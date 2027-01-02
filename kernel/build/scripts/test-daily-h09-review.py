#!/usr/bin/env python3
"""Offline H09 review checks; historical pin and current authorized pack are separate."""
import hashlib
import json
import os
from pathlib import Path
import runpy
import secrets
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).resolve().with_name('prepare-daily-h09-review.py')
review = runpy.run_path(str(TOOL))
OUT = review['OUT']
ROOT = review['ROOT']
Stop = review['Stop']


def digest(src):
    return hashlib.sha256(''.join(
        f'{hashlib.sha256(src[n]).hexdigest()}  {n}\n' for n in sorted(src)).encode()).hexdigest()


def pinned_sources():
    src = {}
    for name in review['SOURCES']:
        src[name] = subprocess.check_output(
            ['git', 'cat-file', 'blob', review['REF'] + ':' + name], cwd=ROOT, timeout=10)
    if digest(src) != review['HISTORICAL_PIN']:
        raise RuntimeError('pinned historical source set differs')
    return src


def current_sources():
    src = {}
    for name in review['SOURCES']:
        path = ROOT / name
        if path.resolve() != path or not path.is_file():
            raise RuntimeError('missing/indirect source: ' + name)
        src[name] = path.read_bytes()
    if digest(src) != review['PIN']:
        raise RuntimeError('current source set differs from reviewed pin')
    return src


class ReviewTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if OUT.resolve() != OUT:
            raise RuntimeError('need local device/out')
        OUT.mkdir(exist_ok=True)
        cls.old_src = pinned_sources()
        cls.src = current_sources()

    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix='h09-review-test-', dir=OUT)
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name)

    def cli(self, name, rc=0):
        flags = '-IOB' if sys.flags.optimize else '-IB'
        run = subprocess.run([sys.executable, flags, str(TOOL), name], cwd=self.work,
                             stdin=subprocess.DEVNULL, capture_output=True, timeout=20)
        self.assertEqual(run.returncode, rc, run.stderr)
        return run

    def report(self):
        work = self.work / ('build-' + secrets.token_hex(4))
        work.mkdir()
        return review['build'](self.src, work)

    def test_identical_two_builds_and_consumers(self):
        a, b = self.report(), self.report()
        self.assertEqual(json.dumps(a, sort_keys=True), json.dumps(b, sort_keys=True))
        self.assertEqual(len(a['sources']), 36)
        self.assertEqual(len(a['historical']), 12)
        self.assertEqual(len(a['d02_required']), 23)
        self.assertEqual(a['d02_required']['probe.sh'], {'status': 'missing non-mock dispatcher'})
        self.assertEqual(sum(r['status'] == 'OFFLINE_ONLY verdict' for r in a['d02_required'].values()), 3)
        haptic = a['d02_required']['hapticd']
        self.assertEqual(haptic['build_sha256'], review['HAPTICD_BUILD_SHA256'])
        self.assertIn('reproducible AArch64 build', haptic['status'])
        self.assertEqual(a['d02_required']['identity.py']['status'],
                         'source only: repo-relative private lookup')
        self.assertEqual(set(a['entrypoints']), {'D00', 'D01', 'D02', 'recover'})
        texts = a['texts']
        self.assertEqual(len(texts), 6)
        for key, row in texts.items():
            self.assertEqual(hashlib.sha256(row['text'].encode()).hexdigest(), row['sha256'], key)
            self.assertNotIn('/in/mock.py', row['text'])
        self.assertEqual(texts['H09/window.sh']['sha256'],
                         '6e1d378f90a8a68051f01aeaea43d527c1de2330592aa230fe00a71e2ea05a82')
        self.assertEqual(texts['D02/hooks.sh']['sha256'],
                         '8f533569167987752dde37fccff45f6ecc928636ea57d492909f24f1b08b0675')
        self.assertNotEqual(texts['D02/hooks.sh'], texts['reference-only/hooks.sh'])
        self.assertIn('hook.pending', texts['D02/hooks.sh']['text'])
        self.assertIn('offline-fixture', texts['D02/hooks.sh']['text'])
        self.assertIn('not a sandbox rehearsal', texts['H09/window.sh']['text'])
        self.assertIn('D00/guard.sh', texts['D00/probe.sh']['text'])
        self.assertIn('D01/hooks.sh', texts['D01/probe.sh']['text'])

    def test_identity_path_relocated(self):
        identity = ROOT / review['SUPPORT']['identity.py']
        mod = runpy.run_path(str(identity))
        moved = OUT / 'daily-placeholder' / 'D02' / 'identity.py'
        self.assertEqual(moved.parents[4], ROOT)
        self.assertIn('def repository_root', identity.read_text())
        self.assertTrue(callable(mod['repository_root']))
        # Old pinned review copy still has its historical lookup text.
        self.assertIn(b"Path(__file__).resolve().parents[3] / 'device/backup'",
                      self.old_src[review['SUPPORT']['identity.py']])
        old, window, _ = review['reconstruct'](self.src, self.work)
        with self.assertRaisesRegex(Stop, 'reassess identity lookup'):
            review['inspect']({**self.src, review['SUPPORT']['identity.py']:
                               self.old_src[review['SUPPORT']['identity.py']]}, old, window)

    def test_historical_pin_rejects_old_pack(self):
        with self.assertRaisesRegex(Stop, 'source pin drift'):
            review['build'](self.old_src, self.work)

    def test_refuse_overwrite(self):
        target = OUT / ('h09-review-' + secrets.token_hex(8))
        target.mkdir(mode=0o700)
        self.addCleanup(target.rmdir)
        before = target.stat().st_ino, target.stat().st_mtime_ns
        self.assertIn(b'output exists', self.cli(target.name, 65).stderr)
        self.assertEqual(before, (target.stat().st_ino, target.stat().st_mtime_ns))

    def test_refuse_run_or_traversal(self):
        for name in ('daily-sample', 'h09-review-../x', 'h09-review-/x'):
            self.assertIn(b'invalid review name', self.cli(name, 65).stderr)

    def test_prepare_current_pack(self):
        name = 'h09-review-test-' + secrets.token_hex(4)
        target = OUT / name
        try:
            run = self.cli(name, 0)
            self.assertIn(b'OFFLINE ONLY: device/out/' + name.encode(), run.stdout)
            self.assertEqual([p.name for p in target.iterdir()], ['review.json'])
            self.assertEqual(target.stat().st_mode & 0o777, 0o700)
            report = json.loads((target / 'review.json').read_text())
            self.assertEqual(report['source_pin'], review['PIN'])
            self.assertEqual(json.dumps(report, sort_keys=True), json.dumps(self.report(), sort_keys=True))
        finally:
            if target.is_dir():
                for child in target.iterdir():
                    child.unlink()
                target.rmdir()

    def test_refuse_altered_patch(self):
        name = review['PATCH']
        bad = {**self.src, name: self.src[name] + b'\n'}
        with self.assertRaisesRegex(Stop, 'source pin drift'):
            review['build'](bad, self.work)

    def test_refuse_injected_hook(self):
        name = review['SUPPORT']['hooks.sh']
        bad = self.src[name].replace(b'umask 077\n', b'umask 077\npython3 -IB /in/mock.py hooks "$@"\n', 1)
        with self.assertRaisesRegex(Stop, 'source pin drift'):
            review['build']({**self.src, name: bad}, self.work)
        self.assertEqual(list(self.work.iterdir()), [])

    def test_refuse_extra_or_missing_source(self):
        for bad in ({**self.src, 'H09/mock.py.txt': b'stub'},
                    {k: v for k, v in self.src.items() if k != review['LAUNCH']}):
            with self.assertRaisesRegex(Stop, 'unexpected source set'):
                review['build'](bad, self.work)
        self.assertEqual(list(self.work.iterdir()), [])

    def test_refuse_old_window_for_new_launch(self):
        old, _, _ = review['reconstruct'](self.src, self.work)
        with self.assertRaisesRegex(Stop, 'launcher window mismatch'):
            review['inspect'](self.src, old, old['H09/window.sh'])


if __name__ == '__main__':
    os.umask(0o077)
    unittest.main(verbosity=2)
