#!/usr/bin/env bash
# scripts/fetch_holidays.sh
# Fetches and parses holiday ICS file, outputs YYYY-MM-DD|Holiday Name per line.
# A failed fetch keeps the old cache; exits non-zero only when there is nothing to parse.

URL="$1"
CACHE_FILE="$2"
CACHE_DIR="$(dirname "$CACHE_FILE")"

mkdir -p "$CACHE_DIR"

# Refetch if file doesn't exist or is older than 7 days
if [ ! -f "$CACHE_FILE" ] || [ -n "$(find "$CACHE_FILE" -mtime +7)" ]; then
    tmp="$(mktemp "$CACHE_FILE.XXXXXX")"
    if curl -sS --fail --max-time 15 -o "$tmp" "$URL" && grep -q "BEGIN:VCALENDAR" "$tmp"; then
        mv "$tmp" "$CACHE_FILE"
        echo "FETCHED" >&2
    else
        rm -f "$tmp"
        echo "FETCH FAILED, using cache" >&2
    fi
else
    echo "CACHED" >&2
fi

[ -f "$CACHE_FILE" ] || exit 1

# Parse VEVENT blocks — all years
awk '
    { sub(/\r$/, "") }
    /^BEGIN:VEVENT/ { in_event=1; dtstart=""; summary="" }
    /^END:VEVENT/ {
        if (in_event && dtstart != "" && summary != "") {
            print dtstart "|" summary
        }
        in_event=0
    }
    in_event && /^DTSTART/ {
        val = substr($0, index($0, ":") + 1)
        gsub(/[^0-9]/, "", val)
        if (length(val) >= 8) {
            dtstart = substr(val,1,4) "-" substr(val,5,2) "-" substr(val,7,2)
        }
    }
    in_event && /^SUMMARY/ {
        summary = substr($0, index($0, ":") + 1)
    }
' "$CACHE_FILE" | sort
