#!/usr/bin/env python3
"""elden-gpt-guard.py — LUN0 分区表护栏（18 项双系统布局，2027-01-02 定 canonical）。

为什么存在：
  * 12-18 安卓恢复会话全量线刷把 LUN0 GPT 换回原厂 16 项（userdata 扩到盘尾）并覆盖
    了当时的 linux17 根（device/reports/android-linux-destroyed-20261218.md）。
  * 12-18 曾临时写入 Denial 16 项（`denial` 386 GiB + 64 GiB userdata），但 12-19 起设备
    已回到 18 项双系统布局；12-25 重部署与 2027-01-02 现场只读复核均为 18 项：
    `super` 22 GiB / `userdata` 256.75 GiB / `linux17` 193 GiB @73277435..123871226 /
    `rawdump` / `pstoredump` / `pstoreblk`。Denial 16 项只留历史，不再作为 canonical。
  * canonical 表在 device/assets/gpt-dual18/（SHA256SUMS 固定，2027-01-02 现场读回）。
  * 本脚本 = 机检护栏：把设备读回的 LUN0 主/备表与 canonical 比对；几何/标识/条数不一致
    就非零退出，并列出「缺了谁/多了谁/几何变了」；`_a`/`_b` 分区的 A/B 属性字节（entry
    byte6）会随切槽/ABL 写成功位变化，只作提示，不判 DRIFT。
    `--restore` 用 linux-gpt-apply.sh 写回 canonical（高风险写表，需显式 --apply）。

判据（三态）：
  0 = PASS      主/备表已解析、CRC 有效，条目的几何/类型/GUID/静态属性与 canonical 一致
  1 = DRIFT     可解析，但与 canonical 有差异（列出 missing/added/changed）
  2 = ERROR     读不到/长度不对/CRC 坏/参数错（不当作 PASS）

用法：
  Android/scripts/elden-gpt-guard.py --self-test
  Android/scripts/elden-gpt-guard.py check --main F --backup F
  Android/scripts/elden-gpt-guard.py check --edl [--enter-edl] [--serial SN]
  Android/scripts/elden-gpt-guard.py list --main F
  Android/scripts/elden-gpt-guard.py restore --enter-edl --apply
"""
import argparse
import hashlib
import importlib.util
import os
import shutil
import subprocess
import sys
import shutil
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
CANON_DIR = os.path.join(ROOT, "device", "assets", "gpt-dual18")
SECTOR = 4096
LOADER_DEFAULT = os.environ.get("LOADER") or os.path.join(ROOT, "device", "backup", "fw", "tb322fc-edl", "xbl_s_devprg_ns.melf")
QDL_DEFAULT = os.environ.get("QDL") or shutil.which("qdl") or ""


def load_gptsurg():
    p = os.path.join(HERE, "gpt-surgery-tb322fc.py")
    spec = importlib.util.spec_from_file_location("gptsurg", p)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def sha(b):
    return hashlib.sha256(b).hexdigest()


def canon_paths(cdir):
    return (os.path.join(cdir, "gpt0_main0.bin"),
            os.path.join(cdir, "gpt0_backup0.bin"))


def load_canonical(cdir):
    mp, bp = canon_paths(cdir)
    if not (os.path.isfile(mp) and os.path.isfile(bp)):
        raise FileNotFoundError(f"canonical GPT 缺失：{mp} / {bp}")
    main = open(mp, "rb").read()
    back = open(bp, "rb").read()
    sums = {}
    sp = os.path.join(cdir, "SHA256SUMS")
    if os.path.isfile(sp):
        for line in open(sp):
            parts = line.split()
            if len(parts) == 2:
                sums[os.path.basename(parts[1])] = parts[0]
        for name, data in (("gpt0_main0.bin", main), ("gpt0_backup0.bin", back)):
            if name in sums and sums[name] != sha(data):
                raise ValueError(f"canonical SHA256SUMS 不匹配：{name}")
    return main, back


