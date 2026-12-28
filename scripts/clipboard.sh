#!/usr/bin/env bash
# Clipboard history for the shell (Services/Clipboard), on top of cliphist.
#
#   clipboard.sh store [MAX]  read one copy on stdin and keep it (wl-paste --watch)
#   clipboard.sh list [N]     the newest N entries, one JSON object per line:
#                             {"id","kind":"text|image","text","thumb"}, pictures also
#                             "format","size" and "width","height"
#   clipboard.sh copy ID      put entry ID back on the clipboard
#   clipboard.sh delete ID    forget entry ID
#   clipboard.sh wipe         forget everything (and the picture previews)
#
# Passwords are never kept: not copies a password manager marks
# (CLIPBOARD_STATE, x-kde-passwordManagerHint), not copies made while a
# password manager window is focused, and not text that looks like a
# password or one-time code (lib/clipboard_secret.py; for Proton Pass and
# browser extensions, which mark nothing). `list` also forgets such
# entries kept before. Picture previews are PNG files in the cache folder.
set -euo pipefail

cmd="${1:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
secret_py="$here/lib/clipboard_secret.py"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/modern/clipboard"

need() { command -v cliphist >/dev/null 2>&1 || { echo "clipboard: cliphist missing" >&2; exit 3; }; }

# Password manager apps, by window class (any case).
MANAGERS='proton-pass|proton pass|protonpass|keepassxc|bitwarden|1password|enpass|secrets|passwordsafe|seahorse|kwalletmanager|keeweb|lastpass'

from_manager() {
    command -v hyprctl >/dev/null 2>&1 || return 1
    local class
    class="$(hyprctl activewindow -j 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin).get("class",""))' 2>/dev/null || true)"
    [[ -n "$class" ]] && grep -Eqi "^(${MANAGERS})" <<<"$class"
}

marked_secret() {
    command -v wl-paste >/dev/null 2>&1 || return 1
    # Read all of it first: an early grep -q match would break the pipe,
    # and pipefail would then call a marked copy unmarked.
    local types
    types="$(wl-paste --list-types 2>/dev/null || true)"
    grep -qx 'x-kde-passwordManagerHint' <<<"$types"
}

line_of() {
    # The full cliphist line for ID (delete and decode take the whole line).
    # awk reads to the end: stopping early would break cliphist's pipe,
    # which pipefail turns into a failed delete.
    cliphist list | awk -F '\t' -v id="$1" '$1 == id && !found { print; found = 1 }'
}

case "$cmd" in
store)
    need
    case "${CLIPBOARD_STATE:-}" in sensitive|clear) cat >/dev/null; exit 0 ;; esac
    max="${2:-100}"
    [[ "$max" =~ ^[0-9]+$ ]] || max=100
    # Held in the user's private runtime folder (memory), never on disk.
    copy="$(mktemp -p "${XDG_RUNTIME_DIR:-/tmp}" clip.XXXXXX)"
    trap 'rm -f "$copy"' EXIT
    cat >"$copy"
    if marked_secret || from_manager || python3 -I "$secret_py" <"$copy"; then
        exit 0
    fi
    cliphist -max-items "$max" store <"$copy"
    ;;
list)
    need
    n="${2:-60}"
    [[ "$n" =~ ^[0-9]+$ ]] || n=60
    mkdir -p "$cache"
    python3 - "$n" "$cache" "$here/lib" <<'PY'
import json, os, re, subprocess, sys
limit, cache = int(sys.argv[1]), sys.argv[2]
sys.path.insert(0, sys.argv[3])
from clipboard_secret import looks_secret
out = subprocess.run(["cliphist", "list"], capture_output=True, text=True, errors="replace").stdout
picture = re.compile(r"^\[\[ binary data .*\b(png|jpe?g|webp|gif|bmp)\b", re.I)
for line in out.splitlines()[:limit]:
    ident, _, text = line.partition("\t")
    if not ident.isdigit():
        continue
    kind, thumb = "text", ""
    # A secret has no spaces, so only such short previews need the full copy.
    if not picture.match(text) and not re.search(r"\s", text.strip()):
        full = subprocess.run(["cliphist", "decode"], input=(line + "\n").encode(),
                              capture_output=True).stdout.decode("utf-8", "replace")
        if looks_secret(full):
            # Kept before this check existed: forget it, never show it.
            subprocess.run(["cliphist", "delete"], input=(line + "\n").encode())
            continue
    if picture.match(text):
        kind, thumb = "image", os.path.join(cache, ident + ".png")
        if not (os.path.exists(thumb) and os.path.getsize(thumb) > 0):
            with open(thumb, "wb") as f:
                subprocess.run(["cliphist", "decode"], input=(line + "\n").encode(), stdout=f)
        if not os.path.exists(thumb) or os.path.getsize(thumb) == 0:
            thumb = ""
    row = {"id": ident, "kind": kind, "text": text[:400], "thumb": thumb}
    if kind == "image":
        # "[[ binary data 1.2 MiB png 1920x1080 ]]" -> what the row says about it.
        m = re.search(r"binary data\s+([\d.]+\s*\w?i?B)\s+(\w+)(?:\s+(\d+)x(\d+))?", text)
        if m:
            row["size"], row["format"] = m.group(1), m.group(2).upper()
            if m.group(3):
                row["width"], row["height"] = int(m.group(3)), int(m.group(4))
    print(json.dumps(row, ensure_ascii=False))
PY
    ;;
copy)
    need
    id="${2:-}"
    [[ "$id" =~ ^[0-9]+$ ]] || { echo "clipboard: bad id" >&2; exit 2; }
    # No list lookup, so the copy is in place before a quick Ctrl+V. The
    # tab ends the id: newer cliphist reads a bare "12\n" as no number.
    # setsid: Quickshell ends the caller's process group, which must not
    # take the serving wl-copy with it.
    tmpc="$(mktemp -p "${XDG_RUNTIME_DIR:-/tmp}" clip.XXXXXX)"
    trap 'rm -f "$tmpc"' EXIT
    printf '%s\t\n' "$id" | cliphist decode >"$tmpc"
    [[ -s "$tmpc" ]] || { echo "clipboard: no entry $id" >&2; exit 1; }
    if command -v setsid >/dev/null 2>&1; then
        setsid wl-copy <"$tmpc"
    else
        wl-copy <"$tmpc"
    fi
    ;;
delete)
    need
    id="${2:-}"
    [[ "$id" =~ ^[0-9]+$ ]] || { echo "clipboard: bad id" >&2; exit 2; }
    line="$(line_of "$id")"
    [[ -n "$line" ]] && printf '%s\n' "$line" | cliphist delete
    rm -f "$cache/$id.png"
    ;;
wipe)
    need
    cliphist wipe
    rm -rf "$cache"
    ;;
*)
    sed -n '2,12p' "$0" >&2
    exit 2
    ;;
esac
