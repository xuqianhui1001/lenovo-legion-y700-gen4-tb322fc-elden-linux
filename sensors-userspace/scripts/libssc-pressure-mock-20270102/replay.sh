#!/bin/bash
# Pack and boot an isolated no-network QEMU guest for the pressure mock A/B.
# Required env:
#   WORK        prepared work directory from prepare.sh (also holds guest root)
#   KERNEL      host vmlinuz path for the private QEMU kernel
#   GUEST_ROOT  template minimal rootfs (python3/gi/libqrtr + qrtr.ko) to copy
# Output: $WORK/serial.txt, asserts JOB_RC=0 and PRESSURE_MOCK_CASES_PASS=18.
set -euo pipefail
export LC_ALL=C.UTF-8
sc=$(cd "$(dirname "$0")" && pwd)
work=$(realpath "${WORK:?prepared work directory}")
kernel=$(realpath "${KERNEL:?QEMU kernel image}")
template=$(realpath "${GUEST_ROOT:?minimal guest rootfs template}")
r=$work/guest/root
rm -rf "$work/guest"
mkdir -p "$work/guest"
cp -a "$template" "$r"
mkdir -p "$r$work/arms/base" "$r$work/arms/clear" "$r$work/build-base"
cp "$work/build-base/src/libssc.so.2" "$r$work/arms/base/libssc.so.2"
cp "$work/build-clear/src/libssc.so.2" "$r$work/arms/clear/libssc.so.2"
cp "$work/probe" "$r$work/probe"
cp -a "$work/build-base/mocking" "$r$work/build-base/mocking"
cp "$sc/job.sh" "$r/job"
chmod +x "$r/job"
if [[ -f $template/init ]]; then
    cp "$template/init" "$r/init"
else
    printf '%s\n' \
        '#!/bin/sh' \
        '/bin/busybox --install -s /bin' \
        'export PATH=/usr/bin:/bin HOME=/root LANG=C.UTF-8 PYTHONDONTWRITEBYTECODE=1' \
        'mount -t proc proc /proc; mount -t sysfs sysfs /sys; mount -t devtmpfs devtmpfs /dev' \
        'mkdir -p /dev/shm; mount -t tmpfs tmpfs /dev/shm; ulimit -c 0' \
        'insmod /qrtr.ko || poweroff -f' \
        'cd "$(head -1 /dir)" || poweroff -f' \
        '/bin/sh -e /job; printf "\\nJOB_RC=%s\\n" "$?"; poweroff -f' > "$r/init"
fi
chmod +x "$r/init"
printf '%s\n' "$work" > "$r/dir"
(cd "$r"; find . -print0 | cpio -o -0 -H newc --quiet | zstd -T2 -1 -qf -o "$work/guest/vm.zst")
timeout 280 qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 2 -m 1536 \
    -nodefaults -nic none -no-reboot -display none -serial stdio \
    -kernel "$kernel" -initrd "$work/guest/vm.zst" \
    -append 'console=ttyS0 quiet panic=-1 loglevel=3' < /dev/null | tr -d '\r' > "$work/serial.txt"
grep -E '^(CASE|PRESSURE_MOCK_CASES_PASS|JOB_RC)' "$work/serial.txt"
grep -qx 'JOB_RC=0' "$work/serial.txt"
grep -qx 'PRESSURE_MOCK_CASES_PASS=18' "$work/serial.txt"
