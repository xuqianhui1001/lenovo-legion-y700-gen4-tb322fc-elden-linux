#!/usr/bin/env python3
"""Offline path-only checks for the relocated D02 identity helper. No device data."""
from pathlib import Path
import runpy
import tempfile

TOOL = Path(__file__).resolve().parents[3] / 'kernel/wifi-bt/scripts/elden-bt-identity.py'
mod = runpy.run_path(str(TOOL))
resolve = mod['repository_root']


def main():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp).resolve()
        (root / 'device/backup').mkdir(parents=True)
        source = root / 'kernel/wifi-bt/scripts/elden-bt-identity.py'
        source.parent.mkdir(parents=True)
        source.write_bytes(TOOL.read_bytes())
        copied = root / 'device/out/daily-fixture/D02/identity.py'
        copied.parent.mkdir(parents=True)
        copied.write_bytes(TOOL.read_bytes())
        assert resolve(script=source, env={}) == root
        assert resolve(script=copied, env={}) == root
        assert resolve(script=root / 'outside/identity.py', env={'REPO_ROOT': str(root)}) == root
        for bad in ({'REPO_ROOT': str(root / 'missing')}, {'REPO_ROOT': str(root / 'device')}):
            try:
                resolve(script=copied, env=bad)
            except ValueError:
                pass
            else:
                raise AssertionError('invalid REPO_ROOT accepted')
        # A copied file outside any validated repository must fail, not walk to '/'.
        outside = root.parent / 'identity-outside.py'
        outside.write_bytes(TOOL.read_bytes())
        try:
            resolve(script=outside, env={})
        except ValueError:
            pass
        else:
            raise AssertionError('unvalidated root accepted')
        outside.unlink()
    print('identity-root source=1 copied=1 explicit=1 invalid=3')


if __name__ == '__main__':
    main()
