#!/bin/sh
# Run once from an isolated root-owned /tmp directory containing headless.sh,
# collect.awk, api-impl.jar, probe.apk and candidate-lib.so. Host owns cleanup.
set -eu
umask 077
[ "$(id -u)" = 0 ] || exit 64
case "$PWD" in /tmp/d383.????????????) ;; *) exit 64 ;; esac
[ "$(stat -c '%u:%a' .)" = 0:700 ] || exit 64
[ "$(head -n1 /proc/sys/kernel/random/boot_id)" = "$1" ] || exit 65
uid=$(ps -eo uid=,comm= | awk '$2 == "phoc" {print $1}')
case "$uid" in ''|0|*[!0-9]*) exit 65 ;; esac
socket=/run/user/$uid/wayland-0
[ -S "$socket" ] && [ "$(stat -c %u "$socket")" = "$uid" ] || exit 65
user=$(id -nu "$uid")
[ "$(id -u "$user")" = "$uid" ] || exit 65
impl=/opt/atl-arm64/lib/aarch64-linux-gnu/java/dex/android_translation_layer
[ "$2" = 38d5ac05389a039652e316377b512d044a59e89cbc3ad8deae6ad4b8344132f4 ] || exit 65
printf '%s  %s\n' 6a5ddd815abfd2d6241982a5a1d31e3c83551f8d6d39f1e8b89569bb092fb181 api-impl.jar \
    "$2" probe.apk "$3" headless.sh "$4" collect.awk \
    40eba90f32989cda5138142c88fa804a78c3316271f5a77ad36c5ccaafc390d9 candidate-lib.so | sha256sum -c - >&2
[ -r "$impl/framework-res.apk" ] && [ -r "$impl/natives/libtranslation_layer_main.so" ] || exit 65
mkdir -p res/framework-res work/run
ln -s "$impl/framework-res.apk" res/framework-res/
for file in "$impl"/natives/*.so "$impl"/ghax.jar "$impl"/gstub.jar; do
    [ -r "$file" ] || exit 65
    [ "$(basename "$file")" = libtranslation_layer_main.so ] && continue
    ln -s "$file" .
done
ln -s candidate-lib.so libtranslation_layer_main.so
chmod 755 res res/framework-res
chmod 644 headless.sh api-impl.jar probe.apk collect.awk candidate-lib.so
chown "$uid" work work/run
chmod 711 .
# No production session bus, HOME, real Wayland socket or WebView.
timeout -k 4 52 runuser -u "$user" -- env -i PATH=/usr/bin:/bin USER="$user" \
    HOME="$PWD/work" XDG_RUNTIME_DIR="$PWD/work/run" TMPDIR="$PWD/work" \
    sh -c 'exec dbus-run-session -- sh ./headless.sh 3>&1 >&2'
