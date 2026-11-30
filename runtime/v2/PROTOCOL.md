# SPL2 wire and ownership contract

SPL2 is a separate compute image; never send it to IB11 or gpupm-lab. All multibyte
integers are little endian. UART is 8N1, default 1,000,000 baud. Request size is
24 bytes; response size is 32 bytes. There are no variable-sized allocations.
CRC is CRC16-CCITT-FALSE, polynomial 0x1021, initial 0xffff, no reflection or
final XOR, covering all bytes except the last two. CRC is error detection, not
authentication. Magic bytes are A5 5A; protocol version is 2.

| Request byte offset | Field |
|---|---|
| 0, 2, 3, 4 | magic u16, version u8, opcode u8, total length u16 |
| 6, 10 | epoch u32, request ID u32 |
| 14, 18, 22 | arg0 u32, arg1 u32, CRC u16 |

| Response byte offset | Field |
|---|---|
| 0, 2, 3, 4 | magic u16, version u8, opcode u8, total length u16 |
| 6, 10, 14 | epoch u32, request ID u32, status u16 |
| 16, 20, 24 | cycles u32, units u32, result u32 |
| 28, 30 | returned credits u16, CRC u16 |

For clarity, request fields are `magic:u16 version:u8 op:u8 length:u16 epoch:u32
id:u32 arg0:u32 arg1:u32 crc:u16`. Response fields are `magic:u16 version:u8
op:u8 length:u16 epoch:u32 id:u32 status:u16 cycles:u32 units:u32 result:u32
credits:u16 crc:u16`.

## Commands

- `0`: reset/hello; nonzero epoch different from current epoch; arg0=arg1=0.
  Atomically invalidates both queues, active work and resident-vector validity.
  Cancels any partial serialized reply. An already-started UART byte may finish.
  ACK echoes ID and new epoch, status=0, cycles=clock Hz, units=256,
  result=0x324c5053 (SPL2), credits=16. This is the only synchronization boundary.
- `W`: upload one packed pair: arg0=0..255, arg1=`uint16(b)<<16 | uint16(a)`.
  Writes must run in ascending order starting at zero. A zero address begins a
  fresh generation and invalidates the old vector until all 256 pairs are written.
  Completion cycles=1, units=1, result=arg1. Writes execute through the same queue
  as kernels, so they cannot overlap a preceding kernel's memory reads.
- `D`: signed int16 dot product of the resident 256 pairs, modulo 2^32.
  arg0=arg1=0; units=256 scalar MACs, result=sum(a[i]*b[i]).
- `X`: sum of 256 zero-extended uint16(a[i]) XOR uint16(b[i]) values, modulo 2^32.
  Same arguments; units=256 pairs (1024 bytes read). This is a memory reduction,
  not a vector-output addition API.

Status 0=success, 1=unsupported opcode/arguments/incomplete upload,
2=watchdog expiry. Invalid commands never expose a framebuffer. `R` is rejected;
raster and autonomous DVI remain available in the unchanged IB11 image.

## Credits, identity and failure

Host starts with exactly 16 tokens after ACK. Each ordinary request consumes one;
each complete response returns exactly one. This is a token protocol, not a
snapshot of free slots. The C++ runtime uses a conservative batch window: it
reserves at most 16 accepted jobs, sends a batch and reads its replies in order
before sending the next batch. Slow future consumers own scalars and do not pin
device memory. Device counters enforce credit exhaustion independently of host.

Within an epoch, IDs must be strictly increasing and nonzero (gaps allowed).
Duplicates, decreasing IDs, credit exhaustion, descriptor queue overflow or
arg0's nonzero top byte latch a link fault. No further ordinary requests are
accepted until a fresh reset. Already admitted work may still complete. There
is no automatic replay or deduplication cache. CRC/length/version errors are
silently discarded; host deadlines detect missing replies. A partial request
expires after 10 ms without a byte. Wrong-epoch requests are ignored.

The host rejects malformed CRC, mismatched ID/opcode/epoch, impossible credits,
nonzero status and invalid count/cycle fields. It fails unfinished futures and
rejects new submissions. A client must validate arbitrary numeric results against
its own expected output; the benchmark does so with an independent C++ reference.

Recovery waits 20 ms for parser expiry after cancelling unsent UART output, sends
a random nonzero distinct epoch, scans through stale/truncated replies with a
bounded deadline, and requires a valid matching ACK. `recover()` is allowed only
on an idle faulted runtime and never retries old work. Re-upload all data. A
physical disconnect may require recreating the runtime after reconnection.
Epochs are random 32-bit session nonces (collision probability, not a security
or persistent uniqueness guarantee); UART is assumed to preserve byte ordering.

The C++ API is safe for concurrent submissions and waits. Stop producer threads
before destruction. Destructor drains accepted work; transport failure cancels
remaining work. Timeout applies to an entire service batch, so a custom very
short timeout must allow all batch replies. Client-held completed futures can
consume unbounded client memory; internal outstanding storage remains bounded.
