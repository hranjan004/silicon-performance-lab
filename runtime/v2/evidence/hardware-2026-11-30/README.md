# Board re-run — November 30, 2026

The same iCEBreaker V1.1a (FTDI serial ib0K3xH8) was programmed again from a fresh build and the
October 29 measurements were repeated. The runtime and RTL sources are unchanged from that session.

## Build

The eight-lane, 30 MHz image was rebuilt from source with the commands in `build.py`
(Yosys, `synth_ice40 -dsp`, nextpnr-ice40 seed 1). nextpnr reported 31.22 MHz maximum frequency,
passing the 30 MHz constraint. The packed bitstream is byte-identical to the committed image:
SHA-256 `45aab881acc620686998610f369158304f08359c094c57d3c7a75b0f0c3baa6c`.

## Programming

`iceprog` wrote and verified the flash (JEDEC EF 40 18 00): **VERIFY OK**, CDONE high.
UART: `/dev/cu.usbserial-ib0K3xH81` at 1,000,000 baud. The board's previous flash contents were
backed up before programming and restored afterwards.

## Results

| Measurement | Oct 29 | Nov 30 |
|---|---:|---:|
| Depth 1, 1,000 jobs | 62.50 jobs/s | 999.02 jobs/s |
| Depth 16, 10,000 jobs, sustained | 702.27 jobs/s | 2,611.10 jobs/s |
| Upload, depth 16 | 368.96 ms | 101.91 ms |
| Mean service time, depth 16 | 8.20 ms | 3.62 ms |
| Device cycles per kernel | 35 | 35 |
| Invalid-command rejection and epoch recovery | 3/3 | 3/3 |
| Every result independently validated | yes | yes |

All 11,000 benchmark jobs validated. The device-side kernel is unchanged at 35 cycles, so the
difference between sessions is on the host and USB side. Its cause was not isolated in this
session, and these figures are not a long-duration qualification. No power measurements are claimed.

Raw results: `depth1.json`, `sustained-depth16.json`, `recovery.json`.
