# Architecture

For developers: how ModernOS is put together — the color and behaviour
data flows, the QML layer rules, the repository layout, and where
config, theme, monitor and translation logic live.

## Data flow

```mermaid
graph TD
  WP[Wallpaper] --> MG[matugen]
  SCHEME["scheme variant + mode + contrast"] --> MG
  MG --> TOK["tokens.json<br/>SINGLE SOURCE OF TRUTH"]
  TOK --> QML[Colors.qml]
  TOK --> GTKC[gtk-3.0 / gtk-4.0]
  TOK --> QTC[kdeglobals + Qt scheme]
  TOK --> KIT[kitty]
  TOK --> VIV[vivaldi theme + custom css]
  TOK --> HYP[hyprland borders]
  TOK --> PLY[plymouth boot/shutdown theme]
  CFG["config.json<br/>behaviour + preferences"] --> LUA[hyprland.lua]
  CFG --> SHELL[Quickshell]
  SET[Settings app] -->|writes| CFG
  SET -->|writes| PROFILE[active theme profile]
  PROFILE --> MG
```

Two flows, deliberately kept separate: **colors** derive from the
wallpaper and the active theme profile; **behaviour** derives from
`config.json`. The Settings app (**System Settings**) is a Hyprland
`FloatingWindow` (title `modern.settings`) and writes JSON only, never
Lua or QML — `hyprland.lua` and the shell parse `config.json` at
load/reload. Page map, aliases, and how to add a section:
`docs/SETTINGS.md`. This one rule is what makes a GUI monitor and
keybind editor safe to build: there is no code generation step that can
produce invalid Lua.

## QML layer pattern

```
Commons/   Tokens.qml Typography.qml Motion.qml Config.qml I18n.qml KeyboardLayouts.qml Logger.qml
           — depends on nothing.

Services/  Hypr Audio Network Bluetooth Brightness Power Notifications Media
           Wallpaper SystemStats Snapshots Update Weather Calendar Ai Secrets
           Passwd KdeConnect Diagnostics Files Store Dock BugReport …
           — imports Commons only. Owns ALL process spawning, IPC, D-Bus and
           filesystem access. Each file is `pragma Singleton` with a
           `Singleton { }` root and a matching line in that directory's
           `qmldir` (docs/DECISIONS.md #19).

Widgets/   MButton MIconButton MSwitch MSlider MCard MChip MListItem
           MTextField MPopup MIcon MText MDialog MTooltip MOverlay
           MLinearProgress MSpinner MSlotBoard MWindowShell …
           — MD3 primitives. Stateless, token-driven, zero system access.

Modules/   Bar/ Launcher/ Dock/ PowerMenu/ Notifications/ Wallpaper/
           Settings/ Store/ Overview/ Session/ Cheatsheet/ Onboarding/
           Files/ Editor/ Viewer/ Player/ BugReport/ …
           — features. Composes Widgets, reads Services.
```

**Rules, enforced by `scripts/lint-layers.sh`:**

- A Module never spawns a process or touches a file — it calls a Service.
- A Service never imports a Module.
- A Widget never imports a Service or a Module.
- A Module never imports another Module's internals, only its `Module.qml`
  entry point.
- Everything a user might want to change lives in `config.json`, never
  hardcoded in QML.

## Directory layout

```
modern_os/
├── AGENTS.md, README.md, LICENSE
├── .cursorrules .cursorignore .gitignore .editorconfig
├── docs/
│   ARCHITECTURE.md DESIGN.md MOTION.md DECISIONS.md INSTALL.md
│   CURSOR-SETUP.md KEYBINDS.md THEMING.md BOOT.md I18N.md WIDGETS.md
│   ISOLATION.md BACKUP.md SECURITY.md GAMING.md TROUBLESHOOTING.md
│   CUTOVER.md SETTINGS.md GIT.md BUGREPORT.md EDITOR.md VIEWER.md
│   PLAYER.md
├── install/
│   ├── install.sh              phased, idempotent, set -euo pipefail
│   ├── lib/                    log.sh ui.sh pkg.sh stow.sh i18n.sh preflight.sh greetd.sh
│   │                            default-apps.sh kernel-boot.sh mirrors.sh ge-proton.sh wifi-wl.sh
│   ├── manifests/               00-base 10-desktop 20-theming 30-apps
│   │                            50-gaming 60-flatpak 90-accounts, hardware layers
│   │                            (+ .aur variants), default-apps.json
│   ├── baseline/                package snapshot from snapshot-packages.sh, for diffing
│   └── system/                  Plymouth, nvidia, polkit usersd, snapper;
│                                greetd configs consumed by install/lib/greetd.sh
├── stow/
│   ├── hypr/.config/hypr/                   hyprland.lua + modules/
│   ├── shell/.config/quickshell/modern/     Commons Services Widgets Modules; Modules/Files is the file manager; Modules/Editor is the Texteditor (own qs process, docs/EDITOR.md); Modules/Viewer is the Imageviewer (own qs process, docs/VIEWER.md); Modules/Player is the Mediaplayer (own qs process, docs/PLAYER.md); Modules/Manual is the documentation reader (own qs process, docs/MANUAL.md); Modules/Dock is the application dock
│   ├── greeter/.config/quickshell/greeter/  shares Session/ with the shell
│   ├── theme/.config/matugen/               config.toml + templates/
│   ├── kitty/ gtk/ qt/ bash/ git/          app configs (default apps: `install/manifests/default-apps.json`)
│   └── modern/.config/modern/               config.default.json, themes/, translations/
├── scripts/    theme-apply.sh wallpaper-*.sh optiscaler.sh game-profile.sh
│               lint-layers.sh snapshot-packages.sh check-isolation.sh
│               doctor.sh modern (IPC CLI) desktop-sync.sh iso-build.sh;
│               lib/ holds the helpers they source or run
├── tests/      test-*.sh / test-*.py run by scripts/ci-check.sh;
│               lib/ holds fake servers (GitHub, CalDAV) for them
├── iso/        releng overlay + airootfs Calamares late (not applied by install.sh)
```

