# iCEBreaker V1.1a + 12-bit DVI Pmod V1.1b

## Active target

This replaces Cu V2 as the active FPGA target of the local performance lab. The target is **iCEBreaker V1.1a, iCE40UP5K-SG48**, connected to the **12-bit DVI Pmod V1.1b** across PMOD1A and PMOD1B. The Cu source and binary remain as historical work, not compatible firmware. Neither the old HX8K bitstream nor an arbitrary previous iCEBreaker lab binary implements this design.

The new image renders a fixed triangle automatically on boot, outputs it to a monitor through the DVI Pmod, and accepts USB UART requests for integer, on-chip memory and rasterization benchmarks. No CUDA, Jupyter, video driver or Mac Neural Engine is involved in FPGA execution. Existing Mac/Core ML and CSE142 work is preserved.

## Verified source material

* [Official iCEBreaker V1.1a schematic](https://github.com/icebreaker-fpga/icebreaker/blob/master/hardware/v1.1a/icebreaker-sch.pdf): device/package, clock, UART, button, LEDs and PMOD signal-to-package mapping. The downloaded sheet identifies itself as V1.1a. This revision includes USB-C and an optional 64 Mbit PSRAM footprint; this implementation does not access PSRAM.
* [Official 12-bit DVI V1.1b schematic directory](https://github.com/icebreaker-fpga/icebreaker-pmod/tree/master/dvi-12bit/v1.1b): RGB, DE, sync and clock wiring. The PDF in that directory has a **V1.1a title block**, a source-document revision discrepancy retained here rather than silently corrected. Confirm the physical Pmod silkscreen and jumper population during bring-up.
* [Manufacturer DVI Pmod description](https://docs.icebreaker-fpga.org/hardware/pmod/dvi/): dual-PMOD, RGB444 parallel input and TFP410/SiI164 transmitter. FPGA pins supply parallel video; the Pmod performs TMDS encoding. An HDMI-shaped connector does not make this design an HDMI audio implementation.
* [Project F board constraints](https://github.com/projf/projf-explore/blob/main/graphics/fpga-graphics/ice40/icebreaker.pcf) independently agree with the DVI mapping below. [Project F's graphics guide](https://projectf.io/posts/fpga-graphics/) documents the usable 25.125 MHz iCEBreaker pixel clock. RTL here is implemented in this project, not copied from Project F.

## Connection map

**Power off before attaching the Pmod.** Connect DVI **J2 to iCEBreaker PMOD1A**, DVI **J1 to PMOD1B**. Match pin 1 and the GND/3.3 V rows; do not reverse or offset the connectors. This is the two-connector 12-bit Pmod, not a direct-TMDS/SmolDVI adapter. Do not attach the Alchitry Io board.

| Pmod connector | Signal | iCEBreaker header pin | FPGA package pin |
|---|---|---|---|
| J2 | R3 / R2 / R1 / R0 | 1A: 1 / 7 / 2 / 8 | 4 / 3 / 2 / 48 |
| J2 | G3 / G2 / G1 / G0 | 1A: 3 / 9 / 4 / 10 | 47 / 46 / 45 / 44 |
| J1 | B3 / B2 / B1 / B0 | 1B: 1 / 7 / 8 / 3 | 43 / 42 / 36 / 34 |
| J1 | Pixel clock | 1B: 2 | 38 |
| J1 | HSYNC | 1B: 4 | 31 |
| J1 | VSYNC | 1B: 10 | 28 |
| J1 | Data enable | 1B: 9 | 32 |

Both PMOD connectors use pins 5/11 for GND and 6/12 for 3.3 V. Input clock: FPGA 35; FPGA RX: 6; TX: 9; active-low user button: 10; active-low red LED: 11; green LED: 37. Pin 10 is the **user button**, not the V1.1a configuration-reset button.

The Pmod schematic provides J5 to select the connector's source-power rail, and J4 for external 5 V. Do not move solder bridges or inject 5 V into a 3.3 V PMOD pin. Inspect the actual factory jumper configuration and use the manufacturer's intended power arrangement. Hardware testing must check that the monitor detects the source. The design assumes the Pmod's standard parallel-input straps; it has no I2C configuration, EDID negotiation, hot-plug detection or audio.

## Architecture and clocks

12 MHz board clock → SB_PLL40_PAD → 25.125 MHz shared system/pixel clock. DIVR=0, DIVF=66, DIVQ=5, filter range=1. This is the actual generated clock, not the nominal 25.175 MHz VGA reference. All UART control, workload logic, memory access and video scanout use this clock domain. Reset release waits for lock and passes through a three-stage synchronizer. The user button resets the logic; PLL configuration is unchanged.

UART → validated single-byte command → benchmark engine → counters and framebuffer → binary reply → Python validation → `data/icebreaker.json` → JavaScript dashboard.

The framebuffer has separate synchronous read ports for UART and video. Synthesis duplicates its storage to support those two reads while retaining the write port. A two-stage video pipeline keeps RGB, DE and sync aligned with the RAM read latency. RGB/control signals update on the pixel clock rising edge. An SB_IO DDR cell forwards an inverted pixel clock so data has about half a cycle to settle before the transmitter's rising sample edge. Board-level setup/hold and transmitter strap behavior still require physical validation; nextpnr's internal timing result is not a measurement of the external link.

Boot injects one R command, creating the framebuffer and a UART raster reply. The host waits 150 ms and drains the UART before issuing its own requests. The image becomes visible at a frame boundary after rendering completes. A new R command hides the triangle region until the newly completed frame is ready; no double buffering is implemented. Compute and memory commands leave the rendered image available. LED green indicates released reset; red indicates an executing workload.

## Video timing and image

| Property | Value |
|---|---|
| Active display | 640 × 480 |
| Horizontal active / front / sync / back | 640 / 16 / 96 / 48 pixels |
| Vertical active / front / sync / back | 480 / 10 / 2 / 33 lines |
| Totals | 800 × 525 |
| HSYNC / VSYNC polarity | Negative / negative |
| Pixel clock | 25.125 MHz |
| Calculated refresh | 59.8214 Hz |
| Physical color interface | RGB444, 12 bits/pixel |
| Triangle framebuffer | 64 × 64, 1 bit/pixel, 512 bytes |
| Displayed triangle area | 256 × 256, 4× nearest-neighbor scaling at (192,112) |

A green triangle appears on a dark square, surrounded by muted color bars. The framebuffer itself remains monochrome; the scanout assigns colors. Blank intervals drive RGB=0 and DE=0. The browser preview reproduces this composition from returned framebuffer bytes; it is not a capture of an attached monitor. Refresh is derived from configured timing, not a measured hardware frame rate.

## Benchmark definitions and protocol

The three workload definitions are unchanged, enabling like-for-like comparison of these small kernels if both boards are later measured:

* C: four 16-bit integer recurrence lanes `(109*x+89) mod 65536`, seeds 1–4, 4,096 iterations, 16,384 integer updates. Final XOR checked.
* M: 1,024 32-bit BRAM writes and reads, `index XOR 0xA5A55A5A`, modulo-2^32 sum checked. 8,192 logical bytes; 2,049 cycles including one read-pipeline fill. This does not benchmark external PSRAM, SPRAM, flash or USB bandwidth. A sum can miss cancelling errors; this is not an exhaustive memory diagnostic.
* R: triangle (8,8), (56,16), (24,56), inclusive edges, one test per pixel, 4,096 tests and cycles. Every returned framebuffer pixel is compared with a coordinate-based software reference. No shaders, depth buffer, arbitrary geometry or floating-point GPU execution.

Protocol remains version 1 but uses **magic `IB11`**, rejecting Cu packets (`CUV2`). Reply: 4-byte magic, command byte, status byte, version=1, reserved=0; then uint32 clock Hz, cycles, work units and result checksum. R appends 512 row-major bytes, bit 0 leftmost in each byte. A trailing little-endian uint16 additive checksum covers all prior bytes. Integers are little-endian; replies total 26 or 538 bytes. Unknown commands return status 1. The additive checksum is a transport check, not cryptographic authentication. UART is 115200 baud nominal, divider 218 (actual 115252.3 baud, +0.0454%), 8N1. Commands arriving during an active command/reply are discarded; host serializes transactions.

Device timing excludes command handling, USB transfers and host checking. The 538-byte raster reply needs roughly 46.7 ms on UART even though the kernel lasts about 163 µs. Monitor refresh is autonomous, not tied to UART throughput. Continuous video is active during benchmark execution and belongs in any whole-board power measurement.

## Build, tests and actual results

```sh
cd ~/mac-performance-lab
npm run test:fpga
npm run build:fpga
npm test
```

Dependencies: Python 3.10+, Icarus Verilog, Yosys with iCE40 support, nextpnr-ice40 and IceStorm icepack. Build selects `--up5k --package sg48 --freq 25.125`. It runs tests first, requires successful placement/routing and timing, then emits `backends/icebreaker/bin/icebreaker-v1.1a-dvi12.bin` and `bin/SHA256SUMS`. `record_build.py` regenerates the source hashes, build report, timing report and simulation dataset from that build. No build command flashes a board.

Actual implementation result on this Mac: **1,503/5,280 logic cells, 10/30 embedded RAM blocks, one PLL, no DSP or SPRAM blocks**. Internal timing maximum reported **29.138 MHz**, passing the configured **25.125 MHz** requirement. This is tool-estimated timing, not hardware measurement. Tool version and source/binary hashes are in `ICEBREAKER-BUILD.json`, with detailed paths in `ICEBREAKER-TIMING.json`.

The controller and UART simulations check C/M/R packets, unknown commands, reset repeatability, serial loopback and independent output correctness. Python checks corruption/truncation, board identity and power integration. The new video test verifies **every RGB output, DE, HSYNC and VSYNC over all 420,000 pixel periods of a complete frame**, using the actual raster core and synchronous framebuffer port. PLL analog behavior, physical serial/monitor connection, Pmod straps and power are not simulated. Hardware UART validation passed on October 25, 2026 (2,113 transactions), and the user confirmed the triangle on the monitor. Electrical DVI timing and power remain unmeasured.

## Use when the board is connected

1. Verify iCEBreaker V1.1a and 12-bit DVI Pmod V1.1b labels and the wiring above while unpowered. Connect a compatible monitor using the Pmod's video connector, then power the board over USB.
2. From `backends/icebreaker`, run `shasum -a 256 -c bin/SHA256SUMS`.
3. After confirming the intended device is the only programmer selected, manually run `iceprog bin/icebreaker-v1.1a-dvi12.bin`. This writes configuration flash and replaces its existing image; preserve your previous image if needed. Do **not** use the Cu binary or Alchitry Loader. No programming was performed by this task.
4. Expect color bars and the scaled triangle. A blank display requires checking header orientation, Pmod supply/straps and monitor timing support; the host test alone does not prove the DVI link.
5. Run `python3 backends/icebreaker/host.py` from the project root to list candidate serial ports. No explicit port returns skip status 77.
6. Select the UART interface: `python3 backends/icebreaker/host.py --port /dev/cu.usbserial-YOUR-PORT`. It checks all three workloads before saving `data/icebreaker.json`. Refresh the dashboard to show the saved hardware timestamp. Close other serial monitors first.
7. Launch/restart the local dashboard with `npm start`, then open its iCEBreaker FPGA tab. An already-running older server must be restarted to load the new backend routes. Legacy `data/fpga.json` is deliberately not selected for this target.

## Power and comparison limits

Watts, joules and performance per watt remain unavailable without an external logging meter. Include the DVI transmitter, USB interface and regulators when reporting whole-board power, and identify the measurement point. Do not count the monitor's separate mains power unless that is explicitly the scope.

Use a long, externally aligned interval of complete transactions and count the validated work in that same interval; typical USB meters cannot resolve these sub-millisecond kernels. `backends/icebreaker/power.py` accepts `time_s,power_w` CSV and explicit `--start`, `--end`, `--work-units`, `--unit`. It integrates with trapezoids and endpoint interpolation, reports average watts, work/joule and maximum sampling gap, and rejects invalid/incomplete traces. It does not infer power from cycles, synchronize a meter, subtract idle power or merge unverified power into the dashboard. Device-only throughput divided by average power from a wider host interval is invalid.

Keep integer updates/s, logical BRAM bytes/s, pixel tests/s and Core ML predictions/s separate. Do not interpret the added monitor refresh as the renderer's benchmark throughput or compare dissimilar workloads as a GPU speedup.

## Hardware follow-up — October 25, 2026

On October 25, 2026, the connected iCEBreaker passed 2,113 measured transactions: 938 compute, 938 memory and 237 raster runs. The user confirmed the triangle on the external monitor. Power remains unmeasured because no external meter was connected. See [hardware report](hardware-tests/2026-10-25/REPORT.md) and its raw transaction log.
