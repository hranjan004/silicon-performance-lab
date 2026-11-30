"""Sequential reproducible workload sweeps. Exit 77 means prerequisites unavailable."""
import argparse
import csv
import datetime
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import time
from analytics import analyze


def save(path, data):
    path.write_text(json.dumps(data, indent=2, allow_nan=False)+'\n')


def capture(command, timeout=30):
    return subprocess.run([str(x) for x in command], text=True, capture_output=True, timeout=timeout)


def stop(proc):
    if proc.poll() is None:
        proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()


def run(args):
    args.output.mkdir(parents=True, exist_ok=False)
    manifest = {'schema_version': 1, 'status': 'running', 'created_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
                'platform': platform.platform(), 'python': sys.version,
                'configuration': {k: str(v) if isinstance(v, Path) else v for k, v in vars(args).items()},
                'cuda_visible_devices': os.environ.get('CUDA_VISIBLE_DEVICES'),
                'telemetry_source': 'custom_library' if os.environ.get('GPUCHAR_NVML_LIBRARY') else 'system_nvml', 'runs': []}
    git = capture(['git', '-C', Path(__file__).resolve().parent, 'rev-parse', 'HEAD'])
    manifest['git_commit'] = git.stdout.strip()
    manifest['git_dirty'] = bool(capture(['git', '-C', Path(__file__).resolve().parent, 'status', '--porcelain']).stdout)
    def finish(status, reason, code):
        manifest.update(status=status, reason=reason)
        save(args.output/'manifest.json', manifest)
        print(f'{status}: {reason}')
        return code
    save(args.output/'manifest.json', manifest)
    bench, collector = args.build/'gpu_benchmark', args.build/'gpu_telemetry'
    if not bench.is_file() or not collector.is_file():
        return finish('skipped', 'Build artifacts unavailable; CUDA compiler and NVIDIA GPU required for benchmarks.', 77)
    try:
        probe = capture([bench, '--probe', args.device])
        (args.output/'probe.stderr').write_text(probe.stderr)
        if probe.returncode == 77:
            return finish('skipped', probe.stderr.strip(), 77)
        if probe.returncode:
            return finish('failed', 'CUDA probe failed', 1)
        identity = json.loads(probe.stdout)
        manifest['device'] = identity
        if shutil.which('nvidia-smi'):
            smi = capture(['nvidia-smi', '-q'])
            (args.output/'nvidia-smi.txt').write_text(smi.stdout+smi.stderr)
        for workload in args.workloads:
            for elements in args.elements:
                for block in args.blocks:
                    for repeat in range(args.repeats):
                        folder = args.output/f'{workload}-n{elements}-b{block}-r{repeat}'
                        folder.mkdir()
                        telemetry = folder/'telemetry.csv'
                        with telemetry.open('w') as out, (folder/'collector.stderr').open('w') as err:
                            proc = subprocess.Popen([str(collector), identity['pci_bus_id'], str(args.interval_ms), '10000000'], stdout=out, stderr=err)
                            try:
                                deadline = time.monotonic()+10
                                while time.monotonic()<deadline:
                                    if proc.poll() is not None:
                                        return finish('skipped' if proc.returncode == 77 else 'failed', 'Telemetry startup failed; see collector.stderr', 77 if proc.returncode == 77 else 1)
                                    if telemetry.stat().st_size and len(telemetry.read_text().splitlines()) >= 2:
                                        break
                                    time.sleep(.02)
                                else:
                                    raise RuntimeError('Telemetry readiness timed out')
                                command = [bench, workload, args.device, elements, args.seconds, block]
                                result = capture(command, timeout=args.seconds+120)
                                (folder/'benchmark.stderr').write_text(result.stderr)
                                if result.returncode:
                                    raise RuntimeError(f'Benchmark failed with exit {result.returncode}')
                                benchmark = json.loads(result.stdout)
                                if benchmark['pci_bus_id'] != identity['pci_bus_id']:
                                    raise RuntimeError('Benchmark and collector GPU mismatch')
                                save(folder/'benchmark.json', benchmark)
                                time.sleep(args.interval_ms/1000*2+.05)
                            finally:
                                stop(proc)
                        if proc.returncode:
                            raise RuntimeError(f'Telemetry failed with exit {proc.returncode}')
                        with telemetry.open() as f:
                            summary = analyze(list(csv.DictReader(f)), benchmark, args.interval_ms)
                        save(folder/'summary.json', summary)
                        manifest['runs'].append({'directory': folder.name, 'command': [str(x) for x in command], **summary})
                        save(args.output/'manifest.json', manifest)
        return finish('completed', 'All requested runs validated and analyzed.', 0)
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.TimeoutExpired) as e:
        return finish('failed', str(e), 1)
    except KeyboardInterrupt:
        return finish('interrupted', 'Cancelled by user', 130)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--build', type=Path, default=Path(__file__).parent/'build')
    p.add_argument('--output', type=Path, required=True, help='New directory; existing results are never overwritten')
    p.add_argument('--device', type=int, default=0)
    p.add_argument('--workloads', nargs='+', choices=['compute', 'memory'], default=['compute', 'memory'])
    p.add_argument('--elements', nargs='+', type=int, default=[16777216])
    p.add_argument('--blocks', nargs='+', type=int, default=[128, 256])
    p.add_argument('--seconds', type=int, default=10)
    p.add_argument('--repeats', type=int, default=3)
    p.add_argument('--interval-ms', type=int, default=100)
    a = p.parse_args()
    if not (0 <= a.device <= 1024 and 1 <= a.seconds <= 3600 and 1 <= a.repeats <= 1000 and 1 <= a.interval_ms <= 60000):
        p.error('device, seconds, repeats or interval outside supported range')
    if any(n < 1 or n > 268435456 for n in a.elements) or any(b < 32 or b > 1024 for b in a.blocks):
        p.error('elements must be 1..268435456; blocks 32..1024')
    if len(set(a.elements)) != len(a.elements) or len(set(a.blocks)) != len(a.blocks) or len(set(a.workloads)) != len(a.workloads):
        p.error('duplicate sweep values are not allowed')
    a.build = a.build.resolve()
    if a.output.exists():
        p.error('output directory already exists')
    return run(a)

if __name__ == '__main__':
    sys.exit(main())
