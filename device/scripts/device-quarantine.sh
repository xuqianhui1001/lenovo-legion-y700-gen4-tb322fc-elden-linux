#!/bin/bash
# device-quarantine.sh — 持久化的设备故障隔离记录（按 TAB 目标）。
#
# 与 /tmp 内的 flock 不同：记录在用户状态目录（默认
# $HOME/.local/state/elden-device-quarantine），跨进程和重启都生效。
# PID 退出、锁后来可取、超时都不会解除；只有带原因的显式 clear 才移除。
#
# usage:
#   device/scripts/device-quarantine.sh status [--target TAB]
#   device/scripts/device-quarantine.sh set --reason TEXT [--target TAB]
#   device/scripts/device-quarantine.sh clear --reason TEXT [--target TAB]
#
# Env: TAB / TABLET（--target 优先），DEVICE_QUARANTINE_DIR 或 XDG_STATE_HOME/HOME。
set -euo pipefail
. "$(dirname "$0")/lib-device-lock.sh"

usage() { echo "usage: device-quarantine.sh status|set --reason TEXT|clear --reason TEXT [--target TAB]" >&2; exit 2; }

cmd=${1:-}
[ -n "$cmd" ] || usage
shift
reason=''
target=''
while [ $# -gt 0 ]; do
	case "$1" in
	--reason)
		[ $# -ge 2 ] || usage
		reason=$2; shift 2 ;;
	--target)
		[ $# -ge 2 ] || usage
		target=$2; shift 2 ;;
	-h|--help) usage ;;
	*) usage ;;
	esac
done
[ -n "$target" ] && TAB=$target
# 拒绝控制字符/多行，避免记录与审计行被注入。
if [ -n "$reason" ]; then
	case "$reason" in
	*$'\n'*|*$'\r'*|*$'\t'*) echo "device-quarantine.sh: reason 不能含换行或制表符" >&2; exit 2 ;;
	esac
fi
case "$cmd" in
	status) ;;
	set|clear) [ -n "$reason" ] || { echo "device-quarantine.sh: $cmd 需要 --reason TEXT" >&2; exit 2; } ;;
	*) usage ;;
esac

path=$(device_quarantine_path)
dir=$(device_quarantine_dir)

log_event() {
	[ -d "$dir" ] || return 0
	printf '%s\t%s\t%s\tuid=%s\t%s\n' "$(date -u +%FT%TZ)" "$1" "${TAB:-${TABLET:-root@192.168.7.1}}" "$(id -u)" "$reason" >>"$dir/events.log" 2>/dev/null || true
}

case "$cmd" in
status)
	if device_quarantine_active; then
		echo quarantine=set
		echo "path=$path"
		if [ -f "$path" ] && [ ! -L "$path" ] && [ -r "$path" ]; then
			sed -n '1,20p' "$path"
		else
			echo record=unreadable
		fi
	else
		echo quarantine=none
	fi ;;
set)
	umask 077
	if [ -L "$dir" ] || { [ -e "$dir" ] && [ ! -d "$dir" ]; }; then
		echo "device-quarantine.sh: 隔离目录非法: $dir" >&2; exit 1
	fi
	mkdir -p "$dir"
	tmp=$(mktemp "$dir/.tmp.XXXXXX")
	trap 'rm -f "$tmp"' EXIT
	printf 'target=%s\ntime=%s\nby=uid=%s\nreason=%s\n' \
		"${TAB:-${TABLET:-root@192.168.7.1}}" "$(date -u +%FT%TZ)" "$(id -u)" "$reason" >"$tmp"
	if ! ln "$tmp" "$path" 2>/dev/null; then
		echo quarantine=exists >&2
		exit 1
	fi
	rm -f "$tmp"
	trap - EXIT
	log_event set
	echo quarantine=set ;;
clear)
	if ! device_quarantine_active; then
		echo quarantine=absent >&2
		exit 1
	fi
	rm -f "$path"
	log_event clear
	echo quarantine=none ;;
esac
