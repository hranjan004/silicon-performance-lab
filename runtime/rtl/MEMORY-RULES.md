# RAM, ROM and FIFO contract

Research checked October 29, 2026. This directory adds an experimental **device
queue subsystem** to Silicon Performance Lab. It reuses the existing C/M/R kernel
core. It is simulated and synthesized, but is not connected to the legacy IB11
UART controller or the C++ host runtime yet. No new board image was programmed.

## What the research changed

Lattice describes iCE40 EBR as synchronous memory with separate read/write ports,
and says read output is undefined until the first valid read. Therefore the FIFO
uses a clocked read and a separate validity signal; reset invalidates entries
instead of treating old RAM contents as meaningful. ROM initialization is a
configuration-time operation, separate from resetting control logic.
[Lattice FPGA-TN-02002-1.7, sections 3.3–3.6](https://www.latticesemi.com/view_document?document_id=47775).

Yosys documents synchronous-read patterns for block RAM, target-dependent
read/write collision semantics, and RAM-style selection. Our FIFO deliberately
avoids accepted same-address read/write collisions. Synthesis must actually
produce `SB_RAM40_4K`, and its mapped model must pass the FIFO test. The sparse
kernel ROM may optimize into LUTs; forcing it into EBR would waste capacity.
[Yosys memory handling](https://yosyshq.readthedocs.io/projects/yosys/en/v0.50/using_yosys/synthesis/memory.html).

Cummings distinguishes a single-clock occupancy counter from asynchronous FIFO
pointer synchronization. This design uses one clock only. A future multi-clock
variant needs a separate CDC design with synchronized Gray pointers and reset
handling; substituting two clocks into this module is invalid.
[Cummings, FIFO Style #1](https://www.paradigm-works.com/hubfs/49408364/technical-library/Sunburst/CummingsSNUG2002SJ_FIFO1_rev1_3.pdf).

## Our FIFO interface rules

`ram_fifo` has one write request and one synchronous read request per clock.
Depth is `2**ADDR_BITS`; tested depths are 2, 4, 16 and 256. Width is configurable.
Occupancy has `ADDR_BITS+1` bits so it can represent the full depth.

At a rising edge:

```text
write_accept = push AND NOT full AND NOT reset
read_accept  = pop  AND NOT empty AND NOT reset
next_count   = count + write_accept - read_accept
```

| State before edge | push + pop behavior |
|---|---|
| Empty | Accept write only; signal underflow for pop; no bypass |
| Partly full | Accept both; occupancy unchanged; read old head and append new tail |
| Full | Accept read only; signal overflow for push; retry write next cycle |
| Reset | Accept neither; clear pointers/count/valid/error flags |

These are deliberate conservative boundary choices, not universal FIFO behavior.
In particular, the full FIFO does not accept a simultaneous replacement write.
This avoids relying on physical RAM read-during-write behavior at a shared address.

- `rdata` and `rvalid` update after the accepted read edge. The consuming sequential
  logic sees that valid/data pair at the following edge. This is **not** FWFT.
- `rvalid` is a one-cycle indication, not a held ready/valid output. Once a reader
  requests a pop, it must capture the response; this interface has no response stall.
- RAM bytes and the read register are not cleared by reset. Data without `rvalid`
  is unspecified. This is logical invalidation, not secure memory erasure.
- `overflow` and `underflow` are one-cycle rejected-request indicators. Rejected
  requests must not change pointers, occupancy or stored data.
- Writes and reads use the same clock and explicit enables; no gated clocks.
- Both pointers wrap naturally at the configured power-of-two depth.

## Queued accelerator interface

```text
descriptor valid/ready
    → 64-bit command RAM FIFO
    → dispatcher → registered kernel policy ROM
    → existing compute / BRAM / raster engine
    → 160-bit completion RAM FIFO
    → completion pop + registered valid/data
```

Descriptor layout, most significant field first:

```text
request_id[31:0] | reserved[23:0] = 0 | opcode[7:0]
```

Completion layout (five 32-bit fields):

```text
request_id | status | active_cycles | work_units | result_checksum
```

| Status | Meaning |
|---|---|
| 0 | Kernel completed and cycle/work counts match ROM policy |
| 1 | Unknown opcode or nonzero reserved descriptor bits |
| 2 | Watchdog expired; engine reset before next dispatch |
| 3 | Kernel cycle/work counts differ from ROM policy |

The request ID is supplied by the caller and echoed; it is not deduplicated.
The caller must manage uniqueness across its outstanding requests. There is no
epoch or wire reset handshake in this internal interface yet.

`cmd_valid && cmd_ready` accepts exactly one descriptor. A producer must hold
valid and data stable under backpressure. `command_stalled` reports that state;
it is not a lost-command error. The command FIFO contains waiting descriptors;
the dispatcher can own one additional active descriptor.

Dispatch requires both a queued command and a free completion slot. Only this
dispatcher writes completions, so that free slot remains reserved throughout
execution. A stalled completion consumer eventually stops dispatch, fills the
command queue, and backpressures the producer. No completion is overwritten.

The 256-entry read-only policy table contains C/M/R cycle and work-count constants;
all other entries are invalid. Its registered read needs a wait state before
validation. This is a small policy ROM, not a programmable microcode engine.

Watchdog expiry resets the kernel engine before posting an error and dispatching
later work. A global synchronous reset instead invalidates both queues and drops
active work without posting completions. The future transport must notify/cancel
host futures at that reset boundary. A timeout reset also invalidates the kernel's
display framebuffer; the next successful raster operation restores it.

**Raster ownership:** completions contain metadata and a checksum only. They do
not own a framebuffer snapshot. The video port exposes the engine's latest frame;
subsequent raster work can replace it. A future per-request image interface needs
separate buffer slots or an explicit release protocol. The existing C++ IB11 path
still returns owned frame bytes through its original serialized transactions.

## Related work used

| Project/source | Concrete use in this addition |
|---|---|
| Silicon Performance Lab | Reuse of `backends/icebreaker/rtl/core.v`; existing C/M/R operation and result contracts |
| Your gpupm-lab | Reference-model testing, completion ownership, explicit fault recovery before reuse; independently implemented here without importing its source |
| Your Osmosis lab | Reviewed `tb_osmosis_check.v`; use explicit post-edge sampling and test reset while work is active |
| [verilog-axis](https://github.com/alexforencich/verilog-axis) | Reviewed FIFO and RAM-based stream component organization; the repository points new work to Taxi |
| [Taxi](https://github.com/fpganinja/taxi) | Reviewed modern transport building-block and simulation organization; future comparison target for stream interfaces |

No third-party RTL was copied or vendored. The new queue logic is project-local;
this is not an AXI-Stream implementation or a dependency on Taxi. The related
projects informed the interfaces and tests, not claims of borrowed capabilities.

## Build, tests and resource evidence

From the repository root:

```sh
npm run test:runtime:rtl
npm run build:runtime:rtl
```

The simulation suite checks:

- 20,000 deterministic randomized cycles each at four FIFO depths, plus directed
  full/empty collisions, rejected requests, simultaneous read/write and reset.
- All 256 policy ROM addresses.
- Queued C/M/R results against independent testbench calculations.
- Both queues full, a held valid descriptor, and resumption without duplication.
- Invalid opcode/reserved bits, watchdog fault injection with queued work behind
  the failed command, and reset with active/queued work followed by a clean run.

Synthesis checks block-RAM inference, records tool version and source hashes, and
reruns the depth-16 FIFO test against mapped iCE40 primitives. See
[machine-readable evidence](../evidence/queue-synthesis.json). The current default
queue subsystem uses 24 EBR blocks. This includes the existing kernel memories;
it excludes a new UART packet adapter, board PLL, pin buffers and DVI scanout.
It is not a place-and-route or timing result, and remaining integration must be
re-budgeted before programming a board.

## Next integration boundary

The internal descriptor/completion interface is implemented. A new framed UART
protocol still needs version negotiation, IDs/epochs, credits and reset acknowledgement
before the C++ runtime can use this hardware queue. Do not send raw 64-bit
descriptors to the existing one-byte IB11 interface. That compatibility boundary
is deliberately explicit rather than silently changing the working board protocol.
