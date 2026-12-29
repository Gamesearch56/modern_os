#!/usr/bin/env bash
# ~/.gitconfig belongs to the account. It used to be a link into the
# clone: `git config --global user.name` then changed the release's own
# file, and the next update put it back without the name. Now it is a real
# file that includes ours. Source, never execute directly.

gitconfig_own() {
    local home="$1" ours file key value
    file="$home/.gitconfig"
    ours="$REPO_ROOT/stow/git/.gitconfig"
    if [ -e "$file" ] || [ -L "$file" ]; then
        # Anything but our old link is the user's own file.
        [ -L "$file" ] || return 0
        case "$(readlink -m "$file")" in
            */stow/git/.gitconfig) ;;
            *) return 0 ;;
        esac
    fi
    printf '[include]\n\tpath = %s\n' "$ours" >"$file.new" || return 1
    for key in user.name user.email user.signingkey init.defaultBranch; do
        value="$(git config --file "$file" --get "$key" 2>/dev/null || true)"
        [ -z "$value" ] || git config --file "$file.new" "$key" "$value"
    done
    mv -f "$file.new" "$file"
}
