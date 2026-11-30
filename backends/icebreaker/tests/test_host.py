import sys, unittest, struct
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from host import decode,energy,reference
class HostTests(unittest.TestCase):
 def test_rtl_packets(self):
  for c in 'CMR':
   with self.subTest(command=c): self.assertTrue(decode(Path('build/'+c+'.packet').read_bytes(),c)['correct'])
 def test_reset(self): self.assertEqual(Path('build/C.packet').read_bytes(),Path('build/C2.packet').read_bytes())
 def test_corruption(self):
  p=bytearray(Path('build/C.packet').read_bytes());p[12]^=1
  with self.assertRaises(ValueError):decode(bytes(p),'C')
 def test_wrong_board(self):
  p=bytearray(Path('build/C.packet').read_bytes());p[:4]=b'CUV2';p[-2:]=(sum(p[:-2])&65535).to_bytes(2,'little')
  with self.assertRaises(ValueError):decode(bytes(p),'C')
 def test_truncated(self):
  with self.assertRaises(ValueError):decode(b'IB11','R')
 def test_unknown(self):
  p=Path('build/X.packet').read_bytes();self.assertEqual(p[5],1)
  with self.assertRaises(ValueError):decode(p,'X')
 def test_energy(self):
  e=energy([(0,1),(1,3),(2,1)],0.5,1.5,10);self.assertEqual(e['energy_j'],2.5);self.assertEqual(e['performance_per_watt'],4)
 def test_invalid_energy(self):
  for samples in [[(0,1),(0,2)],[(0,float('nan')),(2,2)],[(0,-1),(2,2)],[(1,1),(2,1)]]:
   with self.assertRaises(ValueError):energy(samples,0,2,10)
if __name__=='__main__':unittest.main()