def parse_table(main, back):
    """返回 (entries_main, entries_back, note) 或抛 ValueError（不可信读回）。"""
    g = load_gptsurg()
    if len(main) < 6 * SECTOR:
        raise ValueError(f"主表长度不足（{len(main)} B < {6*SECTOR}）")
    hdr = g.parse_header(main, SECTOR)
    if not g.check_header_crc(hdr):
        raise ValueError("主表头 CRC 无效")
    if len(back) < 4 * SECTOR + 92:
        raise ValueError(f"备表长度不足（{len(back)} B）")
    bh = g.parse_header(back, 4 * SECTOR)
    if not g.check_header_crc(bh):
        raise ValueError("备表头 CRC 无效")
    import binascii
    # 主表镜像里条目在 LBA ent_lba；备表镜像（20 KiB）里条目固定从偏移 0 开始、头在 4*SECTOR
    for tag, buf, base, h in (("主表", main, hdr["ent_lba"] * SECTOR, hdr),
                              ("备表", back, 0, bh)):
        blk = buf[base: base + h["nents"] * h["entsz"]]
        if len(blk) != h["nents"] * h["entsz"]:
            raise ValueError(f"{tag} 条目区不完整")
        if (binascii.crc32(blk) & 0xFFFFFFFF) != h["entries_crc"]:
            raise ValueError(f"{tag} 条目 CRC 无效")
    em = g.parse_entries(main, hdr["ent_lba"], hdr["nents"], hdr["entsz"])
    eb = g.parse_entries(back, 0, bh["nents"], bh["entsz"])
    return [e for e in em if e], [e for e in eb if e], hdr, bh


SLOT_ATTR_MASK = 0xFF << 48  # entry flags 的 byte6（active/successful/unbootable/tries）


def _is_slot_part(name):
    return name.endswith("_a") or name.endswith("_b")


def _norm_flags(e):
    """槽后缀分区的 A/B 属性字节由 ABL/切槽维护，不参与 canonical 静态比对。"""
    if _is_slot_part(e["name"]):
        return e["flags"] & ~SLOT_ATTR_MASK
    return e["flags"]


def fmt_entries(ents):
    return {e["name"]: (e["idx"], e["first"], e["last"], str(e["type"]), str(e["part_guid"]),
                         _norm_flags(e)) for e in ents}


def hdr_key(h):
    return (h["first_usable"], h["last_usable"], bytes(h["disk_guid"]), h["nents"], h["entsz"])


def slot_attr_note(ents, cents):
    """列出槽后缀分区 byte6 与 canonical 的差异（仅提示，不算漂移）。"""
    cmap = {e["name"]: e for e in cents}
    out = []
    for e in ents:
        c = cmap.get(e["name"])
        if c and _is_slot_part(e["name"]) and e["flags"] != c["flags"]:
            out.append(f"{e['name']}: flags={e['flags']:#x} (canonical {c['flags']:#x})")
    return out


def check_bytes(main, back, cdir=CANON_DIR):
    """返回 (rc, lines)。0 PASS / 1 DRIFT / 2 ERROR。"""
    lines = []
    try:
        cmain, cback = load_canonical(cdir)
    except Exception as e:
        return 2, [f"ERROR canonical: {e}"]
    if main is None or back is None:
        return 2, ["ERROR 缺主表或备表读回"]
    try:
        me, be, hdr, bh = parse_table(main, back)
        cme, cbe, chdr, cbh = parse_table(cmain, cback)
    except Exception as e:
        return 2, [f"ERROR 读回不可信：{e}"]

    lines.append(f"主表 sha={sha(main)}" + ("  == canonical" if sha(main) == sha(cmain) else "  != canonical"))
    lines.append(f"备表 sha={sha(back)}" + ("  == canonical" if sha(back) == sha(cback) else "  != canonical"))
    cm, cb = fmt_entries(cme), fmt_entries(cbe)
    m, b = fmt_entries(me), fmt_entries(be)
    hdr_ok = (hdr_key(hdr) == hdr_key(chdr) and hdr_key(bh) == hdr_key(cbh))
    if hdr_ok and m == cm and b == cb:
        for tag, ents in (("主表", me), ("备表", be)):
            notes = slot_attr_note(ents, cme if tag == "主表" else cbe)
            if notes:
                lines.append(f"{tag} 槽属性字节差异（ABL/切槽写入，非漂移）：" + "; ".join(notes))
        lines.append(f"PASS：LUN0 主/备表布局与 canonical 一致（{len(me)} 项）")
        return 0, lines

    # 允许「主表对但备表旧」这类：按条目 diff 报告
    if not hdr_ok:
        lines.append(f"header changed: main={hdr_key(hdr)} backup={hdr_key(bh)} "
                     f"canonical=({hdr_key(chdr)}, {hdr_key(cbh)})")
    for tag, cand, want in (("主表", m, cm), ("备表", b, cb)):
        miss = sorted(set(want) - set(cand))
        add = sorted(set(cand) - set(want))
        chg = []
        for n in sorted(set(cand) & set(want)):
            if cand[n] != want[n]:
                if cand[n][1:3] != want[n][1:3]:
                    chg.append(f"{n}: {cand[n][1]}..{cand[n][2]} -> {want[n][1]}..{want[n][2]}")
                else:
                    chg.append(f"{n}: idx/type/guid/static-flags 不同")
        if miss:
            lines.append(f"{tag} missing({len(miss)}): {', '.join(miss)}")
        if add:
            lines.append(f"{tag} extra({len(add)}): {', '.join(add)}")
        if chg:
            lines.append(f"{tag} changed({len(chg)}): " + "; ".join(chg))
        if not (miss or add or chg):
            lines.append(f"{tag} 条目集合一致，但头元数据不同（可能 CRC/头字段差异）")
    lines.append("DRIFT：LUN0 分区表已偏离 canonical（18 项双轨护栏报警）")
    return 1, lines


