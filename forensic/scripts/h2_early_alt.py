"""B19 offline design candidates only. No collector, mount, write or launch path."""

from hashlib import sha256
import re

from h2_early_root import Refused, hex_id, need, path, uid


def lu_eui(page, wwid):
    """Strict offline model for a cached single LU EUI-64 descriptor.

    This is a design comparison with B17's lu_naa(), not a relaxed B17 profile.
    Only binary, LU-associated, 8-byte EUI-64 is considered here; 12/16-byte
    forms and active controller queries are outside this model.
    """
    need(type(page) is bytes and type(wwid) is bytes and 4 < len(page) <= 4096 and
         page[:2] == b'\x00\x83' and int.from_bytes(page[2:4], 'big') == len(page) - 4,
         'not a complete direct-access page 83')
    offset, found = 4, []
    while offset < len(page):
        header = page[offset:offset + 4]
        need(len(header) == 4 and header[2] == 0 and header[3], 'descriptor header')
        offset += 4
        val = page[offset:offset + header[3]]
        need(len(val) == header[3], 'descriptor length')
        offset += len(val)
        if header[:2] == b'\x02\x00':  # same vendor-specific exclusion as B17
            continue
        need(header[:2] in (b'\x01\x02', b'\x61\x93'), 'unsupported identifier')
        if header[:2] == b'\x01\x02':
            need(header[1] & 0x30 == 0, 'not associated with LUN')
            need(len(val) == 8, 'unsupported EUI-64 length')
            need(val not in (b'\x00' * 8, b'\xff' * 8), 'invalid EUI value')
            found.append(val)
    need(len(found) == 1 and wwid == b'eui.' + found[0].hex().encode() + b'\n',
         'missing, ambiguous or inconsistent LU EUI')
    return found[0]


def eui_digest(scsi, seq, evidence):
    """Design-only B19 digest for paired cached page/wwid transcripts."""
    need(len(evidence) == 7 and evidence[0] == scsi and evidence[1] == evidence[6] == seq and
         evidence[2:4] == evidence[4:6], 'SCSI path, generation or cache drift')
    page, wwid = evidence[2:4]
    need(re.fullmatch('[0-9a-f]{10,8192}', page) and re.fullmatch('[0-9a-f]{42}', wwid)
         and len(page) % 2 == 0, 'VPD encoding')
    eui = lu_eui(bytes.fromhex(page), bytes.fromhex(wwid))
    return sha256(b'B19 LU EUI\x00' + eui).hexdigest()


def marker(challenge):
    """The host-minted, byte-exact payload for a fresh in-root challenge."""
    hex_id(challenge, 32)
    return ('B19 marker ' + challenge + '\n').encode('ascii')


def check_challenge(plan, receipts):
    """Model a fresh pre-production marker read back in RAM and new production.

    plan: challenge (32 lowercase hex), path, three distinct boot UUIDs.
    receipts: ordered pre (write+fsync+dir_fsync), ram/post (exact readback).
    This proves content lineage only; a copy made after the pre write still
    carries the marker and is outside what this model can distinguish.
    """
    need(isinstance(plan, dict) and set(plan) == {'challenge', 'path', 'boots'}, 'plan')
    challenge, marker_path, boots = plan['challenge'], plan['path'], plan['boots']
    hex_id(challenge, 32)
    path(marker_path)
    need(type(boots) in (list, tuple) and len(boots) == 3, 'three boots')
    for boot in boots:
        uid(boot)
    need(len(set(boots)) == 3, 'reused boot ID')
    expect = marker(challenge)
    digest = sha256(expect).hexdigest()
    need(type(receipts) in (list, tuple) and len(receipts) == 3, 'three receipts')
    for stage, boot, receipt in zip(('pre', 'ram', 'post'), boots, receipts):
        need(isinstance(receipt, dict) and receipt.get('stage') == stage and
             receipt.get('boot') == boot, 'ordered receipt')
        if stage == 'pre':
            need(set(receipt) == {'stage', 'boot', 'path', 'marker', 'write',
                                  'fsync', 'dir_fsync'}, 'pre receipt')
            need(receipt['path'] == marker_path and receipt['marker'] == expect and
                 receipt['write'] == receipt['fsync'] == receipt['dir_fsync'] == 0,
                 'preparation not durable')
        else:
            need(set(receipt) == {'stage', 'boot', 'path', 'marker', 'digest'},
                 'read receipt')
            need(receipt['path'] == marker_path and receipt['marker'] == expect and
                 receipt['digest'] == digest, 'marker missing or changed')
