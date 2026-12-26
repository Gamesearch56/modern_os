#!/usr/bin/env bash
# SUPER + X (Services/HideUi): the gaps to the screen edges go to 0 with
# the bar and the dock, and come back to what they were.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SH="$ROOT/stow/shell/.config/quickshell/modern"

grep -v '^\.pragma' "$SH/Services/hideGaps.js" | node -e '
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function same(got, want, what) {
            if (JSON.stringify(got) !== JSON.stringify(want)) {
                console.error("test-hide-ui: FAIL " + what + ": " + JSON.stringify(got)); process.exit(1);
            }
        }
        const g = (a, b, s) => ({ gapsOut: a, gapsVertical: b, shown: s });
        const hid = next(g(14, 8, []), true);
        same(hid, g(0, 0, [14, 8]), "hiding sets both to 0 and remembers them");
        same(next(hid, false), g(14, 8, []), "showing brings both back");
        same(next(g(0, 0, [14, 8]), true), null, "hiding at 0 keeps what was remembered");
        same(next(g(10, 10, []), false), null, "showing with nothing remembered changes nothing");
        same(next(g(20, 0, [14, 8]), false), g(20, 8, []), "a gap changed while hidden wins");
        same(next(next(g(0, 12, []), true), false), g(0, 12, []), "a gap that was 0 stays 0");
    });'

if ! grep -q '"gapsShown": \[\]' "$ROOT/stow/modern/.config/modern/config.default.json" \
    || ! grep -q 'property var gapsShown' "$SH/Commons/Config.qml"; then
    echo "test-hide-ui: FAIL windows.gapsShown is not in the config" >&2
    exit 1
fi
# Each gap is saved by its own write; the sync after the first must not put
# the other back to the value the shell still has loaded.
grep -q 'setGapsOut(Config.windows, HideUi.pendingGaps ||' "$SH/Services/Hypr.qml" \
    || { echo "test-hide-ui: FAIL the sync after a write restores the old gaps" >&2; exit 1; }
echo "test-hide-ui: ok"
