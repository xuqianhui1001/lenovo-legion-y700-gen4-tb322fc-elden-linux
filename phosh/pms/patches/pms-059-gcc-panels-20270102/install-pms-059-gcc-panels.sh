#!/bin/sh
# Device-side install/check/restore helper for a self-built
# phosh-mobile-settings 0.59.0 with gcc-panels=true.
# Follows PITFALLS #654: dpkg-divert + apt-mark hold + readback.
#
# Usage (run on the device as root):
#   sh install-pms-059-gcc-panels.sh --check
#   sh install-pms-059-gcc-panels.sh --install /tmp/phosh-mobile-settings.new
#   sh install-pms-059-gcc-panels.sh --restore
#
# Never run automatically by offline preparation; this file is a replayable
# recipe for a later, separately authorized device window.
set -eu

BIN=/usr/bin/phosh-mobile-settings
DIST=$BIN.dpkg-dist
PKG=phosh-mobile-settings
DIVERT_PKG=elden-pms-gcc-panels-override
STOCK_SHA=765a0acfe356be9d66ed6e93ae25fc46b2191ebe151bcab70c26ca499d2a7a77
MARK=/usr/local/share/elden-pms-059-gcc-panels.txt

say() { printf '%s\n' "$*"; }
die() { printf '!! %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "需要 root"

sha_of() { sha256sum "$1" | cut -d' ' -f1; }

check() {
    say "== 现状"
    if [ -e "$BIN" ]; then
        say "    $BIN = $(sha_of "$BIN") ($(stat -c%s "$BIN") B)"
    else
        say "    $BIN 不存在"
    fi
    if [ -e "$DIST" ]; then
        say "    $DIST = $(sha_of "$DIST") ($(stat -c%s "$DIST") B)"
    else
        say "    $DIST 不存在"
    fi
    if dpkg-divert --list 2>/dev/null | grep -q "$DIVERT_PKG"; then
        say "    divert: 已在位 ($DIVERT_PKG)"
    else
        say "    divert: 缺失"
    fi
    if apt-mark showhold 2>/dev/null | grep -qx "$PKG"; then
        say "    hold: 已在位"
    else
        say "    hold: 缺失"
    fi
    if [ -f "$MARK" ]; then
        say "    marker: $(cat "$MARK")"
    fi
}

install_one() {
    src=$1
    [ -f "$src" ] || die "找不到 $src"
    [ "$(sha_of "$src")" != "$STOCK_SHA" ] || die "传入的是 Debian 原件，拒绝安装"
    if ! dpkg-divert --list 2>/dev/null | grep -q "$DIVERT_PKG"; then
        say "== 建立 divert（发行版原件 -> $DIST）"
        dpkg-divert --package "$DIVERT_PKG" --divert "$DIST" --rename "$BIN"
    fi
    say "== 安装自编件（临时名+mv，避免覆盖运行中 inode）"
    install -m 0755 -o root -g root "$src" "$BIN.new"
    mv -f "$BIN.new" "$BIN"
    say "== hold $PKG"
    apt-mark hold "$PKG" >/dev/null
    mkdir -p "$(dirname "$MARK")"
    printf '%s  %s\n' "$(sha_of "$BIN")" "$(basename "$src")" > "$MARK"
    say "== 读回"
    check
    say "    gcc-panels 特征串计数: $(strings "$BIN" | grep -c 'CcWifiPanel' || true)"
    say ""
    say "重启 pms 后验证：pkill -TERM -x phosh-mobile-se; 再走 Wi-Fi Settings 入口"
}

restore() {
    say "== 撤销 hold/divert，恢复 Debian 原件并读回"
    apt-mark unhold "$PKG" >/dev/null 2>&1 || true
    if dpkg-divert --list 2>/dev/null | grep -q "$DIVERT_PKG"; then
        rm -f "$BIN"
        dpkg-divert --package "$DIVERT_PKG" --divert "$DIST" --rename --remove "$BIN"
    fi
    rm -f "$MARK" "$BIN.new"
    check
    if [ -e "$BIN" ]; then
        got=$(sha_of "$BIN")
        [ "$got" = "$STOCK_SHA" ] && say "    stock sha: PASS ($got)" || say "    stock sha: FAIL ($got != $STOCK_SHA)"
    fi
    if dpkg-divert --list 2>/dev/null | grep -q "$BIN"; then
        say "    divert readback: still present"
    else
        say "    divert readback: none"
    fi
    if apt-mark showhold 2>/dev/null | grep -qx "$PKG"; then
        say "    hold readback: still held"
    else
        say "    hold readback: none"
    fi
    dpkg -V "$PKG"; say "    dpkg -V rc=$? (0 = matches package)"
}

case "${1:-}" in
    --install) shift; install_one "${1:?需要文件路径}" ;;
    --restore) restore ;;
    --check|"") check ;;
    *) die "用法: $0 --check | --install <file> | --restore" ;;
esac
