#!/usr/bin/env bash
# A download that breaks off must not end the ISO build: the agent that
# makepkg gets from iso-aur-repo.sh starts over until the file is whole.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
SERVER=""
cleanup() {
    [ -z "$SERVER" ] || kill "$SERVER" 2>/dev/null || true
    rm -rf "${TMP:?}"
}
trap cleanup EXIT
ok() { printf 'test-iso-aur-download: ok %s\n' "$*"; }
die() { printf 'test-iso-aur-download: FAIL %s\n' "$*" >&2; exit 1; }

# shellcheck source=/dev/null
source "$ROOT/scripts/lib/iso-aur-repo.sh"
iso_aur_download_conf "$TMP/makepkg.conf"
# shellcheck disable=SC2016
[ "$(grep -c -- 'makepkg --config "$ISO_AUR_HOME/makepkg.conf"' "$ROOT/scripts/lib/iso-aur-repo.sh")" -eq 2 ] \
    || die "every makepkg call must use the download settings"
# /etc/makepkg.conf exists on Arch only.
sed -i '/^source \/etc\/makepkg.conf$/d' "$TMP/makepkg.conf"
DLAGENTS=()
# shellcheck source=/dev/null
source "$TMP/makepkg.conf"
agent=""
for entry in "${DLAGENTS[@]}"; do
    [ "${entry%%::*}" != https ] || agent="${entry#*::}"
done
[ -n "$agent" ] || die "no download agent for https"

# Breaks off the first two answers in the middle.
cat >"$TMP/server.py" <<'PY'
import http.server, sys
body = b"modernos" * 4096
hits = 0
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        global hits
        hits += 1
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body if hits > 2 else body[:1000])
    def log_message(self, *args):
        pass
server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as port:
    port.write(str(server.server_port))
server.serve_forever()
PY
python3 "$TMP/server.py" "$TMP/port" &
SERVER=$!
for _ in $(seq 50); do [ -s "$TMP/port" ] && break; sleep 0.1; done

agent="${agent//--retry-delay 5/--retry-delay 1}"
# makepkg splits the line at spaces and puts the names in, as here.
read -ra words <<<"$agent"
for i in "${!words[@]}"; do
    case "${words[$i]}" in
        %o) words[i]="$TMP/file" ;;
        %u) words[i]="http://127.0.0.1:$(cat "$TMP/port")/file" ;;
        '""') words[i]="" ;;
    esac
done
no_proxy=127.0.0.1 "${words[@]}" 2>/dev/null || die "the download gave up"
[ "$(stat -c %s "$TMP/file")" -eq 32768 ] || die "the file is not whole"
ok "a download that breaks off twice still arrives whole"
