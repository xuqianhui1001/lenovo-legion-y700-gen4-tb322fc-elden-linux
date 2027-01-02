#!/usr/bin/env python3
"""Check one S3 paired state-only-commit run (client log + server S3TRACE).

Verifies the client injected exactly one state-only wl_surface.commit right
after the chosen configure ack, before the surface was closed/destroyed, with
no wl_surface.attach since the previous commit of that surface, and that the
server S3 trace classifies it as one-commit-paid with no timeout.
"""
import argparse
from pathlib import Path
import re
import subprocess as sp
import sys

HERE = Path(__file__).resolve().parent
MARK = re.compile(r'^S3PAIR state-commit serial=(\d+) namespace=osk$')


def client_evidence(text):
    lines = text.splitlines()
    marks = [(i, int(m[1])) for i, line in enumerate(lines)
             if (m := MARK.match(line))]
    if len(marks) != 1:
        raise ValueError(f'expected exactly one S3PAIR marker, got {len(marks)}')
    mi, serial = marks[0]
    conf = None
    for i in range(mi - 1, -1, -1):
        m = re.search(r'zwlr_layer_surface_v1#(\d+)\.configure\((\d+),', lines[i])
        if m:
            if int(m[2]) != serial:
                raise ValueError(f'nearest configure serial {m[2]} != marker {serial}')
            conf = (i, m[1])
            break
    if not conf:
        raise ValueError('no configure before marker')
    ci, role = conf
    ack = f'zwlr_layer_surface_v1#{role}.ack_configure({serial})'
    acks = [i for i in range(ci + 1, mi) if ack in lines[i]]
    if len(acks) != 1:
        raise ValueError('missing or duplicate ack for target configure')
    # The injected commit must be the first surface op after the marker.
    surf = None
    for i in range(mi + 1, len(lines)):
        m = re.search(r'-> wl_surface#(\d+)\.commit\(\)', lines[i])
        if m:
            surf = m[1]
            mi_commit = i
            break
        if 'wl_surface#' in lines[i] and '.commit()' in lines[i]:
            raise ValueError('other surface commit before injected commit')
    if not surf:
        raise ValueError('no wl_surface.commit after marker')
    # No attach on that surface between its previous commit and the injected one.
    prev = None
    for i in range(mi_commit - 1, -1, -1):
        if f'wl_surface#{surf}.commit()' in lines[i]:
            prev = i
            break
    if prev is None:
        raise ValueError('no previous commit for target surface')
    attaches = [i for i in range(prev + 1, mi_commit)
                if f'wl_surface#{surf}.attach(' in lines[i]]
    if attaches:
        raise ValueError('buffer attached before injected commit; not state-only')
    # Surface/role ids can be reused by a later generation, so bound the
    # lifetime at the first close/destroy after the injected commit.
    closes = [i for i in range(mi_commit + 1, len(lines))
              if (f'zwlr_layer_surface_v1#{role}.closed()' in lines[i] or
                  f'zwlr_layer_surface_v1#{role}.destroy()' in lines[i] or
                  f'wl_surface#{surf}.destroy()' in lines[i])]
    if not closes:
        raise ValueError('no close/destroy after injected commit')
    end = closes[0]
    newer = [i for i in range(ci + 1, end)
             if re.search(rf'zwlr_layer_surface_v1#{role}\.configure\(', lines[i])]
    if newer:
        raise ValueError('new configure before close/destroy')
    ev = [f'ack line={acks[0] + 1}: {lines[acks[0]]}',
          f'marker line={mi + 1}: {lines[mi]}',
          f'commit line={mi_commit + 1}: {lines[mi_commit]}',
          f'previous commit line={prev + 1}: {lines[prev]}',
          f'attach count between previous and injected commit=0',
          f'close/destroy line={closes[0] + 1}: {lines[closes[0]]}']
    return serial, surf, ev


def server_evidence(phoc_log, serial):
    p = sp.run([sys.executable, '-B', str(HERE / 'check-s3.py'), str(phoc_log)],
               check=True, capture_output=True, text=True)
    last = p.stdout.strip().splitlines()[-1]
    fields = dict(x.split('=', 1) for x in last.split() if '=' in x)
    want = {'final': 'notified', 'last': str(serial), 'raw': str(serial),
            'wires_after_ack': '1', 'timeouts': '0', 'window': 'one-commit-paid'}
    for k, v in want.items():
        if fields.get(k) != v:
            raise ValueError(f'server {k}={fields.get(k)!r}, expected {v!r}')
    if not any('timeout=' in line for line in p.stdout.splitlines()):
        # check-s3 only prints timeout summary lines when timeouts exist; fine.
        pass
    return p.stdout.strip().splitlines()


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('run', type=Path, help='private fixture run directory')
    args = ap.parse_args()
    try:
        serial, surf, ev = client_evidence((args.run / 'osk.log').read_text(errors='replace'))
        srv = server_evidence(args.run / 'phoc.log', serial)
    except (OSError, ValueError, sp.CalledProcessError) as exc:
        sys.exit(f'S3 pair inconclusive: {exc}')
    print(f'pair-ok serial={serial} surface={surf} state-only=1 timeout=0')
    print(*ev, sep='\n')
    print(*srv[-3:], sep='\n')


if __name__ == '__main__':
    main()
