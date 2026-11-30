#!/usr/bin/env python3
"""PTY software fault injection and closed-loop C++ <-> Verilog byte bridge."""
import binascii,errno,json,os,pathlib,pty,select,struct,subprocess,threading,time,unittest,tty
ROOT=pathlib.Path(__file__).resolve().parents[3]
B=ROOT/'runtime/build/v2'
def crc(p):return binascii.crc_hqx(p,0xffff)
def response(op,epoch,rid,status,cycles,units,value,credit=1):
 p=struct.pack('<BBBBHIIHIIIH',165,90,2,op,32,epoch,rid,status,cycles,units,value,credit)
 return p+struct.pack('<H',crc(p))
class Device:
 def __init__(self,mode='normal',rtl=False):
  self.master,self.slave=pty.openpty();tty.setraw(self.slave);self.path=os.ttyname(self.slave);self.stop=False;self.error=None;self.mode=mode;self.rtl=rtl;self.requests=0
  self.sim=None
  if rtl:self.sim=subprocess.Popen(['vvp',str(B/'bridge')],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,bufsize=1)
  self.thread=threading.Thread(target=self.run);self.thread.start()
 def run(self):
  pending=b'';epoch=0;loaded=0;words=[]
  try:
   while not self.stop:
    if not select.select([self.master],[],[],.05)[0]:continue
    try:data=os.read(self.master,4096)
    except OSError as e:
     if e.errno==errno.EIO:continue
     raise
    if self.rtl:
     self.sim.stdin.write(''.join(f'{b}\n' for b in data)+'-1\n');self.sim.stdin.flush()
     output=bytearray();markers=0
     while markers<len(data)+1:
      line=self.sim.stdout.readline().strip()
      if line=='.':markers+=1
      elif len(line)==2:output.append(int(line,16))
      else:raise RuntimeError('RTL bridge failed: '+line)
     if output:os.write(self.master,output)
     continue
    pending+=data
    while len(pending)>=24:
     p,pending=pending[:24],pending[24:]
     if p[:3]!=bytes([165,90,2]) or crc(p[:22])!=int.from_bytes(p[22:],'little'):raise RuntimeError('invalid host frame')
     op=p[3];ep,rid,a,b=struct.unpack_from('<IIII',p,6)
     if op==0:
      epoch=ep;loaded=0;words=[];r=response(0,ep,rid,0,24000000,256,0x324c5053,16)
     else:
      self.requests+=1
      if ep!=epoch:raise RuntimeError('host epoch error')
      if op==ord('W'):
       if a==0:words=[]
       if a!=len(words):raise RuntimeError('upload order')
       words.append(b);loaded=len(words);r=response(op,ep,rid,0,1,1,b)
      else:
       val=0
       for w in words:
        aa=w&65535;bb=w>>16
        if op==ord('D'):val+=(aa if aa<32768 else aa-65536)*(bb if bb<32768 else bb-65536)
        else:val+=aa^bb
       r=response(op,ep,rid,0 if loaded==256 else 1,35,256,val&0xffffffff)
      if self.requests==257:
       if self.mode=='crc':r=r[:-1]+bytes([r[-1]^1])
       elif self.mode=='id':r=response(op,ep,rid+1,0,35,256,val&0xffffffff)
       elif self.mode=='epoch':r=response(op,ep^1,rid,0,35,256,val&0xffffffff)
       elif self.mode=='credit':r=response(op,ep,rid,0,35,256,val&0xffffffff,16)
       elif self.mode=='status':r=response(op,ep,rid,2,0,0,0)
       elif self.mode=='truncate':r=r[:10]
       elif self.mode=='drop':continue
       elif self.mode=='result':r=response(op,ep,rid,0,35,256,(val+1)&0xffffffff)
     # Fragment every response, exercising exact deadline and accumulation paths.
     os.write(self.master,r[:3]);os.write(self.master,r[3:])
  except BaseException as e:self.error=e
 def close(self):
  self.stop=True;self.thread.join(5)
  if self.sim:self.sim.stdin.close();self.sim.wait(timeout=5);self.sim.stdout.close()
  os.close(self.master);os.close(self.slave)
  if self.error:raise self.error
class TransportTests(unittest.TestCase):
 def invoke(self,mode='normal',rtl=False,count=100,depth=16):
  d=Device(mode,rtl)
  try:return subprocess.run([str(B/'spl-v2'),d.path,str(count),str(depth),'115200'],text=True,capture_output=True,timeout=20)
  finally:d.close()
 def test_reference_and_window(self):
  results=[]
  for depth in (1,4,16):
   r=self.invoke(count=1000,depth=depth);self.assertEqual(r.returncode,0,r.stderr);item=json.loads(r.stdout);item['provenance']='PTY software device; not UART or FPGA performance';results.append(item)
  (ROOT/'runtime/v2/evidence/pty-benchmark.json').write_text(json.dumps(results,indent=2)+'\n')
 def test_faults(self):
  for mode in ('crc','id','epoch','credit','status','truncate','drop','result'):
   with self.subTest(mode=mode):
    r=self.invoke(mode);self.assertNotEqual(r.returncode,0);self.assertTrue(r.stderr)
 def test_runtime_recovery_concurrency(self):
  d=Device('crc')
  try:
   r=subprocess.run([str(B/'runtime-tests'),d.path],text=True,capture_output=True,timeout=20)
   self.assertEqual(r.returncode,0,r.stderr)
  finally:d.close()
 def test_closed_loop_rtl(self):
  subprocess.run(['iverilog','-g2012','-s','bridge_tb','-o',str(B/'bridge'),*map(str,(ROOT/'runtime/v2/rtl').glob('*.v')),str(ROOT/'runtime/rtl/ram_fifo.v'),str(ROOT/'runtime/v2/tests/bridge_tb.v')],check=True)
  r=self.invoke(rtl=True);self.assertEqual(r.returncode,0,r.stderr)
  item=json.loads(r.stdout);self.assertEqual(item['device_clock_hz'],30000000);item['provenance']='C++ POSIX PTY connected interactively to Icarus RTL byte interface; simulation speed only'
  (ROOT/'runtime/v2/evidence/closed-loop.json').write_text(json.dumps(item,indent=2)+'\n')
if __name__=='__main__':unittest.main()
