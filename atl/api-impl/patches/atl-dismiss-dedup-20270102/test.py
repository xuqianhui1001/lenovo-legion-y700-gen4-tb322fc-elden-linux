#!/usr/bin/env python3
"""Offline regression: strict candidate receipt, rejections, and patch round-trip."""
from hashlib import sha256
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
ART = HERE.parents[2] / 'reports/artifacts/atl-383-dedup-offline-20270102'
OLD_B = HERE.parents[2] / 'reports/artifacts/atl-dialog-dismiss-candidate-20270102/B.txt'
RECEIPT = (ART / 'candidate-receipt.txt').read_bytes()
check = runpy.run_path(str(HERE / 'check.py'))['check']
PATCHES = ('0001-dialog-dedup-pass.patch', '0002-gtk-hide-on-close-reuse.patch')
FILES = {
    'src/api-impl/android/app/Dialog.java': (
        'a3224bd35b69ad56610e9cfffb2a38f99ae7073fb2c17250702c14fd00bda066',
        '6440545abc16750cd810f1324e6b703fb75dbc4e2a76a8c39f70a679cf97d732'),
    'src/api-impl-jni/app/android_app_Dialog.c': (
        'ad253db366647c91f876ca80b697d077eb2d15af4ef5e0e210941ca59e828750',
        '3e06b0e53a32f2e38e9be3fcd0a03f806a86a86dd2fb022355802510d7acadad'),
}


class Candidate(unittest.TestCase):
    def test_receipt(self):
        self.assertEqual(sha256(RECEIPT).hexdigest(),
                         '114b1df5c4ed503cfd8639f8275e1d21ff980c8c21d1e1bc929db3eebb6fa756')
        check(RECEIPT)
        # The old guard-only receipt still fails on the reshow visibility line.
        with self.assertRaisesRegex(ValueError, 'line 13:'):
            check(OLD_B.read_bytes())

    def test_rejections(self):
        lines = RECEIPT.splitlines(keepends=True)
        for i, line in enumerate(lines):
            for bad in (b'', line + line):
                with self.subTest(line=i + 1), self.assertRaises(ValueError):
                    check(b''.join(lines[:i] + [bad] + lines[i + 1:]))
            if b'same=true' in line:
                with self.assertRaises(ValueError):
                    check(RECEIPT.replace(line, line.replace(b'same=true', b'same=false')))

    def test_patch_roundtrip(self):
        merged = Path(os.environ.get('MERGED', '/tmp/mr383-merged'))
        if not (merged / 'src').is_dir():
            self.skipTest(f'missing merged source snapshot: {merged}')
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for rel in FILES:
                dst = root / rel
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(merged / 'src' / rel, dst)
            for name in PATCHES:
                subprocess.run(['patch', '-F0', '-p1', '--batch', '--forward', '-i',
                                str(HERE / name)], cwd=root, check=True,
                               capture_output=True)
            for rel, (orig, patched) in FILES.items():
                self.assertEqual(sha256((root / rel).read_bytes()).hexdigest(), patched)
            for name in reversed(PATCHES):
                subprocess.run(['patch', '-F0', '-p1', '--batch', '-R', '-i',
                                str(HERE / name)], cwd=root, check=True,
                               capture_output=True)
            for rel, (orig, patched) in FILES.items():
                self.assertEqual(sha256((root / rel).read_bytes()).hexdigest(), orig)


if __name__ == '__main__':
    unittest.main()
