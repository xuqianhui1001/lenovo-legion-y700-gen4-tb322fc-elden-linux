#!/usr/bin/env python3
"""Read-only probe for the Y700 Linux host + droidloom cell (IME/sensors baseline).

Runs on the tablet Linux side (Python 3 stdlib only, root). It never writes files,
never starts/reconnects adb, and only talks to an already-running adb server on
127.0.0.1:5037 using the adb wire protocol (no adb client binary invocation).

Sections:
  pre   host identity + screen state (call before and after the main section)
  main  host sensor stub/unit/projection/vendor reads + cell IME/sensor reads

Output is terse KEY=VALUE lines. Raw filtered `dumpsys input_method` field lines
are emitted as `RAWIME\\t<line>` and must be piped through
ime/scripts/parse-droidloom-ime.py on the workstation (never stored verbatim).

Usage on tablet via device-ctl ssh:
  python3 -IBc "<exec base64 payload>" --section pre|main|all
Env:
  CELL_SERIAL (default 10.177.0.2:5555)
  ADB_HOST/ADB_PORT (default 127.0.0.1:5037)

Exit codes: 0 ok, 2 usage, 3 a read-only gate failed (no writes attempted).
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
import re
import socket
import subprocess
import sys

CELL_SERIAL = os.environ.get("CELL_SERIAL", "10.177.0.2:5555")
ADB_HOST = os.environ.get("ADB_HOST", "127.0.0.1")
ADB_PORT = int(os.environ.get("ADB_PORT", "5037"))
SOCK_TIMEOUT = float(os.environ.get("RO_PROBE_TIMEOUT", "8"))

IME_FILTER = (
    "dumpsys input_method | grep -E "
    "'^[[:space:]]*(UserId=[0-9]+[[:space:]]*$|mCurMethodId=|mSelectedMethodId=|"
    "mSelectedImeId=|mSelectedInputMethodId=|mCurId=|mCurImeId=)'"
)
SENSOR_VENDOR_FILES = (
    "/vendor/bin/hw/android.hardware.sensors-service",
    "/vendor/etc/init/droidloom-sensors.rc",
    "/vendor/etc/vintf/manifest/droidloom-sensors.xml",
    "/vendor/lib64/libfmq.so",
    "/vendor/lib64/liblog.so",
)
VENDOR_IMG = "/usr/lib/droidloom/images/images/vendor.raw.img"


class GateError(RuntimeError):
    pass


def emit(k, v):
    v = str(v).replace("\r", "").replace("\n", " | ")
    if len(v) > 400:
        v = v[:397] + "..."
    print(f"{k}={v}")


def run(cmd, timeout=6):
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           text=True, timeout=timeout, check=False)
        return p.returncode, p.stdout.strip()
    except Exception:
        return 127, ""


def read_first(path):
    try:
        with open(path, "r", errors="replace") as f:
            return f.readline().strip()
    except OSError:
        return "na"


def read_json(path):
    try:
        with open(path, "r") as f:
            return json.load(f)
    except Exception:
        return None


def glob_first(pattern):
    for p in sorted(glob.glob(pattern)):
        return p
    return ""


def section_pre():
    emit("utc", __import__("datetime").datetime.now(__import__("datetime").timezone.utc)
         .strftime("%Y-%m-%dT%H:%M:%SZ"))
    dt = ""
    try:
        with open("/proc/device-tree/compatible", "rb") as f:
            dt = "+".join(x.decode("utf-8", "replace")
                          for x in f.read().split(b"\x00") if x)
    except OSError:
        dt = "na"
    emit("dt", dt)
    emit("boot_id", read_first("/proc/sys/kernel/random/boot_id"))
    emit("uname", os.uname().release)
    _rc, slot = run(["qbootctl", "-a"])
    emit("slot", slot.splitlines()[0] if slot else "na")
    root = ""
    try:
        with open("/proc/mounts", "r", errors="replace") as f:
            best = ""
            for line in f:
                parts = line.split()
                if len(parts) >= 2 and parts[1] == "/":
                    root = parts[0]
                    break
    except OSError:
        root = "na"
    emit("root", root or "na")
    dpms_path = glob_first("/sys/class/drm/card*-DSI-1/dpms")
    emit("dpms", read_first(dpms_path) if dpms_path else "na")
    bl_dir = glob_first("/sys/class/backlight/*")
    bl_power = read_first(bl_dir + "/bl_power") if bl_dir else "na"
    emit("bl_power", bl_power)
    emit("bl_count", len(glob.glob("/sys/class/backlight/*")))


def adb_send(sock, payload):
    data = payload.encode()
    sock.sendall(("%04x" % len(data)).encode() + data)


def adb_read_status(sock):
    st = _recv_exact(sock, 4)
    if st != b"OKAY":
        if st == b"FAIL":
            try:
                n = int(_recv_exact(sock, 4), 16)
                _recv_exact(sock, n)
            except Exception:
                pass
        raise GateError(f"adb status={st!r}")
    return st


def _recv_exact(sock, n):
    buf = b""
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            break
        buf += chunk
    return buf


def adb_host_request(service, host=ADB_HOST, port=ADB_PORT):
    with socket.create_connection((host, port), timeout=SOCK_TIMEOUT) as s:
        s.settimeout(SOCK_TIMEOUT)
        adb_send(s, service)
        adb_read_status(s)
        head = _recv_exact(s, 4)
        if not head:
            return ""
        if re.fullmatch(rb"[0-9a-fA-F]{4}", head):
            n = int(head, 16)
            if n > 4 * 1024 * 1024:
                return head.decode("ascii", "replace")
            body = _recv_exact(s, n)
            return body.decode("utf-8", "replace")
        # Legacy raw payload path
        chunks = [head]
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            chunks.append(chunk)
        return b"".join(chunks).decode("utf-8", "replace")


def adb_shell(cmd, serial=CELL_SERIAL, host=ADB_HOST, port=ADB_PORT):
    with socket.create_connection((host, port), timeout=SOCK_TIMEOUT) as s:
        s.settimeout(SOCK_TIMEOUT)
        adb_send(s, f"host:transport:{serial}")
        adb_read_status(s)
        adb_send(s, f"shell:{cmd}")
        adb_read_status(s)
        chunks = []
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            chunks.append(chunk)
        return b"".join(chunks).decode("utf-8", "replace")


def tcp_listen_sockets(port):
    inodes = []
    for p in ("/proc/net/tcp", "/proc/net/tcp6"):
        try:
            with open(p, "r") as f:
                next(f, None)
                for line in f:
                    parts = line.split()
                    if len(parts) < 10:
                        continue
                    local, state, inode = parts[1], parts[3], parts[9]
                    if state != "0A":
                        continue
                    try:
                        _addr, phex = local.rsplit(":", 1)
                        if int(phex, 16) == port:
                            inodes.append(inode)
                    except ValueError:
                        continue
        except OSError:
            continue
    return inodes


def adb_processes():
    pids = []
    for d in glob.glob("/proc/[0-9]*"):
        pid = d.rsplit("/", 1)[1]
        try:
            with open(d + "/comm", "r") as f:
                if f.readline().strip() == "adb":
                    pids.append(pid)
        except OSError:
            continue
    return pids


def hosts_owning_inodes(pids, inodes):
    if not inodes:
        return 0
    targets = {f"socket:[{i}]" for i in inodes}
    hit = set()
    for pid in pids:
        try:
            for fd in os.listdir(f"/proc/{pid}/fd"):
                try:
                    link = os.readlink(f"/proc/{pid}/fd/{fd}")
                except OSError:
                    continue
                if link in targets:
                    hit.add(pid)
        except OSError:
            continue
    return len(hit)


def check_adb_gate():
    procs = adb_processes()
    listen = tcp_listen_sockets(ADB_PORT)
    owner = hosts_owning_inodes(procs, listen)
    emit("adb_procs", len(procs))
    emit("loopback5037_listen", len(listen))
    emit("listener_adb_owners", owner)
    if len(procs) != 1 or len(listen) != 1 or owner != 1:
        raise GateError("adb server gate failed")


def parse_devices(listing, serial=CELL_SERIAL):
    matches = []
    for line in listing.replace("\r", "").splitlines():
        line = line.strip()
        if not line or line.startswith("List of devices"):
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        if parts[0] == serial:
            tid = ""
            for tok in parts[2:]:
                if tok.startswith("transport_id:"):
                    tid = tok.split(":", 1)[1]
            matches.append((parts[0], parts[1], tid))
    return matches


def cell_query_gate():
    listing = adb_host_request("host:devices-l")
    matches = parse_devices(listing)
    emit("cell_match", len(matches))
    if len(matches) != 1 or matches[0][1] != "device":
        raise GateError("cell transport gate failed")
    if not matches[0][2]:
        raise GateError("cell transport id missing")
    emit("cell_state", matches[0][1])


def section_host_reads():
    emit("stub_script", "present" if os.path.exists("/usr/local/bin/droidloom-sensors-stub.py") else "absent")
    unit_paths = (
        "/etc/systemd/system/droidloom-sensors-stub.service",
        "/usr/lib/systemd/system/droidloom-sensors-stub.service",
        "/etc/systemd/system/graphical.target.wants/droidloom-sensors-stub.service",
    )
    present = [p for p in unit_paths if os.path.lexists(p)]
    emit("stub_units_present", len(present))
    for cmd, key in (
        (["systemctl", "is-enabled", "droidloom-sensors-stub"], "stub_enabled"),
        (["systemctl", "is-active", "droidloom-sensors-stub"], "stub_active"),
        (["systemctl", "is-active", "iio-sensor-proxy"], "iio_active"),
    ):
        rc, out = run(cmd)
        emit(key, out or f"rc={rc}")
    dirp = "/var/lib/droidloom-sensors"
    emit("sensors_dir", "present" if os.path.isdir(dirp) else "absent")
    emit("sensors_sock", "present" if os.path.exists(dirp + "/sensors.sock") else "absent")
    try:
        st = os.stat(VENDOR_IMG)
        emit("vendor_bytes", st.st_size)
        h = hashlib.sha256()
        with open(VENDOR_IMG, "rb") as f:
            for chunk in iter(lambda: f.read(1024 * 1024), b""):
                h.update(chunk)
        emit("vendor_sha256", h.hexdigest())
    except OSError:
        emit("vendor_bytes", "na")
        emit("vendor_sha256", "na")
    pkg = read_json("/usr/share/droidloom/package.json") or {}
    emit("release", pkg.get("release", "na"))
    cell = read_json("/etc/droidloom/cell.json") or {}
    dirs = cell.get("android_runtime_directories", [])
    emit("cell_nproj", len(dirs) if isinstance(dirs, list) else "na")
    if isinstance(dirs, list):
        targets = {}
        exact = {}
        for item in dirs:
            if not isinstance(item, dict):
                continue
            src, dst = item.get("source"), item.get("target")
            targets[dst] = targets.get(dst, 0) + 1
            exact[(src, dst)] = exact.get((src, dst), 0) + 1
        emit("proj_ime_target", targets.get("/droidloom/ime", 0))
        emit("proj_ime_exact",
             exact.get(("/usr/lib/droidloom/current/ime", "/droidloom/ime"), 0))
        emit("proj_sensors_target", targets.get("/droidloom/sensors", 0))
        emit("proj_sensors_exact",
             exact.get(("/var/lib/droidloom-sensors", "/droidloom/sensors"), 0))


def section_cell_reads():
    check_adb_gate()
    cell_query_gate()
    for prop in ("sys.boot_completed", "ro.build.version.release",
                 "ro.build.version.sdk"):
        out = adb_shell(f"getprop {prop}").strip()
        emit("prop_" + prop.replace(".", "_"), out or "na")
    emit("default_input_method",
         adb_shell("settings get secure default_input_method").strip() or "na")
    ime_list = adb_shell("ime list -s -a").strip().splitlines()
    emit("ime_list_count", len([x for x in ime_list if x.strip()]))
    emit("ime_list", ",".join(x.strip() for x in ime_list if x.strip()) or "na")
    raw = adb_shell(IME_FILTER)
    for line in raw.replace("\r", "").splitlines():
        if len(line) <= 2000 and re.match(r"^[ \t]*(UserId=[0-9]+[ \t]*$|"
                                          r"(mCurMethodId|mSelectedMethodId|mSelectedImeId|"
                                          r"mSelectedInputMethodId|mCurId|mCurImeId)=)",
                                          line):
            print("RAWIME\t" + line)
    svc = adb_shell("service list | grep -c 'android.hardware.sensors.ISensors' || true")
    emit("cell_isensors_service", svc.strip() or "0")
    mgr = adb_shell("service list | grep -c 'ISensorManager' || true")
    emit("cell_isensormanager_service", mgr.strip() or "0")
    feat = adb_shell("pm list features | grep -c 'android.hardware.sensor\\.' || true")
    emit("cell_sensor_features", feat.strip() or "0")
    files_cmd = "".join(
        f'if [ -e "{p}" ]; then echo "present:{p}"; else echo "absent:{p}"; fi; '
        for p in SENSOR_VENDOR_FILES
    )
    out = adb_shell(files_cmd).replace("\r", "")
    present = [l.split(":", 1)[1] for l in out.splitlines() if l.startswith("present:")]
    emit("cell_vendor_files_present", f"{len(present)}/{len(SENSOR_VENDOR_FILES)}")
    for p in SENSOR_VENDOR_FILES:
        emit("cell_vendor_" + p.rsplit("/", 1)[1],
             "present" if f"present:{p}" in out.splitlines() else "absent")
    dmesg_cmd = ("if dmesg >/dev/null 2>&1; then echo dm=readable; "
                 "dmesg 2>/dev/null | grep -i -E 'sensors-droidloom|"
                 "android\\.hardware\\.sensors' | tail -20; else echo dm=unreadable; fi")
    dm = adb_shell(dmesg_cmd).replace("\r", "").splitlines()
    emit("cell_dmesg", dm[0] if dm else "empty")
    emit("cell_dmesg_matches", max(0, len(dm) - 1))
    for line in dm[1:]:
        print("RAWDMESG\t" + line[:400])


def selftest():
    import threading
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.bind(("127.0.0.1", 0))
    port = srv.getsockname()[1]
    srv.listen(8)
    payload = b"List of devices attached\n10.177.0.2:5555\tdevice product:x transport_id:7\n\n"

    def handle(conn):
        try:
            req = _recv_exact(conn, 4)
            n = int(req, 16)
            cmd = _recv_exact(conn, n).decode()
            if cmd == "host:devices-l":
                conn.sendall(b"OKAY" + ("%04x" % len(payload)).encode() + payload)
            elif cmd.startswith("host:transport:"):
                conn.sendall(b"OKAY")
                req = _recv_exact(conn, 4)
                n = int(req, 16)
                scmd = _recv_exact(conn, n).decode()
                if scmd.startswith("shell:"):
                    conn.sendall(b"OKAY" + b"ok\n")
            else:
                conn.sendall(b"FAIL" + b"0004nope")
        except Exception:
            pass
        finally:
            conn.close()

    def loop():
        for _ in range(4):
            c, _ = srv.accept()
            handle(c)
    t = threading.Thread(target=loop, daemon=True)
    t.start()
    listing = adb_host_request("host:devices-l", port=port)
    assert parse_devices(listing) == [("10.177.0.2:5555", "device", "7")], listing
    assert adb_shell("getprop sys.boot_completed", port=port) == "ok\n"
    srv.close()
    print("selftest=ok")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--section", choices=("pre", "main", "all"), default="all")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    try:
        if args.section in ("pre", "all"):
            section_pre()
        if args.section in ("main", "all"):
            section_host_reads()
            section_cell_reads()
    except GateError as e:
        emit("gate_error", str(e))
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
