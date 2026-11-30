# FPGA Accelerator Runtime — v1

C++17 asynchronous host runtime for Silicon Performance Lab's existing iCEBreaker
compute, BRAM and raster kernels. Runs on macOS and Linux using POSIX serial I/O.
No third-party C++ libraries are needed.

An experimental [RAM/ROM device queue subsystem](rtl/MEMORY-RULES.md) now reuses
the same kernels behind command/completion FIFOs and a registered policy ROM.
It is tested in RTL and synthesized to iCE40 primitives. The C++ UART path below
still uses the original IB11 interface; a framed transport adapter is pending.

## Run locally

From the repository root:

```sh
npm run build:runtime
npm run test:runtime
runtime/build/spl-runtime --simulate --count 300 --depth 16
```

`--simulate` runs a CPU reference implementation. Its timings are host software
measurements, not FPGA execution or UART throughput. JSON explicitly identifies
this backend as `host_simulation` and omits device cycle measurements.

For a board **already running the Silicon Performance Lab IB11 bitstream**:

```sh
runtime/build/spl-runtime --port /dev/cu.usbserial-YOUR-PORT --count 300 --depth 16 > runtime-hardware.json
```

Use the UART interface you previously verified. Stop other serial applications
first. The runtime claims exclusive terminal access against subsequent opens;
it cannot evict another process that already holds the port. Startup drains the
automatic raster response and requires 150 ms of quiet, within a 3 second bound.
It does not program flash, change the FPGA image, or modify power settings.
The gpupm-lab bitstream uses a different protocol and is not compatible.

## Architecture and ownership

```text
concurrent C++ callers
    → bounded host command ring (IDs assigned under lock)
    → one device worker / one outstanding UART transaction
    → existing FPGA controller → compute / BRAM / raster
    → validated response → promise → caller-owned future/result
```

The ring capacity includes queued and actively executing work. `try_submit`
returns an empty optional when full, without changing the device or consuming an
ID. Unsupported kernels throw before submission. Accepted submissions receive
monotonically increasing host IDs and execute FIFO in acceptance order. Calls
from different threads are ordered by the submission mutex.

Each completion owns its raster bytes. Results survive the next command and
runtime destruction; clients do not borrow device or worker memory. The runtime
holds at most `capacity` outstanding commands. Clients retaining arbitrarily many
completed futures can still consume arbitrarily much client memory.

```cpp
#include "runtime.hpp"
spl::Runtime device(spl::simulator(), 16);
auto ticket = device.try_submit(spl::Kernel::raster);
if (ticket) {
    auto completion = ticket->completion.get(); // throws on a failed transaction
    // completion.id, queue_ms, service_ms, total_ms, result.framebuffer
}
```

Build a client with `-std=c++17 -pthread -Iruntime/include` and link
`runtime/src/runtime.cpp` and `runtime/src/serial.cpp`. The CLI demonstrates a
window of multiple submissions followed by future collection. Submission batching
does not combine wire packets or imply parallel device execution.

## Existing kernels

| Kernel | Work | Returned data |
|---|---|---|
| Compute (`C`) | Four recurrence lanes, 16,384 updates | Final lane XOR |
| BRAM (`M`) | 1,024-word write/read test, 8,192 logical bytes | Word sum |
| Raster (`R`) | Fixed triangle, 4,096 pixel tests | Coverage and 512-byte framebuffer |

The runtime validates the complete IB11 header, version, clock, command echo,
packet checksum, counts and reference result; raster validation covers every byte.
This retains the original fixed kernels and unchanged FPGA bitstream. It does
not yet support arbitrary input buffers, vector addition, GEMM or model inference.

## Deadlines and failure recovery

The configurable `--timeout-ms` (default 3000) starts when a command enters service,
not at submission. Queue waiting is reported separately. Serial reads/writes are
nonblocking and use a monotonic deadline, including fragmented responses.

A timeout, disconnect, malformed reply or incorrect result faults the runtime.
The active future fails, queued futures fail as cancelled, and new submissions
are rejected. No command is silently retried. Since IB11 has no wire request IDs
or reset handshake, a late reply cannot safely be matched after a timeout.

For hardware recovery, close the failed runtime, reset the board into the known
IB11 image, and create a new runtime. Do not treat flushing the serial port as a
device reset. The C++ `recover(fresh_transport)` API is available for an idle,
faulted runtime once the caller has re-established synchronization. Unit tests
exercise this with a fresh simulator; hardware recovery has not been validated.

Destruction stops accepting work and drains accepted work before joining the
worker. With the built-in serial backend, an unresponsive transaction faults and
cancels the remaining queue. Custom Transport implementations must honor their
deadline; the runtime cannot forcibly interrupt arbitrary blocking user code.
Callers must finish their submission threads before destroying the runtime.

## Measurements

JSON includes request IDs, kernel, queue wait, service time and total completion
latency. Percentiles use nearest rank and describe the mixed C/M/R workload.
Throughput counts validated commands over the complete submission/collection run.

Service time includes USB/UART, host scheduling and validation. Hardware replies
also supply active kernel cycles at 25.125 MHz; they exclude queueing and transport.
Keep these quantities separate. Queue depth hides caller scheduling gaps but
cannot overcome the serial link's bandwidth or execute kernels concurrently.

## Validation

```sh
npm run test:runtime
npm run test:runtime:sanitize
npm run test:fpga
```

- Bounded capacity including active work, ring wraparound and 800 submissions
  from eight threads, unique IDs, owned buffers and graceful shutdown.
- Injected failure and deadline expiry, queued cancellation, rejected submission
  after fault and successful recovery on a fresh transport.
- Actual POSIX serial backend against a pseudo-terminal: fragmented frames,
  truncation, checksum corruption, wrong identity, wrong command and wrong result.
- When Icarus Verilog is installed, freshly simulated controller/core replies are
  replayed through the serial backend and validated by C++ (otherwise explicit skip).
- AddressSanitizer and UndefinedBehaviorSanitizer.

Pseudo-terminal tests are transport simulation, even though they exercise the
same `--port` code used on hardware. RTL reply replay validates compatibility;
it is not a closed-loop hardware or cycle-accurate host co-simulation. Earlier
2,113 board transactions belong to the original Python harness, not this runtime.
See [validation record](VALIDATION.md).

## Next protocol revision

1. Add framed requests with on-wire ID, epoch, payload length and checksum, plus
   a reset/handshake command. Reject malformed descriptors explicitly.
2. Connect the implemented `rtl/queued_accelerator.v` descriptor/completion queues
   to that transport. Internal backpressure and watchdog recovery are tested;
   wire credits, reset acknowledgement and board integration remain pending.
3. Add bounded input/output BRAM regions and explicit upload/download commands;
   define buffer ownership until completion, bounds checks and overlap semantics.
4. Implement vector add, then tiled integer matrix multiplication, with CPU
   comparison and randomized dimensions/overflow cases.
5. Re-synthesize, check timing/resources, and validate on the board before claiming
   device-side queueing or hardware performance improvements.

The C++ UART runtime uses host request IDs and a host ring only. The separate RTL
extension has device command/completion queues, but is not yet reachable over
UART. Neither path implements DMA, PCIe, zero-copy or an inference scheduler.
