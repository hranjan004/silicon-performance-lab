# iCEBreaker hardware performance test — October 25, 2026

Board: iCEBreaker V1.1a, 12-bit DVI Pmod V1.1b. The user confirmed that the external monitor displays the triangle. No FPGA programming or clock changes were performed for these tests.

## Actual results

All recorded transactions passed the existing protocol and independent workload checks. Three warmups per workload preceded three approximately five-second windows per workload, with rotated command order. Continuous DVI scanout remained enabled. Host timing includes UART transfer and Python correctness validation.

| Workload | Passed transactions | Host median | Host p95 | End-to-end throughput | Device-counter throughput |
|---|---:|---:|---:|---:|---:|
| Integer compute | 938 | 15.744 ms | 16.404 ms | 1.023 million integer updates/s | 100.500 million integer updates/s |
| BRAM transfers | 938 | 15.685 ms | 15.939 ms | 0.512 million logical BRAM bytes/s | 100.451 million logical BRAM bytes/s |
| Rasterization | 237 | 63.679 ms | 65.384 ms | 0.064 million pixel tests/s | 25.125 million pixel tests/s |

## Interpretation

Device-counter throughput uses returned active cycle counts divided by the configured 25.125 MHz clock. The oscillator frequency was not independently measured. The nearly fixed device result is a deterministic workload property; it is not a distribution of physical wall-clock latency. End-to-end throughput counts completed validated work over each entire host measurement window.

The small kernels spend most of a transaction waiting on USB/UART and host processing. They are not a sustained compute-saturation or maximum-board-power test. The kernel-active fraction does not describe total FPGA utilization because video scanout and other logic continue operating.

- Integer compute: kernel active time / host window = 1.018%.
- BRAM transfers: kernel active time / host window = 0.509%.
- Rasterization: kernel active time / host window = 0.255%.

## Power and energy: not measured

The user reports no power meter connected. A hex seven-segment Pmod is a display, not a power sensor. Watts, joules and performance per watt are unavailable; no software estimate is substituted. Additional attached Pmods/devices were not electrically inventoried. They must be documented as part of the measurement scope if supplied through a future meter.

An external logging meter or a suitable voltage/current-sensing module is required. Its measurement interval must match completed work in the transaction log. A USB descriptor current rating, supply limit or host-Mac power estimate is not an FPGA power measurement.

## Reproduce

From the project folder (use a fresh output directory):

```sh
python3 backends/icebreaker/benchmark.py \
  --port /dev/cu.usbserial-YOUR-PORT \
  --seconds 5 --trials 3 \
  --output data/runs/icebreaker-repeat
```

Raw results: `results.json`. Every measured transaction: `transactions.csv`, including wall-clock timestamps for potential meter alignment. Wall-clock/meter synchronization is not established automatically. Warmup transactions are excluded from the CSV and summary.

No energy result may be derived from this run without an aligned trace recorded over the same interval. A future power test must rerun the workload while capturing power.
