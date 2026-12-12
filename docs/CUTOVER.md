# Install onto an existing Arch user

For admins and developers who want ModernOS on an Arch account that
already has a home directory and possibly another desktop, instead of a
fresh ISO install. Covers backing up, installing, removing replaced
packages, and unstowing again.

Stow writes under `--target`. `install.sh`
also enables the greetd login screen on a real user home. Plymouth,
NVIDIA initramfs, snapper, and `modern-usersd` stay gated
(`docs/ISOLATION.md`).

## Before you start

1. Clone the latest **release tag** (`vX.Y.Z` on the Releases page),
   not `dev` (`docs/GIT.md`), or use a local clone of this repo.
2. Archive `~/.config` and `~/.local` so you can unwind stow.
3. Dry-run first.

If `MODERN_PROTECT_HOME` is set to this home, pass `--allow-live-home`.
Unset, the guard is idle and `--target` defaults to `$HOME`.

```bash
git clone --branch vX.Y.Z https://github.com/Gamesearch56/modern_os.git
cd modern_os
./install/install.sh --profile full --dry-run
./install/install.sh --profile full
```

`--profile m0` is enough for bar/launcher/session and the login screen.
`gaming` adds the gaming layer; `full` adds the gaming layer and flatpak
apps.

Then disable leftover bar/notification user units (for example
`waybar.service`), uninstall packages this desktop replaced (see below),
and reboot into greetd. Hyprland ≥ 0.53 needs `start-hyprland` (greetd
already launches it). tty1 `.bash_profile` is only the fallback if
greetd is down.

## Packages this desktop replaces

Do not `-Rns` anything listed in `install/manifests/`. Confirm with
`scripts/snapshot-packages.sh --diff`. Typical leftovers from a previous
Hyprland bar/launcher/notification stack:

```bash
sudo pacman -Rns \
  waybar swaync rofi \
  wallust \
  hyprlock hyprpaper hyprpolkitagent \
  woff2-font-awesome \
  qt5-graphicaleffects qt5-quickcontrols2 \
  dolphin
```

Panel applets Settings already covers (optional):

```bash
sudo pacman -Rns \
  network-manager-applet nm-connection-editor \
  blueman pavucontrol
```

If `-Rns` wants to drop a reverse dependency you still need, abort and
use `-R` without `-s`.

`install.sh` asks for `matugen-bin` and `bibata-cursor-theme-bin`. If
the system already has the source AUR packages (`matugen`,
`bibata-cursor-theme`), they conflict — `install_aur` treats the source
names as already satisfying the manifest and skips the `-bin` packages.

## What this does not do

- It does not rewrite mkinitcpio, copy polkit helpers, or apply Plymouth.
  Those stay `install/system/` / ISO late.
- It does not uninstall other compositors. Remove leftover session units
  yourself if they still start on login (`systemctl --user disable --now
  waybar.service`).
- It does not rewrite this repo's Lua/QML from Settings — Settings
  writes `config.json` only.

## Unstow

Conflict backups live under `$HOME/.local/state/modern/stow-backups`.
GNU Stow can also restore from that tree. To leave the desktop:

If a role in `install/manifests/default-apps.json` has a `stow` name
(an external default app), include it in the unstow list too. The
shipped defaults are ModernOS apps and have none.

```bash
cd /path/to/modern_os/stow
stow -D -t "$HOME" hypr shell theme kitty gtk qt bash git modern systemd xdg fontconfig fastfetch pipewire
```

Then start another session of your choice.

## Move a development machine to a fresh install

`scripts/dev-backup.sh` (`modern backup`) packs what the repo does not
hold: `~/.config/modern` without the installer's links (settings,
`secrets.json`, `report-token`, `battlenet.env`, `bashrc.local`),
machine-local files in `~/.config/hypr`, a few files from
`~/.local/state/modern` (install id, launcher and AI history), and the
working copy as a git bundle with its uncommitted changes and new files.
`--with-keys` adds `~/.ssh`, `~/.gitconfig` and the GitHub CLI login,
`--wallpapers DIR` a folder, `--encrypt` locks the archive with gpg.

On the fresh install, `scripts/dev-setup.sh --from FILE`
(`modern dev-setup`) rebuilds the working copy from the bundle (every
branch and unpushed commit), points `~/.config/modern/repo` at it,
installs the git hooks, relinks the dotfiles with
`install.sh --dotfiles-only` and restores the archive. Without `--from`
it clones `dev` from GitHub. `restore` never deletes: a replaced file
stays as `NAME.before-restore-<time>`. Tested by `tests/test-dev-setup.sh`.
