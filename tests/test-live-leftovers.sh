#!/usr/bin/env bash
# What Arch's live profile puts into the image must not stay on the
# installed system: calamares-late.sh drops it on new installs,
# install/lib/live-leftovers.sh on computers installed before.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-live-leftovers: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-live-leftovers: ok %s\n' "$*"; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-leftovers-XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

log_info() { :; }
log_warn() { :; }
run() { :; }
# shellcheck source=../install/lib/live-leftovers.sh
source "$ROOT/install/lib/live-leftovers.sh"

export MODERN_LEFTOVERS_ROOT="$TMP/root"
mkdir -p "$TMP"/root/etc/{ssh/sshd_config.d,systemd/{journald,logind,resolved}.conf.d}
printf '[Journal]\nStorage=volatile\n' >"$TMP/root/etc/systemd/journald.conf.d/volatile-storage.conf"
printf '[Login]\nHandleLidSwitch=ignore\n' >"$TMP/root/etc/systemd/logind.conf.d/do-not-suspend.conf"
printf 'PermitRootLogin yes\n' >"$TMP/root/etc/ssh/sshd_config.d/10-archiso.conf"
printf 'my own words\n' >"$TMP/root/etc/motd"
printf 'mine\n' >"$TMP/root/etc/systemd/journald.conf.d/50-mine.conf"

plan="$TMP/plan"
DRY_RUN=0 MODERN_ROOT_PLAN="$plan" prune_live_leftovers
# shellcheck source=../scripts/lib/pkg-name.sh
source "$ROOT/scripts/lib/pkg-name.sh"
# shellcheck source=../scripts/lib/root-plan.sh
source "$ROOT/scripts/lib/root-plan.sh"
read_root_plan "$plan"
if [ "$ROOT_PLAN_LEFTOVERS" = 1 ] && grep -q 'ROOT_PLAN_LEFTOVERS' "$ROOT/scripts/update-apply.sh"; then
    ok "an update asks its root step to remove them"
else
    err "the root plan does not carry the step: $(cat "$plan")"
fi

remove_live_leftovers >/dev/null
if [ -z "$(live_leftovers)" ] && [ ! -e "$TMP/root/etc/ssh/sshd_config.d/10-archiso.conf" ] \
    && [ -d "$TMP/root/var/log/journal" ] \
    && [ "$(cat "$TMP/root/etc/motd")" = "my own words" ] \
    && [ -f "$TMP/root/etc/systemd/journald.conf.d/50-mine.conf" ]; then
    ok "only the live image's files go, and the journal gets its folder"
else
    err "left: $(cd "$TMP/root" && find . -type f)"
fi
rm -f "$plan"
DRY_RUN=0 MODERN_ROOT_PLAN="$plan" prune_live_leftovers
if [ -e "$plan" ]; then err "asks again with nothing left"; else ok "nothing left, nothing asked"; fi

LATE="$ROOT/iso/airootfs/usr/lib/modern/calamares-late.sh"
listed="$(sed -n '/^LIVE_ONLY_PATHS=(/,/^)/p' "$LATE" | tr -d ' ')"
missing=""
for entry in "${LIVE_LEFTOVERS[@]}"; do
    grep -Fxq "${entry%% *}" <<<"$listed" || missing="$missing ${entry%% *}"
done
if [ -z "$missing" ]; then ok "new installs never get them"; else err "calamares-late.sh keeps$missing"; fi

# With archiso at hand, name whatever its profile adds in the future.
profile="${MODERN_ARCHISO_PROFILE:-/usr/share/archiso/configs/releng}/airootfs"
if [ -d "$profile" ]; then
    # Replaced by the installer, or links to units ModernOS does not install.
    known='^(etc/(hostname|locale\.conf|localtime|passwd|shadow|resolv\.conf)|root/customize_airootfs\.sh)$'
    known+='|^etc/systemd/system/(cloud-init\.target\.wants|multi-user\.target\.wants|sockets\.target\.wants)/'
    known+='|^etc/systemd/system/(dbus-org\.freedesktop\.(ModemManager1|resolve1|timesync1)|sysinit\.target\.wants/systemd-timesyncd)\.service$'
    known+='|^etc/systemd/system-generators/systemd-gpt-auto-generator$'
    new="$(cd "$profile" && find . \( -type f -o -type l \) | sed 's|^\./||' | sort \
        | grep -Fxv -f <(printf '%s\n' "$listed") | grep -Ev "$known" || true)"
    if [ -z "$new" ]; then
        ok "Arch's live profile adds nothing else"
    else
        err "decide in LIVE_ONLY_PATHS about: $(tr '\n' ' ' <<<"$new")"
    fi
else
    ok "skipped the live profile (no archiso here)"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-live-leftovers: ok\n'
