#!/usr/bin/env bash
# Hides a desktop entry from every launcher via ~/.local/share/applications/<id>.desktop with NoDisplay=true
# (a user entry shadows the system one). A system entry is copied there, keeping MimeType so xdg-open still works;
# an existing user entry is edited in place.
# Usage: hide_app.sh <desktop id>...   |   hide_app.sh --unhide <desktop id>...
set -euo pipefail

user_apps="$HOME/.local/share/applications"
marker="# Hidden copy made by hide_app.sh; delete this file to unhide"
mkdir -p "$user_apps"

unhide=false
if [ "${1:-}" = "--unhide" ]; then
    unhide=true
    shift
fi
[ $# -gt 0 ] || { echo "usage: $0 [--unhide] <desktop id>..." >&2; exit 2; }

find_system_entry() {
    local dir
    for dir in /var/lib/flatpak/exports/share/applications /usr/local/share/applications /usr/share/applications; do
        [ -f "$dir/$1.desktop" ] && { echo "$dir/$1.desktop"; return; }
    done
    return 1
}

# Sets NoDisplay=true in the [Desktop Entry] group only, leaving action groups alone.
set_nodisplay() {
    awk '
        /^\[/ { if (main && !done) { print "NoDisplay=true"; done = 1 } main = ($0 == "[Desktop Entry]") }
        main && /^NoDisplay=/ { if (!done) { print "NoDisplay=true"; done = 1 } next }
        { print }
        END { if (main && !done) print "NoDisplay=true" }
    '
}

for id in "$@"; do
    target="$user_apps/$id.desktop"
    # A linked entry (e.g. one kept in dotfiles) is edited where it lives, keeping the link.
    [ -L "$target" ] && target="$(readlink -f "$target")"

    if $unhide; then
        if [ ! -f "$target" ]; then
            echo "not hidden: $id" >&2
        elif [ "$(head -1 "$target")" = "$marker" ]; then
            rm "$target"
            echo "unhidden: $id"
        else
            sed -i '/^NoDisplay=true$/d' "$target"
            echo "unhidden: $id (kept your own entry)"
        fi
        continue
    fi

    if [ -f "$target" ]; then
        src="$target"
        header=""
    else
        src="$(find_system_entry "$id")" || { echo "not found: $id" >&2; continue; }
        header="$marker"
    fi
    { [ -n "$header" ] && echo "$header"; set_nodisplay < "$src"; } > "$target.tmp"
    mv "$target.tmp" "$target"
    echo "hidden: $id"
done
