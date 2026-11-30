# Validation and evidence scope

All commands run October 29, 2026. Physical testing was initially unavailable; the subsequent programming session
passed 12,000 validated jobs and three fresh-epoch recoveries. See
[evidence/hardware-2026-10-29](evidence/hardware-2026-10-29/README.md).
`TARGETS.md` records targets set before implementation; `RESULTS.md` reports the
final measured/estimated results and the remaining gap to hardware validation.

| Layer | Coverage |
|---|---|
| RTL arithmetic | 30 independent random/extreme input sets per 1/2/4/8 lane variant, dot and XOR reduction; signed -32768×-32768 and modulo overflow |
| Mapped primitives | 1- and 8-lane arithmetic repeated using Yosys output and installed SB_MAC16/EBR models |
| Queue | Random signed uploads and stalled consumers, full queues, ordered memory replacement, invalid descriptors, watchdog injection and global reset |
| Framing | Tests for invalid length/version, corrupt CRC, stale epoch, duplicate ID, partial-request expiry, credit exhaustion, reset during reply, reset invalidation and raster rejection |
| C++ runtime | 800 concurrent submissions from 8 threads, bounded capacity, unique IDs, fault cancellation, fresh-epoch recovery, output lifetime and draining destructor |
| POSIX transport | Fragmented replies; injected CRC, ID, epoch, credit, status, truncation, missing reply and wrong-result faults |
| Closed loop | Actual C++ runtime ↔ PTY ↔ interactive Icarus link/queue/kernel; arbitrary uploaded input and independently checked results |
| Pin-level UART | Real UART RTL in both directions at 1 Mbaud; complete uploads and 128 resident dot requests, windows 1 and 16, CRC and reference validation |
| Software diagnostics | C++17 warnings as errors; ASan and UBSan |
| Legacy regression | Original runtime tests, 80,000 randomized FIFO cycles and original queue suite; 8 FPGA Python tests, controller/UART/video simulations; 13 project tests |
| Placement and routing | All variant reports and rejected clock trials retained; no timing exceptions or `--timing-allow-fail` |
| Hardware | Subsequently programmed and verified; 12,000 validated jobs and 3 recovery cycles; no new power data |

Reproduce with `make -C runtime/v2 test`, `make -C runtime/v2 mapped`,
`make -C runtime/v2 sanitize`, `make -C runtime/v2 uart` and
`make -C runtime/v2 build-fpga`. The old suite remains available through
`make -C runtime test`, `sh runtime/rtl/test.sh`, `npm run test:fpga`, `npm test`.
The dashboard suite needs permission to listen on loopback; it passed with that
access after the sandbox initially denied its local server.

Fault tests take their expected results from independent C++/Python/testbench
calculations. PTY timing reflects a software endpoint; bridge timing reflects
Icarus execution speed; neither is physical throughput. UART model results omit
USB scheduling, OS pauses, oscillator error, cable noise and real device behavior.
nextpnr reports are routed timing estimates, not an oscilloscope measurement or
vendor signoff. Hardware must still verify UART tolerance and long-running resets.

Source preservation is checked against `evidence/baseline-manifest.json`: all 21
recorded pre-existing files remained byte-for-byte unchanged. The original
`runtime/rtl/queued_accelerator.v` and IB11 transport remain separate baselines.
The prior 2,113 hardware transactions are still Python-harness measurements and
are not attributed to SPL2 or the new C++ runtime.
