# SPL2 queued integer accelerator

Runnable C++17 runtime and a separate compute-only iCEBreaker V1.1a/UP5K-SG48
candidate. The board was subsequently programmed and verified on October 29, 2026; see
[evidence and restore instructions](evidence/hardware-2026-10-29/README.md).
The existing IB11 runtime, core, DVI binary and prior uncommitted files are kept.
A 10,000-job hardware run validated every result at 702.27 jobs/s; long-duration
USB reliability remains unqualified. A November 30, 2026 repeat with a byte-identical rebuild
validated 11,000 more jobs at 2,611 jobs/s (depth 16); see `evidence/hardware-2026-11-30/`.

## Build and reproduce

From the repository root:

```sh
make -C runtime/v2 test          # C++, randomized RTL, PTY faults, C++↔RTL loop
make -C runtime/v2 mapped        # synthesized DSP/EBR primitive simulation
make -C runtime/v2 sanitize      # ASan + UBSan, same host integration suite
make -C runtime/v2 uart          # bit-level UART timing model, depths 1 and 16
make -C runtime/v2 build-fpga    # lane/clock sweep, timing and resource reports
```

Requires C++17, Python 3 standard library, Icarus, Yosys, nextpnr-ice40 and
IceStorm. No command above programs flash. Build products live in
`runtime/build/v2/`; reviewable evidence is in `runtime/v2/evidence/`.
`build.py` does not suppress timing failures. A failed candidate is recorded,
never packed into a new bitstream. Read `evidence/build.json` for passing variants.
The selected eight-lane, 30 MHz candidate is `runtime/v2/bin/icebreaker-spl2.bin`
(SHA-256 in `bin/SHA256SUMS`). A 24 MHz fallback is `runtime/build/v2/lanes-8.bin`.
The tested 36 MHz candidate failed timing and was not packed.

Only after the correct SPL2 image is deliberately loaded on an available board:

```sh
runtime/build/v2/spl-v2 /dev/cu.usbserial-VERIFIED 1000 16 1000000
```

The 115200 CLI option is used by PTY tests and requires a matching UART divisor
if used on a board; the standard candidate images all use 1 Mbaud. Do not point
this command at another experiment's board. The runtime claims exclusive UART
access but cannot evict an existing owner, and never flashes the device.

## Architecture

```text
concurrent C++ callers → bounded queue/futures → batch of ≤16 framed requests
 → UART RX / CRC / epoch / credit checks → 96-bit command EBR FIFO
 → ordered upload or banked vector kernel → 128-bit scalar completion EBR FIFO
 → framed UART reply → identity/count validation → caller-owned scalar result
```

Uploads and kernels share the command queue. Uploading address zero invalidates
old vector data; execution becomes valid after addresses 0..255 complete in order.
All results are independent scalars. No caller can borrow the framebuffer or
observe a subsequent upload through an earlier result. The dispatcher uses the
original synchronous `ram_fifo.v`; its descriptor and completion layout differs
from the separate experimental C/M/R dispatcher.

`D` computes a signed int16 dot product of 256 user-supplied pairs, modulo 2^32.
`X` sums the zero-extended XOR of each pair to exercise memory reads. These are
fixed-length integer primitives, not GEMM or inference. There is no fabricated
CPU speedup: supplying each fresh vector over UART is expensive.

The vector pipeline reads one packed pair per bank, registers signed products
(or XOR values), accumulates per lane, then reduces lane sums. Compare 1/2/4/8
lanes with identical inputs. Eight lanes consume all 8 DSPs and all 30 EBRs;
the four SPRAM blocks remain available but do not supply eight 32-bit ports.
`RESEARCH.md` explains the resource and timing choices and links primary sources.

## Use from C++

```cpp
#include "runtime/v2/runtime.hpp"
spl::v2::Runtime device(port, 1000000, 16);
// Submit W commands for addresses 0..255, collecting futures / honoring full.
auto job = device.try_submit({'D', 0, 0});
if (job) {
    auto result = job->completion.get();
    // result.id, result.cycles, result.result, queue_ms, service_ms, total_ms
}
```

Compile/link `runtime/v2/runtime.cpp` with `-std=c++17 -pthread`. The example CLI
supplies reproducible arbitrary signed inputs, validates every dot/reduction
against an independent reference, and reports upload and resident timings
separately. CLI `backend=serial_transport_requires_provenance` intentionally does
not label a PTY as hardware. Physical measurements must record board/image/port
provenance alongside JSON. Device clock comes from the validated handshake.

Host queue wait ends when the batch enters service. Service includes UART,
scheduling, validation and waiting behind earlier requests in that batch;
active cycles count only kernel work. Application time includes upload and the
resident run; handshake is excluded. The CLI uses batch windows, not a continuously
refilled stream, so window-boundary gaps remain. The deadline covers the batch.
A protocol error faults the runtime, fails pending futures and requires an
explicit fresh-epoch recovery followed by re-upload. See `PROTOCOL.md`.

## Hardware handover

During initial implementation, no `/dev/cu.usb*` port or matching FTDI/iCEBreaker
USB listing was visible; current board image/purpose therefore could not be established. At that stage, no
flash read was attempted (some programmers reset the FPGA while accessing flash).
Before a future programming run: establish board ownership and that gpupm-lab or
another experiment is stopped, read and hash the complete existing SPI flash
with the appropriate board programmer, verify the backup by a second read, and
record the restore command and current SRAM-image provenance. A flash backup
alone does not recover an image that was loaded only into SRAM. Preserve the
matching source/bitstream for that case. Only then program a timing-passing
candidate and validate both UART rates, fault recovery and sustained throughput.
The unchanged IB11 binary is a known project baseline, not a backup of the
currently attached board. No push, commit, release or publication was performed.

## Limits and next bottleneck

Results distinguish RTL cycle measurements, nextpnr timing estimates, pin-level
UART simulation, PTY host measurements and actual board data (none). Do not treat
simulator execution speed or theoretical DSP MAC/s as application throughput.
Uploads currently use one framed pair per request and one reply per pair: 256
requests transfer a 1 KiB data set with substantial overhead. A bounded bulk-upload
format and aggregate acknowledgements are the next communication optimization.
Supporting variable dimensions, larger SPRAM tiles, matrix outputs or DVI in the
same image requires another memory/ownership design and renewed timing checks.
