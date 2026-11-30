#!/usr/bin/env python3
"""Build only. Never programs hardware. Reports timing failures honestly."""
import collections,hashlib,json,pathlib,subprocess,sys
root=pathlib.Path(__file__).resolve().parents[2]
build=root/'runtime/build/v2';build.mkdir(parents=True,exist_ok=True)
sources=['runtime/v2/rtl/vector.v','runtime/v2/rtl/queue.v','runtime/v2/rtl/link.v','runtime/v2/rtl/top.v','runtime/rtl/ram_fifo.v','backends/icebreaker/rtl/uart.v']
source_paths=sources+['runtime/v2/icebreaker.pcf']
source_hashes={s:hashlib.sha256((root/s).read_bytes()).hexdigest() for s in source_paths}
results=[]
variants=[(int(n),24) for n in sys.argv[1:]] if len(sys.argv)>1 else [(1,24),(2,24),(4,24),(8,24),(8,30),(8,36)]
for lanes,mhz in variants:
 name=f'lanes-{lanes}' + (f'-{mhz}mhz' if mhz!=24 else '')
 (build/f'{name}.bin').unlink(missing_ok=True)
 (build/f'{name}-timing.json').unlink(missing_ok=True)
 (root/'runtime/v2/evidence'/f'{name}-timing.json').unlink(missing_ok=True)
 with (build/f'{name}-synthesis.log').open('w') as log:
  subprocess.run(['yosys','-p',f'read_verilog {" ".join(sources)}; chparam -set CLOCK_MHZ {mhz} -set LANES {lanes} accelerator_top; synth_ice40 -dsp -top accelerator_top -json {build/name}.json'],cwd=root,stdout=log,stderr=subprocess.STDOUT,check=True)
 cells=collections.Counter(c['type'] for c in json.loads((build/f'{name}.json').read_text())['modules']['accelerator_top']['cells'].values())
 with (build/f'{name}-route.log').open('w') as log:
  rc=subprocess.run(['nextpnr-ice40','--up5k','--package','sg48','--json',str(build/f'{name}.json'),'--pcf','runtime/v2/icebreaker.pcf','--asc',str(build/f'{name}.asc'),'--freq',str(mhz),'--seed','1','--report',str(build/f'{name}-timing.json')],cwd=root,stdout=log,stderr=subprocess.STDOUT).returncode
 entry={'clock_mhz':mhz,'lanes':lanes,'kernel_cycles':256//lanes+3,'cells':dict(cells),'route_passed':rc==0}
 if rc==0:
  subprocess.run(['icepack',str(build/f'{name}.asc'),str(build/f'{name}.bin')],check=True)
  timing=json.loads((build/f'{name}-timing.json').read_text());entry.update(fmax=timing['fmax'],utilization=timing['utilization'],bitstream_sha256=hashlib.sha256((build/f'{name}.bin').read_bytes()).hexdigest())
 import shutil
 for suffix in ('-timing.json','-route.log','-synthesis.log'):
  source=build/f'{name}{suffix}'
  if source.exists():shutil.copyfile(source,root/'runtime/v2/evidence'/source.name)
 results.append(entry)
 print(json.dumps(entry),flush=True)
 evidence={'provenance':'RTL simulation and nextpnr timing estimates; no hardware measurements','uart_baud':1000000,'yosys':subprocess.check_output(['yosys','-V'],text=True).strip(),'source_sha256':source_hashes,'variants':results,'hardware_programmed':False}
 (root/'runtime/v2/evidence/build.json').write_text(json.dumps(evidence,indent=2)+'\n')

assert source_hashes=={s:hashlib.sha256((root/s).read_bytes()).hexdigest() for s in source_paths}, 'sources changed during build; rerun'
passing=[r for r in results if r['route_passed']]
if not passing:raise SystemExit('No timing-passing candidate')
best=max(passing,key=lambda r:r['clock_mhz']/(r['kernel_cycles']+6))
evidence['selected']={'lanes':best['lanes'],'clock_mhz':best['clock_mhz'],'basis':'highest timing-passing modeled resident kernel/dispatcher throughput among tested variants, not hardware measurement'}
evidence['nextpnr']=subprocess.run(['nextpnr-ice40','--version'],capture_output=True,text=True).stderr.strip()
(root/'runtime/v2/evidence/build.json').write_text(json.dumps(evidence,indent=2)+'\n')

name=f"lanes-{best['lanes']}"+(f"-{best['clock_mhz']}mhz" if best['clock_mhz']!=24 else '')
artifact=root/'runtime/v2/bin/icebreaker-spl2.bin'
artifact.parent.mkdir(exist_ok=True)
shutil.copyfile(build/f'{name}.bin',artifact)
(artifact.parent/'SHA256SUMS').write_text(best['bitstream_sha256']+'  icebreaker-spl2.bin\n')
