#!/usr/bin/env bash
# Files and folders in the home folder whose name contains QUERY, for the
# launcher's "/" search. Prints "d<TAB>path" or "f<TAB>path", at most
# LIMIT lines, names that start with QUERY first. Hidden folders and
# caches are skipped; the search stops after a second.
#
# Usage: launcher-files.sh QUERY [LIMIT]
set -euo pipefail

query="${1:-}"
limit="${2:-8}"
[[ ${#query} -ge 2 ]] || exit 0
[[ "$limit" =~ ^[0-9]+$ ]] || limit=8
home="${HOME:?}"

# Glob characters in the query are searched for literally.
pattern="$(printf '%s' "$query" | sed 's/[][*?\\]/\\&/g')"

list() {
    if command -v plocate >/dev/null 2>&1 && [[ -r /var/lib/plocate/plocate.db ]]; then
        plocate -i -l 400 -b -- "$query" 2>/dev/null | grep -F -- "$home/" | grep -v '/\.'
    else
        timeout 1 find "$home" -mindepth 1 -maxdepth 6 \
            \( -name '.*' -o -name node_modules -o -name __pycache__ \) -prune -o \
            -iname "*${pattern}*" -print 2>/dev/null || true
    fi
}

low="$(printf '%s' "$query" | tr '[:upper:]' '[:lower:]')"
list | awk -v q="$low" '{
    n = $0; sub(/.*\//, "", n); n = tolower(n)
    print (index(n, q) == 1 ? 0 : 1) "\t" length($0) "\t" $0
}' | sort -t "$(printf '\t')" -k1,1n -k2,2n | cut -f3- | head -n "$limit" | while IFS= read -r p; do
    if [[ -d "$p" ]]; then printf 'd\t%s\n' "$p"; else printf 'f\t%s\n' "$p"; fi
done
