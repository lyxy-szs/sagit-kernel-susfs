#!/usr/bin/env python3
"""Host integration tests. Fake sysfs does not emulate kernel callbacks."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1] / 'module'
CPU = '/sys/devices/system/cpu/cpufreq'
GPU = '/sys/class/kgsl/kgsl-3d0/devfreq'


class Profiles(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        self.fs = self.base / 'fs'
        self.mod = self.base / 'module'
        shutil.copytree(SOURCE, self.mod)
        (self.fs / 'dev').mkdir(parents=True)
        self.put('/proc/sys/kernel/random/boot_id', 'boot-one')
        self.put('/proc/sys/kernel/sched_upmigrate', '80')
        self.put('/proc/sys/kernel/sched_downmigrate', '60')
        self.put('/sys/module/cpu_boost/parameters/input_boost_ms', '1500')
        self.put('/sys/module/cpu_boost/parameters/input_boost_freq', '0:1900800 4:2457600')
        self.put('/sys/module/cpu_boost/parameters/sched_boost_on_input', '1')
        self.put('/sys/module/msm_performance/parameters/cpu_min_freq',
                 '0:1900800 1:0 2:0 3:0 4:2457600 5:0 6:0 7:0')
        self.put(GPU + '/available_frequencies', '710000000 560000000 414000000 342000000 257000000 180000000')
        self.put(GPU + '/min_freq', '180000000')
        self.put(GPU + '/max_freq', '710000000')
        self.put('/sys/class/thermal/thermal_message/sconfig', 'thermal-original')
        self.put('/sys/module/msm_thermal/parameters/enabled', 'Y')
        for n, cpus, maximum, freqs in (
            (0, '0 1 2 3', 1900800, '300000 748800 1036800 1248000 1324800 1747200 1900800'),
            (4, '4 5 6 7', 2457600, '300000 806400 1190400 1497600 1574400 2208000 2457600'),
        ):
            pol = f'{CPU}/policy{n}'
            for key, value in {
                'related_cpus': cpus, 'scaling_governor': 'performance',
                'scaling_available_governors': 'performance powersave interactive ondemand',
                'cpuinfo_min_freq': 300000, 'cpuinfo_max_freq': maximum,
                'scaling_min_freq': 300000, 'scaling_max_freq': maximum,
                'scaling_available_frequencies': freqs, 'scaling_cur_freq': maximum,
            }.items():
                self.put(f'{pol}/{key}', value)
            for key in ('boost', 'hispeed_freq', 'target_loads', 'go_hispeed_load',
                        'timer_rate', 'min_sample_time', 'above_hispeed_delay',
                        'boostpulse_duration', 'io_is_busy', 'use_migration_notif',
                        'use_sched_load', 'enable_prediction', 'max_freq_hysteresis',
                        'fast_ramp_down', 'timer_slack'):
                self.put(f'{pol}/interactive/{key}', '1')
        self.bin = self.base / 'bin'
        self.bin.mkdir()
        for command, script in {
            'getprop': 'case "$1" in ro.product.device) echo "${TEST_DEVICE:-sagit}";; sys.boot_completed) echo "${TEST_BOOT:-1}";; esac',
            'uname': 'echo 4.4.302-perf', 'id': 'echo 0',
        }.items():
            path = self.bin / command
            path.write_text('#!/bin/sh\n' + script + '\n')
            path.chmod(0o755)
        self.env = dict(os.environ, PATH=f'{self.bin}:' + os.environ['PATH'], PBF_FS_ROOT=str(self.fs))
        self.original = self.contents()

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, path, value):
        p = self.fs / path.lstrip('/')
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(str(value) + '\n')

    def get(self, path):
        return (self.fs / path.lstrip('/')).read_text().strip()

    def contents(self):
        return {str(p.relative_to(self.fs)): p.read_text()
                for p in self.fs.rglob('*') if p.is_file()}

    def run_mode(self, mode, ok=True):
        p = subprocess.run(['sh', str(self.mod / 'powercfg.sh'), mode],
                           env=self.env, text=True, capture_output=True, timeout=10)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return p

    def test_p_b_f_and_roundtrip(self):
        for mode, caps, load in [('p', (1248000, 1497600), 95),
                                 ('b', (1747200, 2208000), 85),
                                 ('f', (1900800, 2457600), 75),
                                 ('p', (1248000, 1497600), 95)]:
            self.run_mode(mode)
            for n, cap in zip((0, 4), caps):
                self.assertEqual(self.get(f'{CPU}/policy{n}/scaling_max_freq'), str(cap))
                self.assertEqual(self.get(f'{CPU}/policy{n}/scaling_min_freq'), '300000')
                self.assertEqual(self.get(f'{CPU}/policy{n}/scaling_governor'), 'interactive')
                self.assertEqual(self.get(f'{CPU}/policy{n}/interactive/target_loads'), str(load))
                self.assertEqual(self.get(f'{CPU}/policy{n}/interactive/boost'), '0')
            self.assertEqual(self.get('/sys/module/msm_thermal/parameters/enabled'), 'Y')
        self.run_mode('restore')
        self.assertEqual(self.contents(), self.original)
        self.assertTrue((self.mod / 'disable').exists())
        self.run_mode('b', ok=False)

    def test_aliases_and_boot_persistence(self):
        for mode, expected in [('powersave', 'p'), ('balance', 'b'), ('fast', 'f')]:
            self.run_mode(mode)
            self.assertEqual((self.mod / 'mode').read_text().strip(), expected)
        self.run_mode('boot')
        self.assertEqual((self.mod / 'state/applied').read_text().strip(), 'f')

    def test_invalid_mode_no_writes(self):
        self.run_mode('performance', ok=False)
        self.assertEqual(self.contents(), self.original)
        self.assertFalse((self.mod / 'state').exists())

    def test_wrong_device_or_booting_no_writes(self):
        for key, value in [('TEST_DEVICE', 'chiron'), ('TEST_BOOT', '0')]:
            self.env[key] = value
            self.run_mode('b', ok=False)
            del self.env[key]
        self.assertEqual(self.contents(), self.original)

    def test_preflight_missing_governor_no_writes(self):
        self.put(f'{CPU}/policy4/scaling_available_governors', 'performance ondemand')
        before = self.contents()
        self.run_mode('p', ok=False)
        self.assertEqual(self.contents(), before)

    def test_failed_apply_rolls_back_both_clusters(self):
        (self.fs / f'{CPU}/policy4/interactive/target_loads'.lstrip('/')).unlink()
        before = self.contents()
        self.run_mode('b', ok=False)
        self.assertEqual(self.contents(), before)
        self.assertTrue((self.mod / 'disable').exists())

    def test_no_gpu_interface_supported(self):
        shutil.rmtree(self.fs / GPU.lstrip('/'))
        p = self.run_mode('b')
        self.assertIn('跳过 GPU', p.stderr)

    def test_opp_rounds_down_for_other_dtb(self):
        self.put(f'{CPU}/policy0/scaling_available_frequencies', '300000 960000 1324800 1670400')
        self.put(f'{CPU}/policy0/cpuinfo_max_freq', '1670400')
        self.put(f'{CPU}/policy4/scaling_available_frequencies', '300000 1056000 1420800 2112000')
        self.put(f'{CPU}/policy4/cpuinfo_max_freq', '2112000')
        self.run_mode('b')
        self.assertEqual(self.get(f'{CPU}/policy0/scaling_max_freq'), '1670400')
        self.assertEqual(self.get(f'{CPU}/policy4/scaling_max_freq'), '2112000')

    def test_shared_interactive(self):
        for n in (0, 4):
            shutil.rmtree(self.fs / f'{CPU}/policy{n}/interactive'.lstrip('/'))
        for path, value in self.original.items():
            prefix = f'{CPU}/policy0/interactive/'.lstrip('/')
            if path.startswith(prefix):
                self.put(f'{CPU}/interactive/' + path[len(prefix):], value.strip())
        self.run_mode('f')
        self.assertLessEqual(int(self.get(f'{CPU}/interactive/hispeed_freq')), 1324800)

    def test_stale_snapshot_not_replayed(self):
        self.run_mode('p')
        self.put('/proc/sys/kernel/random/boot_id', 'boot-two')
        before = self.contents()
        self.run_mode('restore', ok=False)
        self.assertEqual(self.contents(), before)
        self.put(f'{CPU}/policy0/scaling_governor', 'ondemand')
        self.run_mode('b')
        self.assertEqual((self.mod / 'state/boot_id').read_text().strip(), 'boot-two')
        self.run_mode('restore')
        self.assertEqual(self.get(f'{CPU}/policy0/scaling_governor'), 'ondemand')

    def test_concurrent_operation_refused(self):
        (self.fs / 'dev/.sagit-v19-pbf-lock').mkdir()
        self.run_mode('f', ok=False)
        self.assertEqual(self.contents(), self.original)

    def test_status_reports_governor_conflict(self):
        self.run_mode('b')
        self.put(f'{CPU}/policy0/scaling_governor', 'performance')
        self.assertIn('覆盖', self.run_mode('status').stderr)

    def test_caf_getter_trailing_space_is_normalized_on_restore(self):
        path = '/sys/module/cpu_boost/parameters/input_boost_freq'
        self.put(path, '0:1900800 4:2457600 ')
        self.run_mode('b')
        self.run_mode('restore')
        self.assertEqual((self.fs / path.lstrip('/')).read_text(), '0:1900800 4:2457600\n')


if __name__ == '__main__':
    unittest.main(verbosity=2)
