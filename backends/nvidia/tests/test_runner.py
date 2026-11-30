import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from test_collector import ROOT


class RunnerTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(); self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name); self.build=self.root/'build'; self.build.mkdir()
        self.output=self.root/'output'
    def invoke(self, *extra, env=None):
        return subprocess.run([sys.executable,str(ROOT/'run.py'),'--build',str(self.build),'--output',str(self.output),'--seconds','1','--repeats','1','--blocks','128','--elements','32','--interval-ms','10',*extra],capture_output=True,text=True,timeout=30,env=env)
    def test_missing_binary_records_skip(self):
        result=self.invoke(); self.assertEqual(result.returncode,77,result.stderr)
        self.assertEqual(json.loads((self.output/'manifest.json').read_text())['status'],'skipped')
    def test_no_overwrite(self):
        self.output.mkdir(); (self.output/'sentinel').write_text('keep')
        self.assertEqual(self.invoke().returncode,2)
        self.assertEqual((self.output/'sentinel').read_text(),'keep')
    def test_invalid_args(self):
        self.assertEqual(self.invoke('--seconds','0').returncode,2)
    def test_synthetic_end_to_end(self):
        collector=Path(os.environ.get('GPUCHAR_COLLECTOR',ROOT/'build/gpu_telemetry'))
        if not collector.exists() or not shutil.which('cc'):
            self.skipTest('C compiler and built collector required')
        shutil.copy(collector,self.build/'gpu_telemetry')
        import platform
        lib=self.root/'fake.so'
        subprocess.run(['cc','-dynamiclib' if platform.system()=='Darwin' else '-shared','-fPIC',str(ROOT/'tests/fake_nvml.c'),'-o',str(lib)],check=True)
        script=self.build/'gpu_benchmark'
        script.write_text('#!'+sys.executable+'\n'+'''import json,sys,time
if sys.argv[1]=='--probe':
 print(json.dumps({'pci_bus_id':'0000:01:00.0'}))
else:
 start=time.clock_gettime_ns(time.CLOCK_MONOTONIC); time.sleep(.08); end=time.clock_gettime_ns(time.CLOCK_MONOTONIC)
 print(json.dumps({'pci_bus_id':'0000:01:00.0','start_ns':start,'end_ns':end,'work_units':1000,'unit':'flop','validated':True}))
''')
        script.chmod(0o755)
        p=self.invoke(env={**os.environ,'GPUCHAR_NVML_LIBRARY':str(lib)})
        self.assertEqual(p.returncode,0,p.stdout+p.stderr)
        m=json.loads((self.output/'manifest.json').read_text())
        self.assertEqual(m['status'],'completed'); self.assertEqual(len(m['runs']),2)
        for run in m['runs']:
            self.assertAlmostEqual(run['average_power_w'],100)
            self.assertGreater(run['energy_j'],0)

    def test_probe_failure_is_not_skip(self):
        for name in ('gpu_benchmark','gpu_telemetry'):
            f=self.build/name
            f.write_text('#!'+sys.executable+'\nimport sys; sys.exit(1)\n')
            f.chmod(0o755)
        result=self.invoke()
        self.assertEqual(result.returncode,1,result.stdout+result.stderr)
        self.assertEqual(json.loads((self.output/'manifest.json').read_text())['status'],'failed')