def find_loader():
    if os.path.isfile(LOADER_DEFAULT):
        return LOADER_DEFAULT
    alt = os.path.join(ROOT, "device", "backup", "official-rom-15.10.259", "xbl_s_devprg_ns.melf")
    return alt


def read_edl(enter_edl=False, serial=None, main_out=None, back_out=None):
    serial = serial or os.environ.get("ELDEN_SERIAL") or ""
    qdl = os.environ.get("QDL", QDL_DEFAULT)
    loader = os.environ.get("LOADER", find_loader())
    if not qdl or not os.access(qdl, os.X_OK):
        raise RuntimeError(f"qdl 不可执行：{qdl or '（设 QDL= 或放进 PATH）'}")
    if not os.path.isfile(loader):
        raise RuntimeError(f"loader 不存在：{loader}")
    if enter_edl:
        fb = ["fastboot"] + (["-s", serial] if serial else []) + ["oem", "edl"]
        r = subprocess.run(["timeout", "-k", "5", "20"] + fb, capture_output=True, text=True)
        if r.returncode != 0:
            raise RuntimeError(f"fastboot oem edl 失败 rc={r.returncode}: {r.stderr.strip()}")
        import time
        for _ in range(12):
            time.sleep(1)
            l = subprocess.run(["lsusb"], capture_output=True, text=True)
            if "05c6:9008" in l.stdout:
                break
        else:
            raise RuntimeError("等不到 EDL 9008")
    # canonical backup_lba 123871231 -> 备表 entries 起点 123871227，读 5 扇区（entries 4 + header 1）
    main_f = main_out or tempfile.mktemp(suffix=".main0.bin")
    back_f = back_out or tempfile.mktemp(suffix=".backup0.bin")
    cmd = ["timeout", "-k", "10", "120", qdl, "-s", "ufs", "-R", loader,
           "read", "0/0+6", main_f, "read", "0/123871227+5", back_f]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(f"qdl read 失败 rc={r.returncode}: {r.stdout[-300:]} {r.stderr[-300:]}")
    return open(main_f, "rb").read(), open(back_f, "rb").read()


def cmd_check(a):
    if a.edl:
        try:
            main, back = read_edl(enter_edl=a.enter_edl, serial=a.serial)
        except Exception as e:
            print(f"ERROR EDL 读回失败：{e}", file=sys.stderr)
            return 2
    else:
        if not (a.main and a.backup):
            print("ERROR 需要 --main/--backup 或 --edl", file=sys.stderr)
            return 2
        try:
            main = open(a.main, "rb").read()
            back = open(a.backup, "rb").read()
        except Exception as e:
            print(f"ERROR 读文件失败：{e}", file=sys.stderr)
            return 2
    rc, lines = check_bytes(main, back, a.canonical)
    for l in lines:
        print(l)
    return rc


def cmd_list(a):
    g = load_gptsurg()
    main = open(a.main, "rb").read()
    hdr = g.parse_header(main, SECTOR)
    ents = g.parse_entries(main, hdr["ent_lba"], hdr["nents"], hdr["entsz"])
    print(f"nents={hdr['nents']} first_usable={hdr['first_usable']} last_usable={hdr['last_usable']} sha={sha(main)}")
    for e in ents:
        if e:
            print(f"  [{e['idx']:2d}] {e['name']:18s} {e['first']:>10d}..{e['last']:<10d} "
                  f"({(e['last']-e['first']+1)*SECTOR/2**30:.3f} GiB) flags={e['flags']:#x}")
    return 0


def cmd_restore(a):
    mp, bp = canon_paths(a.canonical)
    cmd = [os.path.join(HERE, "linux-gpt-apply.sh"), "--lun", "0", "--gpt", mp, "--backup", bp]
    if a.enter_edl:
        cmd.append("--enter-edl")
    cmd.append("--apply" if a.apply else "--dry-run")
    print("+", " ".join(cmd))
    return subprocess.run(cmd).returncode


