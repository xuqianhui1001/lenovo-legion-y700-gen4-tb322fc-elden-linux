#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""B19 offline design comparison. No VM, mounts, devices or production writes."""
from hashlib import sha256
import unittest

import h2_early_alt as alt
from h2_early_root import Refused, lun_digest

# Synthetic bytes only. Never a device identifier.
SAMPLE = bytes.fromhex('1234567890abcdef')
PORT = bytes.fromhex('5000cc0000330001')
PAGE = b'\x00\x83\x00\x0c\x01\x02\x00\x08' + SAMPLE
WWID = b'eui.' + SAMPLE.hex().encode() + b'\n'
SCSI = '/sys/devices/platform/soc/1d84000.ufs/host0/target0:0:0/0:0:0:0'
B1 = '11111111-1111-4111-8111-111111111111'
B2 = '22222222-2222-4222-8222-222222222222'
B3 = '33333333-3333-4333-8333-333333333333'
CH = '0123456789abcdef0123456789abcdef'
PATH = '/var/lib/b19-example/marker'


def receipts(challenge=CH, *, pre_marker=None, ram_marker=None, post_marker=None,
             boots=(B1, B2, B3)):
    expect = alt.marker(challenge)
    digest = sha256(expect).hexdigest()
    pre_marker = expect if pre_marker is None else pre_marker
    ram_marker = expect if ram_marker is None else ram_marker
    post_marker = expect if post_marker is None else post_marker
    return [
        {'stage': 'pre', 'boot': boots[0], 'path': PATH, 'marker': pre_marker,
         'write': 0, 'fsync': 0, 'dir_fsync': 0},
        {'stage': 'ram', 'boot': boots[1], 'path': PATH, 'marker': ram_marker,
         'digest': sha256(ram_marker).hexdigest() if isinstance(ram_marker, bytes) else ''},
        {'stage': 'post', 'boot': boots[2], 'path': PATH, 'marker': post_marker,
         'digest': sha256(post_marker).hexdigest() if isinstance(post_marker, bytes) else ''},
    ]


class EuiCandidate(unittest.TestCase):
    def test_strict_single_lu_eui(self):
        self.assertEqual(alt.lu_eui(PAGE, WWID), SAMPLE)
        body = b'\x01\x02\x00\x08' + SAMPLE + b'\x61\x93\x00\x08' + PORT
        self.assertEqual(alt.lu_eui(b'\x00\x83\x00' + bytes([len(body)]) + body, WWID),
                         SAMPLE)
        # A vendor-specific descriptor remains ignored, as in B17.
        vend = b'\x02\x00\x00\x04test'
        body = b'\x01\x02\x00\x08' + SAMPLE
        mixed = b'\x00\x83\x00' + bytes([len(vend) + len(body)]) + vend + body
        self.assertEqual(alt.lu_eui(mixed, WWID), SAMPLE)

    def test_framing_association_ambiguity_and_value(self):
        for n in range(len(PAGE)):
            with self.assertRaises(Refused):
                alt.lu_eui(PAGE[:n], WWID)
        bad_pages = [
            b'\x00\x83\x00\x0c\x01\x02\x00\x08' + b'\0' * 8,
            b'\x00\x83\x00\x0c\x01\x02\x00\x08' + b'\xff' * 8,
            b'\x00\x83\x00\x18\x01\x02\x00\x08' + SAMPLE + b'\x01\x02\x00\x08' + SAMPLE,
            b'\x00\x83\x00\x0c\x01\x12\x00\x08' + SAMPLE,  # non-LU association
            b'\x00\x83\x00\x0c\x02\x02\x00\x08' + SAMPLE,  # not binary code set
            b'\x00\x83\x00\x10\x01\x02\x00\x0c' + SAMPLE + b'1234',
            b'\x00\x83\x00\x14\x01\x02\x00\x10' + SAMPLE + b'12345678',
            b'\x00\x83\x00\x0c\x01\x03\x00\x08' + SAMPLE,  # NAA type, not EUI
            b'\x00\x83\x00\x0c\x01\x02\x00\x07' + SAMPLE[:7],
            b'\x00\x83\x00\x0c\x01\x02\x01\x08' + SAMPLE,
        ]
        for page in bad_pages:
            with self.subTest(page=page.hex()), self.assertRaises(Refused):
                alt.lu_eui(page, WWID)
        for wwid in (b'', b'eui.' + SAMPLE.hex().encode(),
                     b'eui.' + SAMPLE.hex().encode() + b'\n\n',
                     b'eui.' + SAMPLE.hex().encode().upper() + b'\n',
                     b'naa.' + SAMPLE.hex().encode() + b'\n',
                     b'eui.' + bytes(reversed(SAMPLE)).hex().encode() + b'\n'):
            with self.subTest(wwid=wwid), self.assertRaises(Refused):
                alt.lu_eui(PAGE, wwid)

    def test_digest_drift_and_independent_expectation(self):
        page, wwid = PAGE.hex(), WWID.hex()
        evidence = [SCSI, '10', page, wwid, page, wwid, '10']
        digest = alt.eui_digest(SCSI, '10', evidence)
        other = b'eui.' + bytes(reversed(SAMPLE)).hex().encode() + b'\n'
        for bad in ([SCSI, '10', page, other.hex(), page, other.hex(), '10'],
                    [SCSI, '10', page, wwid, page, wwid, '11'],
                    [SCSI.replace('host0', 'host1'), '10', page, wwid, page, wwid, '10'],
                    [SCSI, '10', page.upper(), wwid, page.upper(), wwid, '10'],
                    [SCSI, '10', page, wwid, page, wwid[:-2], '10']):
            with self.assertRaises(Refused):
                alt.eui_digest(SCSI, '10', bad)
        self.assertEqual(len(digest), 64)
        self.assertNotEqual(lun_digest('/sys/devices/platform/soc/1d84000.ufs', digest,
                                       '0', '73728', '4096'),
                            lun_digest('/sys/devices/platform/soc/1d84000.ufs',
                                       sha256(b'other').hexdigest(), '0', '73728', '4096'))

    def test_collocated_twin_still_indistinguishable(self):
        # B16 twin reuses the same unit identity at the same LUN. EUI lives in
        # the same cached LU descriptor source, so a copied/reused descriptor
        # produces the identical digest: this candidate still accepts the swap.
        page, wwid = PAGE.hex(), WWID.hex()
        pre = alt.eui_digest(SCSI, '10', [SCSI, '10', page, wwid, page, wwid, '10'])
        mid = alt.eui_digest(SCSI, '10', [SCSI, '10', page, wwid, page, wwid, '10'])
        self.assertEqual(pre, mid)  # counterexample: cannot reject the collocated twin


