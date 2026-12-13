#!/usr/bin/env bash
# The ISO bundle starts as a clone of the release pin. With --stale-bundle
# the installed desktop is this working tree instead: install/, stow/,
# scripts/ and docs/, including edits that are not committed. Ignored files stay
# out. The clone's commit stays the pin, so the installed system still
# reports that tag.

overlay_worktree_bundle() {
    local root=$1 bundle=$2 rel dest
    while IFS= read -r -d '' rel; do
        [ -n "$rel" ] || continue
        # Tracked but deleted here (still in the index): the loop below
        # takes it out of the bundle.
        [ -e "$root/$rel" ] || [ -L "$root/$rel" ] || continue
        dest="$bundle/$rel"
        mkdir -p "$(dirname "$dest")"
        cp -a "$root/$rel" "$dest"
        # Files written through a share or by an editor can be 0600/0700,
        # and a patch applied over a share can lose the x bit: the installed
        # user (another uid) then got "Permission denied". A script under
        # scripts/ with a #! line is a program, whatever the share says.
        if [ ! -L "$dest" ]; then
            if [ -x "$root/$rel" ] || { [[ $rel == scripts/* ]] && [ "$(head -c 2 "$root/$rel" 2>/dev/null)" = '#!' ]; }; then
                chmod 0755 "$dest"
            else
                chmod 0644 "$dest"
            fi
        fi
    done < <(git -C "$root" ls-files -z --cached --others --exclude-standard -- install stow scripts docs)
    # A file the pin still has and this tree removed must not be installed.
    while IFS= read -r -d '' rel; do
        [ -n "$rel" ] || continue
        if [ ! -e "$root/$rel" ] && [ ! -L "$root/$rel" ]; then
            rm -f "$bundle/$rel"
        fi
    done < <(git -C "$bundle" ls-files -z -- install stow scripts docs)
}
