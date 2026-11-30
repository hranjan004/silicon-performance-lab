# Silicon Performance Lab

**Apple silicon inference benchmarks, custom FPGA graphics, and a C++ accelerator runtime.**

Measure native Core ML predictions on a Mac, build a small graphics accelerator for an iCEBreaker, inspect raw results, and keep simulated performance separate from physical measurements. No notebooks are required.

![Performance lab workflow](docs/assets/workflow.gif)

*Animated architecture illustration, not a live recording. [Static version](docs/assets/workflow.png).*

[Quick start](#quick-start) · [FPGA setup](backends/icebreaker/README.md) · [Measured results](#results-and-evidence) · [Hardware report](reports/HARDWARE.md) · [Architecture](reports/ARCHITECTURE.md)

**New: [SPL2 asynchronous FPGA runtime](runtime/v2/README.md)** — physically
validated on October 29, 2026. C++17 futures, a bounded 16-job window, CRC-protected
UART frames, credit flow control and eight compute lanes run on the iCEBreaker.

| Physical SPL2 measurement | Result |
|---|---:|
| Independently validated benchmark jobs | 12,000 |
| Sustained throughput, depth 16 (10,000 jobs) | 702.266 jobs/s |
| Throughput, depth 1 (1,000 jobs) | 62.5021 jobs/s |
| Throughput improvement with queued work | 11.2× |
| 256-pair dot/reduction device cycles, eight lanes | 35 at 30 MHz |
| Invalid-command rejection and epoch recovery | 3/3 passed |

A repeat on November 30, 2026 with a byte-identical rebuilt bitstream validated 11,000 more jobs,
reaching 2,611 jobs/s at depth 16 and 999 jobs/s at depth 1, with recovery again 3/3
([November 30 evidence](runtime/v2/evidence/hardware-2026-11-30/README.md)).

[Raw hardware evidence](runtime/v2/evidence/hardware-2026-10-29/README.md) ·
[Timing and throughput analysis](runtime/v2/RESULTS.md) ·
[Validation](runtime/v2/VALIDATION.md)

The selected SPL2 image is **compute-only**; the earlier DVI graphics image and
its 2,113 hardware transactions remain separate. The sustained run lasted roughly
15 seconds. Physical throughput reached 22.5% of the ideal reply bandwidth;
the 80% target remains unmet. No power or thermal measurements are claimed.

The [original runtime](runtime/README.md) and its
[RAM/ROM queue extension](runtime/rtl/MEMORY-RULES.md) are retained as earlier
implementations. SPL2 integrates host queues and the framed device protocol.

## What the project does

| Component | Work performed | Evidence available |
|---|---|---|
| JavaScript dashboard | Charts, hardware inventory, experiment controls, exports and DVI preview | Local HTTP and result-contract tests |
| C++17 accelerator runtime | Concurrent host submissions, bounded command ring, futures, serial validation and fault recovery | Eight-producer stress, injected faults, RTL reply integration, ASan/UBSan |
| Swift / Core ML | Four convolution layers under four compute policies | Measured latency distributions and full output checks on an M4 Mac |
| iCEBreaker V1.1a | Integer recurrence, BRAM transfers, triangle rasterization and RGB444 DVI output | RTL simulations, synthesized bitstream and placement/routing timing |
| External power analysis | Integrates an aligned power trace and computes work per joule | Tested integration code; no physical power measurements yet |
| Historical backends | Alchitry Cu V2 and Linux/NVIDIA experiments | Preserved source, documentation and earlier validation |
| CSE142 reference | CPU parallelism coursework and Markdown notebook exports | Original file hashes and migration record |

The active FPGA target is **iCEBreaker V1.1a / iCE40UP5K-SG48 with a 12-bit DVI Pmod V1.1b**. The earlier Cu HX8K binary is incompatible with it.

## Quick start

### Run SPL2

```sh
make -C runtime/v2
make -C runtime/v2 test
```

See the [SPL2 guide](runtime/v2/README.md) for physical UART commands and the
separate compute bitstream. Programming changes the board image.

### Run the original accelerator runtime

Requires a C++17 compiler, Make and Python 3 for tests. Icarus Verilog enables
the additional RTL compatibility test.

```sh
npm run build:runtime
npm run test:runtime
runtime/build/spl-runtime --simulate --count 300 --depth 16
```

See the [runtime guide](runtime/README.md) for the C++ API, physical UART command,
failure semantics, measurement scope and device-protocol roadmap.

### View the dashboard

Node.js 20+ is required. There are no npm runtime dependencies and no front-end build step.

```sh
git clone git@github.com:hranjan004/silicon-performance-lab.git
cd silicon-performance-lab
npm start
```

Open **http://127.0.0.1:4173**. The saved Mac experiment and FPGA simulation are included, so viewing them does not require an attached FPGA. Linux can serve the saved dashboard; collecting a new Mac experiment requires Apple silicon and macOS.

The server listens only on loopback. Benchmark requests require same-origin JSON, and only one native experiment runs at a time. The dashboard cannot flash an FPGA or execute arbitrary shell commands. Stop it with Control-C.

### Collect a fresh Mac experiment

Requirements: Apple silicon Mac, macOS 14.4+, Node.js 20+ and Xcode command-line tools. The recorded system uses macOS 15.7.4.

```sh
npm run build:native
npm run hardware
npm run benchmark
npm test
npm start
```

The **Run benchmark** button invokes the native Swift runner. Use the charts to compare median/p95 latency or throughput, inspect preferred execution devices, and export results. `Start.command` is an alternative Finder launcher.

### Build the FPGA image

Requirements: Python 3.10+, Icarus Verilog, Yosys with iCE40 support, nextpnr-ice40 and IceStorm `icepack`.

```sh
npm run test:fpga
npm run build:fpga
npm run benchmark:fpga
```

The last command lists candidate UART ports and exits **77 (skipped)** until a port is explicitly selected. No command above programs hardware. Read the [wiring and programming guide](backends/icebreaker/README.md) before using the supplied binary.

## FPGA graphics in motion

![Illustrated iCEBreaker rasterization](docs/assets/raster.gif)

*Illustration generated from the validated RTL framebuffer, slowed for readability. It is not monitor footage or measured rendering speed. [Static version](docs/assets/raster.png).*

The FPGA renders a fixed triangle into a 64×64 monochrome framebuffer. Independent video scanout scales it 4× and assigns colors, producing a 640×480 RGB444 DVI signal through the Pmod. UART can read back the same framebuffer and run the other benchmarks while video remains active.

- **Compute:** four unsigned 16-bit recurrence lanes, 4,096 iterations, 16,384 integer updates.
- **Memory:** 1,024 32-bit BRAM writes and reads, 8,192 logical bytes transferred.
- **Raster:** 4,096 pixel tests with every returned pixel checked against a software reference.
- **Video:** 800×525 total timing, negative sync, 25.125 MHz pixel clock, approximately 59.8214 Hz calculated refresh.

This is fixed-function graphics hardware, not a CUDA-capable GPU, arbitrary shader processor, GPT-2 implementation or replacement for the M4 Neural Engine.

## Results and evidence

### Measured Mac snapshot

The bundled run was captured on **2026-10-24**, on an **Apple M4 MacBook Pro, 24 GB unified memory, 10 CPU cores and 10 GPU cores**, while using battery power.

| Compute policy | Median latency | p95 latency | Throughput |
|---|---:|---:|---:|
| CPU only | 0.154 ms | 0.166 ms | 6,388 predictions/s |
| CPU + Neural Engine | 0.139 ms | 0.157 ms | 7,083 predictions/s |
| CPU + GPU | 0.153 ms | 0.162 ms | 6,485 predictions/s |
| All compute units | 0.139 ms | 0.164 ms | 6,999 predictions/s |

Each policy has 5 warmups and 3 trials × 50 synchronous predictions. All 131,072 output elements are checked. These values describe one saved synthetic workload, not general hardware performance. Raw samples, timestamps and hashes are in [data/benchmark.json](data/benchmark.json).

Core ML's preferred device is scheduling evidence, **not a runtime trace**. CPU fallback is allowed even in CPU + Neural Engine and CPU + GPU policies. Repeat on AC power across independent runs before drawing broader conclusions.

### FPGA simulation and build

| Workload | Simulated cycles | Time derived at 25.125 MHz | Work units |
|---|---:|---:|---:|
| Integer recurrence | 4,096 | 163.02 µs | 16,384 integer updates |
| BRAM write + read | 2,049 | 81.55 µs | 8,192 logical bytes |
| Triangle rasterization | 4,096 | 163.02 µs | 4,096 pixel tests |

**These are simulation-derived figures, not board measurements.** UART transport is excluded. A raster reply takes roughly 46.7 ms to transmit at nominal 115200 baud; monitor refresh operates independently.

The supplied image uses **1,503/5,280 logic cells**, **10/30 embedded RAM blocks** and one PLL. Placement/routing reports **29.138 MHz maximum internal frequency**, passing the configured **25.125 MHz** constraint. Physical UART benchmarks now pass and the user confirmed monitor output. External DVI signal timing has not been instrumented; power remains unmeasured.

[Build manifest and hashes](reports/ICEBREAKER-BUILD.json) · [Detailed timing](reports/ICEBREAKER-TIMING.json) · [Simulation dataset](data/icebreaker-simulation.json)

### Physical FPGA results — October 25, 2026

On October 25, 2026, the connected iCEBreaker passed 2,113 measured transactions: 938 compute, 938 memory and 237 raster runs. The user confirmed the triangle on the external monitor. Power remains unmeasured because no external meter was connected.

| Workload | Passed transactions | Host median | Host p95 | End-to-end throughput |
|---|---:|---:|---:|---:|
| Integer compute | 938 | 15.744 ms | 16.404 ms | 1.023 million updates/s |
| BRAM transfers | 938 | 15.685 ms | 15.939 ms | 0.512 MB/s |
| Rasterization | 237 | 63.679 ms | 65.384 ms | 64,025 pixel tests/s |

Three approximately five-second windows per workload, rotating order, with three warmups per workload. Host timing includes USB/UART and Python correctness validation. Continuous DVI scanout remains active. This serialized test is not a saturation or maximum-power test. Device-counter rates remain separate from host throughput.

[Hardware report](reports/hardware-tests/2026-10-25/REPORT.md) · [Raw transactions](reports/hardware-tests/2026-10-25/transactions.csv) · [Results JSON](reports/hardware-tests/2026-10-25/results.json)

```sh
python3 backends/icebreaker/benchmark.py --port /dev/cu.usbserial-YOUR-PORT \
  --seconds 5 --trials 3 --output data/runs/icebreaker-repeat
```

### Validation status

| Check | Recorded result |
|---|---|
| Dashboard/server, saved data, privacy and source hashes | 13 tests passed |
| FPGA host protocol and power integration | 8 tests passed |
| Workload/controller simulation | Passed |
| UART loopback simulation | Passed |
| Full video-frame simulation | All 420,000 pixel periods checked for RGB, DE, HS and VS |
| UP5K synthesis and placement/routing | Passed at 25.125 MHz |
| Physical FPGA / monitor | 2,113 validated hardware transactions; triangle display confirmed by user |
| Watts, joules and performance per watt | Not measured |

See [dashboard test output](reports/icebreaker-dashboard-tests.txt), [FPGA test output](reports/icebreaker-tests.txt), and [hardware skip status](reports/icebreaker-hardware-status.json). These logs describe the recorded validation, not a continuously running CI service.

## Measurement method

### Native inference

The bundled synthetic model has four 3×3 convolutions, 32 channels per layer, ReLU activations and a 1×32×64×64 input. Seed 142 makes generation deterministic. Internal arithmetic is FP16; input and output are FP32.

Policies run in fixed order: CPU only, CPU + Neural Engine, CPU + GPU, all compute units. Compilation, loading, input preparation, plan inspection and validation are outside the measured interval. Median and p95 use linear interpolation; throughput is `1000 / mean_latency_ms`.

Accuracy checks require finite outputs and `abs(error) <= 0.01 + 0.01 * abs(CPU_reference)`. This tests consistency against the same FP16 model on CPU, not an independent mathematical oracle. The model is a workload, not a trained application model.

Python is optional for model regeneration:

```sh
python3 -m venv .venv
.venv/bin/pip install -r scripts/requirements-model.txt
.venv/bin/python scripts/generate-model.py
npm run build:native
npm run benchmark
```

Generation was tested with Python 3.9.6, coremltools 8.3.0 and NumPy 1.26.4. The requirements file records that environment. The dashboard itself requires no Python packages.

### Power and energy

FPGA cycle counts cannot supply watts. Provide an externally measured CSV with `time_s,power_w`, aligned to a known interval containing a known amount of completed work:

```sh
python3 backends/icebreaker/power.py meter.csv \
  --start 10 --end 30 --work-units 1638400 --unit integer_updates
```

Those values are example arguments, not experimental results. The tool calculates:

```text
energy [J]               = integral of power [W] over the selected interval
average power [W]        = energy / interval duration
performance per watt     = completed work units / energy
```

The integration uses trapezoids and endpoint interpolation. Samples must be finite, nonnegative, ordered and cover the interval. Match work and power windows; do not divide device-only throughput by power averaged across a longer USB transaction. Report whether the DVI transmitter, USB interface and regulators are included. There is no automatic meter synchronization or idle-power subtraction.

## Project map

```text
silicon-performance-lab/
├── dashboard/                 Plain JavaScript, HTML and CSS
├── server.js                  Loopback HTTP API and native-run control
├── native/                    Swift Core ML benchmark and hardware queries
├── scripts/                   Orchestration, inventory, model/README asset generation
├── models/                    Reproducible synthetic Core ML package
├── backends/
│   ├── icebreaker/            Active UP5K + DVI RTL, host, tests and bitstream
│   ├── alchitry-cu/           Historical Cu V2 implementation
│   └── nvidia/                Linux NVML/CUDA backend
├── data/                      Saved measurements and labeled simulation fixtures
├── reports/                   Hardware, architecture, timing and validation evidence
├── docs/assets/               Locally stored GIF and static README illustrations
├── tests/                     Dashboard and project-contract tests
```

Mac runs are archived under ignored `data/runs/<timestamp>/`. A successful FPGA run writes `data/icebreaker.json`; the dashboard falls back to the labeled simulation fixture when it is absent. Historical Cu results are kept separate.

## Reproduce the documentation

README animations are local GIF files, so GitHub does not need scripts, external animation services or tracking images to display them. Generate them with Python and Pillow:

```sh
python3 -m pip install Pillow
python3 scripts/render-readme-assets.py
```

Static alternatives are linked under both animations. Screenshots are in `reports/`. Read [the detailed Mac hardware report](reports/HARDWARE.md), [iCEBreaker architecture and wiring report](reports/ICEBREAKER.md), and [migration record](reports/MIGRATION.json).

## Coursework and third-party material

The CSE142 source files are preserved byte-for-byte where recorded in the migration manifest. Two notebooks were exported to readable Markdown; cell outputs and embedded images were not copied. The original repository remains the source for those notebooks. Coursework may depend on its original Linux/x86 environment. No GPT-2 implementation was present in the original checkout.

Existing copyright notices and source references are retained. No blanket license is asserted over imported coursework or third-party material; consult their original terms before redistribution or reuse.
