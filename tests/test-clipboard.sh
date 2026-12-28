#!/usr/bin/env bash
# scripts/clipboard.sh: keeps copies (not sensitive ones), lists text and
# pictures with a preview file, copies one back, forgets one or all.
# cliphist and wl-copy are stubs that keep their data in a folder.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLIP="$ROOT/scripts/clipboard.sh"
FAIL=0
err() { printf 'test-clipboard: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-clipboard: ok %s\n' "$*"; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/db"
export XDG_CACHE_HOME="$tmp/cache" STUB_DB="$tmp/db" PATH="$tmp/bin:$PATH"

# A tiny cliphist: one file per entry, newest id first in `list`.
cat >"$tmp/bin/cliphist" <<'STUB'
#!/usr/bin/env bash
db="$STUB_DB"
[[ "$1" == -max-items ]] && { echo "$2" >"$db/.max"; shift 2; }
case "$1" in
store)
    n=$(( $(ls "$db" | grep -c '^[0-9]' || true) + 1 ))
    cat >"$db/$n"
    ;;
list)
    for f in $(ls "$db" | grep '^[0-9]' | sort -rn); do
        if head -c 4 "$db/$f" | grep -q PNG; then
            printf '%s\t[[ binary data 1 KiB png 2x2 ]]\n' "$f"
        else
            printf '%s\t%s\n' "$f" "$(tr '\n' ' ' <"$db/$f")"
        fi
    done
    ;;
decode)
    # Like the real one: the id ends at a tab, not at the line break.
    IFS= read -r -d '' line || true
    id="${line%%$'\t'*}"
    [[ "$id" =~ ^[0-9]+$ && "$id" != *$'\n'* ]] || { echo "converting id: invalid syntax" >&2; exit 1; }
    cat "$db/$id"
    ;;
delete) IFS=$'\t' read -r id _; rm -f "$db/$id" ;;
wipe) rm -f "$db"/[0-9]* ;;
esac
STUB
# How many entries the stub keeps.
entries() {
    local n=0 f
    for f in "$tmp/db"/[0-9]*; do
        [ -e "$f" ] && n=$((n + 1))
    done
    echo "$n"
}

printf '#!/bin/sh\ncat >"%s/copied"\n' "$tmp" >"$tmp/bin/wl-copy"
chmod +x "$tmp/bin/cliphist" "$tmp/bin/wl-copy"

printf 'hello world' | "$CLIP" store 50
printf 'secret' | CLIPBOARD_STATE=sensitive "$CLIP" store 50
printf '\x89PNG\r\n\x1a\nfake' | "$CLIP" store 50
printf 'second\nline' | "$CLIP" store 50
# Look like passwords or codes (Proton Pass marks nothing): never kept.
printf 'Plunge-Sincere7-Gravity' | "$CLIP" store 50
printf '%s' "x7\$Kd9!pQ2" | "$CLIP" store 50
printf '483920' | "$CLIP" store 50
# Copied while a password manager window is focused: never kept.
printf '#!/bin/sh\necho %s\n' "'{\"class\": \"Proton Pass\"}'" >"$tmp/bin/hyprctl"
chmod +x "$tmp/bin/hyprctl"
printf 'a plain note' | "$CLIP" store 50
rm -f "$tmp/bin/hyprctl"

if [ "$(entries)" = 3 ] && [ "$(cat "$tmp/db/.max")" = 50 ]; then
    ok "copies are kept with the limit; a sensitive copy is not"
else
    err "store kept $(ls "$tmp/db")"
fi

out="$("$CLIP" list 10)"
if python3 - "$out" "$tmp" <<'PY'
import json, sys
rows = [json.loads(l) for l in sys.argv[1].splitlines()]
assert [r["id"] for r in rows] == ["3", "2", "1"], rows
assert rows[0]["kind"] == "text" and rows[0]["text"].startswith("second line"), rows[0]
assert rows[1]["kind"] == "image" and rows[1]["thumb"].endswith("/2.png"), rows[1]
assert (rows[1]["format"], rows[1]["size"], rows[1]["width"], rows[1]["height"]) == ("PNG", "1 KiB", 2, 2), rows[1]
assert open(rows[1]["thumb"], "rb").read().startswith(b"\x89PNG"), "preview file"
assert rows[2]["text"] == "hello world"
PY
then
    ok "the list is newest first, with a preview file for a picture"
else
    err "list: $out"
fi

"$CLIP" copy 1
if [ "$(cat "$tmp/copied")" = "hello world" ]; then ok "an entry is copied back"; else err "copy"; fi
"$CLIP" delete 2
if [ ! -e "$tmp/db/2" ] && [ ! -e "$tmp/cache/modern/clipboard/2.png" ]; then ok "one entry and its preview are forgotten"; else err "delete"; fi
if "$CLIP" copy 'x;rm' 2>/dev/null; then err "a bad id was accepted"; else ok "only number ids are taken"; fi
"$CLIP" wipe
if [ "$(entries)" = 0 ] && [ ! -d "$tmp/cache/modern/clipboard" ]; then ok "wipe forgets everything"; else err "wipe"; fi

# A password kept before the check existed is forgotten, not listed.
printf 'note' >"$tmp/db/1"
printf 'Hunter2-Strong!' >"$tmp/db/2"
out="$("$CLIP" list 10)"
if [ "$(printf '%s\n' "$out" | grep -c .)" = 1 ] && [ ! -e "$tmp/db/2" ]; then
    ok "a password kept earlier is forgotten when listed"
else
    err "old password: $out"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-clipboard: ok\n'