class ChallengeCandidate(unittest.TestCase):
    def plan(self):
        return {'challenge': CH, 'path': PATH, 'boots': [B1, B2, B3]}

    def test_valid_chain(self):
        self.assertIsNone(alt.check_challenge(self.plan(), receipts()))
        self.assertEqual(alt.marker(CH), b'B19 marker ' + CH.encode() + b'\n')

    def test_pre_existing_twin_is_rejected(self):
        # A byte-copy made before the pre write lacks the fresh marker.
        for kwargs in ({'ram_marker': b''},
                       {'ram_marker': alt.marker('f' * 32)},
                       {'post_marker': b''},
                       {'post_marker': alt.marker('f' * 32)}):
            with self.subTest(kwargs=kwargs), self.assertRaises(Refused):
                alt.check_challenge(self.plan(), receipts(**kwargs))
        # A copy made after the pre write already has it: explicit limitation.
        self.assertIsNone(alt.check_challenge(self.plan(), receipts()))

    def test_plan_preparation_and_boot_role(self):
        base = self.plan()
        for bad in ({'challenge': '0' * 32}, {'path': PATH + '/..'}, {'path': 'relative'},
                    {'boots': [B1, B1, B3]}, {'boots': [B1, B2]},
                    {'boots': ['not-a-uuid', B2, B3]}):
            with self.subTest(bad=bad), self.assertRaises(Refused):
                alt.check_challenge(dict(base, **bad), receipts())
        for field in ('write', 'fsync', 'dir_fsync'):
            rows = receipts()
            rows[0][field] = 1
            with self.subTest(field=field), self.assertRaises(Refused):
                alt.check_challenge(base, rows)
        rows = receipts()
        rows[0]['path'] = '/var/lib/other'
        with self.assertRaises(Refused):
            alt.check_challenge(base, rows)
        rows = receipts()
        rows[1]['digest'] = '0' * 64
        with self.assertRaises(Refused):
            alt.check_challenge(base, rows)
        rows = receipts()
        rows[2]['boot'] = '4' * 8 + '-4444-4444-8444-' + '4' * 12
        with self.assertRaises(Refused):
            alt.check_challenge(base, rows)
        rows = receipts()
        rows[1]['stage'] = 'post'
        with self.assertRaises(Refused):
            alt.check_challenge(base, rows)


if __name__ == '__main__':
    unittest.main()
