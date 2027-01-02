# lib-device-lock.sh — the SINGLE source of the tablet device lock.
#
# Source this and call device_lock_acquire() instead of copy-pasting the flock
# block into every device-touching script (the old pattern; see audit
# .pi/plans/2026-10-07-造轮子审计.md §1.2).
#
# Usage:
#   . "$(dirname "$0")/lib-device-lock.sh"   # from scripts/*.sh
#   . "$(dirname "$0")/scripts/lib-device-lock.sh"   # from root-level scripts
#   device_lock_acquire
#
# Env:
#   TAB / TABLET   ssh target (default root@192.168.7.1); TAB wins
#   DEVICE_LOCK    lock file path (default /tmp/elden-device-<tab>.lock)
#   LOCK_WAIT      seconds to wait for the lock (default 300)
#   DEVICE_LOCK_HELD=1  set by this function; nested callers skip re-locking
#
# The lock is held for the life of the calling shell (fd 9), so every child
# (ssh/fastboot/…) inherits it.
# device_lock_path — 锁文件路径的**唯一**计算口径。
# 存在的理由（PITFALLS #834，2026-12-04 实测）：`device/scripts/device-lock.sh` 旧实现用
#   `$(echo "$TAB" | tr -c 'A-Za-z0-9' '_')`，`echo` 的尾换行也被替换成下划线 ⇒ 得到
#   `/tmp/elden-device-root_192_168_7_1_.lock`，而本库用 `printf '%s'` 得到 `…_1.lock`。
#   两条路径 = 两把锁 ⇒ device-lock.sh 的持有者与 device-ctl/device-regression 完全**不互斥**
#   （`/tmp` 里两个锁文件同时存在即证据）。所以路径只许在这里算，别处一律调本函数。
device_lock_path() {
	_dlp_tab=${TAB:-${TABLET:-root@192.168.7.1}}
	printf '%s' "${DEVICE_LOCK:-/tmp/elden-device-$(printf '%s' "$_dlp_tab" | tr -c 'A-Za-z0-9' '_').lock}"
}

# 故障后的设备级隔离记录（persistent device quarantine）。
# 与 /tmp 锁不同，它落在用户状态目录，跨进程和重启都保留；PID 退出、锁后来
# 可取、超时都**不能**清除它，只能由显式操作（device-quarantine.sh clear）解除。
# 路径与 key 口径同锁：TAB（或 TABLET/默认）→ 非字母数字替成 `_`。
device_quarantine_dir() {
	printf '%s' "${DEVICE_QUARANTINE_DIR:-${XDG_STATE_HOME:-${HOME:-/nonexistent}/.local/state}/elden-device-quarantine}"
}

device_quarantine_key() {
	_dq_tab=${TAB:-${TABLET:-root@192.168.7.1}}
	printf '%s' "$_dq_tab" | tr -c 'A-Za-z0-9' '_'
}

device_quarantine_path() {
	printf '%s/%s.quarantine' "$(device_quarantine_dir)" "$(device_quarantine_key)"
}

# 只判存在（fail closed）：文件损坏、空、无权限也按隔离处理，不解析内容。
device_quarantine_active() {
	_dq_path=$(device_quarantine_path)
	[ -e "$_dq_path" ] || [ -L "$_dq_path" ]
}

# 拒绝本次设备访问；用于取锁前的硬门。输出固定，不泄露记录正文。
device_quarantine_check() {
	if device_quarantine_active; then
		echo "[lock] device quarantined — clear only after independent recovery ($(device_quarantine_path))" >&2
		return 1
	fi
	return 0
}

device_lock_acquire() {
	# 隔离门在最前：即使外层已持锁（DEVICE_LOCK_HELD=1，例如 dev-lease 传入），
	# 也不允许本入口继续访问设备。
	device_quarantine_check || exit 1
	[ "${DEVICE_LOCK_HELD:-0}" = 1 ] && return 0
	_dl_lock=$(device_lock_path)
	exec 9>>"$_dl_lock"
	flock -w "${LOCK_WAIT:-300}" 9 || {
		echo "[lock] device busy — another agent holds it" >&2
		exit 1
	}
	DEVICE_LOCK_HELD=1
	export DEVICE_LOCK_HELD
}
