# Cu V2 graphics and performance laboratory

## Scope and compatibility

This implementation targets the **Alchitry Cu V2, Lattice iCE40HX8K-CB132** confirmed by the owner. It is a small fixed-function graphics accelerator: one hardcoded 2D triangle rasterizer, a four-lane integer recurrence, and an on-chip RAM workload. It does not execute CUDA, Core ML, GPT-2, arbitrary shaders or the full Alchitry GPU tutorial. The existing Mac inference experiment and preserved CSE142 work remain available.

The linked [Alchitry GPU tutorial](https://alchitry.com/tutorials/projects/gpu/) targets Au V2/Pt V2 with the Hd video board. Its complete graphics design is not a drop-in Cu project. Here the Mac displays a 64×64 monochrome framebuffer received over USB UART. The Io board supplies buttons, switches and indicators, not the Hd video output. This first implementation leaves expansion signals unused; it does not assume the attached Io revision or drive its pins.

## Board inventory and constraints

The [official Cu V2 product specification](https://shop.alchitry.com/products/alchitry-cu-v2) identifies the HX8K CB132 device, 100 MHz oscillator, 79 user I/O, 32 Mbit configuration flash and FT2232HQ USB UART. Flash capacity is not working framebuffer memory. Supply current ratings are not measured consumption.

The [Lattice iCE40 LP/HX datasheet](https://www.latticesemi.com/-/media/LatticeSemi/Documents/DataSheets/iCE/FPGA-DS-02029-4-3-iCE40-LP-HX-Family-Data-Sheet.ashx?document_id=49312) specifies 7,680 logic cells and 32 RAM4K blocks (128 Kbit / 16 KiB) for HX8K. This design uses inferred logic for integer arithmetic, not hard GPU execution units. There is no assumed external DRAM.

Pins are taken from the [official CuV2Pin mapping](https://github.com/alchitry/Alchitry-Labs-V2/blob/master/src/main/kotlin/com/alchitry/labs2/hardware/pinout/CuV2Pin.kt); the [Cu V2 schematic](https://cdn.alchitry.com/docs/Cu-V2/CuSchematic.pdf) is also available for wiring verification. Clock P7, active-low reset P8, UART RX P14/TX M9; LEDs J11, K11, G12, H12, K14, J12, L14, K12. The V2 LED map differs from V1. Input clock 100 MHz feeds a PLL with DIVR=0, DIVF=7, DIVQ=5, yielding 25 MHz. Reset release is synchronized after PLL lock. LED0 indicates released reset; LED1 indicates an executing workload.


## Architecture

Mac Python host → FTDI UART (115200, 8N1) → synchronized UART receiver → command controller → workload engine → result packet → host validation → JSON → JavaScript dashboard.

* C: four unsigned 16-bit lanes, seed 1/2/3/4, each updated 4,096 times by `(109*x+89) mod 65536`. 16,384 integer updates. Final lane XOR is checked; this is not a floating-point metric.
* M: write 1,024 32-bit BRAM words using `index XOR 0xA5A55A5A`, then read and sum them modulo 2^32. Counts 8,192 logical transferred bytes, including writes and reads. One read pipeline cycle is included. This is on-chip RAM traffic, not DRAM or USB bandwidth. Sum validation can miss cancelling errors; the test is a deterministic smoke workload, not an exhaustive RAM diagnostic.
* R: evaluate three signed edge equations for every pixel against triangle (8,8), (56,16), (24,56). Inclusive edges; 4,096 pixel tests. Pack 8 pixels/byte into 512 bytes of framebuffer. Host compares every returned pixel to an independent coordinate-based reference and checks coverage count. No depth, shading, clipping or programmable vertices yet.

Cycles start with the first active engine cycle and include the final active cycle. Startup controller overhead and serial transmission are excluded. Host round-trip timing includes transport and validation. At 115200 baud, the 538-byte raster reply alone takes about 46.7 ms; do not confuse its device execution time with interactive frame rate. Commands are serialized; commands arriving during an active reply are discarded. There is no command queue.

## Protocol v1

One ASCII command C/M/R. Reply fields in order: magic `CUV2` (4 bytes), echoed command (1), status (1), version=1 (1), reserved=0 (1), clock Hz (uint32), active cycles (uint32), logical work units (uint32), result checksum (uint32). All integers little-endian. R adds 512 framebuffer bytes, row-major, least-significant bit is leftmost pixel in each group of eight. Then uint16 additive sum of every preceding packet byte, modulo 65536. Total 26 bytes for C/M, 538 for R. This checksum detects common transmission errors but is not cryptographic. Unknown commands return status 1 and zero result fields. Host checks signature, version, command, checksum, expected clock, cycles, units and independent reference outputs. Reply timeout: 3 seconds.

## Build and test

From the project folder:

```sh
npm run test:fpga
npm run build:fpga
```

Required executables: Python 3.10+, Icarus Verilog, Yosys with iCE40 support, nextpnr-ice40, IceStorm icepack. No Python packages or CUDA installation needed. Build synthesizes HDL, places/routes HX8K CB132 at 25 MHz, rejects failed timing, packages a binary and records SHA-256. Logs are under `backends/alchitry-cu/build/`; the checked-in timing report is `reports/FPGA-TIMING.json`. Do not use an unconstrained or timing-failed build.

Measured tool outcome on this Mac: 1,348 / 7,680 logic cells (17.6%), 9 / 32 RAM blocks (28.1%), one PLL; reported timing maximum 74.289 MHz, passing the 25 MHz constraint. This is static timing analysis, not measured hardware frequency or a guarantee of operation at 74 MHz. Only the 25 MHz binary is supplied.

Validation: controller simulation produces binary packets for C/M/R, rejects an unknown command, and repeats C after reset. The Python tests validate packets against independent workload references, compare every framebuffer byte, reject corrupted/truncated data, and verify interval-clipped energy integration and invalid samples. Separate UART simulation loops back 0x00, 0xFF, 0xA5 and 0x43. These are RTL simulations; PLL lock, physical wiring, FTDI behavior and post-route operation still require the actual board.

## Connect the board later

1. Confirm the physical board is Cu V2. Inspect Io revision/compatibility before powering the stack. The bitstream does not use the expansion pins.
2. Verify `backends/alchitry-cu/bin/SHA256SUMS` from that backend folder with `shasum -a 256 -c bin/SHA256SUMS`.
3. Use [Alchitry Labs/Loader](https://alchitry.com/alchitry-labs/) for your board and load the new Cu V2 binary. Programming is a manual step; neither the dashboard nor host script flashes devices.
4. Run `python3 backends/alchitry-cu/host.py` to list candidate serial ports. With no selected port it returns an explicit skip (exit 77), not a fake result.
5. Run `python3 backends/alchitry-cu/host.py --port /dev/cu.usbserial-YOUR-PORT`. Select the UART interface, not the programming interface. Do not run a serial monitor at the same time.
6. A passing run saves `data/fpga.json`. Refresh the dashboard’s Cu V2 tab; its provenance switches from RTL simulation to hardware. Host failures leave the previous saved record intact. The timestamp distinguishes saved results from a currently attached board.

## Energy and performance per watt

No board power sensor is assumed. Missing power is represented as null, never zero. Measure the actual supply with an external logging power meter; document its sample rate, accuracy, supply point and whether Io/FTDI/regulators are included. USB-board power is not FPGA-core power. Avoid simultaneous supply paths that bypass the meter.

The individual workloads last tens to hundreds of microseconds, too short for typical USB power meters. Capture a sufficiently long sequence of complete transactions and include idle and transfer overhead in that window. Count completed, validated work units within the same measurement interval. Device-only throughput divided by whole-window average watts is invalid. This release does not automate synchronized meter capture or continuous device stress; the user must supply aligned timestamps and matching total work.

CSV columns: `time_s,power_w`. Analyze explicitly aligned endpoints:

```sh
python3 backends/alchitry-cu/power.py meter.csv --start 10 --end 30 --work-units 1638400 --unit integer_updates
```

The numbers above illustrate arguments, not measured results. This command trapezoid-integrates linearly interpolated watts, clipping both ends of the window. Energy = integral P(t)dt; average watts = energy/duration; performance per watt = completed work/energy. It requires finite, nonnegative watts, strictly increasing timestamps, full interval coverage and positive energy. It reports maximum sampling gap; review sampling adequacy yourself. It does not subtract idle power or invent uncertainty. Results are printed as a separate JSON analysis; they are not automatically merged into the dashboard because meter/workload alignment is external evidence.

## Comparison limits

Keep Core ML predictions/s, integer updates/s, pixel tests/s and BRAM bytes/s in separate charts. This FPGA project measures custom logic efficiency; it is not an NVIDIA GPU substitute and cannot support an honest M4-vs-HX8K speedup claim for different workloads. The dashboard displays simulated cycle-derived times explicitly until physical results exist.