def self_test(cdir=CANON_DIR):
    import binascii
    ok = True
    cmain, cback = load_canonical(cdir)
    g = load_gptsurg()
    cases = []
    # 正例
    cases.append(("canonical", 0, cmain, cback))

    def valid_rewrite(buf, is_backup, mutator):
        """按 mutator(e) -> raw|None 改条目并重算条目/头 CRC。"""
        hdr = g.parse_header(buf, 4 * SECTOR if is_backup else SECTOR)
        base = 0 if is_backup else hdr["ent_lba"] * SECTOR
        ents = g.parse_entries(buf, 0 if is_backup else hdr["ent_lba"], hdr["nents"], hdr["entsz"])
        blk = bytearray(hdr["nents"] * hdr["entsz"])
        for e in ents:
            if not e:
                continue
            raw = mutator(e)
            if raw is not None:
                blk[e["idx"] * hdr["entsz"]:(e["idx"] + 1) * hdr["entsz"]] = raw
        crc = binascii.crc32(bytes(blk)) & 0xFFFFFFFF
        out = bytearray(buf)
        out[base: base + len(blk)] = blk
        if is_backup:
            out[4 * SECTOR:4 * SECTOR + 92] = g.build_primary_header(
                hdr["cur_lba"], 1, hdr["first_usable"], hdr["last_usable"], hdr["disk_guid"],
                hdr["ent_lba"], hdr["nents"], hdr["entsz"], crc)
        else:
            out[SECTOR:SECTOR + 92] = g.build_primary_header(
                hdr["cur_lba"], hdr["backup_lba"], hdr["first_usable"], hdr["last_usable"],
                hdr["disk_guid"], hdr["ent_lba"], hdr["nents"], hdr["entsz"], crc)
        return bytes(out)

    # 构造「合法但漂移」的表：删掉 pstoreblk 并重算 CRC（模拟 stock GPT 覆盖后的读回）
    def drop_pstore(e):
        return None if e["name"] == "pstoreblk" else e["raw"]

    drift_m = valid_rewrite(cmain, False, drop_pstore)
    drift_b = valid_rewrite(cback, True, drop_pstore)
    cases.append(("drop-pstoreblk", 1, drift_m, drift_b))
    cases.append(("main-only-drift", 1, drift_m, cback))

    # 正例：槽后缀分区 byte6 变化（切槽/ABL 写 success 位）按静态布局算 PASS
    import struct
    def toggle_slot_attr(e):
        if e["name"] != "vbmeta_system_a":
            return e["raw"]
        raw = bytearray(e["raw"])
        flags = struct.unpack_from("<Q", raw, 48)[0] ^ (0x40 << 48)
        struct.pack_into("<Q", raw, 48, flags)
        return bytes(raw)

    slot_m = valid_rewrite(cmain, False, toggle_slot_attr)
    slot_b = valid_rewrite(cback, True, toggle_slot_attr)
    cases.append(("slot-attr-toggle", 0, slot_m, slot_b))

    # 阴性：篡改 entry 但不重算 CRC → ERROR（读回不可信，不判 PASS/DRIFT）
    bad = bytearray(cmain)
    hdr = g.parse_header(bytes(bad), SECTOR)
    ents = g.parse_entries(bytes(bad), hdr["ent_lba"], hdr["nents"], hdr["entsz"])
    di = next(e for e in ents if e and e["name"] == "linux17")
    off = hdr["ent_lba"] * SECTOR + di["idx"] * 128 + 40
    struct.pack_into("<Q", bad, off, di["last"] - 1)
    cases.append(("bad-entries-crc", 2, bytes(bad), cback))
    # 空/截断 → ERROR
    cases.append(("empty", 2, b"", b""))
    cases.append(("truncated", 2, cmain[:100], cback[:100]))
    for name, want, m, b in cases:
        rc, lines = check_bytes(m, b, cdir)
        good = (rc == want)
        ok &= good
        print(f"[selftest] {name:22s} want={want} got={rc} {'OK' if good else 'FAIL'} :: {lines[-1] if lines else ''}")
    print("selftest:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--canonical", default=CANON_DIR)
    sub = ap.add_subparsers(dest="cmd")

    c = sub.add_parser("check")
    c.add_argument("--main")
    c.add_argument("--backup")
    c.add_argument("--edl", action="store_true")
    c.add_argument("--enter-edl", action="store_true")
    c.add_argument("--serial", default=os.environ.get("ELDEN_SERIAL") or "")
    c.add_argument("--canonical", default=None)

    l = sub.add_parser("list")
    l.add_argument("--main", required=True)

    r = sub.add_parser("restore")
    r.add_argument("--enter-edl", action="store_true")
    r.add_argument("--apply", action="store_true")
    r.add_argument("--canonical", default=None)

    a = ap.parse_args()
    if a.self_test:
        return self_test(a.canonical)
    if a.cmd == "check":
        if a.canonical is None:
            a.canonical = CANON_DIR
        return cmd_check(a)
    if a.cmd == "list":
        return cmd_list(a)
    if a.cmd == "restore":
        if a.canonical is None:
            a.canonical = CANON_DIR
        return cmd_restore(a)
    ap.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
