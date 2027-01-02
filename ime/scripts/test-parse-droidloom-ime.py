#!/usr/bin/env python3
"""Strict offline unit tests for parse-droidloom-ime.py.

Run (both must be green):
  python3 -IB ime/scripts/test-parse-droidloom-ime.py
  python3 -IOB ime/scripts/test-parse-droidloom-ime.py
"""
from __future__ import annotations

import importlib.util
import json
import pathlib
import subprocess
import sys
import unittest

HERE = pathlib.Path(__file__).resolve().parent
SCRIPT = HERE / "parse-droidloom-ime.py"
_spec = importlib.util.spec_from_file_location("parse_droidloom_ime", SCRIPT)
parser_mod = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(parser_mod)


def cli(data, *args, expect_rc=0):
    if isinstance(data, str):
        data = data.encode()
    proc = subprocess.run(
        [sys.executable, "-IB", str(SCRIPT), *args],
        input=data,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if proc.returncode != expect_rc:
        raise AssertionError(
            f"rc={proc.returncode} expected={expect_rc} stderr={proc.stderr!r}"
        )
    return proc


class ParseKnownLayouts(unittest.TestCase):
    def test_android14_indented_and_same_line_multi_key(self):
        dump = (
            "Current Input Method Manager state:\n"
            "  Input Methods: mMethodMapUpdateCount=2\n"
            "  mCurMethodId=com.android.droidloom.ime/.HostInputMethod\n"
            "  mCurClient=null mCurSeq=3\n"
            "  mCurId=com.android.droidloom.ime/.HostInputMethod"
            " mHaveConnection=true mBoundToMethod=true mVisibleBound=false\n"
        )
        proc = cli(dump)
        self.assertEqual(
            proc.stdout.decode(),
            "user=- selected=com.android.droidloom.ime/.HostInputMethod"
            " current=com.android.droidloom.ime/.HostInputMethod\n",
        )
        self.assertEqual(proc.stderr, b"")

    def test_android16_binding_controller_fields(self):
        dump = (
            "Input Method Manager Service state:\n"
            "  mCurrentImeUserId=0\n"
            "  UserId=0\n"
            "    mBindingController:\n"
            "      mSelectedMethodId=org.fossify.keyboard/.services.SimpleKeyboardIME\n"
            "      mCurrentSubtype=null\n"
            "      mCurSeq=1\n"
            "      mCurId=org.fossify.keyboard/.services.SimpleKeyboardIME\n"
            "      mHasMainConnection=true\n"
        )
        proc = cli(dump)
        self.assertEqual(
            proc.stdout.decode(),
            "user=0 selected=org.fossify.keyboard/.services.SimpleKeyboardIME"
            " current=org.fossify.keyboard/.services.SimpleKeyboardIME\n",
        )

    def test_android17_ime_named_fields(self):
        dump = (
            "Input Method Manager Service state:\n"
            "  mCurrentImeUserId=0\n"
            "  UserId=0\n"
            "    mBindingController:\n"
            "      mSelectedImeId=org.fossify.keyboard/.services.SimpleKeyboardIME\n"
            "      mCurImeId=org.fossify.keyboard/.services.SimpleKeyboardIME\n"
            "      mActive=true\n"
        )
        proc = cli(dump, "--json")
        self.assertEqual(
            json.loads(proc.stdout),
            [
                {
                    "user": 0,
                    "selected": "org.fossify.keyboard/.services.SimpleKeyboardIME",
                    "current": "org.fossify.keyboard/.services.SimpleKeyboardIME",
                }
            ],
        )

    def test_same_line_selected_and_current_keys(self):
        dump = (
            "  mSelectedMethodId=com.example.ime/.Ime mCurId=com.example.ime/.Ime"
            " mCurSeq=9\n"
        )
        records, conflict = parser_mod.parse_bytes(dump)
        self.assertFalse(conflict)
        self.assertEqual(
            records,
            [
                {
                    "user": None,
                    "selected": "com.example.ime/.Ime",
                    "current": "com.example.ime/.Ime",
                }
            ],
        )

    def test_legacy_alias_and_tabs_crlf(self):
        dump = (
            "\t mSelectedInputMethodId=com.legacy/.Ime\r\n"
            "\t mCurId=com.legacy/.Ime mHaveConnection=false\r\n"
        )
        proc = cli(dump.encode())
        self.assertEqual(
            proc.stdout.decode(),
            "user=- selected=com.legacy/.Ime current=com.legacy/.Ime\n",
        )

    def test_multi_user_sections(self):
        dump = (
            "  mCurrentImeUserId=0\n"
            "  UserId=0\n"
            "    mBindingController:\n"
            "      mSelectedImeId=com.a/.Ime\n"
            "      mCurImeId=com.a/.Ime\n"
            "  UserId=10\n"
            "    mBindingController:\n"
            "      mSelectedImeId=com.b/.Ime\n"
            "      mCurImeId=null\n"
        )
        proc = cli(dump, "--json")
        self.assertEqual(
            json.loads(proc.stdout),
            [
                {"user": 0, "selected": "com.a/.Ime", "current": "com.a/.Ime"},
                {"user": 10, "selected": "com.b/.Ime", "current": None},
            ],
        )

    def test_no_selection_nulls(self):
        dump = (
            "  UserId=0\n"
            "    mBindingController:\n"
            "      mSelectedMethodId=null\n"
            "      mCurId=null\n"
        )
        proc = cli(dump)
        self.assertEqual(proc.stdout.decode(), "user=0 selected=- current=-\n")

    def test_user_section_without_fields(self):
        proc = cli("  UserId=0\n  mSystemReady=true\n")
        self.assertEqual(proc.stdout.decode(), "user=0 selected=- current=-\n")

    def test_empty_input_and_whitespace_only(self):
        for dump in (b"", b"\n\n", b"   \n\t\n"):
            proc = cli(dump)
            self.assertEqual(proc.stdout, b"")
            self.assertEqual(proc.stderr, b"")
        proc = cli(b"", "--json")
        self.assertEqual(proc.stdout, b"[]\n")

    def test_selected_only_or_current_only(self):
        proc = cli("  mSelectedMethodId=com.a/.Ime\n")
        self.assertEqual(proc.stdout.decode(), "user=- selected=com.a/.Ime current=-\n")
        proc = cli("  mCurId=com.a/.Ime mHaveConnection=true\n")
        self.assertEqual(proc.stdout.decode(), "user=- selected=- current=com.a/.Ime\n")


class InjectionAndPrivacy(unittest.TestCase):
    def test_rejects_log_prefixed_and_prose_noise(self):
        secret = "PRIVATE-WINDOW-TITLE-123"
        dump = (
            f"01-02 12:00:00.000  123 456 W/Foo: {secret}"
            " mSelectedImeId=evil/.Fake\n"
            "arbitrary prose mSelectedMethodId=evil/.Fake\n"
            f"{secret} mCurMethodId=evil/.Fake\n"
            "  mSelectedMethodId=not-an-ime-value\n"
            "  mSelectedMethodId=evil/.Fake;rm -rf /\n"
            "  mSelectedMethodId=<script>\n"
            "  xmSelectedImeId=evil/.Fake\n"
            "  mCurId=evil/.Fake extra=1\n"
        )
        proc = cli(dump)
        self.assertEqual(proc.returncode, 0)
        self.assertNotIn(secret.encode(), proc.stdout)
        self.assertNotIn(secret.encode(), proc.stderr)
        self.assertEqual(
            proc.stdout.decode(), "user=- selected=- current=evil/.Fake\n"
        )

    def test_invalid_values_dropped_without_leaking(self):
        secret = "private-package-label"
        dump = (
            "  mSelectedMethodId=" + secret + "\n"
            "  mCurId=" + secret + "\n"
            "  mCurMethodId=/bad\n"
            "  mCurMethodId=bad/\n"
            "  mCurMethodId=a/b/c\n"
            "  mCurMethodId=" + ("a" * 201) + "/.Ime\n"
        )
        proc = cli(dump)
        self.assertEqual(proc.stdout, b"")
        self.assertEqual(proc.stderr, b"")

    def test_conflicting_valid_values_fail_closed(self):
        dump = (
            "  mSelectedImeId=com.real/.Ime\n"
            "  mSelectedImeId=com.evil/.Fake\n"
        )
        proc = cli(dump, expect_rc=3)
        self.assertEqual(proc.stdout, b"")
        self.assertEqual(
            proc.stderr, b"error: conflicting field values; refusing output\n"
        )
        self.assertNotIn(b"com.real", proc.stderr)
        self.assertNotIn(b"com.evil", proc.stderr)

    def test_same_value_repeated_and_aliases_allowed(self):
        dump = (
            "  mCurMethodId=com.a/.Ime mSelectedImeId=com.a/.Ime\n"
            "  mCurId=com.a/.Ime mCurImeId=com.a/.Ime\n"
        )
        proc = cli(dump, "--json")
        self.assertEqual(
            json.loads(proc.stdout),
            [{"user": None, "selected": "com.a/.Ime", "current": "com.a/.Ime"}],
        )

    def test_control_chars_and_oversize_lines_ignored(self):
        dump = (
            "  mSelectedImeId=com.a/.Ime\x00com.b/.Bad\n"
            "  mCurImeId=com.a/.Ime " + ("x" * 70000) + "\n"
            "  mCurMethodId=com.valid/.Ime\n"
        )
        proc = cli(dump)
        self.assertEqual(
            proc.stdout.decode(), "user=- selected=com.valid/.Ime current=-\n"
        )

    def test_privacy_text_never_echoed(self):
        dump = (
            "  mCurClient=ClientState{secret-token-xyz}\n"
            "  mCurMethodId=com.valid/.Ime\n"
            "  mCurFocusedWindow=Window{private-title}\n"
        )
        proc = cli(dump)
        self.assertNotIn(b"secret-token-xyz", proc.stdout)
        self.assertNotIn(b"private-title", proc.stdout)
        self.assertEqual(
            proc.stdout.decode(), "user=- selected=com.valid/.Ime current=-\n"
        )


class CliErrors(unittest.TestCase):
    def test_missing_file_returns_2(self):
        proc = subprocess.run(
            [sys.executable, "-IB", str(SCRIPT), "/nonexistent/input_method.txt"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        self.assertEqual(proc.returncode, 2)
        self.assertEqual(proc.stdout, b"")

    def test_bad_option_returns_2(self):
        proc = subprocess.run(
            [sys.executable, "-IB", str(SCRIPT), "--no-such-option"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        self.assertEqual(proc.returncode, 2)

    def test_file_argument(self):
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / "dump.txt"
            path.write_text(
                "  mCurMethodId=com.file/.Ime\n", encoding="utf-8"
            )
            proc = subprocess.run(
                [sys.executable, "-IB", str(SCRIPT), str(path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
            self.assertEqual(proc.returncode, 0)
            self.assertEqual(
                proc.stdout.decode(), "user=- selected=com.file/.Ime current=-\n"
            )


if __name__ == "__main__":
    unittest.main()
