"""Actual CUDA validation; skipped explicitly on hosts without a CUDA build/device."""
import os
from pathlib import Path
import json
import subprocess
import unittest
from test_collector import ROOT

class HardwareTests(unittest.TestCase):
    def test_both_kernels(self):
        binary=Path(os.environ.get('GPUCHAR_BUILD_DIR',ROOT/'build'))/'gpu_benchmark'
        if not binary.exists(): self.skipTest('CUDA benchmark not built')
        probe=subprocess.run([str(binary),'--probe','0'],capture_output=True,text=True,timeout=30)
        if probe.returncode==77: self.skipTest('NVIDIA device/driver unavailable')
        self.assertEqual(probe.returncode,0,probe.stderr)
        for workload in ('compute','memory'):
            p=subprocess.run([str(binary),workload,'0','65536','1','128'],capture_output=True,text=True,timeout=30)
            self.assertEqual(p.returncode,0,p.stderr)
            b=json.loads(p.stdout); self.assertTrue(b['validated'])
            self.assertGreater(b['work_units'],0); self.assertGreater(b['event_ms'],0)