## Config layer

`stow/modern/.config/modern/config.default.json` is the schema and the
shipped defaults — tracked in git. `~/.config/modern/config.json` is the
live, per-machine file — gitignored, created by the installer as a copy
of the default on first run, then mutated only by the Settings app (or by
hand). `Commons/Config.qml` is a `FileView`-backed singleton that watches
it and exposes reactive properties; every consumer (widgets, Hyprland's
Lua reader) re-reads on change, so Settings changes apply live with no
restart.

`hyprland.lua` reads the same file through `lib/json.lua`, a small,
dependency-free JSON decoder (Hyprland's Lua runtime ships no JSON
module), via `modules/config.lua`.

## Theme layer

`themes/<name>.json` profiles (`{ variant, mode, contrast, sourceMode,
fixedSeed }`) plus the current wallpaper feed `matugen`, which writes
`tokens.json` — the single source of truth for every color everywhere.
`scripts/theme-apply.sh` is the only thing that runs matugen and then
copies/merges its template output into every consumer: `Colors.qml`,
GTK 3/4 CSS, `kdeglobals` + Qt color scheme, kitty, Hyprland border
colors, the Vivaldi `Preferences` theme + CSS overlay, and (on explicit
sync) the Plymouth theme. See `docs/THEMING.md` for the full pipeline and
`docs/MOTION.md` for the animation token system layered on top.

## Monitors

No hardcoded output names anywhere. `Services/Hypr` (with
`Services/HyprMonitors`) enumerates monitors
via the Hyprland IPC socket and keys everything on `description + serial`
(via `hyprctl monitors -j`), because connector names (`DP-1`, `DP-2`)
shuffle across reboots and cable changes. Unknown monitors fall back to
`preferred`/`auto`. `monitors.workspaceMode` `fixed` keeps five
workspaces per display from left to right (1–5, 6–10, 11–15, …);
`dynamic` opens on the monitor under the cursor and each bar lists
only that output’s workspaces.
Optional `monitors.rules` pin extra workspaces by description.

The dock is one `PanelWindow` per screen, opposite `bar.position`.
It reserves that edge while it is shown and not auto-hidden, and
reserves nothing while auto-hidden, matching the bar. Pins, themes,
and icon size live in `dock` in `config.json`. `Services/Dock` is the
only writer of that pin list.

## i18n

`translations/{en,de}.json` are the single source, consumed by
`Commons/I18n.qml` (reactive singleton, English fallback,
`I18n.t("bar.volume")`) and `install/lib/i18n.sh` for shell scripts.
Quickshell's QML does not integrate with Qt Linguist (`qsTr()` is dead
code in this environment), so this JSON approach is used everywhere
instead of mixing `envsubst` with duplicated shell loaders. The lookup
function is named `t()`, not `tr()`, for brevity and to stay clear of
the `tr()` every QtObject inherits from Qt Linguist (docs/DECISIONS.md
#18).

## Where things run

Everything under `stow/` becomes a symlink into the **target** user's
`$HOME` via GNU Stow, run from `install.sh` (`--target`, default
`$HOME`). Runtime state the
system generates (not tracked in git) lives in `$HOME/.local/state/modern/`,
`$HOME/.local/share/modern/`, or — for state that must be readable by the
unprivileged `greeter` user without touching `$HOME` — the shared,
world-readable `/var/lib/modern/session/` (see `docs/BOOT.md`).
