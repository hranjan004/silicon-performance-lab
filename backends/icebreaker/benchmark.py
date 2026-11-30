"""Repeat validated FPGA transactions; retain raw timings and meter-alignment windows."""
import argparse,csv,datetime,json,math,os,statistics,termios,time
from pathlib import Path
from host import transact

def percentile(values,p):
    a=sorted(values);at=(len(a)-1)*p;lo=math.floor(at);hi=math.ceil(at)
    return a[lo]+(a[hi]-a[lo])*(at-lo)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port',required=True);parser.add_argument('--seconds',type=float,default=5)
    parser.add_argument('--trials',type=int,default=3);parser.add_argument('--output',type=Path,required=True)
    a=parser.parse_args()
    if not math.isfinite(a.seconds) or a.seconds<=0 or a.trials<1:parser.error('Positive duration and trial count required')
    a.output.mkdir(parents=True,exist_ok=False)
    record={'board':'iCEBreaker V1.1a','provenance':'hardware','status':'running',
      'started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
      'methodology':'Serialized UART transactions, including host validation; continuous DVI scanout. Three warmups per workload. Rotating workload order across trials. Device seconds are reported cycles / configured clock, not independently timed frequency.',
      'power_status':'unavailable: no aligned external meter trace supplied','energy_j':None,'average_power_w':None,'performance_per_watt':None,
      'trials':[],'summary':[]}
    fd=os.open(a.port,os.O_RDWR|os.O_NOCTTY|os.O_NONBLOCK);old=termios.tcgetattr(fd)
    rawfile=(a.output/'transactions.csv').open('w',newline='');writer=csv.writer(rawfile)
    writer.writerow(['trial','command','start_epoch_s','end_epoch_s','host_round_trip_s','device_cycles','device_seconds','work_units','correct'])
    try:
      settings=termios.tcgetattr(fd);settings[0]=settings[1]=settings[3]=0;settings[2]=termios.CS8|termios.CREAD|termios.CLOCAL
      settings[4]=settings[5]=termios.B115200;settings[6][termios.VMIN]=settings[6][termios.VTIME]=0;termios.tcsetattr(fd,termios.TCSANOW,settings);time.sleep(.15)
      for c in 'CMR':
        for _ in range(3):transact(fd,c)
      for trial in range(a.trials):
        order='CMR'[trial%3:]+'CMR'[:trial%3]
        for c in order:
          start_epoch=time.time();begin=time.perf_counter();samples=[];units=cycles=0;active=0
          while time.perf_counter()-begin<a.seconds:
            wall_start=time.time();r=transact(fd,c);wall_end=time.time()
            samples.append(r['host_round_trip_seconds']);units+=r['work_units'];cycles+=r['cycles'];active+=r['device_seconds']
            writer.writerow([trial+1,c,wall_start,wall_end,r['host_round_trip_seconds'],r['cycles'],r['device_seconds'],r['work_units'],True])
          elapsed=time.perf_counter()-begin;end_epoch=time.time();rawfile.flush()
          t={'trial':trial+1,'command':c,'start_epoch_s':start_epoch,'end_epoch_s':end_epoch,'elapsed_seconds':elapsed,'transactions':len(samples),'work_units':units,'unit':r['unit'],'active_device_seconds':active,'device_cycles':cycles,'latency_seconds':samples}
          record['trials'].append(t)
          print('Trial %d %s: %d correct transactions in %.3f s'%(trial+1,c,len(samples),elapsed),flush=True)
      for c in 'CMR':
        rows=[t for t in record['trials'] if t['command']==c];samples=[v for t in rows for v in t['latency_seconds']]
        wall=sum(t['elapsed_seconds'] for t in rows);active=sum(t['active_device_seconds'] for t in rows);units=sum(t['work_units'] for t in rows)
        record['summary'].append({'command':c,'unit':rows[0]['unit'],'transactions':len(samples),'correct_transactions':len(samples),'elapsed_seconds':wall,'work_units':units,
           'host_median_ms':statistics.median(samples)*1000,'host_p95_ms':percentile(samples,.95)*1000,
           'end_to_end_units_per_second':units/wall,'device_units_per_second':units/active,
           'kernel_active_fraction':active/wall,'energy_j':None,'performance_per_watt':None})
      record['status']='passed'
    except Exception as e:
      record['status']='failed';record['error']=str(e);raise
    finally:
      record['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat()
      (a.output/'results.json').write_text(json.dumps(record,indent=2)+'\n')
      rawfile.close();termios.tcsetattr(fd,termios.TCSANOW,old);os.close(fd)
    print(json.dumps(record['summary'],indent=2))
if __name__=='__main__':main()
