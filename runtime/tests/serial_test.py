"""Real POSIX serial transport against a pseudo-terminal, never a physical board.

Wire replies come from the existing Python oracle (independent from C++).
"""
import importlib.util
import json
import os
from pathlib import Path
import pty
import select
import shutil
import struct
import subprocess
import threading
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
BIN = ROOT / 'runtime/build/spl-runtime'
spec = importlib.util.spec_from_file_location('legacy_host', ROOT / 'backends/icebreaker/host.py')
host = importlib.util.module_from_spec(spec)
spec.loader.exec_module(host)

def packet(command):
    cycles, units, checksum, frame = host.reference(command)
    p = b'IB11' + command.encode() + b'\x00\x01\x00' + struct.pack('<IIII', 25125000, cycles, units, checksum) + frame
    return p + struct.pack('<H', sum(p) & 65535)

class SerialTests(unittest.TestCase):
    def run_device(self, mode='good', count=9, packets=None):
        master, slave = pty.openpty()
        path = os.ttyname(slave)
        stop = threading.Event()
        commands = []
        failures = []
        def device():
            try:
                # Opening serial may discard input. Normal command responses remain deterministic.
                while not stop.is_set():
                    if not select.select([master], [], [], .02)[0]:
                        continue
                    data = os.read(master, 1024)
                    for byte in data:
                        command = chr(byte)
                        commands.append(command)
                        if mode == 'timeout':
                            continue
                        p = bytearray(packets[command] if packets else packet(command))
                        if mode == 'corrupt':
                            p[-1] ^= 1
                        elif mode == 'wrong_identity':
                            p[0] = ord('X')
                        elif mode == 'wrong_result':
                            p[20] ^= 1
                            p[-2:] = struct.pack('<H', sum(p[:-2]) & 65535)
                        elif mode == 'wrong_command':
                            p[4] = ord('X')
                            p[-2:] = struct.pack('<H', sum(p[:-2]) & 65535)
                        elif mode == 'truncated':
                            p = p[:10]
                        # Fragmentation exercises partial reads, including the raster payload.
                        for i in range(0, len(p), 7):
                            os.write(master, p[i:i+7])
                            time.sleep(.0001)
            except OSError:
                if not stop.is_set():
                    failures.append('unexpected pseudo-terminal error')
            except Exception as e:
                failures.append(str(e))
        thread = threading.Thread(target=device)
        thread.start()
        try:
            result = subprocess.run([str(BIN), '--port', path, '--count', str(count),
                                     '--depth', '3', '--timeout-ms', '200'], capture_output=True, text=True, timeout=10)
        finally:
            stop.set()
            thread.join(timeout=2)
            os.close(master)
            os.close(slave)
        self.assertFalse(thread.is_alive())
        self.assertFalse(failures, failures)
        return result, commands

    def test_fragmented_wire_and_fifo(self):
        result, commands = self.run_device()
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(result.stdout)
        self.assertEqual(commands, list('CMRCMRCMR'))
        self.assertEqual([s['id'] for s in data['samples']], list(range(1, 10)))
        self.assertEqual([s['kernel'] for s in data['samples']], commands)
        self.assertEqual(data['commands'], 9)

    def test_failures_poison_queue_without_retries(self):
        for mode in ['timeout', 'truncated', 'corrupt', 'wrong_identity', 'wrong_result', 'wrong_command']:
            with self.subTest(mode=mode):
                result, commands = self.run_device(mode)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(commands, ['C'])
                self.assertEqual(result.stdout, '')

    @unittest.skipUnless(shutil.which('iverilog') and shutil.which('vvp'), 'Icarus Verilog required for RTL integration')
    def test_actual_rtl_replies_through_cpp_serial_runtime(self):
        backend = ROOT / 'backends/icebreaker'
        with tempfile.TemporaryDirectory() as temporary:
            work = Path(temporary)
            (work / 'build').mkdir()
            subprocess.run(['iverilog', '-g2012', '-s', 'system_tb', '-o', str(work / 'sim'),
                            str(backend / 'rtl/core.v'), str(backend / 'rtl/controller.v'),
                            str(backend / 'tests/system_tb.v')], check=True, capture_output=True)
            subprocess.run(['vvp', str(work / 'sim')], cwd=work, check=True, capture_output=True, timeout=10)
            packets = {c: (work / 'build' / (c + '.packet')).read_bytes() for c in 'CMR'}
            result, commands = self.run_device(count=12, packets=packets)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(commands, list('CMR' * 4))

    def test_simulation_provenance(self):
        p = subprocess.run([str(BIN), '--simulate', '--count', '40', '--depth', '4'], capture_output=True, text=True, check=True)
        data = json.loads(p.stdout)
        self.assertEqual(data['provenance'], 'host_simulation')
        self.assertEqual(data['commands'], 40)
        self.assertTrue(all('device_cycles' not in s for s in data['samples']))

    def test_cli_requires_explicit_backend_and_valid_bounds(self):
        for args in [[], ['--simulate', '--port', '/bad'], ['--simulate', '--depth', '0'],
                     ['--simulate', '--count', '-1'], ['--simulate', '--count', '2x']]:
            self.assertNotEqual(subprocess.run([str(BIN), *args], capture_output=True).returncode, 0)

if __name__ == '__main__':
    unittest.main(verbosity=2)
