# Architecture and measurement contract

## Integration

All additions live in `gpu_characterization/`, independent of the course Makefile.
The feature branch starts at `0f65702`. This project observes GPU power/performance;
it does not implement DVFS control, firmware, drivers or P-state transitions.

## Data flow

1. Python records configuration and probes the CUDA-visible device's PCI bus ID.
2. The C collector resolves that same physical device using NVML and flushes a sample.
3. Runner waits for that complete sample before launching the benchmark.
4. CUDA allocates, warms up, then repeats kernels within a host CLOCK_MONOTONIC window.
5. CUDA records event elapsed time separately and validates every output element.
6. Collector continues past workload completion, then is signalled and reaped.
7. Analytics clips and integrates sampled power over the exact host workload window.
8. Runner saves per-run outputs and a completed, skipped, failed or interrupted manifest.

## Components and design decisions

`src/telemetry.c` loads a minimal stable NVML C ABI subset dynamically. Required
initialization, shutdown and PCI lookup symbols must exist. Optional missing
symbols/readings become empty CSV fields with numeric status codes. The explicit
local ABI declarations allow a toolkit-free C build; the synthetic fixture tests
our ABI usage, not NVIDIA's driver implementation. Hardware validation remains
necessary. Sample start/end timestamps expose the query-batch duration; reads are
not atomic across sensors. Sampling sleeps after each batch.

`src/benchmark.cu` has observable output to prevent dead-code elimination. The
compute kernel counts eight FLOPs per iteration per element (four FMAs); memory
counts two input reads and one output write. CUDA errors are checked at API calls,
launches and synchronization. CPU-reference validation occurs after timing and
checks all elements. CUDA event time includes stream idle gaps between launches.

`run.py` owns subprocess lifetimes, bounded timeouts, logs, provenance and sequential
sweeps. It uses argument arrays, not shell commands. Results are never overwritten.
A custom library supplied via GPUCHAR_NVML_LIBRARY is recorded as `custom_library`;
production uses `libnvidia-ml.so.1`. Tests inject synthetic libraries only into their
subprocesses. The runner gives collection an extra two sample periods after the
benchmark; analytics still verifies actual bracketing rather than assuming it.

`analytics.py` interpolates power at clipped interval boundaries and sums
E[J] = sum((P0[mW]+P1[mW])/2 * dt[s])/1000. No missing data are bridged; no data are
extrapolated. Gaps over five configured periods fail analysis. Throughput and
average power share the host window, so efficiency = total work / energy.

## Testing and limitations

Analytical tests check constant/ramp power, clipped boundaries, units, missing
readings, nonfinite values, ordering, coverage and invalid benchmark records.
A compiled synthetic NVML library exercises C loading, argument validation,
unsupported metrics, unavailable drivers/libraries and unexpected errors.
The end-to-end test runs the real collector with synthetic NVML and a synthetic
benchmark to exercise orchestration and saved artifacts; it is not a GPU result.
Hardware tests check both kernels only when CUDA is built and a device is available.

Linux/NVIDIA acceptance requires compilation for the target SM, both correctness
checks, real NVML validation, and repeated 10-second experiments on an idle GPU.
Use compute-sanitizer where available. Inspect power, temperature, clocks and
P-state changes, retain raw traces, and quantify variation before drawing conclusions.

Limitations: board-level rather than process energy; no MIG isolation; no automatic
frequency/power changes; no thermal stabilization or randomized sweep order;
no endpoint-aligned energy-counter estimate; power sensor averaging/query latency;
logical memory traffic; host launch overhead. A lost GPU produces status-coded
missing readings, invalidating energy analysis. The existing course build also
requires its own Linux/x86 and course-specific dependencies; it is not replaced.
