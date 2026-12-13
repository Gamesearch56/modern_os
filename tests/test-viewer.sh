#!/usr/bin/env bash
# Imageviewer: file layer (test-viewer.py), launcher, desktop entry, window
# rules, command table, and the pure picture math.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QS="$ROOT/stow/shell/.config/quickshell/modern"
VW="$QS/Modules/Viewer"
DESKTOP="$ROOT/stow/xdg/.local/share/applications/modern.imageviewer.desktop"
FAIL=0
err() { printf 'test-viewer: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-viewer: ok %s\n' "$*"; }

same() {
    if [ "$2" = "$1" ]; then ok "$3"; else err "$3 (got: $2)"; fi
}
has() {
    if grep -q "$1" "$2"; then ok "$3"; else err "$3"; fi
}

python3 "$ROOT/tests/test-viewer.py" || FAIL=1

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-viewer-sh-XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/dir with space"

run() { (cd "$TMP" && MODERN_VIEWER_DRY=1 "$ROOT/scripts/modern-imageviewer" "$@"); }
same "start [\"$TMP/dir with space/a b.png\"]" "$(run "dir with space/a b.png")" "a relative path opens against the working folder"
same "start [\"$TMP/b[0] #1.png\"]" "$(run "file://$TMP/b%5B0%5D%20%231.png")" "a file:// URI is decoded"
same "start []" "$(run)" "no argument starts with the chooser"
same "start [\"$TMP/a.png\", \"$TMP\"]" "$(run a.png "" "https://example.org/x.png" .)" "empty and remote arguments are dropped"
same "start [\"$TMP/a.png\"] edit" "$(run --edit a.png)" "--edit opens the picture in edit mode"

# edit-open.sh: the screenshot notification and the Files menu.
printf 'x' >"$TMP/shot.png"
printf 'x' >"$TMP/anim.gif"
printf 'x' >"$TMP/notes.txt"
same "$ROOT/scripts/modern-imageviewer --edit $TMP/shot.png" \
    "$(MODERN_EDIT_DRY=1 "$ROOT/scripts/edit-open.sh" "$TMP/shot.png")" "a picture opens in the viewer's edit mode"
same "$ROOT/scripts/modern-imageviewer $TMP/shot.png" \
    "$(MODERN_EDIT_DRY=1 "$ROOT/scripts/edit-open.sh" --view "$TMP/shot.png")" "the screenshot notification opens the picture to view"
for f in anim.gif notes.txt missing.png; do
    if "$ROOT/scripts/edit-open.sh" --can "$TMP/$f"; then err "$f should not be editable"; else ok "$f falls back to the file manager"; fi
done
has 'MediaEdit.view(file)' "$QS/Services/Notifications.qml" "a screenshot or recording toast opens the file to view, not to edit"
has 'Notifications.toastEdit' "$QS/Modules/Screenshot/Module.qml" "the screenshot notification opens its file"
has 'add("edit", "files.menu.edit"' "$QS/Modules/Files/ContextMenu.qml" "the Files menu offers Edit for pictures"
want_images="$(cd "$ROOT/scripts/lib" && python3 -c 'import viewer_formats as f; print("|" + "|".join(sorted(e for e, v in f.FORMATS.items() if v[1] and e != "gif")) + "|")')"
has "_images: \"$want_images\"" "$QS/Services/MediaEdit.qml" "Edit is offered for exactly the pictures the viewer can write"

field() { sed -n "s/^$1=//p" "$DESKTOP" | head -1; }
same "ModernOS Imageviewer" "$(field Name)" "desktop entry is ModernOS Imageviewer"
same "modern-imageviewer %F" "$(field Exec)" "desktop entry passes files"
same "modern.imageviewer" "$(field StartupWMClass)" "desktop entry matches the window class"
same "modern-imageviewer" "$(field Icon)" "desktop entry uses the system icon"
want="$(cd "$ROOT/scripts/lib" && python3 -c 'import viewer_formats as f; print(";".join(f.mime_types()) + ";")')"
same "$want" "$(field MimeType)" "desktop entry claims exactly the formats the viewer reads"
if grep -qi 'imv' "$DESKTOP"; then err "desktop entry mentions another viewer"; else ok "desktop entry names only this viewer"; fi

