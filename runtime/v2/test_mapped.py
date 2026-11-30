#!/usr/bin/env python3
"""Verify banked multiplier against the actual installed iCE40 primitive model."""
from pathlib import Path
import shutil,subprocess
root=Path(__file__).resolve().parents[2];out=root/'runtime/build/v2/mapped';out.mkdir(parents=True,exist_ok=True)
yosys=Path(shutil.which('yosys')).resolve();cells=yosys.parents[1]/'share/yosys/ice40/cells_sim.v'
if not cells.exists():raise SystemExit(f'Missing primitive simulation library: {cells}')
logs=[]
for lanes in (1,8):
 with (out/'synthesis.log').open('w') as log:
  subprocess.run(['yosys','-p',f'read_verilog runtime/v2/rtl/vector.v; chparam -set LANES {lanes} vector_engine; synth_ice40 -dsp -top vector_engine; write_verilog -noattr {out}/vector.v'],cwd=root,stdout=log,check=True)
 source=(root/'runtime/v2/tests/vector_tb.v').read_text().replace('vector_engine #(.LANES(LANES)) dut','vector_engine dut')
 (out/'test.v').write_text(source)
 subprocess.run(['iverilog','-g2012','-s','vector_tb',f'-Pvector_tb.LANES={lanes}','-o',str(out/'test'),str(cells),str(out/'vector.v'),str(out/'test.v')],check=True)
 logs.append(subprocess.check_output(['vvp',str(out/'test')],text=True))
(root/'runtime/v2/evidence/mapped-vector-test.txt').write_text(''.join(logs));print(''.join(logs))
