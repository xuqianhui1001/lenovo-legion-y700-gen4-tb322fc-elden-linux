#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Synthetic host checks for K2 tail observer PID 1 isolation (0003 + 0004)."""
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import unittest
import uuid
import zlib

from h2_ufs_late_frame import ARM, FRAME, LINE, SLOT_BYTES, decode
from h2_ufs_tail_debug import decode_tail

USB = Path(__file__).resolve().parents[1]
SOURCE = USB.parent / 'general/drafts/h2-ufs-late/h2_blk_late.c'
PATCHES = [
    USB / 'patches/h2-ufs-late/0003-h2-tail-debug.patch',
    USB / 'patches/h2-ufs-late/0004-h2-tail-pid1-isolation.patch',
]
SHIM = USB / 'scripts/h2_ufs_tail_debug_host.c'
BOOT, TOKEN = (str(uuid.UUID(int=i)) for i in (1, 2))
HIT = b'<0>[   23.000004][    T1] reboot: Restarting system\n'
MISS = HIT.replace(b'<0>', b'<8>')
IRQ = b'<4>[   23.000005][    C2] irq\n'


def reseal(slot, pos, value):
    raw = bytearray(slot)
    raw[pos:pos + len(value)] = value
    struct.pack_into('<I', raw, 156, zlib.crc32(raw[:156]))
    return bytes(raw)


ARMED = reseal(FRAME.pack(1, ARM, 0, uuid.UUID(BOOT).bytes, uuid.UUID(TOKEN).bytes,
                          90, 90, 90, 0, b'', 0).ljust(SLOT_BYTES, b'\0'), 0, b'')


def build(directory, count):
    directory.mkdir()
    copy = directory / SOURCE.name
    shutil.copyfile(SOURCE, copy)
    for patch in PATCHES[:count]:
        subprocess.run(['patch', '--batch', '--forward', '--fuzz=0', '-p1'],
                       cwd=directory, input=patch.read_bytes(), check=True,
                       stdout=subprocess.DEVNULL)
    source = copy.read_text()
    body = source[source.index('#define FRAME_BYTES'):source.index('static int __init late_init(')]
    (directory / 'witness.inc').write_text(body)
    exe = directory / 'host'
    subprocess.run(['cc', '-std=gnu11', '-O2', '-Wall', '-Wextra', '-Werror',
                    '-Wno-unused-parameter', '-Wno-unused-variable', '-I', directory,
                    SHIM, '-lz', '-o', exe], check=True)
    return exe


class Isolation(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.tmp = Path(temp.name)
        cls.before = build(cls.tmp / 'k2', 1)
        cls.after = build(cls.tmp / 'k4', 2)

    def invoke(self, exe, records, *, debug=1, fault='none', target=0, measure=0,
               text=0, hook=None):
        env = dict(os.environ)
        env.pop('H2_HOST_HOOK', None)
        if hook:
            env['H2_HOST_HOOK'] = hook
        args = [str(exe), str(debug), fault, str(target), str(measure), str(text), *records]
        out = subprocess.check_output(args, timeout=3, cwd=self.tmp, env=env)
        counts, slot = out.split(b'\n', 1)
        self.assertEqual(len(slot), SLOT_BYTES)
        return tuple(map(int, counts.split())), slot

    def test_ordinary_pid1_output_is_byte_identical(self):
        cases = (
            ([MISS, HIT], {}),
            ([HIT], {}),
            ([MISS, HIT, HIT], {}),
            ([HIT, HIT], {}),
            ([MISS, HIT, HIT, IRQ], {}),
            ([MISS, MISS], {}),
            ([MISS, HIT, HIT], {'debug': 0}),
            ([MISS, HIT, HIT, IRQ], {'fault': 'read-gap', 'target': 2}),
            ([MISS, HIT, HIT, IRQ], {'fault': 'short', 'target': 2}),
            ([MISS, HIT, HIT], {'text': 50_000_000, 'target': 2}),
        )
        for records, opts in cases:
            with self.subTest(records=records, opts=opts):
                result = self.invoke(self.after, records, **opts)
                self.assertEqual(result, self.invoke(self.before, records, **opts))

    def test_non_pid1_dump_cannot_clobber_diagnostic_reason(self):
        records = [MISS, HIT, HIT]
        baseline = self.invoke(self.after, records)
        counts, slot = self.invoke(self.after, records, hook='other-dump')
        self.assertEqual((counts, slot), baseline)
        diag = decode_tail(slot, ARMED, BOOT, TOKEN)
        self.assertEqual((diag.offset, diag.status, diag.next_match, diag.next_length),
                         (1, 'observed', True, len(HIT)))
        before = self.invoke(self.before, records, hook='other-dump')[1]
        self.assertEqual(FRAME.unpack_from(before)[6], 1)
        with self.assertRaises(ValueError):
            decode_tail(before, ARMED, BOOT, TOKEN)

    def test_non_pid1_restart_request_cannot_cancel_line(self):
        records = [MISS, HIT]
        baseline = self.invoke(self.after, records)
        counts, slot = self.invoke(self.after, records, hook='other-restart')
        self.assertEqual((counts, slot), baseline)
        self.assertEqual(decode(slot, LINE, BOOT, TOKEN, arm_end=90).line, HIT)
        before_counts, before_slot = self.invoke(self.before, records, hook='other-restart')
        self.assertEqual(before_counts[2], 1)
        self.assertEqual(FRAME.unpack_from(before_slot)[1:3], (3, 0))
        self.assertEqual(FRAME.unpack_from(before_slot)[6], 1)

    def test_non_pid1_commit_writes_no_frame(self):
        records = [MISS, HIT]
        before_counts, before_slot = self.invoke(self.before, records, hook='other-commit')
        self.assertEqual(before_counts[2], 1)
        self.assertEqual(FRAME.unpack_from(before_slot)[1], 2)
        after_counts, after_slot = self.invoke(self.after, records, hook='other-commit')
        self.assertEqual(after_counts[2], 0)
        self.assertEqual(after_slot, bytes(SLOT_BYTES))


if __name__ == '__main__':
    unittest.main(verbosity=2)
