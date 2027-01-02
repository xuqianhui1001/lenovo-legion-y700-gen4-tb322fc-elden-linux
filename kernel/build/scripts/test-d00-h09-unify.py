#!/usr/bin/env python3
"""Same frozen H09 package passes both D00 and D02 local preflights."""
import hashlib
import json
import os
from pathlib import Path as P
import runpy
import subprocess as sp
import sys
import tempfile
from types import SimpleNamespace

HERE = P(__file__).resolve()
GUEST = HERE == P('/in/unify')
D = SimpleNamespace(**runpy.run_path('/in/d00' if GUEST else str(HERE.with_name('test-daily-d00.py'))))
check = D.check
CLIENT = [P('device/scripts') / n for n in ('device-ctl', 'lib-device-lock.sh', 'lib-ssh.sh')]
PREP = P('kernel/build/scripts/prepare-daily-h09-review.py')
D02 = P('kernel/build/scripts/launch-daily-d02.py')
PAYLOAD = ('probe.sh', 'hooks.sh', 'service', 'on-device.sh', 'boot-stage.sh',
           'elden-dpu-trace.service', 'identity.py', 'provision', 'ready', 'condition',
           'runtime', 'hapticd', 'trace.sh', 'd02-aux.sh', 'd02-dpms-window.sh',
           'd02-dpms-guard.sh', 'd02-dpms-capture.sh', 'g1-22-dpms-test.sh',
           'd02-dpms.py', 'd02-render-capture.sh', 'd02-render.py',
           'd02-touch-capture.sh', 'd02-touch.py')


def window_bytes():
    review = runpy.run_path(str(PREP))
    src = {}
    for name in review['SOURCES']:
        if name == review['SUPPORT']['identity.py']:
            continue
        src[name] = (review['ROOT'] / name).read_bytes()
    with tempfile.TemporaryDirectory() as tmp:
        _, window, _ = review['reconstruct'](src, P(tmp))
        return window


def guest(d02_window):
    check(D.inside(), 'sandbox missing')
    run, target, tab = D.RUN, 'fixture', 'root@fixture'
    approval = D.fixture('normal')
    D.put(P.cwd() / D02, P('/in/launch-d02').read_text())
    a, o, w = D.A, D.O, D.W
    # One frozen H09 tree: D02 uses the top-level paths, D00 uses H09/D00.
    top_window = D.put(o / 'H09/window.sh', d02_window)
    top_inputs = D.put(a / 'H09/inputs.sha256', ''.join(
        f'{D.h(p)}  {p.as_posix()}\n' for p in (top_window, D02)))
    wd = o / 'D02'
    ed = a / 'D02'
    wd.mkdir()
    ed.mkdir()
    for name in PAYLOAD:
        D.put(wd / name, 'd02 fixture ' + name + '\n')
    d02_inputs = D.put(wd / 'inputs.sha256', ''.join(
        f'{D.h(wd / n)}  {(wd / n).as_posix()}\n' for n in PAYLOAD))
    h09_result = a / 'H09/result.md'
    h09_result.write_text(h09_result.read_text() + f'\n{D.h(top_window)}\n{D.h(top_inputs)}\n')
    ledger = a / 'accepted.tsv'
    rows = dict(line.split('\t') for line in ledger.read_text().splitlines())
    rows['H09'] = D.h(h09_result)
    ledger.write_text(''.join(f'{k}\t{v}\n' for k, v in rows.items()))
    fields = dict(line.split('\t') for line in w.joinpath('review.tsv').read_text().splitlines())
    fields['LEDGER_SHA256'] = D.h(ledger)
    D.put(w / 'review.tsv', ''.join(f'{k}\t{v}\n' for k, v in fields.items()))
    approval = D.h(w / 'review.tsv')
    env = dict(os.environ, RUN=run, TARGET=target, TAB=tab)
    d00 = sp.run(['python3', '-IB', D.LAUNCH[2], '--check', 'D00', approval], env=env, capture_output=True, text=True)
    check((d00.returncode, d00.stderr) == (0, ''), ('D00', d00.returncode, d00.stderr))
    baseline = D.put(a / 'D00/window-baseline.tsv', 'UTS\tfixture\n')
    d00_result = D.put(a / 'D00/result.md', f'# D00 1/1\n{run}\n{D.h(baseline)}\n')
    d01_result = D.put(a / 'D01/result.md', f'# D01 1/1\n{run}\n')
    h09_result.write_text(h09_result.read_text() + f'{D.h(baseline)}\n')
    rows = dict(line.split('\t') for line in ledger.read_text().splitlines())
    rows['H09'] = D.h(h09_result)
    rows['D00'] = D.h(d00_result)
    rows['D01'] = D.h(d01_result)
    ledger.write_text(''.join(f'{k}\t{v}\n' for k, v in rows.items()))
    now = int(__import__('time').time())
    review = dict(RUN=run, TASK='D02', TARGET=target, TAB=tab, IDLE='confirmed', RECOVERY='confirmed',
                  WINDOW_SHA256=D.h(top_window), PROBE_SHA256=D.h(wd / 'probe.sh'),
                  HOOKS_SHA256=D.h(wd / 'hooks.sh'), INPUTS_SHA256=D.h(d02_inputs),
                  UNTIL=now + 7200, PROBE_TIMEOUT=1830)
    D.put(wd / 'review.tsv', ''.join(f'{k}\t{v}\n' for k, v in review.items()))
    d02 = sp.run(['python3', '-IB', str(D02), '--check', 'D02'], env=env, capture_output=True, text=True)
    check((d02.returncode, d02.stderr) == (0, ''), ('D02', d02.returncode, d02.stderr))
    check('D00 local review only' in d00.stdout and 'D02 local inputs only' in d02.stdout, 'missing check output')
    print('same-h09 D00=1 D02=1 conflict=0')

def host():
    check(os.geteuid() != 0 and len(sys.argv) == 1, 'unprivileged only; no arguments')
    root = HERE.parents[3]
    os.chdir(root)
    window = window_bytes()
    with tempfile.NamedTemporaryFile() as f:
        f.write(window)
        f.flush()
        cmd = D.sandbox(root)
        cmd.extend(['--ro-bind', str(HERE), '/in/unify',
                    '--ro-bind', str(root / D02), '/in/launch-d02',
                    '--ro-bind', f.name, '/in/d02-window',
                    'python3', '-IB', '/in/unify', 'guest'])
        sp.run(cmd, stdin=sp.DEVNULL, timeout=40, check=True)


if __name__ == '__main__':
    if GUEST:
        guest(P('/in/d02-window').read_text())
    else:
        host()
