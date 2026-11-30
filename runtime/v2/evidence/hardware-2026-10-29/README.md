# Board programming session — October 29, 2026

User explicitly requested programming the connected iCEBreaker V1.1a.
FTDI serial: ib0K3xH8. Programmer interface A; UART interface B.
No process was reported holding either serial port before access.
Flash JEDEC response: EF 40 18 00. Complete backup size: 16 MiB.

`flash-before.bin` is the local-only pre-programming persistent flash backup (excluded from Git along with programmer transcripts). A separate
`iceprog -c` pass verifies every byte against a fresh flash read before writing.
The programmer resets the FPGA while accessing flash. This backup preserves
persistent flash, not an unidentified image previously loaded only into SRAM.

Restore the saved flash, only when this board is available and restoration is
intended, from the repository root:

```sh
iceprog -d s:0x0403:0x6010:ib0K3xH8 runtime/v2/evidence/hardware-2026-10-29/flash-before.bin
```

The normal programming operation erases the required aligned sectors and verifies
the written bytes. No bulk erase is requested. See programming and verification
logs, hashes and hardware benchmark JSON in this directory for actual outcomes.

## Outcome

- Complete flash backup: 16,777,216 bytes; independent read/compare: **VERIFY OK**.
- SPL2 programming: **VERIFY OK**, CDONE high; persistent 30 MHz compute image.
- UART: `/dev/cu.usbserial-ib0K3xH81`, 1,000,000 baud.
- 12,000 benchmark jobs validated (1,000 at window 1; 11,000 at window 16).
- Sustained 10,000-job result: **702.266 jobs/s**, 368.956 ms upload,
  14,608.6 ms application time. Window-one baseline: **62.5021 jobs/s**.
- Three intentionally rejected commands and fresh-epoch recoveries passed,
  followed by a validated result with freshly uploaded signed input.
- Hardware target of 80% of ideal UART response bandwidth was not met; measured
  rate is about 22.5%. Physical results supersede simulation-only projections.

Hashes, program/backup verification and provenance: `session.json`.
This session does not include power measurements or long-duration qualification.
