import csv
import io
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]

class CollectorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not shutil.which('cc'):
            raise unittest.SkipTest('C compiler unavailable')
        cls.tmp=tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.collector=Path(os.environ.get('GPUCHAR_COLLECTOR', ROOT/'build/gpu_telemetry'))
        if not cls.collector.exists():
            raise unittest.SkipTest('Build collector first')
        cls.lib=Path(cls.tmp.name)/'fake.so'
        subprocess.run(['cc','-Wall','-Wextra','-Werror','-dynamiclib' if platform.system()=='Darwin' else '-shared','-fPIC',str(ROOT/'tests/fake_nvml.c'),'-o',str(cls.lib)],check=True)
    def call(self,*args,**env):
        return subprocess.run([str(self.collector),*(args or ('0000:01:00.0','1','3'))],capture_output=True,text=True,timeout=5,env={**os.environ,'GPUCHAR_NVML_LIBRARY':str(self.lib),**env})
    def test_samples(self):
        p=self.call(); self.assertEqual(p.returncode,0,p.stderr)
        r=list(csv.DictReader(io.StringIO(p.stdout)))
        self.assertEqual(len(r),3); self.assertEqual(r[0]['power_mw'],'100000')
        self.assertLess(int(r[0]['monotonic_ns']),int(r[1]['monotonic_ns']))
    def test_missing_library(self):
        self.assertEqual(self.call(GPUCHAR_NVML_LIBRARY='/does/not/exist').returncode,77)
    def test_unsupported_field(self):
        p=self.call(FAKE_UNSUPPORTED='1'); self.assertEqual(p.returncode,0)
        r=list(csv.DictReader(io.StringIO(p.stdout)))[0]
        self.assertEqual(r['power_mw'],''); self.assertEqual(r['power_status'],'3')
    def test_bad_args(self):
        for value in ('0','-1','x','1.5','999999999999999999999999'):
            self.assertEqual(self.call('0000:01:00.0',value,'3').returncode,2)
    def test_bad_device(self):
        self.assertEqual(self.call('wrong','1','3').returncode,1)
    def test_driver_missing(self):
        self.assertEqual(self.call(FAKE_INIT='9').returncode,77)
    def test_unexpected_error(self):
        self.assertEqual(self.call(FAKE_INIT='999').returncode,1)

    def test_signal_shutdown(self):
        proc=subprocess.Popen([str(self.collector),'0000:01:00.0','10','100000'],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,env={**os.environ,'GPUCHAR_NVML_LIBRARY':str(self.lib)})
        try:
            self.assertIn('monotonic_ns',proc.stdout.readline())
            self.assertTrue(proc.stdout.readline().strip())
            proc.terminate()
            proc.communicate(timeout=5)
            self.assertEqual(proc.returncode,0)
        finally:
            if proc.poll() is None: proc.kill()
            proc.communicate()
