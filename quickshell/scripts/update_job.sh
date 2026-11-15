#!/usr/bin/env bash
# scripts/update_job.sh
# One paru job for the launcher's updates tab, run in its own user unit (systemd-run) so a Quickshell reload or crash
# can't kill pacman mid-transaction. Quickshell follows LOG and reattaches after a reload.
#
#   update_job.sh LOG FIFO paru-args...
#
# The sudo password arrives once through FIFO (made 0600 by Quickshell), is kept in an unexported variable, checked
# with sudo -k -v, then piped into paru's first sudo (--sudoflags -S); sudo's timestamp covers paru's later calls.
# It never reaches argv, the environment or the log. Marker lines for Quickshell start with "::qs::".
set -u
log="$1" fifo="$2"
shift 2

exec >>"$log" 2>&1
echo "::qs:: start $(date -Iseconds) paru $*"

pw=""
if ! IFS= read -r -t 60 pw <>"$fifo"; then
    rm -f -- "$fifo"
    echo "no password arrived"
    echo "::qs:: exit 4"
    exit 4
fi
rm -f -- "$fifo"

if ! printf '%s\n' "$pw" | sudo -S -k -p '' -v 2>/dev/null; then
    pw=""
    echo "::qs:: badpw"
    exit 3
fi

printf '%s\n' "$pw" | paru "$@" --noconfirm --sudoloop --sudoflags -S
rc=$?
pw=""
echo "::qs:: exit $rc"
exit "$rc"
