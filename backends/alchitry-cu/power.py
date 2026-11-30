"""Analyze an externally aligned power trace; never infer FPGA watts from counters."""
import argparse,csv,json
from host import energy
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('csv');p.add_argument('--start',type=float,required=True);p.add_argument('--end',type=float,required=True)
p.add_argument('--work-units',type=float,required=True);p.add_argument('--unit',required=True)
a=p.parse_args()
with open(a.csv,newline='') as f: samples=[(float(r['time_s']),float(r['power_w'])) for r in csv.DictReader(f)]
result=energy(samples,a.start,a.end,a.work_units)
result.update(unit=a.unit,source=a.csv,alignment='user-supplied interval; verify against meter timestamps',max_sample_gap_s=max(b[0]-a[0] for a,b in zip(samples,samples[1:])))
print(json.dumps(result,indent=2))
