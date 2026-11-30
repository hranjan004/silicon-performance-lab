import unittest
from analytics import analyze


def rows(values=(100000,100000,100000)):
    return [dict(monotonic_ns=str(i*1000000000), power_mw=str(v), power_status='0') for i,v in enumerate(values)]


def bench(start=0,end=2000000000):
    return dict(start_ns=start,end_ns=end,work_units=1000,unit='flop',validated=True)


class AnalyticsTests(unittest.TestCase):
    def test_constant_power_units(self):
        a=analyze(rows(),bench(),1000)
        self.assertEqual(a['energy_j'],200)
        self.assertEqual(a['average_power_w'],100)
        self.assertEqual(a['performance_per_watt'],5)
    def test_clips_and_interpolates(self):
        a=analyze(rows((0,100000,200000)),bench(500000000,1500000000),1000)
        self.assertEqual(a['energy_j'],100)
    def test_missing_is_not_zero(self):
        r=rows(); r[1]['power_status']='3'; r[1]['power_mw']=''
        with self.assertRaises(ValueError): analyze(r,bench(),1000)
    def test_unbracketed(self):
        with self.assertRaises(ValueError): analyze(rows(),bench(end=3000000000),1000)
    def test_gap(self):
        with self.assertRaises(ValueError): analyze(rows(),bench(),100)
    def test_duplicate_time(self):
        r=rows(); r[1]['monotonic_ns']='0'
        with self.assertRaises(ValueError): analyze(r,bench(),1000)
    def test_invalid_values(self):
        for v in ('nan','inf',-1):
            with self.subTest(v=v), self.assertRaises(ValueError): analyze(rows((v,v,v)),bench(),1000)
    def test_invalid_benchmark(self):
        for b in (bench(1,1),dict(bench(),validated=False),dict(bench(),work_units=float('inf'))):
            with self.assertRaises(ValueError): analyze(rows(),b,1000)
