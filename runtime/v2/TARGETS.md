# Targets recorded before implementation (2026-10-29)

Baseline: existing IB11 fixed C/M/R runtime and 24-EBR internal queue remain intact.
No serial device is currently visible; physical measurements are unavailable.

Candidate workloads: user-supplied 256-element signed int16 dot product, and
sum of 256 unsigned packed-word XOR reductions (memory workload). Arithmetic
wraps modulo 2^32. Upload cost is reported separately from resident-data reuse.
Compare 1, 2, 4 and 8 pipelined lanes, never compare unrelated kernel checksums as
speedups. Target <= 256/LANES + 16 kernel clocks per dot and >= 4x cycle speedup
for eight lanes over one; queue overhead <= 12 clocks/job. Target 24 MHz timing
closure with no timing exceptions, <=5280 logic cells, <=30 EBR, <=8 DSP.

Use a 12 MHz board input and PLL for 24 MHz. Initially 115200 baud compatibility;
compare 1 Mbaud (exact divisor 24) as a candidate, unverified on physical UART.
Target bounded window=16 and >=80% of the response-limited UART ceiling on a
physical resident workload; do not report a PTY result as satisfying that target.
32-byte responses imply 3125 jobs/s at 1 Mbaud (8N1), versus 360 at 115200.
Report upload+compute application latency, resident job throughput, host queue
wait, transport service time and device cycles separately. No CPU speedup or
power/inference claim. Pipeline and framing tests must use independent references.

Protocol must have version, length, CRC, epoch, IDs, bounded credits, timeout,
reset acknowledgement and owned results. No raster request may expose a reused
framebuffer. Baseline raster stays available in the separate IB11 image.
