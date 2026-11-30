"""Map the queue subsystem to iCE40 primitives and re-test the mapped FIFO.

This is synthesis, not board placement/routing, timing signoff or programming.
"""
import collections
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/rtl'
OUT.mkdir(parents=True, exist_ok=True)

def run(args, log):
    p = subprocess.run(args, cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (OUT / log).write_text(p.stdout)
    if p.returncode:
        raise RuntimeError(f'{args[0]} failed; see {OUT / log}\n{p.stdout[-3000:]}')
    return p.stdout

fifo_script = ('read_verilog rtl/ram_fifo.v; chparam -set WIDTH 32 -set ADDR_BITS 4 ram_fifo; '
               'synth_ice40 -top ram_fifo -json build/rtl/fifo.json; '
               'write_verilog -noattr build/rtl/fifo_mapped.v')
run(['yosys', '-p', fifo_script], 'fifo-synthesis.log')
queue_script = ('read_verilog rtl/ram_fifo.v rtl/kernel_rom.v rtl/queued_accelerator.v '
                '../backends/icebreaker/rtl/core.v; '
                'synth_ice40 -top queued_accelerator -json build/rtl/queue.json')
run(['yosys', '-p', queue_script], 'queue-synthesis.log')
counts = {}
for name, top in [('fifo', 'ram_fifo'), ('queue', 'queued_accelerator')]:
    design = json.loads((OUT / (name + '.json')).read_text())
    cells = collections.Counter(cell['type'] for cell in design['modules'][top]['cells'].values())
    if not cells['SB_RAM40_4K']:
        raise RuntimeError(f'{name}: expected block RAM was not inferred')
    if name == 'queue' and cells['SB_RAM40_4K'] > 30:
        raise RuntimeError('queue subsystem exceeds UP5K EBR budget')
    counts[name] = dict(sorted(cells.items()))

# Discover the matching simulation primitives for the installed synthesis tool.
yosys = Path(shutil.which('yosys')).resolve()
cells_sim = yosys.parents[1] / 'share/yosys/ice40/cells_sim.v'
if not cells_sim.exists():
    raise RuntimeError(f'Cannot find installed iCE40 simulation library: {cells_sim}')
run(['iverilog', '-g2012', '-DMAPPED', '-s', 'fifo_tb', '-o', 'build/rtl/fifo-mapped-test',
     str(cells_sim), 'build/rtl/fifo_mapped.v', 'rtl/tests/fifo_tb.v'], 'mapped-compile.log')
mapped_result = run(['vvp', 'build/rtl/fifo-mapped-test'], 'mapped-test.log')
sources = list((ROOT / 'rtl').glob('*.v')) + [ROOT.parent / 'backends/icebreaker/rtl/core.v']
record = {
    'provenance': 'synthesis_and_mapped_simulation',
    'target': 'iCE40UP5K, subsystem only; not placed/routed',
    'yosys': subprocess.check_output(['yosys', '-V'], text=True).strip(),
    'cells': counts,
    'mapped_fifo_test': mapped_result.strip(),
    'source_sha256': {str(p.relative_to(ROOT.parent)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources},
    'hardware_programmed': False,
}
(ROOT / 'evidence/queue-synthesis.json').write_text(json.dumps(record, indent=2) + '\n')
print(json.dumps({'cells': counts, 'mapped_fifo_test': mapped_result.strip()}, indent=2))
