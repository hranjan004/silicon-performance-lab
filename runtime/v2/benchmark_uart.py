#!/usr/bin/env python3
"""Pin-level timing model, not a host or physical board measurement."""
import json,pathlib,re,subprocess,sys
root=pathlib.Path(__file__).resolve().parents[2];b=root/'runtime/build/v2';b.mkdir(parents=True,exist_ok=True)
results=json.loads((root/'runtime/v2/evidence/uart-benchmark.json').read_text()) if len(sys.argv)>1 else []
variants=[(16,30)] if len(sys.argv)>1 else [(1,24),(16,24),(16,30)]
for depth,mhz in variants:
 subprocess.run(['iverilog','-g2012','-s','framed_uart_tb',f'-Pframed_uart_tb.DEPTH={depth}',f'-Pframed_uart_tb.CLOCK_MHZ={mhz}','-o',str(b/'uart'),*map(str,(root/'runtime/v2/rtl').glob('*.v')),str(root/'runtime/rtl/ram_fifo.v'),str(root/'backends/icebreaker/rtl/uart.v'),str(root/'runtime/v2/tests/uart_tb.v')],check=True)
 output=subprocess.check_output(['vvp',str(b/'uart')],text=True)
 values=dict((k,int(v)) for k,v in re.findall(r'(\w+)=(\d+)',output))
 values.update(provenance='Pin-level UART RTL simulation; no USB/OS latency or physical board',resident_jobs_per_s=values['jobs']*values['clock_hz']/values['resident_cycles'],upload_ms=values['upload_cycles']*1000/values['clock_hz'])
 results.append(values);print(output,flush=True)
 (root/'runtime/v2/evidence/uart-benchmark.json').write_text(json.dumps(results,indent=2)+'\n')
