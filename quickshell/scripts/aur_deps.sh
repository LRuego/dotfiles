#!/usr/bin/env bash
# scripts/aur_deps.sh
# The AUR packages paru would also build for TARGETS, for the launcher's review step: every depends, makedepends and
# checkdepends that isn't installed (pacman -T, provides included) and isn't in the official repos, followed down
# through the AUR. Prints one line per package, in the order they were found:
#
#   ::dep <name>\t<first package that needs it>\t<targets it's built for, comma-separated>
#   ::error <message>       the AUR couldn't be asked; nothing after it
#
#   aur_deps.sh TARGET...
set -u -o pipefail
rpc="https://aur.archlinux.org/rpc/v5"

declare -A target   # target -> 1
declare -A known    # dependency name -> AUR package it resolved to, or "-" when it isn't an AUR package to build
declare -A parents  # AUR dependency -> space-separated packages that need it
order=()
for t in "$@"; do target[$t]=1; known[$t]=$t; done

aur() {
    curl -sS --fail --max-time 20 "$rpc/$1"
}

fail() {
    echo "::error couldn't reach the AUR"
    exit 1
}

uri() {
    jq -rn --arg s "$1" '$s|@uri'
}

queue=("$@")
while [ ${#queue[@]} -gt 0 ]; do
    query=""
    for p in "${queue[@]}"; do query+="arg[]=$(uri "$p")&"; done
    info=$(aur "info?$query") || fail
    next=()
    while IFS=$'\t' read -r pkg dep; do
        [ -n "$dep" ] || continue
        name=${dep%%[<>=]*}
        if [ -z "${known[$name]+x}" ]; then
            if pacman -T -- "$dep" >/dev/null 2>&1 || pacman -Sddp --print-format %n -- "$name" >/dev/null 2>&1; then
                known[$name]=-
            else
                # An AUR package by that name, else the first one that provides it (what paru --noconfirm picks).
                hit=$(aur "info?arg[]=$(uri "$name")" | jq -r '.results[0].Name // empty') || fail
                [ -n "$hit" ] || hit=$(aur "search/$(uri "$name")?by=provides" | jq -r '.results[0].Name // empty') || fail
                known[$name]=${hit:--}
            fi
        fi
        got=${known[$name]}
        [ "$got" = - ] && continue
        [ -n "${target[$got]+x}" ] && continue
        if [ -z "${parents[$got]+x}" ]; then
            parents[$got]=""
            order+=("$got")
            next+=("$got")
        fi
        case " ${parents[$got]} " in *" $pkg "*) ;; *) parents[$got]+=" $pkg" ;; esac
    done < <(jq -r '.results[] | .Name as $n | ((.Depends // []) + (.MakeDepends // []) + (.CheckDepends // []))[] | [$n, .] | @tsv' <<<"$info")
    queue=("${next[@]}")
done

# The targets above a dependency, walking its parents up (the AUR can have cycles, so each walk tracks its path).
targets_of() {
    local pkg=$1 path=$2 p out=""
    for p in ${parents[$pkg]}; do
        if [ -n "${target[$p]+x}" ]; then
            out+=",$p"
        else
            case " $path " in *" $p "*) continue ;; esac
            out+=",$(targets_of "$p" "$path $p")"
        fi
    done
    printf '%s' "$out"
}

for got in "${order[@]}"; do
    list=$(targets_of "$got" "$got" | tr ',' '\n' | awk 'NF && !seen[$0]++' | paste -sd,)
    first=${parents[$got]# }
    printf '::dep %s\t%s\t%s\n' "$got" "${first%% *}" "$list"
done
