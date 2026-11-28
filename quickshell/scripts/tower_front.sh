#!/usr/bin/env bash
# Brings an Android app to the front inside Waydroid's full UI, over adb (am start of its launcher activity).
# Not `waydroid app launch` / `app intent`: both set waydroid.active_apps to the app, which then gets its own window
# and anything opened after it another one. Waits up to 90 s for Android to boot (the session may just be starting).
# Every adb call has a timeout, and a failed one drops the connection: after a session restart the adb server can
# keep listing the old one as "device" while every command on it hangs.
# Usage: tower_front.sh <package>
set -uo pipefail

pkg="${1:?usage: $0 <package>}"
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/tower_front.lock"
flock -n 9 || exit 0   # one already waiting: it'll do it

end=$((SECONDS + 90))
while [ $SECONDS -lt $end ]; do
    ip=$(timeout 10 waydroid status 2>/dev/null | sed -n 's/^IP address:\s*//p')
    if [ -n "$ip" ]; then
        dev="$ip:5555"
        timeout 10 adb connect "$dev" >/dev/null 2>&1
        booted=$(timeout 8 adb -s "$dev" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
        if [ "$booted" = "1" ]; then
            activity=$(timeout 10 adb -s "$dev" shell cmd package resolve-activity --brief \
                       -c android.intent.category.LAUNCHER "$pkg" 2>/dev/null | tail -1 | tr -d '\r')
            case "$activity" in
                */*) timeout 10 adb -s "$dev" shell am start -n "$activity" >/dev/null 2>&1 && exit 0 ;;
            esac
        elif [ -z "$booted" ]; then
            timeout 10 adb disconnect "$dev" >/dev/null 2>&1   # no answer: drop it, connect fresh next round
        fi
    fi
    sleep 2
done
echo "tower_front.sh: couldn't start $pkg within 90 s" >&2
exit 1
