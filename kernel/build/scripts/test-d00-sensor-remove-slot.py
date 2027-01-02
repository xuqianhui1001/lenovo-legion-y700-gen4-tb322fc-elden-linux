#!/usr/bin/env python3
"""Merged d00-sensor remove path rejects a failed qbootctl query before deleting."""
import os
from pathlib import Path as P
import runpy
import subprocess as sp
import sys
from types import SimpleNamespace

HERE = P(__file__).resolve()
GUEST = HERE == P('/in/remove-slot')
D = SimpleNamespace(**runpy.run_path('/in/d00' if GUEST else str(HERE.with_name('test-daily-d00.py'))))
check = D.check
CLIENT = [P('device/scripts') / n for n in ('device-ctl', 'lib-device-lock.sh', 'lib-ssh.sh')]
SOURCE = P('kernel/build/scripts/d00-sensor.sh')


def guest():
    check(D.inside(), 'sandbox missing')
    source = P('/in/sensor-source').read_text()
    guard = P('/tmp/d00-guard.test000001')
    guard.mkdir(mode=0o700)
    (guard / 'sensor').write_text(source)
    (guard / 'sensor').chmod(0o600)
    P('/mock').mkdir(exist_ok=True)
    (P('/mock') / 'qbootctl').write_text(
        '#!/bin/sh\nset -eu\ntest "$#" = 1 && test "$1" = -a || exit 99\n'
        'printf "call\\n" >> /work/slot-log\necho "Active slot: _b"\nexit 37\n')
    (P('/mock') / 'qbootctl').chmod(0o700)
    (P('/mock') / 'uname').write_text('#!/bin/sh\necho ' + os.uname().release + '\n')
    (P('/mock') / 'uname').chmod(0o700)
    (P('/mock') / 'head').write_text('#!/bin/sh\nread -r line < "$2"; printf "%s\\n" "$line"\n')
    (P('/mock') / 'head').chmod(0o700)
    boot = P('/proc/sys/kernel/random/boot_id').read_text().strip()
    d = P('/etc/systemd/system/elden-sensorspd.service.d')
    d.mkdir(parents=True)
    install = D.PKG / 'extra'
    (d / '.window').write_text('round\n')
    (P('/') / D.READY).parent.mkdir(parents=True, exist_ok=True)
    (P('/') / D.READY).write_text('ready\n')
    (d / '20-node-ready.conf').write_text('condition\n')
    before = {p.name: p.read_bytes() for p in (d / '.window', d / '20-node-ready.conf', P('/') / D.READY)}
    env = dict(os.environ, PATH='/mock:/usr/bin', LC_ALL='C')
    args = ['remove', boot, os.uname().release, 'a' * 64, 'b' * 64, 'c' * 64, '/dev/test', 'd' * 64]
    result = sp.run(['/usr/bin/sh', str(guard / 'sensor'), *args], cwd=guard, env=env,
                    stdin=sp.DEVNULL, capture_output=True)
    check((result.returncode, result.stdout, result.stderr) == (65, b'', b''), (result.returncode, result.stdout))
    check((P('/work/slot-log').read_bytes() == b'call\n'), 'slot query not exactly once')
    after = {p.name: p.read_bytes() for p in (d / '.window', d / '20-node-conf', P('/') / D.READY)} if False else {
        p.name: p.read_bytes() for p in (d / '.window', d / '20-node-ready.conf', P('/') / D.READY)}
    check(after == before, 'remove mutated files after slot failure')
    print('remove-slot=37 rc=65 query=1 preserved=3')


def host():
    check(os.geteuid() != 0 and len(sys.argv) == 1, 'unprivileged only; no arguments')
    root = HERE.parents[3]
    os.chdir(root)
    cmd = D.sandbox(root, originals=CLIENT, binaries=['flock'])
    cmd.extend(['--ro-bind', str(HERE), '/in/remove-slot',
                '--ro-bind', str(root / SOURCE), '/in/sensor-source',
                'python3', '-IB', '/in/remove-slot', 'guest'])
    sp.run(cmd, stdin=sp.DEVNULL, timeout=30, check=True)


if __name__ == '__main__':
    if GUEST:
        guest()
    else:
        host()
