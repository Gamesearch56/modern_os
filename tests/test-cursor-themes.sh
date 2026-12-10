#!/usr/bin/env bash
# Cursor themes for Settings → Design: scripts/cursor-themes.sh finds
# themes and cuts preview pictures from their Xcursor files, and
# cursorNames.js turns "Bibata-Modern-Classic" into "Bibata", "Rounded ·
# Black".
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAMES="$ROOT/stow/shell/.config/quickshell/modern/Modules/Settings/sections/design/cursorNames.js"
FAIL=0
err() { printf 'test-cursor-themes: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-cursor-themes: ok %s\n' "$*"; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
theme="$tmp/home/.icons/Bibata-Modern-Ice"
mkdir -p "$theme/cursors" "$tmp/home/.icons/NoCursors"
printf '[Icon Theme]\nName=Bibata-Modern-Ice\nComment=White and rounded\n' >"$theme/index.theme"
# A tiny Xcursor file with a 24 and a 48 px image; hand2 links to it.
python3 - "$theme/cursors/left_ptr" <<'PY'
import struct, sys
imgs = []
for s in (24, 48):
    px = b"".join(struct.pack("<BBBB", 0, 0, 0, 255) for _ in range(s * s))
    imgs.append((s, struct.pack("<IIIIIIIII", 36, 0xFFFD0002, s, 1, s, s, 0, 0, 0) + px))
toc, body, pos = b"", b"", 16 + 12 * len(imgs)
for s, b in imgs:
    toc += struct.pack("<III", 0xFFFD0002, s, pos + len(body))
    body += b
open(sys.argv[1], "wb").write(struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(imgs)) + toc + body)
PY
ln -s left_ptr "$theme/cursors/hand2"

out="$(HOME="$tmp/home" XDG_DATA_HOME="$tmp/none" XDG_CACHE_HOME="$tmp/cache" "$ROOT/scripts/cursor-themes.sh")"
if python3 - "$out" "$tmp/cache" <<'PY'
import json, sys, struct
rows = [json.loads(l) for l in sys.argv[1].splitlines() if l.strip()]
mine = [r for r in rows if r["id"] == "Bibata-Modern-Ice"]
assert len(mine) == 1 and not any(r["id"] == "NoCursors" for r in rows), rows
r = mine[0]
assert r["comment"] == "White and rounded", r
assert set(r["previews"]) == {"arrow", "hand"}, r["previews"]
png = open(r["previews"]["arrow"], "rb").read()
assert png[:8] == b"\x89PNG\r\n\x1a\n" and struct.unpack(">II", png[16:24]) == (48, 48), png[:24]
assert r["previews"]["arrow"].startswith(sys.argv[2])
PY
then
    ok "finds the theme, skips folders without cursors, writes 48 px previews"
else
    err "cursor-themes.sh: $out"
fi

if grep -v '^\.pragma' "$NAMES" | node -e '
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function check(cond, what) { if (!cond) { console.error(what); process.exit(1); } }
        const d = describe({ id: "Bibata-Modern-Classic" });
        check(d.family === "Bibata" && d.look.join() === "settings.cursorLook.rounded,settings.cursorLook.black", "Bibata Modern Classic");
        check(describe({ id: "Bibata-Original-Amber" }).look.join() === "settings.cursorLook.pointed,settings.cursorLook.amber", "Bibata Original Amber");
        check(describe({ id: "Adwaita" }).family === "Adwaita (GNOME)", "Adwaita");
        check(describe({ id: "my_fancy-cursors", name: "my_fancy-cursors" }).family === "My Fancy Cursors", "unknown ids read as words");
        check(describe({ id: "x", name: "Nice Pointers", comment: "a white theme" }).look.join() === "settings.cursorLook.white", "colour from the comment");
        const order = sorted(["Bibata-Original-Ice", "Bibata-Modern-Amber", "Adwaita", "Bibata-Modern-Classic", "Bibata-Modern-Ice"].map(id => ({ id }))).map(t => t.id).join(" ");
        check(order === "Adwaita Bibata-Modern-Classic Bibata-Modern-Ice Bibata-Modern-Amber Bibata-Original-Ice", order);
    });
'; then
    ok "plain names and order"
else
    err "plain names"
fi

[ "$FAIL" -eq 0 ] || exit 1
