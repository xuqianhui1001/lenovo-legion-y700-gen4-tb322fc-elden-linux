#!/bin/sh
# Runs inside the isolated QEMU guest from the work directory; no host QRTR bus,
# no tablet, no external network. Expects arms/{base,clear}/libssc.so.2, probe,
# and build-base/mocking/ssc_server/ssc-server (pressure-capable fixture).
set -eu
W=$(pwd)
export LC_ALL=C.UTF-8 G_MESSAGES_DEBUG=all PYTHONDONTWRITEBYTECODE=1
unset SSC_MOCK_DISABLE_RESPONSE
mkdir -p /tmp/logs
uname -a
ldd --version | head -1

run() {
    name=$1 arm=$2 sensor=$3 strict=$4
    rc=0
    (
        export LD_LIBRARY_PATH="$W/arms/$arm"
        if [ "$strict" = 1 ]; then export G_DEBUG=fatal-criticals; else unset G_DEBUG || :; fi
        exec timeout -k 1 30 "$W/build-base/mocking/ssc_server/ssc-server" "$W/probe $sensor"
    ) > "/tmp/logs/$name.log" 2>&1 || rc=$?
    log=/tmp/logs/$name.log
    crit=$(grep -c 'GLib-GObject-CRITICAL.*has no handler with id' "$log" || true)
    warn=$(grep -c 'GLib-GObject-WARNING' "$log" || true)
    rets=$(grep -c '^RETURN ' "$log" || true)
    echo "CASE $name arm=$arm sensor=$sensor strict=$strict rc=$rc crit=$crit warn=$warn returns=$rets"
    grep -E '^(START|TARGET|BEGIN|OPEN|LIVE|CLOSE|RETURN|DRAIN|END) ' "$log" || :
    grep -F 'GLib-GObject-CRITICAL' "$log" | head -2 || :
    grep -F 'CRITICAL' "$log" | head -2 || :
    if [ "$strict" = 0 ]; then
        [ "$rc" -eq 0 ] || { tail -30 "$log"; exit 20; }
        [ "$rets" -eq 3 ] || { tail -30 "$log"; exit 21; }
        grep -q '^LIVE raw=[1-9][0-9]* public=[1-9][0-9]*$' "$log" || { tail -30 "$log"; exit 22; }
        [ "$(grep -c '^LIVE raw=[1-9]' "$log")" = 2 ] || exit 23
        [ "$(grep -c '^END .*raw=0 public=0 events=0$' "$log")" = 2 ] || exit 24
        [ "$warn" -eq 0 ] || exit 25
        case $arm in
            base) [ "$crit" -eq 1 ] || { tail -30 "$log"; exit 26; } ;;
            clear) [ "$crit" -eq 0 ] || { tail -30 "$log"; exit 27; } ;;
            *) exit 28 ;;
        esac
    else
        case $arm in
            base)
                [ "$rc" -ne 0 ] || { tail -30 "$log"; exit 30; }
                [ "$rets" -eq 1 ] || { tail -30 "$log"; exit 31; }
                [ "$crit" -eq 1 ] || exit 32
                grep -q '^CLOSE n=2 ' "$log" || exit 33
                ! grep -q '^DRAIN ' "$log" || exit 34
                ! grep -q '^BEGIN cycle=2' "$log" || exit 35 ;;
            clear)
                [ "$rc" -eq 0 ] || { tail -30 "$log"; exit 36; }
                [ "$rets" -eq 3 ] || exit 37
                [ "$crit" -eq 0 ] || exit 38 ;;
            *) exit 39 ;;
        esac
    fi
}

n=0
for round in 1 2 3; do
    if [ "$round" = 2 ]; then
        order='clear base'
    else
        order='base clear'
    fi
    for sensor in pressure accelerometer; do
        for arm in $order; do
            run "$round-$arm-$sensor" "$arm" "$sensor" 0
            n=$((n + 1))
        done
    done
    for arm in $order; do
        run "$round-strict-$arm-pressure" "$arm" pressure 1
        n=$((n + 1))
    done
done
echo "PRESSURE_MOCK_CASES_PASS=$n"
