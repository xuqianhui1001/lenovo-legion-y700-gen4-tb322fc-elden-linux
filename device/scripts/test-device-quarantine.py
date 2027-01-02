#!/usr/bin/env python3
"""Offline regression for the persistent device quarantine gate.

No adb/fastboot/ssh/device access: every such client is replaced by a stub that
only records the call. All state lives in private temporary directories.
"""
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = ROOT / 'device/scripts'
QUAR = SCRIPTS / 'device-quarantine.sh'
LOCK = SCRIPTS / 'device-lock.sh'
CTL = SCRIPTS / 'device-ctl'
LIB = SCRIPTS / 'lib-device-lock.sh'
TAB = 'root@192.0.2.7'
TAB2 = 'root@192.0.2.8'
KEY = 'root_192_0_2_7'
KEY2 = 'root_192_0_2_8'

STUB = '#!/bin/sh\necho "$0 $*" >>"$CALL_LOG"\nexit 1\n'


class Quarantine(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix='device-quarantine-'))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.state = self.tmp / 'state'
        self.home = self.tmp / 'home'
        self.home.mkdir()
        self.stub = self.tmp / 'stub'
        self.stub.mkdir()
        self.calls = self.tmp / 'calls.log'
        self.logs = self.tmp / 'device-ctl-out'
        for name in ('ssh', 'scp', 'adb', 'fastboot'):
            p = self.stub / name
            p.write_text(STUB)
            p.chmod(0o700)
        self.lock = self.tmp / 'bridge.lock'
        self.base_env = {
            'PATH': f'{self.stub}:/usr/bin:/bin',
            'LC_ALL': 'C',
            'HOME': str(self.home),
            'TAB': TAB,
            'DEVICE_QUARANTINE_DIR': str(self.state),
            'DEVICE_LOCK': str(self.lock),
            'DEVICE_CTL_OUT': str(self.logs),
            'CALL_LOG': str(self.calls),
        }

    def env(self, **kw):
        e = dict(self.base_env)
        e.update({k: str(v) for k, v in kw.items()})
        return e

    def cmd(self, argv, env=None, **kw):
        return sp.run([str(a) for a in argv], env=env or self.env(),
                      stdin=sp.DEVNULL, capture_output=True, text=True, timeout=20, **kw)

    def record(self, tab=TAB, key=KEY):
        return self.state / f'{key}.quarantine'

    def no_calls(self):
        self.assertFalse(self.calls.exists() and self.calls.read_text(), 'unexpected client call')

    def test_status_set_persistence_and_clear(self):
        r = self.cmd([QUAR, 'status'])
        self.assertEqual((r.returncode, r.stdout), (0, 'quarantine=none\n'))

        r = self.cmd([QUAR, 'set'])
        self.assertEqual(r.returncode, 2)
        r = self.cmd([QUAR, 'set', '--reason', 'incident alpha'])
        self.assertEqual((r.returncode, r.stdout), (0, 'quarantine=set\n'))
        rec = self.record()
        self.assertTrue(rec.is_file())
        self.assertEqual(rec.stat().st_mode & 0o777, 0o600)
        first = rec.read_bytes()

        # New process still sees it; a second set does not overwrite evidence.
        r = self.cmd([QUAR, 'status'])
        self.assertEqual(r.returncode, 0)
        self.assertTrue(r.stdout.startswith('quarantine=set\n'))
        self.assertIn(f'path={rec}', r.stdout)
        self.assertIn('target=' + TAB, r.stdout)
        self.assertIn('reason=incident alpha', r.stdout)
        r = self.cmd([QUAR, 'set', '--reason', 'second'])
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stderr.strip(), 'quarantine=exists')
        self.assertEqual(rec.read_bytes(), first)

        # Removing the /tmp lock or its holder does not clear the record.
        self.lock.unlink(missing_ok=True)
        r = self.cmd([QUAR, 'status'])
        self.assertTrue(r.stdout.startswith('quarantine=set\n'))
        events = (self.state / 'events.log').read_text().splitlines()
        self.assertEqual(len(events), 1)
        self.assertIn('\tset\t' + TAB + '\t', events[0])

        r = self.cmd([QUAR, 'clear'])
        self.assertEqual(r.returncode, 2)
        r = self.cmd([QUAR, 'clear', '--reason', 'operator verified recovery'])
        self.assertEqual((r.returncode, r.stdout), (0, 'quarantine=none\n'))
        self.assertFalse(rec.exists())
        events = (self.state / 'events.log').read_text().splitlines()
        self.assertEqual(len(events), 2)
        self.assertIn('\tclear\t' + TAB + '\t', events[1])
        self.assertIn('operator verified recovery', events[1])
        r = self.cmd([QUAR, 'clear', '--reason', 'again'])
        self.assertEqual((r.returncode, r.stderr.strip()), (1, 'quarantine=absent'))

    def test_lock_entry_refuses_even_when_nested_or_free(self):
        marker = self.tmp / 'ran'
        r = self.cmd([LOCK, 'touch', marker])
        self.assertEqual(r.returncode, 0)
        self.assertTrue(marker.exists())
        marker.unlink()

        # Even DEVICE_LOCK_HELD=1 (e.g. inherited from dev-lease) does not bypass.
        self.assertEqual(self.cmd([QUAR, 'set', '--reason', 'q']).returncode, 0)
        r = self.cmd(['bash', '-c', f'. {LIB}; DEVICE_LOCK_HELD=1 device_lock_acquire; touch "$1"', '_', marker],
                     env=self.env(DEVICE_LOCK_HELD='1'))
        self.assertEqual(r.returncode, 1)
        self.assertIn('device quarantined', r.stderr)
        self.assertFalse(marker.exists())

        r = self.cmd([LOCK, 'touch', marker])
        self.assertEqual(r.returncode, 1)
        self.assertFalse(marker.exists())
        r = self.cmd([LOCK, '--status'])
        self.assertEqual(r.returncode, 0)
        self.assertTrue(r.stdout.startswith('QUARANTINED ('))
        self.assertIn('free (', r.stdout)

        # The record survives a fresh lock file and new processes.
        self.lock.unlink(missing_ok=True)
        self.lock.touch()
        self.assertEqual(self.cmd([LOCK, 'touch', marker]).returncode, 1)
        self.assertFalse(marker.exists())
        self.no_calls()

        self.assertEqual(self.cmd([QUAR, 'clear', '--reason', 'recovered']).returncode, 0)
        r = self.cmd([LOCK, 'touch', marker])
        self.assertEqual(r.returncode, 0)
        self.assertTrue(marker.exists())

    def test_who_and_limited_who_refuse_before_any_client(self):
        self.assertEqual(self.cmd([QUAR, 'set', '--reason', 'q']).returncode, 0)
        r = self.cmd([CTL, 'who'])
        self.assertEqual((r.returncode, r.stdout), (1, 'who=quarantine\n'))
        self.assertEqual(r.stderr, '')
        self.no_calls()

        fd = os.open(self.lock, os.O_RDWR | os.O_CREAT, 0o600)
        if fd != 9:
            os.dup2(fd, 9)
            os.close(fd)
        try:
            env = self.env(DEVICE_LOCK_HELD='1')
            r = self.cmd([CTL, 'who', '--linux-only'], env=env, pass_fds=(9,))
            self.assertEqual((r.returncode, r.stdout), (1, 'who=quarantine\n'))
            self.assertEqual(r.stderr, '')
            self.no_calls()
            # Invalid lock still reports lock-error before quarantine, never accesses a client.
            r = self.cmd([CTL, 'who', '--linux-only'], env=dict(env, DEVICE_LOCK_HELD='0'), pass_fds=(9,))
            self.assertEqual((r.returncode, r.stdout), (1, 'who=lock-error\n'))
            self.no_calls()
        finally:
            os.close(9)

    def test_target_isolation_and_fail_closed(self):
        self.assertEqual(self.cmd([QUAR, 'set', '--reason', 'q']).returncode, 0)
        marker = self.tmp / 'other-ran'
        env2 = self.env(TAB=TAB2, DEVICE_LOCK=str(self.tmp / 'other.lock'))
        r = self.cmd([LOCK, 'touch', marker], env=env2)
        self.assertEqual(r.returncode, 0)
        self.assertTrue(marker.exists())
        marker.unlink()

        # A symlink/corrupt record still blocks (presence only, fail closed).
        q2 = self.state / f'{KEY2}.quarantine'
        q2.symlink_to(self.tmp / 'missing-target')
        r = self.cmd([QUAR, 'status'], env=env2)
        self.assertEqual(r.returncode, 0)
        self.assertTrue(r.stdout.startswith('quarantine=set\n'))
        self.assertIn('record=unreadable', r.stdout)
        r = self.cmd([LOCK, 'touch', marker], env=env2)
        self.assertEqual(r.returncode, 1)
        self.assertFalse(marker.exists())
        q2.unlink()

    def test_remaining_device_entrypoints_refuse_under_quarantine(self):
        self.assertEqual(self.cmd([QUAR, 'set', '--reason', 'q']).returncode, 0)
        scene = ROOT / 'device/fixtures/scenes/touch-smoke.scene'
        dummy_img = self.tmp / 'dummy.img'
        dummy_img.write_bytes(b'not-a-real-image')
        fixtures = [
            ([ 'bash', SCRIPTS / 'fixture-run.sh', scene, '--allow-input',
               '--out', self.tmp / 'fixture-out' ], 4, 'fixture-run.sh'),
            ([ 'bash', SCRIPTS / 'fixture-run.sh', scene, '--allow-input',
               '--out', self.tmp / 'fixture-held-out' ], 4, 'fixture-run.sh (DEVICE_LOCK_HELD=1)',
             {'DEVICE_LOCK_HELD': '1'}),
            ([ 'bash', SCRIPTS / 'fixture-screen-teardown.sh', '--out', self.tmp / 'teardown-out' ],
             1, 'fixture-screen-teardown.sh'),
            ([ 'bash', SCRIPTS / 'fb-boot.sh', '--check' ], 1, 'fb-boot.sh', {'SER': 'FAKESN'}),
            ([ 'sh', SCRIPTS / 'firmware-audit.sh', '--check' ], 1, 'firmware-audit.sh'),
            ([ 'sh', SCRIPTS / 'firmware-swap-a-class.sh', '--check' ], 1, 'firmware-swap-a-class.sh'),
            ([ 'bash', SCRIPTS / 'devlogs.sh', 'pstore' ], 1, 'devlogs.sh'),
            ([ 'bash', SCRIPTS / 'gui-freeze-watch.sh', '1' ], 1, 'gui-freeze-watch.sh'),
            ([ 'sh', SCRIPTS / 'linux-state-audit.sh', '--device' ], 1, 'linux-state-audit.sh'),
            ([ 'sh', SCRIPTS / 'preinstall-soname-check.sh', '--list' ], 2,
             'preinstall-soname-check.sh', {'HAVE_CACHE': str(self.tmp / 'have')}),
            ([ 'bash', SCRIPTS / 'zero-to-desktop-check.sh' ], 1, 'zero-to-desktop-check.sh'),
            ([ 'bash', SCRIPTS / 'device-regression.sh' ], 1, 'device-regression.sh'),
            ([ 'bash', SCRIPTS / 'bl-preunlock-evidence.sh' ], 1, 'bl-preunlock-evidence.sh'),
            ([ 'bash', SCRIPTS / 'bl-unlock.sh', dummy_img ], 1, 'bl-unlock.sh'),
            ([ 'bash', SCRIPTS / 'arm-console-run.sh', dummy_img, 'quarantine-test', '0' ], 1,
             'arm-console-run.sh', {'FB_BIN': str(self.stub / 'fastboot')}),
            ([ sys.executable, SCRIPTS / 'check-device-deployed.py', '--host', '192.0.2.7',
               '--no-write' ], 1, 'check-device-deployed.py'),
            ([ 'bash', SCRIPTS / 'gui-stress.sh', '1' ], 1, 'gui-stress.sh'),
        ]
        gui_logs = ROOT / 'device/logs'
        gui_before = {p.name for p in gui_logs.glob('gui-stress-*')} if gui_logs.is_dir() else set()
        for item in fixtures:
            argv, want, label = item[:3]
            extra = dict(item[3]) if len(item) > 3 else {}
            with self.subTest(entry=label):
                if self.calls.exists():
                    self.calls.unlink()
                r = self.cmd(argv, env=self.env(**extra))
                self.assertEqual(r.returncode, want, (label, r.stdout, r.stderr))
                self.assertIn('device quarantined', r.stderr, label)
                self.no_calls()
        self.assertIn('stop_reason=BLOCKED:device_quarantined',
                      (self.tmp / 'fixture-out' / 'summary.txt').read_text())
        self.assertIn('status=BLOCKED',
                      (self.tmp / 'fixture-held-out' / 'summary.txt').read_text())
        gui_after = {p.name for p in gui_logs.glob('gui-stress-*')} if gui_logs.is_dir() else set()
        self.assertEqual(gui_after, gui_before, 'gui-stress created logs before quarantine gate')

    def test_check_device_deployed_takes_device_lock(self):
        argv = [sys.executable, SCRIPTS / 'check-device-deployed.py',
                '--host', '192.0.2.7', '--no-write']
        # 先独占共享设备锁：入口必须等待/失败，且在拿锁前不启动任何 ssh。
        fd = os.open(self.lock, os.O_RDWR | os.O_CREAT, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        try:
            r = self.cmd(argv, env=self.env(LOCK_WAIT='0'))
            self.assertEqual(r.returncode, 1, (r.stdout, r.stderr))
            self.assertIn('device busy', r.stderr)
            self.no_calls()
        finally:
            fcntl.flock(fd, fcntl.LOCK_UN)
            os.close(fd)
        # 释放后走正常路径：桩 ssh 失败 ⇒ SKIP rc=0，且只对指定目标发起一次调用。
        r = self.cmd(argv, env=self.env(LOCK_WAIT='0'))
        self.assertEqual(r.returncode, 0, (r.stdout, r.stderr))
        self.assertIn('SKIP', r.stdout)
        calls = [ln for ln in self.calls.read_text().splitlines()
                 if ln.startswith(str(self.stub))]
        self.assertEqual(len(calls), 1, calls)
        self.assertIn('ssh -o BatchMode=yes', calls[0])
        self.assertIn('root@192.0.2.7', calls[0])

    def test_offline_modes_still_run_under_quarantine(self):
        self.assertEqual(self.cmd([QUAR, 'set', '--reason', 'q']).returncode, 0)
        scene = ROOT / 'device/fixtures/scenes/touch-smoke.scene'
        cases = [
            (['bash', SCRIPTS / 'fixture-run.sh', scene, '--dry-run'], 'fixture-run dry-run'),
            (['bash', SCRIPTS / 'fb-boot.sh', '--help'], 'fb-boot help'),
            (['sh', SCRIPTS / 'firmware-audit.sh', '--selftest'], 'firmware-audit selftest'),
            (['sh', SCRIPTS / 'firmware-swap-a-class.sh', '--selftest'], 'firmware-swap selftest'),
            (['bash', SCRIPTS / 'zero-to-desktop-check.sh', '--list'], 'zero-to-desktop list'),
            (['bash', SCRIPTS / 'zero-to-desktop-check.sh', '--dry-run'], 'zero-to-desktop dry-run'),
            (['bash', SCRIPTS / 'device-regression.sh', '--dry-run'], 'device-regression dry-run'),
        ]
        deploy_fixture = self.tmp / 'deploy-fixture.json'
        deploy_fixture.write_text(json.dumps({
            'expect_vk': 'vk1',
            'registry': [['vk1', '7.0.0-test']],
            'sections': {
                'UNAME': ['7.0.0-test'],
                'MODDIR': ['yes'],
                'MODCOUNT': ['1'],
                'VERMAGIC': ['7.0.0-test'],
                'WPCTL': ['Sinks:', '  Speaker', 'Sources:', '  Microphone'],
                'FASTRPC': ['present'],
                'QRTR': ['1'],
                'VIDEO_DEV': ['2'],
                'VIDEO_SYS': ['2'],
                'SMR': ['0'],
                'DRM': ['card0-DSI-1:connected'],
                'WIFI': ['    inet 192.0.2.7/24'],
                'UPTIME': ['100'],
                'BT': ['hci0', 'Powered: yes'],
            },
        }))
        cases.append(([sys.executable, SCRIPTS / 'check-device-deployed.py',
                       '--input', deploy_fixture, '--json', '--no-write'],
                      'check-device-deployed input'))
        for argv, label in cases:
            with self.subTest(mode=label):
                if self.calls.exists():
                    self.calls.unlink()
                r = self.cmd(argv)
                self.assertEqual(r.returncode, 0, (label, r.stdout, r.stderr))
                self.no_calls()

    def test_default_state_dir_and_validation(self):
        # Default path is under XDG_STATE_HOME / HOME, not /tmp.
        env = self.env()
        env.pop('DEVICE_QUARANTINE_DIR')
        env['XDG_STATE_HOME'] = str(self.tmp / 'xdg')
        r = self.cmd([QUAR, 'set', '--reason', 'default-path'], env=env)
        self.assertEqual(r.returncode, 0)
        f = self.tmp / 'xdg/elden-device-quarantine' / f'{KEY}.quarantine'
        self.assertTrue(f.is_file())
        r = self.cmd([QUAR, 'status'], env=env)
        self.assertIn('quarantine=set', r.stdout)
        r = self.cmd([QUAR, 'clear', '--reason', 'done'], env=env)
        self.assertEqual(r.returncode, 0)
        self.assertFalse(f.exists())

        for reason in ('line1\nline2', 'tab\there', 'cr\r'):
            r = self.cmd([QUAR, 'set', '--reason', reason])
            self.assertEqual(r.returncode, 2)
        self.assertFalse(self.record().exists())

        # A directory symlink is rejected rather than followed for writing.
        bad = self.tmp / 'bad-state'
        (self.tmp / 'real-state').mkdir()
        bad.symlink_to(self.tmp / 'real-state')
        r = self.cmd([QUAR, 'set', '--reason', 'q'], env=self.env(DEVICE_QUARANTINE_DIR=bad))
        self.assertEqual(r.returncode, 1)
        self.assertIn('隔离目录非法', r.stderr)
        self.assertFalse((self.tmp / 'real-state' / f'{KEY}.quarantine').exists())


if __name__ == '__main__':
    unittest.main()
