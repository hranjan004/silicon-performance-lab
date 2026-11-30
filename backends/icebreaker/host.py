"""iCEBreaker V1.1a protocol and honest measurement analytics; Python standard library only."""
import argparse, glob, json, math, os, select, struct, termios, time
from pathlib import Path

def reference(command):
    if command == 'C':
        a=[1,2,3,4]
        for _ in range(4096): a=[(v*109+89)&65535 for v in a]
        return 4096,16384,a[0]^a[1]^a[2]^a[3],b''
    if command == 'M':
        return 2049,8192,sum(i^0xA5A55A5A for i in range(1024))&0xffffffff,b''
    frame=bytearray(512)
    for y in range(64):
        for x in range(64):
            edges=[(x-8)*8-(y-8)*48,(x-56)*40-(y-16)*(-32),(x-24)*(-48)-(y-56)*(-16)]
            if all(v<=0 for v in edges): frame[(y*64+x)//8] |= 1<<(x%8)
    return 4096,4096,sum(bin(v).count("1") for v in frame),bytes(frame)

def decode(packet, command):
    size=538 if command=='R' else 26
    if len(packet)!=size or packet[:4]!=b'IB11': raise ValueError('Invalid packet length or board signature')
    if packet[4]!=ord(command) or packet[5]!=0 or packet[6:8]!=b'\x01\x00': raise ValueError('Command, status or version mismatch')
    if sum(packet[:-2])&65535 != int.from_bytes(packet[-2:],'little'): raise ValueError('Packet checksum failed')
    hz,cycles,units,checksum=struct.unpack('<IIII',packet[8:24])
    if hz!=25125000: raise ValueError('Unexpected clock profile')
    ec,eu,er,frame=reference(command)
    if (cycles,units,checksum)!=(ec,eu,er) or packet[24:-2]!=frame: raise ValueError('Workload correctness failed')
    duration=cycles/hz
    return dict(command=command,cycles=cycles,clock_hz=hz,device_seconds=duration,work_units=units,
        unit={'C':'integer updates','M':'logical BRAM bytes','R':'pixel tests'}[command],
        units_per_second=units/duration,result_checksum=checksum,correct=True,
        framebuffer_hex=frame.hex() if frame else None,energy_j=None,average_power_w=None,performance_per_watt=None)

def energy(samples,start,end,work_units):
    """Integrate externally measured BOARD watts over an explicitly aligned interval.
    Caller supplies matching work units for this entire interval, not device-only rate.
    """
    if not math.isfinite(start) or not math.isfinite(end) or end<=start: raise ValueError('Invalid interval')
    if not math.isfinite(work_units) or work_units<=0: raise ValueError('Invalid work units')
    if len(samples)<2 or any(not math.isfinite(t) or not math.isfinite(w) or w<0 for t,w in samples): raise ValueError('Invalid samples')
    if any(b[0]<=a[0] for a,b in zip(samples,samples[1:])): raise ValueError('Times must increase')
    if samples[0][0]>start or samples[-1][0]<end: raise ValueError('Samples must cover interval')
    joules=0
    for (ta,wa),(tb,wb) in zip(samples,samples[1:]):
        lo,hi=max(ta,start),min(tb,end)
        if hi<=lo: continue
        wl=wa+(wb-wa)*(lo-ta)/(tb-ta);wh=wa+(wb-wa)*(hi-ta)/(tb-ta)
        joules+=(wl+wh)*(hi-lo)/2
    if joules<=0: raise ValueError('Energy must be positive')
    return dict(energy_j=joules,average_power_w=joules/(end-start),performance_per_watt=work_units/joules,
        measurement_scope='external whole-board interval',interval_seconds=end-start)

def transact(fd,command):
    termios.tcflush(fd,termios.TCIFLUSH)
    begin=time.perf_counter();os.write(fd,command.encode());packet=b''
    count=538 if command=='R' else 26
    deadline=begin+3
    while len(packet)<count:
        remaining=deadline-time.perf_counter()
        if remaining<=0: raise TimeoutError('FPGA reply timed out; check board, bitstream and UART')
        if select.select([fd],[],[],remaining)[0]: packet+=os.read(fd,count-len(packet))
    result=decode(packet,command);result['host_round_trip_seconds']=time.perf_counter()-begin
    return result

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--port');parser.add_argument('--output',type=Path,default=Path(__file__).resolve().parents[2]/'data/icebreaker.json')
    args=parser.parse_args()
    if not args.port:
        print(json.dumps(dict(status='skipped',reason='Select the iCEBreaker V1.1a UART explicitly with --port after loading the verified bitstream',ports=glob.glob('/dev/cu.usbserial*'))));return 77
    fd=os.open(args.port,os.O_RDWR|os.O_NOCTTY|os.O_NONBLOCK)
    old=termios.tcgetattr(fd)
    try:
        settings=termios.tcgetattr(fd);settings[0]=0;settings[1]=0;settings[2]=termios.CS8|termios.CREAD|termios.CLOCAL;settings[3]=0
        settings[4]=settings[5]=termios.B115200;settings[6][termios.VMIN]=0;settings[6][termios.VTIME]=0;termios.tcsetattr(fd,termios.TCSANOW,settings)
        # Allow the automatic boot render/reply to finish before draining UART.
        time.sleep(0.15)
        results=[transact(fd,c) for c in 'CMR']
        record=dict(board='iCEBreaker V1.1a',provenance='hardware',timestamp=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),results=results)
        args.output.parent.mkdir(parents=True,exist_ok=True);args.output.write_text(json.dumps(record,indent=2)+'\n');print(json.dumps(record,indent=2))
    finally: termios.tcsetattr(fd,termios.TCSANOW,old);os.close(fd)
    return 0
if __name__=='__main__': raise SystemExit(main())
