# iCEBreaker Graphics & Performance Backend

**iCEBreaker V1.1a · iCE40UP5K-SG48 · 12-bit DVI Pmod V1.1b**

A fixed-function triangle renderer with autonomous monitor output, integer and memory benchmarks, USB result readback and external-power analytics.

![Rasterization illustration](../../docs/assets/raster.gif)

*Slowed explanatory animation from validated RTL framebuffer bytes. Not a hardware recording. [Static image](../../docs/assets/raster.png).*

[Full architecture and wiring report](../../reports/ICEBREAKER.md) · [Build manifest](../../reports/ICEBREAKER-BUILD.json) · [Timing report](../../reports/ICEBREAKER-TIMING.json) · [Main project](../../README.md)

## Current status

The binary is synthesized and routed for **UP5K / SG48**. RTL tests pass, including every RGB pixel and sync signal across a full 800×525 video frame. **Physical UART benchmarks passed and the user confirmed monitor output. Power remains unmeasured.** Missing hardware produces a skip, not invented results.

| Build property | Recorded value |
|---|---:|
| Input clock | 12 MHz |
| System / pixel clock | 25.125 MHz |
| Active video | 640 × 480, RGB444 |
| Calculated refresh | 59.8214 Hz |
| Logic cells | 1,503 / 5,280 |
| Embedded RAM blocks | 10 / 30 |
| Static timing maximum | 29.138 MHz |
| Timing target | 25.125 MHz — passed |

Do not load the historical Cu V2 HX8K image onto this board. This backend has its own pin constraints, PLL configuration and `IB11` packet identity.

## Measured hardware results

On October 25, 2026, the connected iCEBreaker passed 2,113 measured transactions: 938 compute, 938 memory and 237 raster runs. The user confirmed the triangle on the external monitor. Power remains unmeasured because no external meter was connected.

Compute and memory each passed 938 transactions; raster passed 237, including every returned pixel. Median host round trips were 15.744 / 15.685 / 63.679 ms respectively. These include transport and host validation, not only device execution. See [raw evidence and methodology](../../reports/hardware-tests/2026-10-25/REPORT.md).

## Connect the display

Attach the Pmod with power off. Align pin 1, GND and 3.3 V; do not offset or reverse the headers.

| DVI board connector | iCEBreaker connector | Signals |
|---|---|---|
| J2 | PMOD1A | Red and green, 4 bits each |
| J1 | PMOD1B | Blue, pixel clock, HSYNC, VSYNC and DE |

Use the **12-bit dual-PMOD transmitter**, not a direct-TMDS adapter. The Pmod encodes the parallel RGB/sync signals into DVI. The image uses an HDMI-shaped video connector but does not implement HDMI audio, EDID negotiation or hot-plug control.

