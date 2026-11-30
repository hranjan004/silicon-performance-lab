# Actual local validation — 2026-10-24

Host: Apple Silicon, Darwin arm64. Compiler: Apple Clang 16.0.0. CMake 4.2.0.
Direct tests used Python 3.9.6; CMake selected Python 3.14.7 for CTest.
Neither `nvcc` nor `nvidia-smi` is installed; NVML is unavailable.

## Results

- CMake configure and C collector build succeeded with `-Wall -Wextra -Werror`.
- **22 unittest cases: 21 passed, 1 hardware test skipped**, zero failures.
- CTest: 1/1 registered suite passed (same tests, including the explicit GPU skip).
- Real collector invocation returned **77**, with an NVML-library-unavailable diagnostic.
- Real runner invocation returned **77** and wrote a **skipped** manifest because
  the CUDA benchmark build is unavailable. No hardware timing, power, energy or
  performance-per-watt values were generated.
- All original tracked repository files matched baseline `0f65702` before staging
  the extension. No GPT-2 source was found in the checked-out tracked files.
- Existing coursework autograde dry-run failed with:
  `No rule to make target build/join_main.o, needed by join.exe.`
  Therefore that target was not run. The course also specifies Linux/x86,
  g++-9, OpenMP and course-specific libraries unavailable in this environment.

Tests exercise integration units and clipping, data rejection, synthetic NVML
loading, optional unsupported readings, missing drivers/libraries, error-vs-skip
classification, argument checking, signal shutdown, overwrite protection and
synthetic end-to-end orchestration. Synthetic fixture values are test inputs,
**not measured GPU results**. An initial synthetic test uncovered a macOS clock
epoch mismatch; the fixture was corrected to CLOCK_MONOTONIC, matching both C
binaries, and the end-to-end test passed.

Raw evidence: [unittest log](validation/tests.txt), [CTest log](validation/ctest.txt),
[runner output](validation/run.txt), [skipped manifest](validation/local-run/manifest.json),
[collector diagnostic](validation/collector.stderr).

## Outstanding hardware validation

CUDA source has **not been compiled or executed** here. Before relying on GPU
results, build on Linux with the target NVIDIA GPU/toolkit, run both kernel
correctness tests and compute-sanitizer where available, verify real NVML metrics,
and execute the repeated sweep in the README. Synthetic tests cannot establish
CUDA correctness, real driver ABI compatibility, hardware stability or energy
accuracy. There are no measured GPU performance conclusions in this report.
