"""Window-aligned board energy estimates; standard library only."""
import csv
import json
import math
from pathlib import Path


def integrate(rows, start, end, key, status, max_gap_ns):
    if end <= start:
        raise ValueError('measurement window must be positive')
    points = []
    previous = None
    for row in rows:
        t = int(row['monotonic_ns'])
        if previous is not None and t <= previous:
            raise ValueError('timestamps must strictly increase')
        previous = t
        value = None
        if row[status] == '0' and row[key] != '':
            value = float(row[key])
            if not math.isfinite(value) or value < 0:
                raise ValueError('invalid telemetry value')
        points.append((t, value))
    total = 0.0
    covered = 0
    for (ta, va), (tb, vb) in zip(points, points[1:]):
        lo, hi = max(ta, start), min(tb, end)
        if hi <= lo:
            continue
        if va is None or vb is None or tb-ta > max_gap_ns:
            raise ValueError('missing telemetry or excessive sampling gap')
        a = va + (vb-va)*(lo-ta)/(tb-ta)
        b = va + (vb-va)*(hi-ta)/(tb-ta)
        total += (a+b)/2 * (hi-lo)/1e9
        covered += hi-lo
    if covered != end-start:
        raise ValueError('telemetry does not bracket the complete benchmark')
    return total


def analyze(rows, benchmark, interval_ms=100):
    start, end = int(benchmark['start_ns']), int(benchmark['end_ns'])
    seconds = (end-start)/1e9
    work = float(benchmark['work_units'])
    if not benchmark.get('validated') or seconds <= 0 or not math.isfinite(work) or work <= 0:
        raise ValueError('invalid or unvalidated benchmark')
    energy = integrate(rows, start, end, 'power_mw', 'power_status', interval_ms*5_000_000)/1000
    if energy <= 0:
        raise ValueError('nonpositive energy')
    warnings = ['Board-level sampled power estimate includes idle/host-launch gaps; not kernel-only energy.',
                'NVML power may be averaged over one second; short runs can be biased.']
    return {'duration_s': seconds, 'energy_j': energy, 'average_power_w': energy/seconds,
            'throughput_per_s': work/seconds, 'performance_per_watt': work/energy,
            'efficiency_unit': benchmark['unit']+'/J', 'energy_method': 'trapezoidal_sampled_power',
            'warnings': warnings}


def main():
    import argparse
    p = argparse.ArgumentParser()
    p.add_argument('telemetry', type=Path)
    p.add_argument('benchmark', type=Path)
    p.add_argument('--interval-ms', type=int, default=100)
    a = p.parse_args()
    with a.telemetry.open() as f:
        result = analyze(list(csv.DictReader(f)), json.loads(a.benchmark.read_text()), a.interval_ms)
    print(json.dumps(result, indent=2, allow_nan=False))

if __name__ == '__main__':
    main()
