# Mac hardware report

Captured: 2026-10-24T20:44:00.302Z

## Observed hardware

- Model: MacBook Pro (Mac16,1)
- SoC: Apple M4
- CPU layout: proc 10:4:6 (10 cores: 4 performance + 6 efficiency on this M4)
- Unified memory: 24 GB; reported type LPDDR5; vendor Hynix
- Integrated GPU: Apple M4; 10 cores; Metal status: Metal 3 supported
- macOS: macOS 15.7.4 (24G517)
- Kernel: Darwin 24.6.0
- Firmware: 13822.81.10
- Power source at capture: Battery Power; battery 59%

## Native framework queries

Core ML reports 16 Neural Engine cores. Metal device: Apple M4; unified memory: true; Metal 3: true. ProcessInfo reports 10 logical processors and 24 GiB physical memory. Metal recommended working set: 16.00 GiB (a runtime budget, not dedicated VRAM).

## Storage

Internal APPLE SSD AP0512Z ssd; interface Apple Fabric; filesystem APFS. APFS capacity 494.38 GB; shared-container free space 34.24 GB. SMART status: Verified. Capacity is the reported APFS volume/container capacity, not an independent raw NAND capacity measurement.

## Published hardware specifications

Apple lists a 16-core Neural Engine and 120 GB/s unified-memory bandwidth for this model. These are specifications, not measurements from this experiment. [Apple technical specifications](https://support.apple.com/en-au/121552).

## Implications for this project

The CPU, GPU and Neural Engine share unified memory. Core ML routes supported operations according to the selected compute policy; CPU fallback remains possible. JavaScript runs the dashboard and orchestration, while native Swift executes the model through Core ML. The browser itself does not directly program the Neural Engine. NVIDIA CUDA/NVML cannot characterize this Apple GPU, so the earlier backend is retained separately for Linux/NVIDIA machines.

The benchmark uses a locally generated, deterministic four-layer convolution model with FP16 internal arithmetic and FP32 inputs/outputs. It is a synthetic inference workload, not GPT-2, training, or application-level AI quality evaluation. CPU and GPU selections here also mean Core ML policies, not isolated raw hardware peak throughput.

## Measurement boundaries

The report does not measure device power, energy, Neural Engine utilization, physical memory bandwidth, sustained clock speed, thermal headroom or battery life. Core ML compute-plan preferences do not prove exclusive runtime hardware execution. No performance-per-watt claim is made. Battery operation, background applications, policy order and thermal conditions can affect timing. Record repeat experiments on AC power before treating differences as stable.

## Provenance and privacy

Collected locally with system_profiler hardware/display/memory/software/storage queries and pmset battery status. Serial numbers, platform UUIDs, provisioning IDs, volume UUIDs and user names are excluded from saved data. Published specifications are kept separate from observed fields.
