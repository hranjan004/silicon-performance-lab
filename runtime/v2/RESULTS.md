# Measured results and limits — October 29, 2026

**Selected candidate: eight lanes at 30 MHz, 1 Mbaud UART.** This is the fastest
of the tested timing-passing variants for resident dot products. It is not a
claim of global optimality or physical hardware throughput. Initial implementation had no board available. The subsequent authorized
programming and hardware tests are recorded below; nothing was published.

## Subsequent physical-board validation

The board was connected and programmed at the user's request on October 29.
A complete 16 MiB flash backup was saved and independently verified before writing.
Programming verification passed and CDONE was high. The physical runtime handshake
reports 30 MHz. All 1,000 initial and 10,000 sustained mixed D/X requests matched
independent reference results. The sustained run measured **702.27 jobs/s**, with
**368.956 ms** upload time and **14,608.6 ms** total application time. Device-reported
active cycles remained **35**, separate from host/transport latency.

A further 1,000-job window-one baseline passed at **62.50 jobs/s**. Window 16
therefore delivered about **11.2×** the measured host throughput on this setup.
The 16 ms mean window-one service time suggests a host/USB batching bottleneck,
but does not by itself identify a specific driver setting.

Three deliberate uninitialized-vector rejections and fresh-epoch recoveries
passed, followed by a correct uploaded-vector result. These do not establish
recovery from every physical fault or long-duration reliability.

The hardware rate is about **22.5%** of the ideal 3125-job/s response ceiling,
so the real-hardware >=80% target is **not met**. The much higher pin-level
simulation result omitted USB/driver/host effects. Their individual contributions
have not yet been isolated. See [session evidence and restore instructions](evidence/hardware-2026-10-29/README.md).

## Kernel comparison (same arbitrary-input 256-pair workload)

| Lanes | Clock target | Active cycles | Active latency from cycles | Routed LC | EBR / DSP | nextpnr Fmax estimate | Result |
|---|---:|---:|---:|---:|---|---:|---|
| 1 | 24 MHz | 259 | 10.792 µs | 2450 | 16 / 1 | 30.15 MHz | pass |
| 2 | 24 MHz | 131 | 5.458 µs | 2550 | 18 / 2 | 31.96 MHz | pass |
| 4 | 24 MHz | 67 | 2.792 µs | 2918 | 22 / 4 | 30.46 MHz | pass |
| 8 | 24 MHz | 35 | 1.458 µs | 3838 | 30 / 8 | 33.68 MHz | pass |
| **8** | **30 MHz** | **35** | **1.167 µs** | **3835** | **30 / 8** | **31.22 MHz** | **selected** |
| 8 | 36 MHz | 35 | — | — | 30 / 8 | 31.28 MHz (fails 36 MHz) | rejected |

Cycle counts are from RTL and mapped-primitive simulations. Latencies are derived
from those counts at the target clock. Eight lanes reduce active cycles by
259/35 = **7.4×** at equal clock. The scheduler's minimum measured interval is
41 clocks: six additional clocks per resident kernel. This meets the <=12-clock
overhead target. FPGA capacity is 5280 LC, 30 EBR and 8 DSP; the selected design
has no EBR or DSP headroom. All four SPRAM blocks are unused.

The first 30 MHz trial failed at a post-route 28.72 MHz. Its critical path was
packet validation. Registering header/identity/reset checks before the final
CRC byte and accounting credits at descriptor admission shortened that path.
The resulting 30 MHz variant passes; the failed before report is retained in
`evidence/before-parser-pipeline-30mhz-route.log`. No timing failure was waived.
`evidence/build.json` records tool versions, source/pin hashes, resource counts,
selection and bitstream hashes; the full synthesis/route/timing reports accompany it.

## Communication comparison

At 24 MHz and 1 Mbaud, the pin-level UART model measures:

| Host window | Resident jobs/s | 1 KiB upload time | Provenance |
|---|---:|---:|---|
| 1 | 1770.17 | 144.224 ms | RTL UART pins, no USB or OS |
| 16 | 2960.27 | 86.454 ms | RTL UART pins, no USB or OS |

The same 128 resident dot requests give **1.67×** higher simulated throughput
with batching. A 32-byte response at 1 Mbaud/8N1 has an ideal ceiling of 3125
jobs/s; window 16 reaches 94.7% in this model. Active kernel time is around a
microsecond; one response consumes at least 320 µs of wire time. Increasing core
clock has little effect on end-to-end UART throughput. See
`evidence/uart-benchmark.json` for the selected 30 MHz run: 2965.31 jobs/s and 86.312 ms upload time.

An upload sends 256 × (24 request + 32 response) bytes for only 1024 input bytes.
The link is full duplex, so those byte counts must not simply be summed into a
batched latency prediction. Nevertheless, fresh-data jobs are strongly upload
bound. Resident reuse should not be presented as fresh-vector application speed.

The C++ benchmark reports upload_ms, resident_jobs_per_s, application_ms,
mean_queue_ms, mean_service_ms, mean_total_ms, cycles and handshake clock. Its
PTY and interactive RTL results are saved with explicit simulation provenance.
They verify the software path and outputs; their wall times measure the emulator
and host scheduler, not the accelerator. There is no measured FPGA-vs-CPU speedup.

## Target assessment

- Kernel cycle, queue overhead and resource/timing targets: met in simulation
  and implementation-tool reports; selected clock increased from 24 to 30 MHz.
- >=80% sustained link ceiling on real hardware: **not met**; measured about 22.5%.
  UART simulation exceeds it, but USB/driver/host effects remain to be isolated.
- Correctness and recovery: independent reference outputs, random queues,
  fault injection, mapped arithmetic, closed-loop C++/RTL and sanitizer checks pass.
- Physical programming, flash backup and basic recovery: passed in the subsequent
  session. Thermal/power behavior and long-duration qualification remain pending.

The earlier IB11 C/M/R kernel results are different workloads and are not used
as a numerical speedup baseline. All existing runtime files and uncommitted
changes were preserved. Current limits include scalar outputs, fixed 256-pair
length, per-pair upload framing, batch-boundary gaps, no DVI in this candidate,
and no matrix/inference stack. Bulk upload and aggregate completions are the
next useful communication experiments; simply adding arithmetic lanes cannot
remove the measured serial bottleneck.
