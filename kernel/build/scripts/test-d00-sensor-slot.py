#!/usr/bin/env python3
"""Check the second slot query in a patched, isolated D00 sensor; stop before installation."""
import hashlib
import os
from pathlib import Path as P
import runpy
import signal
import subprocess as sp
import sys
import tempfile
from types import SimpleNamespace

HERE = P(__file__).resolve()
GUEST = HERE == P('/in/sensor-slot-test')
A = SimpleNamespace(**runpy.run_path('/in/admission-test' if GUEST else str(HERE.with_name('test-d00-stage-admission.py'))))
D, F, I, T, check = A.D, A.F, A.I, A.T, A.check
SENSOR = D.S / 'd00-sensor.sh'
CANDIDATE = None  # filled from the merged script below


def guest(second, ns):
    initial = {1, os.getpid()}
    check(D.inside() and os.getpid() != 1 and T.processes() == initial and len(ns) == 4 and
          all(a != b for a, b in zip(I.namespaces(), ns, strict=True)), 'not private namespaces')
    source = P('/in') / SENSOR
    check(not any(P('/usr/bin', name).exists() for name in ('scp', 'fastboot', 'dev-lease')) and
          all(os.statvfs(p).f_flag & os.ST_RDONLY for p in [*T.CLIENT, source, '/in/admission', HERE]) and
          second in ('37', '0'), 'candidate or sandbox')
    signal.alarm(20)
    os.umask(0o077)
    args, grant = A.fixture()
    A.audit(args, grant)
    D.put(P('/mock/qbootctl'), f'''#!/bin/sh
set -eu
test "$#" = 1 && test "$1" = -a || exit 99
if test -e /work/sensor-exec; then rc={second}; else rc=0; fi
echo "$rc" >> /work/slot-log
echo 'Active slot: _b'
exit "$rc"
''', True)
    # Permit only the admission decision. Deny the sensor's very first mkdir,
    # even in the positive control. Do not let the test install a drop-in.
    D.put(I.TOOLS / 'mkdir', f'''#!/bin/sh
set -eu
test /proc/self/fd/8 -ef seal
case "$*" in
    '-m 700 {A.ROUND}/claimed') exec /usr/bin/mkdir "$@" ;;
    '-m 700 {I.MARKER.parent}') echo denied >> /work/denied; exit 97 ;;
    *) exit 98 ;;
esac
''', True)
    A.peer('stage', args, 65 if second == '37' else 97)
    check(P('/work/slot-log').read_text().splitlines() == ['0', second] and
          A.SENSOR.read_bytes() == b'sensor stage\n', 'query order')
    A.audit(args, grant, 'claimed')
    check(not any(os.path.lexists(p) for p in (I.MARKER.parent, I.HELPER)) and T.processes() == initial,
          'installation or process leak')
    denied = P('/work/denied')
    if second == '37':
        check(not os.path.lexists(I.LOG) and not os.path.lexists(denied), 'sensor continued after slot failure')
        print('admission=0 sensor-slot=37 stage=65 service-ps=0 install-dir-attempts=0')
    else:
        unit = D.UNIT.name
        calls = [f'systemctl show -p User --value {unit}', f'systemctl is-enabled {unit}',
                 f'systemctl show -p DropInPaths --value {unit}', f'systemctl show -p ExecCondition --value {unit}',
                 f'systemctl is-active {unit}', 'ps -eo comm']
        check(I.LOG.read_text().splitlines() == calls and denied.read_bytes() == b'denied\n', 'control')
        print('admission=0 sensor-slot=0 stage=97 service-ps=6 install-dir-attempts=1 intercepted=1')
    print('claimed=1 upload=4 installed=0 extra=0 restored=0')


def host():
    check(os.geteuid() != 0 and len(sys.argv) == 1, 'unprivileged only; no arguments')
    root = HERE.parents[3]
    os.chdir(root)
    folder = D.S.parent / 'patches/d00-stage-admission'
    patch, admission = folder / 'sensor-slot.patch', folder / 'admission.sh'
    cmd = D.sandbox(root, originals=T.CLIENT, binaries=['flock'])
    cmd.extend(['--ro-bind', str(T.HERE), '/in/transport', '--ro-bind', str(I.HERE), '/in/inflight'])
    paths = sorted(P(cmd[i+1]).relative_to(root) for i, arg in enumerate(cmd)
                   if arg == '--ro-bind' and P(cmd[i+1]).is_relative_to(root))
    manifest = ''.join(f'{D.h(p)}  {p}\n' for p in paths)
    check(len(set(paths)) == len(paths) == 18 and hashlib.sha256(manifest.encode()).hexdigest() == F.PIN,
          'original inputs changed')
    check(patch.resolve() == root / patch and admission.resolve() == root / admission and
          D.h(patch) == '73e5cccfa7e5633009edd6ad162abbde09764650679d2b2d49c5515dd9eb763c' and
          D.h(admission) == '8fae84fd1ae3e39526cac4e9f4f8592a56a86c166147c208c21a29b31b2419f4', 'fixture drift')
    raw = SENSOR.read_bytes()
    check(b'slot=$(qbootctl -a && printf .) || exit 65' in raw and
          b"# Never let head or test hide a failed slot query from the actual writer." in raw, 'patch not merged')
    print('sha256 merged', D.h(SENSOR), 'patch', D.h(patch), 'test', D.h(HERE), flush=True)
    cmd.extend(['--ro-bind', str(F.HERE), '/in/fence-test', '--ro-bind', str(A.HERE), '/in/admission-test',
                '--ro-bind', str(root / admission), '/in/admission', '--ro-bind', str(HERE), '/in/sensor-slot-test',
                'python3', '-IB', '/in/sensor-slot-test'])
    for second in ('37', '0'):
        sp.run([*cmd, second, *I.namespaces()], stdin=sp.DEVNULL, timeout=30, check=True)


if __name__ == '__main__':
    if GUEST:
        guest(sys.argv[1], sys.argv[2:])
    else:
        host()
