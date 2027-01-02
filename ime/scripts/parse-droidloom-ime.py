#!/usr/bin/env python3
"""Offline, redacting parser for selected/current IME IDs in `dumpsys input_method`.

Supported AOSP dump layouts (verified against android-14.0.0_r1, android-16.0.0_r1,
android-17.0.0_r1 InputMethodManagerService / InputMethodBindingController):
  Android 14: "  mCurMethodId=<id>" (selected) and "  mCurId=<id> ..." (current)
  Android 16: "      mSelectedMethodId=<id>" / "      mCurId=<id>"
  Android 17: "      mSelectedImeId=<id>" / "      mCurImeId=<id>"
Also accepts legacy "mSelectedInputMethodId" as a selected alias.

Only recognized field lines (the first whitespace-separated token is one of the
supported dump keys) are considered. Values must look like an IME component ID
(package/class) and be at most 200 characters per side. Everything else --
client/window text, package labels, logs, injected prose, invalid values -- is
discarded and never echoed. Multi-user sections introduced by "  UserId=<n>"
are kept separately. Any conflict between distinct valid values for the same
field of the same user fails closed (rc=3, no stdout).

Exit codes: 0 = parsed (possibly no fields), 2 = I/O/usage error,
3 = conflicting field values (no stdout).
"""
from __future__ import annotations

import argparse
import json
import re
import sys

MAX_LINE_BYTES = 65536
USER_RE = re.compile(r"^[ \t]*UserId=([0-9]{1,9})[ \t]*$")
TOKEN_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
IME_ID_RE = re.compile(
    r"^[A-Za-z0-9_][A-Za-z0-9_.-]{0,199}/"
    r"[A-Za-z0-9_.$][A-Za-z0-9_.$-]{0,199}$"
)
SELECTED_KEYS = frozenset(
    {"mCurMethodId", "mSelectedMethodId", "mSelectedImeId", "mSelectedInputMethodId"}
)
CURRENT_KEYS = frozenset({"mCurId", "mCurImeId"})
KNOWN_KEYS = SELECTED_KEYS | CURRENT_KEYS
NULL_VALUES = frozenset({"null", "None", ""})


class _Bucket:
    __slots__ = ("user", "selected", "current")

    def __init__(self, user):
        self.user = user
        self.selected = set()
        self.current = set()


def _observe(bucket, slot, value):
    getattr(bucket, slot).add(value)


def _value_observation(raw_value):
    """Return (kind, value): 'none' for null, 'id' for valid IME ID, 'ignore'."""
    if raw_value in NULL_VALUES:
        return "none", None
    if IME_ID_RE.match(raw_value):
        return "id", raw_value
    return "ignore", None


def parse_bytes(data):
    """Parse raw dump bytes/str into a list of redacted record dicts.

    Returns (records, conflict). On conflict records is empty.
    """
    if isinstance(data, bytes):
        lines = data.splitlines()
        decoded = []
        for raw in lines:
            if len(raw) > MAX_LINE_BYTES:
                continue
            decoded.append(raw.decode("utf-8", "replace"))
        lines = decoded
    elif isinstance(data, str):
        lines = data.splitlines()
    else:
        raise TypeError("data must be bytes or str")

    buckets = {}
    order = []

    def get_bucket(user):
        if user not in buckets:
            buckets[user] = _Bucket(user)
            order.append(user)
        return buckets[user]

    current_user = None
    for line in lines:
        if len(line) > MAX_LINE_BYTES:
            continue
        if any(ord(ch) < 32 and ch != "\t" for ch in line):
            continue
        stripped = line.strip(" \t")
        if not stripped:
            continue

        user_match = USER_RE.match(line)
        if user_match:
            current_user = int(user_match.group(1))
            get_bucket(current_user)
            continue

        parts = stripped.split()
        first = TOKEN_RE.match(parts[0]) if parts else None
        # Strict structural gate: real AOSP dump field lines always begin with
        # one of the recognized keys. Log prefixes / arbitrary prose are ignored.
        if first is None or first.group(1) not in KNOWN_KEYS:
            continue
        bucket = None
        for token in parts:
            match = TOKEN_RE.match(token)
            if match is None:
                continue
            key, raw_value = match.group(1), match.group(2)
            if key not in KNOWN_KEYS:
                continue
            kind, value = _value_observation(raw_value)
            if kind == "ignore":
                continue
            if bucket is None:
                bucket = get_bucket(current_user)
            slot = "selected" if key in SELECTED_KEYS else "current"
            _observe(bucket, slot, value)

    records = []
    conflict = False
    for user in order:
        bucket = buckets[user]
        record = {"user": user, "selected": None, "current": None}
        for slot in ("selected", "current"):
            observed = getattr(bucket, slot)
            if len(observed) > 1:
                conflict = True
            elif len(observed) == 1:
                record[slot] = next(iter(observed))
        if len(bucket.selected) == 0 and len(bucket.current) == 0:
            # An explicit UserId section with no recognized fields is still a
            # meaningful "no selection observed" record.
            pass
        records.append(record)
    if conflict:
        return [], True
    return records, False


def render_text(records):
    lines = []
    for record in records:
        user = "-" if record["user"] is None else str(record["user"])
        selected = "-" if record["selected"] is None else record["selected"]
        current = "-" if record["current"] is None else record["current"]
        lines.append(
            f"user={user} selected={selected} current={current}"
        )
    return ("\n".join(lines) + "\n") if lines else ""


def render_json(records):
    return json.dumps(records, ensure_ascii=True, separators=(",", ":")) + "\n"


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Extract only selected/current IME IDs from dumpsys input_method output."
    )
    parser.add_argument("file", nargs="?", default="-", help="input file (default: stdin)")
    parser.add_argument("--json", action="store_true", help="emit JSON array")
    args = parser.parse_args(argv)

    try:
        if args.file == "-":
            raw = sys.stdin.buffer.read(64 * 1024 * 1024)
        else:
            with open(args.file, "rb") as handle:
                raw = handle.read(64 * 1024 * 1024)
    except OSError:
        sys.stderr.write("error: cannot read input\n")
        return 2

    records, conflict = parse_bytes(raw)
    if conflict:
        sys.stderr.write("error: conflicting field values; refusing output\n")
        return 3

    output = render_json(records) if args.json else render_text(records)
    sys.stdout.write(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
