#!/usr/bin/env bash
# scripts/aur_review.sh
# What an AUR package's build files would change, for the launcher's review step. Fetches paru's clone of the package
# base (cloning it the first time, as paru would) and prints, from SINCE (the commit last approved; else the clone's
# HEAD, i.e. what was last built) to the new upstream HEAD:
#
#   ::head <sha>            the commit that would be built
#   ::base <sha>|none       none: nothing to compare with, the files follow in full (as added lines)
#   ::oldhost <host>        each URL host in the old PKGBUILD (to spot a source moving somewhere new)
#   ::diff                  then a unified diff of every file but .SRCINFO
#
#   aur_review.sh PKGBASE [SINCE]
set -u
base="$1" since="${2:-}"
dir="${XDG_CACHE_HOME:-$HOME/.cache}/paru/clone/$base"
url="https://aur.archlinux.org/$base.git"

if [ -d "$dir/.git" ]; then
    timeout 60 git -C "$dir" fetch -q origin || { echo "::error couldn't fetch $base"; exit 1; }
    fresh=0
else
    mkdir -p "${dir%/*}"
    timeout 60 git clone -q "$url" "$dir" || { echo "::error couldn't clone $base"; exit 1; }
    fresh=1
fi
cd "$dir" || exit 1

head=$(git rev-parse -q --verify origin/HEAD 2>/dev/null || git rev-parse -q --verify origin/master 2>/dev/null)
if [ -z "$head" ]; then
    [ "$fresh" = 1 ] && rm -rf -- "$dir" # an empty clone would confuse paru later
    echo "::error $base isn't on the AUR"
    exit 1
fi
from=""
if [ -n "$since" ] && git cat-file -e "$since^{commit}" 2>/dev/null; then
    from="$since"
elif [ "$fresh" = 0 ]; then
    from=$(git rev-parse HEAD)
fi
echo "::head $head"
echo "::base ${from:-none}"

if [ -n "$from" ]; then
    git show "$from:PKGBUILD" 2>/dev/null | grep -oE 'https?://[^/"'"'"' )]+' | sed -E 's#^https?://##' | sort -u | sed 's/^/::oldhost /'
    echo "::diff"
    git diff --no-color -U3 "$from" "$head" -- . ':(exclude).SRCINFO'
else
    echo "::diff"
    # Every text file in full, as if added, so the same rules read it.
    git ls-tree -r --name-only "$head" | grep -vx '.SRCINFO' | while IFS= read -r f; do
        git show "$head:$f" | grep -qI . || continue
        echo "diff --git a/$f b/$f"
        echo "new file"
        echo "+++ b/$f"
        git show "$head:$f" | head -n 2000 | sed 's/^/+/'
    done
fi