has 'pragma AppId modern.imageviewer' "$QS/imageviewer.qml" "imageviewer.qml sets the app id"
has 'settings.watchFiles: false' "$QS/imageviewer.qml" "a file change never reloads the window away"
has '"modern.imageviewer": *{ *nameKey: "viewer.launcherName"' "$QS/Commons/ModernApps.qml" "the launcher shows the short name"
has '"modern-imageviewer-symbolic"' "$QS/Commons/SystemIcons.qml" "the viewer joins the system icon plate"
has 'return \["modern.imageviewer"' "$QS/Commons/DesktopRoles.qml" "the viewer is the first image viewer choice"
has '"imageViewer": "modern.imageviewer.desktop"' "$ROOT/stow/modern/.config/modern/config.default.json" "the viewer is the default image viewer"
has 'property string imageViewer: "modern.imageviewer.desktop"' "$QS/Commons/Config.qml" "Config falls back to the viewer"
has '^qt6-imageformats ' "$ROOT/install/manifests/20-theming.txt" "WebP, TIFF and TGA decoding is installed"
has 'modern-imageviewer-no-blur' "$ROOT/stow/hypr/.config/hypr/modules/windowrules.lua" "the opaque viewer skips blur"
has 'stayOpen: true' "$QS/Modules/Viewer/TopBar.qml" "the viewer menu stays open after a choice"
if grep -q 'modern.imageviewer\|modern-imageviewer' "$ROOT/stow/hypr/.config/hypr/modules/windows.lua"; then
    err "windows.lua floats the viewer; it must tile like any window"
else
    ok "the viewer tiles like any window"
fi

for lang in en de; do
    file="$ROOT/stow/modern/.config/modern/translations/$lang.json"
    while read -r id key; do
        [ "$(jq -r --arg k "$key" 'getpath($k | split(".")) // empty' "$file")" != "" ] \
            || err "$lang.json lacks $key"
        grep -qE "case \"$id\":" "$VW/Actions.qml" || err "Actions.run has no case for $id"
    done < <(sed -n 's/.*{ id: "\([^"]*\)", key: "\([^"]*\)".*/\1 \2/p' "$VW/actions.js")
    while read -r key; do
        [ "$(jq -r --arg k "$key" 'getpath($k | split(".")) // empty' "$file")" != "" ] \
            || err "$lang.json lacks $key"
    done < <(grep -rhoE '"viewer\.[A-Za-z0-9_.]+[A-Za-z0-9_]"' "$VW" "$QS/Services/ViewerDoc.qml" | tr -d '"' | sort -u)
    for e in missing directory special empty denied readOnlyFs full badName changed unsupported tooLarge protected failed; do
        [ "$(jq -r --arg e "$e" '.viewer.errors[$e] // empty' "$file")" != "" ] || err "$lang.json lacks viewer.errors.$e"
    done
done
[ "$FAIL" = 0 ] && ok "every command and message has a label in both languages and a handler"

