#!/usr/bin/env bash
# The launcher's typed searches: prefixes, emoji, windows, the web
# address and Settings pages (Services/launcherFind.js), and the home
# folder file search (scripts/launcher-files.sh).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOD="$ROOT/stow/shell/.config/quickshell/modern"
FAIL=0
err() { printf 'test-launcher-find: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-launcher-find: ok %s\n' "$*"; }

if { grep -v '^\.pragma' "$MOD/Services/launcherFind.js"; grep -v '^\.pragma' "$MOD/Commons/settingsIndex.js" | sed 's/^function matches/function indexMatches/'; } | node -e '
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function check(cond, what) { if (!cond) { console.error(what); process.exit(1); } }
        check(body(":smile", ":") === "smile", "a prefix is taken off");
        check(body("smile", ":") === null, "no prefix, no match");
        check(body("anything", "") === null, "an empty prefix never matches");
        check(body("w  steam", "w ") === "steam", "a two-letter prefix");
        const test = [
            "# group: Smileys & Emotion",
            "1F600 ; fully-qualified # 😀 E1.0 grinning face",
            "263A FE0F ; fully-qualified # ☺️ E0.6 smiling face",
            "263A ; unqualified # ☺ E0.6 smiling face",
            "# group: People & Body",
            "1F44D ; fully-qualified # 👍 E0.6 thumbs up",
            "1F44D 1F3FB ; fully-qualified # 👍🏻 E1.0 thumbs up: light skin tone"
        ].join("\n");
        const list = parseEmoji(test);
        check(list.length === 3, "fully-qualified only, no skin tones: " + list.length);
        check(list[0].emoji === "😀" && list[0].group === "Smileys & Emotion", "emoji and group");
        check(searchEmoji(list, "thumbs", 8)[0].emoji === "👍", "a name search");
        check(searchEmoji(list, "smil", 8)[0].emoji === "☺️", "a name that starts with the word ranks first");
        check(searchEmoji(list, "face grin", 8).length === 1, "every word has to match");
        check(searchEmoji(list, "", 8).length === 0, "nothing typed, nothing listed");
        const wins = [{ kind: "window", title: "Steam", cls: "steam" }, { kind: "tray", title: "Steam" },
            { kind: "window", title: "Inbox - Mail", cls: "vivaldi" }];
        check(searchWindows(wins, "steam", 8).length === 1, "windows only, by title or app");
        check(searchWindows(wins, "", 8).length === 2, "an empty search lists every window");
        check(webUrl("https://duckduckgo.com/?q=%s", "a&b c") === "https://duckduckgo.com/?q=a%26b%20c", "the query is encoded");
        check(webUrl("javascript:alert(1)%s", "x").indexOf("https://www.startpage.com/") === 0, "only https search addresses");
        const title = id => ({ dock: "Dock", power: "Energie", network: "Netzwerk", backup: "Sicherung" })[id] || id;
        const pages = settingsPages(ids, "wifi", title, indexMatches);
        check(pages.length === 1 && pages[0].id === "network", "a search word finds its page");
        check(settingsPages(ids, "energ", title, indexMatches)[0].id === "power", "a translated title finds its page");
        check(settingsPages(ids, "d", title, indexMatches).length === 0, "one letter is not a search");
        check(settingsPages(ids, "snapper", title, indexMatches, id => id !== "backup").length === 0, "admin pages stay hidden");
    });'; then
    ok "prefixes, emoji, windows, web and Settings pages"
else
    err "a typed launcher search returned the wrong rows"
fi

home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
mkdir -p "$home/Docs/Reports" "$home/.cache/report"
touch "$home/Docs/report-2026.pdf" "$home/my report.md" "$home/.cache/report/x"
out="$(HOME="$home" "$ROOT/scripts/launcher-files.sh" Report 5)"
if [ "$(printf '%s\n' "$out" | head -1)" = "$(printf 'd\t%s' "$home/Docs/Reports")" ] \
    && printf '%s\n' "$out" | grep -qF "$(printf 'f\t%s' "$home/my report.md")" \
    && ! printf '%s\n' "$out" | grep -qF ".cache"; then
    ok "file search finds names in any case, folders marked, hidden folders skipped"
else
    err "file search: $out"
fi
if [ -z "$(HOME="$home" "$ROOT/scripts/launcher-files.sh" r 5)" ]; then ok "one letter is not a file search"; else err "one letter searched files"; fi
if [ -z "$(HOME="$home" "$ROOT/scripts/launcher-files.sh" '*' 5)" ]; then ok "a glob character is searched literally"; else err "a glob listed files"; fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-launcher-find: ok\n'
