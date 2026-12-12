#!/usr/bin/env bash
# Open one picture in the Imageviewer's edit mode, or one video in the
# Mediaplayer's (Files context menu). With --view the same apps open it
# for viewing (screenshot and recording notifications). Exit 3 when the
# file is not for them, so the caller falls back to showing it in the
# file manager.
#
# Usage: edit-open.sh [--can|--view] PATH
#   --can   exit 0 when PATH can be edited, 3 when not; open nothing.
#   --view  open it in view mode, not edit mode.
# MODERN_EDIT_DRY=1 prints the command instead of running it.
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
can=0
edit=(--edit)
if [[ "${1:-}" == "--can" ]]; then
    can=1
    shift
elif [[ "${1:-}" == "--view" ]]; then
    edit=()
    shift
fi
path="${1:-}"
if [[ -z "$path" || "$path" != /* || ! -f "$path" ]]; then
    exit 3
fi

kind="$(python3 - "$dir/lib" "$path" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import player_formats as media
import viewer_formats as images
path = sys.argv[2]
# A GIF would lose every frame but the first. WebP is usually a still
# (screenshots can be saved as WebP), so it stays editable.
if images.magick_format(path) and images.ext(path) != "gif":
    print("image")
elif media.kind(path) == "video":
    print("video")
PY
)"

case "$kind" in
    image) cmd=("$dir/modern-imageviewer" "${edit[@]}" "$path") ;;
    video) cmd=("$dir/modern-mediaplayer" "${edit[@]}" "$path") ;;
    *) exit 3 ;;
esac

if [[ "$can" -eq 1 ]]; then
    exit 0
fi
if [[ "${MODERN_EDIT_DRY:-}" == "1" ]]; then
    printf '%s\n' "${cmd[*]}"
    exit 0
fi
exec "${cmd[@]}"