dupes="$(sed -n 's/.*keys: \[\([^]]*\)\].*/\1/p' "$VW/actions.js" | grep -oE '"[^"]+"' | sort | uniq -d)"
same "" "$dupes" "no key is bound to two commands"

if command -v node >/dev/null 2>&1; then
    {
        grep -v '^\.pragma' "$VW/viewops.js"
        cat <<'JS'
const assert = (c, m) => { if (!c) { console.error("FAIL " + m); process.exitCode = 1; } };
const near = (a, b) => Math.abs(a - b) < 1e-9;
assert(near(fitScale(1000, 500, 4000, 1000), 0.25), "fit uses the tighter side");
assert(fitScale(0, 500, 10, 10) === 1 && fitScale(100, 100, 0, 0) === 1, "an unknown size fits at 1");
assert(baseScale("shrink", 3) === 1 && baseScale("shrink", 0.5) === 0.5, "shrink never enlarges");
assert(baseScale("fit", 3) === 3 && baseScale("actual", 0.2) === 1, "fit fills, actual is 1:1");
assert(near(zoomed(1, 1, 1), 1.25) && near(zoomed(1, -1, 1), 1 / 1.25), "one notch is a quarter step");
assert(near(nudged(0.43, 1, 1), 0.44) && near(nudged(0.43, -1, 1), 0.42), "a toolbar click moves the percent by one");
assert(nudged(maxScale, 1, 1) === maxScale && near(nudged(0.01, -1, 0.5), 0.5 / 8), "a one percent step stays inside the limits");
assert(zoomed(30, 5, 1) === maxScale && near(zoomed(0.01, -5, 0.5), 0.5 / 8), "zoom is bounded");
assert(notches(120, 0) === 1 && notches(0, -48) === -1 && notches(0, 0) === 0, "wheel and touchpad agree");
assert(notches(120, 24) === 1, "pixels sent with a wheel notch stay one step");
assert(near(anchoredOffset(0, 40, 1, 2), -40), "a transform zoom keeps the point under the pointer");
assert(clampOffset(0, 2, 100, 10, 90) === -20, "a zoomed picture stays against the view");
assert(near(clampOffset(0, 1, 100, 10, 40), 25), "a small picture stays centred");
assert(anchored(0, 50, 100, 100, 1, 2) === 50, "zooming keeps the point under the pointer");
assert(anchored(0, 50, 100, 100, 2, 0.5) === 0, "zooming out of view clamps to the start");
assert(anchored(500, 100, 100, 100, 2, 2) === 100, "the offset never runs past the end");
assert(panned(10, -50, 100, 300) === 0 && panned(150, 100, 100, 300) === 200, "panning stays inside");
assert(JSON.stringify(sizeParts(512)) === '{"value":512,"unit":"byte"}', "bytes stay bytes");
assert(JSON.stringify(sizeParts(1536)) === '{"value":1.5,"unit":"kb"}', "kilobytes keep one decimal");
assert(JSON.stringify(sizeParts(20 * 1048576)) === '{"value":20,"unit":"mb"}', "large values round");
assert(sizeParts("x") === null && sizeParts(-1) === null, "nonsense has no size");
assert(mtimeDate("1795284061415438585").getTime() === 1795284061415, "nanoseconds become a date");
assert(mtimeDate("") === null && mtimeDate("12a") === null, "a bad mtime has no date");
assert(fileUrl("/a/b #1?.png", 0) === "file:///a/b%20%231%3F.png", "a URL keeps # and ? as part of the name");
assert(fileUrl("/a.png", 3) === "file:///a.png#r3" && fileUrl("", 1) === "", "a rewrite reloads");
JS
    } >"$TMP/viewops.js"
    if node "$TMP/viewops.js"; then ok "picture fit, zoom, pan and URL helpers"; else err "viewops"; fi
    {
        grep -v '^\.pragma' "$VW/actions.js"
        cat <<'JS'
const assert = (c, m) => { if (!c) { console.error("FAIL " + m); process.exitCode = 1; } };
const items = menuItems();
assert(items.length === list.filter(a => a.menu).length, "the menu shows every menu command once");
assert(items.filter(a => a.divider).length >= 2, "menu groups are divided");
assert(bindable().every(a => a.keys.length > 0), "only commands with keys are bound");
assert(byId("next").keys.indexOf("Right") >= 0 && byId("zoomIn").keys.indexOf("Up") >= 0, "arrows step and zoom like before");
JS
    } >"$TMP/actions.js"
    if node "$TMP/actions.js"; then ok "command table"; else err "actions.js"; fi
    {
        grep -v '^\.pragma' "$QS/Widgets/markops.js" | sed 's/^const \(minStep\|highlight\|pixel\)/var \1/'
        cat <<'JS'
const assert = (c, m) => { if (!c) { console.error("FAIL " + m); process.exitCode = 1; } };
const b = box({ x: 10, y: 5 }, { x: 2, y: 9 });
assert(b.x === 2 && b.y === 5 && b.w === 8 && b.h === 4, "a box from any two corners has a positive size");
const a = arrow(0, 0, 100, 0, 5);
assert(a.head[0][0] === 100 && a.points[1][0] < 100 && a.points[1][0] > a.head[1][0], "the shaft ends inside the head");
assert(a.head[1][1] === -a.head[2][1], "the head is even on both sides");
const l = layers([{ kind: "path" }, { kind: "pixelate" }, { kind: "rect" }]);
assert(l.length === 2 && l[0].marks.length === 1 && l[1].pixelate && l[1].marks[0].kind === "rect",
    "marks after a pixelated area stay above it");
JS
    } >"$TMP/markops.js"
    if node "$TMP/markops.js"; then ok "edit mode geometry"; else err "markops.js"; fi
else
    ok "node not installed; picture math checks skipped"
fi

[ "$FAIL" = 0 ] || exit 1