The [full report](../../reports/ICEBREAKER.md#connection-map) lists every FPGA package pin and discusses the Pmod's power/strap configuration. The vendor's V1.1b schematic directory contains a PDF with a V1.1a title block; check the physical board revision during bring-up. Do not change solder bridges based on the animation or connect 5 V to a 3.3 V PMOD pin.

## Build from source

From the repository root:

```sh
npm run test:fpga
npm run build:fpga
```

Or from this directory:

```sh
sh test.sh
sh build.sh
```

Required tools: Python 3.10+, Icarus Verilog, Yosys with iCE40 synthesis, nextpnr-ice40 and IceStorm `icepack`. Python runtime code uses only the standard library.

The build pipeline is:

```text
RTL simulations + Python checks
           ↓
Yosys synth_ice40
           ↓
nextpnr --up5k --package sg48 --freq 25.125
           ↓
icepack → bin/icebreaker-v1.1a-dvi12.bin
           ↓
SHA-256 + timing report + simulation dataset
```

Outputs:

- `bin/icebreaker-v1.1a-dvi12.bin`: configuration image.
- `bin/SHA256SUMS`: binary integrity check.
- `build/synthesis.log` and `build/place-route.log`: local build logs.
- `../../reports/ICEBREAKER-BUILD.json`: source hashes, binary hash, tool and utilization evidence.
- `../../reports/ICEBREAKER-TIMING.json`: timing paths.
- `../../data/icebreaker-simulation.json`: labeled simulation results.

Build and test scripts **never flash a device**.

## Program and run

After confirming the board and wiring, and selecting only the intended programmer:

```sh
# From backends/icebreaker:
shasum -a 256 -c bin/SHA256SUMS
iceprog bin/icebreaker-v1.1a-dvi12.bin
```

The programming command replaces configuration flash; keep any previous image you need. No programming was performed as part of the recorded validation.

At boot, the design renders one triangle automatically. A compatible monitor should show muted color bars around a dark square with a green triangle. The user button resets the logic. Green LED indicates released reset; red indicates an executing workload.

Read back benchmark results from the repository root:

```sh
# List candidate serial ports; returns exit 77 without an explicit selection.
python3 backends/icebreaker/host.py

# Replace the placeholder with the board's actual UART interface.
python3 backends/icebreaker/host.py --port /dev/cu.usbserial-YOUR-PORT

npm start
```

Close serial monitors before running the host. A passing run saves `data/icebreaker.json`. Refresh the **iCEBreaker FPGA** dashboard tab to view its hardware timestamp. The browser uses the simulation fixture only when this hardware file is absent.

## Workloads and metrics

| Command | Operation | Counted work | Correctness check |
|---|---|---|---|
| `C` | Four 16-bit recurrence lanes | 16,384 integer updates | Independent final-lane XOR |
| `M` | Write/read 1,024 × 32-bit BRAM words | 8,192 logical bytes | Independent modulo-2³² sum |
| `R` | Rasterize one triangle in a 64×64 frame | 4,096 pixel tests | Every returned pixel plus coverage count |

C and R take 4,096 active cycles; M takes 2,049 including its read pipeline fill. Device time is `cycles / 25,125,000`. Host round-trip time additionally includes transport and validation. The checksum-based memory workload is not an exhaustive RAM fault test.

The FPGA has a one-bit framebuffer; scanout applies color and 4× scaling. The physical RGB444 interface carries 12 color bits per output pixel. Rendering speed, monitor refresh and USB readback rate are three different quantities.

## UART protocol

Nominal 115200 baud, 8N1. Divider 218 produces approximately 115252.3 baud. Host requests are one ASCII byte: C, M or R.

| Offset | Bytes | Field |
|---:|---:|---|
| 0 | 4 | `IB11` magic |
| 4 | 1 | Echoed command |
| 5 | 1 | Status: 0 success, 1 unknown command |
| 6 | 1 | Version: 1 |
| 7 | 1 | Reserved: 0 |
| 8 | 4 | Clock Hz |
| 12 | 4 | Active cycles |
| 16 | 4 | Work units |
| 20 | 4 | Workload result checksum |
| 24 | 0 or 512 | Framebuffer for R only |
| End | 2 | Additive packet checksum modulo 65536 |

Integers are little-endian. Framebuffer bytes are row-major, least significant bit leftmost. Replies contain 26 bytes for C/M and 538 for R. The packet checksum is not cryptographic.

The host rejects the wrong board identity, clock, command, version, transport checksum or workload result. Transactions are serialized; commands arriving while the controller is busy are discarded. Boot emits an R reply, which the host drains before requesting its own results. Reply timeout is 3 seconds.

## Energy analysis

Provide an external logging meter trace with columns `time_s,power_w`, then identify an interval and the validated work completed within it:

```sh
python3 power.py meter.csv \
  --start 10 --end 30 --work-units 1638400 --unit integer_updates
```

These are example inputs, not measured values. The tool returns energy, average power, work/joule and maximum sample gap. It rejects invalid samples and intervals without full coverage. It does not synchronize the meter, subtract idle power or automatically add readings to the dashboard.

Measure a long interval if the meter cannot resolve sub-millisecond kernels. Include the DVI Pmod, regulators and USB interface in a whole-board result, and document the measurement point. Video runs continuously during the benchmarks. Keep the monitor's separate power outside the result unless explicitly included in the scope.

## Tests and troubleshooting

```sh
sh test.sh
```

The recorded run passes 8 Python tests and 3 RTL simulations: controller/workloads, UART loopback and a full video frame. See [test output](../../reports/icebreaker-tests.txt).

| Symptom | Check |
|---|---|
| No candidate serial ports | USB data cable, board power and OS serial support |
| UART timeout | Correct UART interface, loaded image, no competing serial monitor |
| Board-signature rejection | Wrong binary or stale/foreign reply; do not bypass the check |
| Blank monitor | Connector orientation, Pmod power/straps, monitor support and video cable |
| UART passes but monitor is blank | UART correctness does not validate the external DVI link |
| Dashboard still shows simulation | Run the host from the current project and refresh; inspect `data/icebreaker.json` |
| Old Cu page or download | Restart an older local server so it loads the updated routes |
| Timing/build failure | Inspect logs; do not use a timing-failed image |

For signal-level details, reset behavior, memory-port implementation and source schematics, read [the architecture report](../../reports/ICEBREAKER.md).
