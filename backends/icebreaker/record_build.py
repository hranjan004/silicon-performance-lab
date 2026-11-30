"""Record actual synthesis outputs and simulation results after a successful build."""
import hashlib,json,subprocess
from pathlib import Path
from host import decode
p=Path(__file__).resolve().parent;root=p.parents[1]
timing=json.loads((p/'build/timing.json').read_text())
manifest={'board':'iCEBreaker V1.1a','pmod':'12-bit DVI V1.1b','device':'iCE40UP5K-SG48','clock_hz':25125000,
 'source_sha256':{str(f.relative_to(p)):hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted((p/'rtl').glob('*.v'))+[p/'icebreaker-v1.1a.pcf']},
 'bitstream_sha256':hashlib.sha256((p/'bin/icebreaker-v1.1a-dvi12.bin').read_bytes()).hexdigest(),
 'yosys':subprocess.check_output(['yosys','-V'],text=True).strip(),
 'timing':timing['fmax'],'utilization':timing['utilization'],'hardware_validation':'pending; board and monitor not connected'}
(root/'reports/ICEBREAKER-BUILD.json').write_text(json.dumps(manifest,indent=2)+'\n')
(root/'reports/ICEBREAKER-TIMING.json').write_text(json.dumps(timing,indent=2)+'\n')
record={'board':manifest['board'],'provenance':'RTL simulation','hardware_status':'Awaiting board and monitor connection',
 'display':{'width':640,'height':480,'total_width':800,'total_height':525,'pixel_clock_hz':25125000,'refresh_hz':25125000/(800*525),'color_bits':12},
 'results':[decode((p/f'build/{c}.packet').read_bytes(),c) for c in 'CMR'],'build':manifest}
(root/'data/icebreaker-simulation.json').write_text(json.dumps(record,indent=2)+'\n')
