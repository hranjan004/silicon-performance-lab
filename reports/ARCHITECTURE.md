# Architecture and migration

The user-facing entry point has moved from Jupyter to a local JavaScript dashboard.
The original repository remains untouched. The new folder has no notebook runtime.

## Request and measurement path

Browser → loopback Node.js server → JavaScript runner → native Swift executable →
Core ML → permitted CPU/GPU/Neural Engine devices → measured JSON → dashboard.

`POST /api/run` starts only the fixed bundled benchmark. Host and Origin validation
prevent another website from launching benchmarks through the local endpoint;
concurrent runs are rejected. Static serving uses an explicit allowlist, not arbitrary
filesystem paths. No external fonts, scripts, analytics or frontend dependencies.

The runner creates a timestamped directory, collects a sanitized hardware snapshot,
runs the native process with a three-minute timeout, captures diagnostic output and
saves the result. Only successful runs replace the latest-result JSON. Failed runs
retain their failure and log files. The source and model specification are hashed.
Model weights are part of the included deterministic model package; the seed and
generator are preserved. Dynamic hardware conditions remain a reproducibility limit.

Native code compiles the model, loads each compute policy, obtains a compute plan,
warms up, validates all output elements and measures three trials. Model output
names are taken from the model description. Input buffers are reused. Timings are
native synchronous prediction-call latency, not browser or Node request latency.

## Migration boundary

The existing CUDA/NVML backend is copied into `backends/nvidia` without generated
build products. Both original
notebooks' Markdown/code cells are exported into Markdown documents. The active
project contains no `.ipynb` files. Original notebook outputs and images remain
available in the original repository, which is left intact as a recovery source.

This is a new local project, not a force-push or rewrite of the coursework repository.
The previous no-push/no-merge constraint remains in effect.

## Limits and next experiments

Core ML device preferences are not proof of exclusive hardware execution. In this
workload, CPU + GPU can choose CPU operations. No direct Neural Engine utilization,
energy or wattage sensor is read. Core ML accelerates supported inference operations;
this project does not expose undocumented Neural Engine APIs or train on the ANE.

The CPU reference uses the same FP16 model. Add an independent mathematical reference
and several input distributions for deeper numerical validation. Use Instruments
Core ML profiling to inspect actual execution. Longer workloads, randomized policy
order, AC power and repeated sessions would strengthen performance conclusions.

## Active FPGA target: iCEBreaker V1.1a + DVI V1.1b

The default FPGA scripts and dashboard now use `backends/icebreaker`. Its UP5K-SG48 build adds independent framebuffer readout for RGB444 DVI scanout on PMOD1A/PMOD1B. The shared system/pixel clock is 25.125 MHz from a 12 MHz input. Its protocol identity is `IB11`; hardware data is saved to `data/icebreaker.json`, separate from Cu records. See `ICEBREAKER.md` for the wiring map, cycle definitions, video timings and external-power methodology. The Cu V2 implementation remains historical and its bitstream must not be loaded onto iCEBreaker.
