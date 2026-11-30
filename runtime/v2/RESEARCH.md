# Architecture sources and decisions — checked October 29, 2026

Primary documents retrieved from Lattice:

- [UP5K family table](https://www.latticesemi.com/en/products/fpgaandcpld/ice40ultraplus):
  5,280 LUTs, 120 Kbits EBR (30 × 4 Kbit), 1,024 Kbits SPRAM, eight DSP blocks.
- [FPGA-DS-02008-2.4, February 2025](https://www.latticesemi.com/view_document?document_id=51968):
  sections 3.1.5–3.1.7 describe memory/DSP architecture; table 4.17 gives 50 MHz
  for signed 16×16 multiplication bypassing the pipeline register; table 4.18
  gives SPRAM frequency information. These are block specifications, not a
  routed design's achievable clock. PLL VCO range is 533–1066 MHz: our 24/30/36
  MHz candidates use 768/960/576 MHz VCO respectively (36 MHz needs DIVQ=4).
- [DSP usage, FPGA-TN-02007-1.2](https://www.latticesemi.com/view_document?document_id=50669):
  signed multiplier inputs and pipeline registers inform the registered product
  stage. `synth_ice40 -dsp` must actually infer SB_MAC16; mapped simulation verifies
  the primitive implementation against the same independent test vectors.
- [SPRAM usage, FPGA-TN-02022-1.4](https://www.latticesemi.com/view_document?document_id=51966):
  four 16K×16 single-port memories. The guide's extracted prose says “KB”; the
  primitive dimensions and data sheet establish **Kbits**, not kilobytes.
- [EBR usage, FPGA-TN-02002-1.7](https://www.latticesemi.com/view_document?document_id=47775),
  already researched for the original FIFO, informs synchronous read and explicit
  validity. See ../rtl/MEMORY-RULES.md for that prior review.

The resident data set is only 1 KiB, but eight independent 32-bit reads per clock
need sixteen EBRs. Four SPRAM ports supply only 64 bits/clock, versus 256 bits/clock
for these eight banks. SPRAM would help larger capacity, not this eight-lane
feed rate without staging. We deliberately leave SPRAM unused. Queue descriptors
use six EBRs and scalar completions eight EBRs: the eight-lane design uses all
thirty. The four-lane candidate leaves eight EBRs available for future features.

A dot product is a useful building block for integer correlation and matrix-vector
work. This implementation does not provide GEMM, a tensor compiler, variable
lengths or inference. Reusing identical resident vectors measures compute/queue
capacity; it is not the same as processing fresh independent data every time.
The XOR reduction separately exercises memory reads. Signed arithmetic overflow
is defined by modulo reduction; host reference multiplication uses int32_t and
accumulates as uint32_t to avoid C++ signed-overflow undefined behavior.

The old 24-EBR queued raster subsystem cannot simply share the remaining six EBRs
with eight lanes. The compute-only candidate therefore reuses its tested
`ram_fifo.v` primitive and ownership/watchdog discipline in a new dispatcher with
96-bit input and 128-bit scalar-completion records. It does not pretend the old
metadata-only raster completions are owned images. The original subsystem, core,
C++ runtime, DVI binary and uncommitted work remain intact.

Prior project's documented power-controller/gpupm fault approach is followed:
independent reference, bounded queues, injected failures, explicit recovery,
reset invalidation and no silent retry. No local gpupm/power-controller checkout
was located in the searched project/worktree paths, so no additional source from
that project was imported or claimed reviewed here. The original runtime's fault
suite and FIFO stress tests were rerun as regression coverage.
