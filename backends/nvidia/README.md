# GPU Power & Performance Characterization

Independent extension to the CSE142 parallelism repository. Original files are
unchanged. Baseline: `0f65702`. No GPT-2 source was found in its 28 tracked files;
this module supplies microbenchmarks, not GPT-2 or a GPU control policy.

## Build and test

C11 compiler, CMake >=3.18 and Python >=3.9 suffice for the collector and portable
tests. No Python packages or CUDA headers are needed for the collector.
From the repository root:

```sh
cmake -S backends/nvidia -B backends/nvidia/build -DCMAKE_BUILD_TYPE=Release
cmake --build backends/nvidia/build -j
ctest --test-dir backends/nvidia/build --output-on-failure
```

Real benchmarks require Linux, an NVIDIA CUDA GPU, compatible NVIDIA driver and
CUDA toolkit with `nvcc` visible to CMake. Set `-DCMAKE_CUDA_ARCHITECTURES` to your
GPU's SM architecture if required. Without CUDA, CMake omits the benchmark target
and the hardware test is explicitly skipped.

```sh
cd backends/nvidia
python3 -m unittest discover -s tests -v
# Real GPU correctness smoke checks; every output element is checked:
./build/gpu_benchmark compute 0 65536 1 128
./build/gpu_benchmark memory 0 65536 1 128
# Two workloads x two block sizes x three repetitions:
python3 run.py --output results/baseline --seconds 10 --repeats 3 \
  --elements 16777216 --blocks 128 256 --interval-ms 100
```

Always choose a new output directory; existing results are never overwritten.
`--device` is a CUDA-visible ordinal (default 0). The runner probes its PCI bus ID
and passes that ID to NVML, avoiding ordinal-order mismatches. Use full GPUs;
MIG partitions are unsupported because board power cannot isolate a partition.
Run on an otherwise idle GPU. Record cooling/ambient conditions and keep workload
size, duration and block sizes fixed across comparisons. Inspect thermal drift
and repeat variation. Sweep order is deterministic; there is no automatic cooldown
or randomization. No power limits, clocks or privileged system state are modified.

## CLI and data contract

`gpu_telemetry PCI_BUS_ID INTERVAL_MS SAMPLES` writes CSV to stdout and diagnostics
to stderr. SIGINT/SIGTERM stops it cleanly. Exit 0 = success, 2 = bad arguments,
77 = unavailable library/driver or initialization permission, 1 = operational error.
Each sample records CLOCK_MONOTONIC start/end nanoseconds, power and power limit in
mW, P-state, temperature in Celsius, SM clock in MHz and energy counter in mJ.
Each metric has a status field: 0 means success, 3 means unsupported. Failed metrics
are empty, never fabricated zeros. Query overhead adds to the requested sampling
period; actual timestamps govern integration.

`gpu_benchmark --probe DEVICE` returns physical PCI identity. The workload command
is `gpu_benchmark compute|memory DEVICE ELEMENTS SECONDS BLOCK`. Compute uses four
FMA chains and 1024 iterations: 8192 FLOPs per element. Memory performs
`out = a + 2*b`: 12 logical bytes per element. Allocation, transfers, warmup and
full CPU-reference output validation are outside the reported workload window.
CUDA errors fail the run. CUDA event time and host monotonic boundaries are both
saved. Host timing includes launch/synchronization gaps between iterations.

Each experiment saves a `manifest.json` with configuration, platform, Python,
Git revision/dirty state, CUDA visibility, PCI identity, telemetry source and status.
Optional `nvidia-smi.txt` captures driver/device state. Each workload/size/block/repeat
folder has raw `telemetry.csv`, `benchmark.json`, `summary.json`, and stderr logs.
Skipped runs return 77 and retain a manifest. Failed runs retain partial files.
Subprocess timeouts include 120 seconds beyond the requested duration for setup and
validation; collectors are always terminated and reaped.

```sh
python3 analytics.py results/baseline/compute-n16777216-b128-r0/telemetry.csv \
  results/baseline/compute-n16777216-b128-r0/benchmark.json --interval-ms 100
```

Energy is the trapezoidal integral of power over the host workload window, with
linearly interpolated boundaries. Samples must bracket the entire window. Missing,
nonfinite or negative readings, duplicate/reversed timestamps, gaps greater than
five requested periods, invalid benchmark records and nonpositive energy fail
analysis. Throughput and power use the same window: work/s, W = J/s, and
performance-per-watt = work/J. CUDA event time is not mixed with host-window energy.

## Interpretation limits

Board power includes baseline consumption and unrelated GPU activity. Recent GPUs
may report one-second averaged power, so sampling faster does not create higher
sensor resolution. Use 10-second or longer runs and inspect raw traces. There is
no idle subtraction. The energy counter is logged for future cross-checks but not
used for endpoint-aligned energy calculation.

Compute is an FMA workload, not GEMM/tensor-core peak performance. Memory reports
logical traffic, not measured DRAM transactions: small arrays can measure cache
bandwidth. Default memory buffers total 192 MiB; increase size to exceed your GPU's
cache, within device memory limits. These tools make no speedup or energy claims
without real hardware measurements.

See [architecture](docs/ARCHITECTURE.md) and [actual validation](docs/VALIDATION.md).
References: [NVML device queries](https://docs.nvidia.com/deploy/nvml-api/latest/api/group__nvmlDeviceQueries.html),
[CUDA runtime API](https://docs.nvidia.com/cuda/cuda-runtime-api/index.html).
