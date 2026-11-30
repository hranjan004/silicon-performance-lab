# Actual validation report — 2026-10-24

Machine: MacBook Pro (Mac16,1), Apple M4, 24 GB, macOS 15.7.4 (24G517).
Run: 2026-10-24T20-41-58.340Z. Power source: Battery Power. All four final thermal states were nominal.

## Executed checks

- Swift optimized compilation succeeded for the Core ML benchmark and Metal/Core ML hardware inspector.
- Native benchmark completed all four compute policies, 3 trials × 50 measured predictions each (600 predictions per run).
- All 131,072 output elements per policy passed the finite-value and cross-policy tolerance check.
- JavaScript automated tests: 11 passed, zero failures (see tests.txt).
- Preserved NVIDIA backend: C collector compiled; CTest passed its 22-case suite (21 passed, one CUDA hardware case skipped).
- Browser verification: dashboard rendered at narrow viewport; Run benchmark completed through the UI; metric selector switched to throughput; hardware navigation displayed inventory.
- Original source preservation: 26 non-notebook course files copied byte for byte; two notebooks exported to Markdown/code-cell documents. The original repository remains unchanged.

## Recorded validation-run median prediction latency

- CPU only: 0.154292 ms median, 0.164021 ms p95; preferred operations: {'CPU': 10}; max absolute error vs CPU: 0.00000000.
- CPU + Neural Engine: 0.138438 ms median, 0.157380 ms p95; preferred operations: {'Neural Engine': 10}; max absolute error vs CPU: 0.00317383.
- CPU + GPU: 0.142354 ms median, 0.155471 ms p95; preferred operations: {'CPU': 10}; max absolute error vs CPU: 0.00000000.
- All compute units: 0.131958 ms median, 0.155400 ms p95; preferred operations: {'Neural Engine': 10}; max absolute error vs CPU: 0.00317383.

## Interpretation

The CPU + Neural Engine and automatic policies preferred the Neural Engine for all 10 reported operations. CPU + GPU preferred CPU for all operations. These are Core ML plan preferences, not measured utilization or a runtime trace. CPU fallback remains allowed. Results apply only to this small synthetic convolution model. Multiple successful runs, including one initiated through the dashboard, are retained in the timestamped run archive; their medians varied. No generalized speedup claim is made.

Native framework queries independently reported 16 Neural Engine cores, a Metal device with unified memory and Metal 3 support. Apple specification values are identified separately in HARDWARE.md.

## Issues found and resolved

Initial model output lookup assumed a requested output name survived conversion. The converter named it relu_3; native code now queries the model description. The failed run log is retained. Initial server tests were blocked by the execution sandbox; all passed with localhost permission. A system_profiler run omitted Metal capability fields; the hardware report now obtains this capability directly from Metal.

No CUDA or NVIDIA hardware was tested. No device power or energy was measured. The Core ML CPU reference is not an independent mathematical oracle. Tests do not establish peak CPU/GPU/ANE throughput or sustained thermal behavior.

Raw data: ../data/benchmark.json. All latency samples, trial summaries, compute-plan operations, validation errors, model/source hashes and hardware snapshot are included.

The dashboard and data/benchmark.json may show a newer run than the validation-run ID above when the user reruns the experiment. The timestamped archive preserves each run.
