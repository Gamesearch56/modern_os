# Gaming

For players and admins: how ModernOS handles games — automatic
fullscreen and optimization, Battle.net, OptiScaler, HDR — and the
optional system tweaks for Proton and native games. Kernel sysctls live under `install/system/` and are **gated** —
`install.sh` never applies them. Read `docs/ISOLATION.md` first.

## Kernel: `vm.max_map_count`

Some Proton/Wine titles mmap huge numbers of regions. The default
`vm.max_map_count` (often 65530) is too low.

Staged file: `install/system/sysctl.d/99-modern-gaming.conf`

```
vm.max_map_count = 1048576
```

Apply only when you want it system-wide:

```bash
sudo cp install/system/sysctl.d/99-modern-gaming.conf /etc/sysctl.d/
sudo sysctl --system
```

## File-descriptor limits

Wine also opens many files. A typical Steam soft limit of **9216** is
too low once Steam starts probing multiple Proton installs
(`d3ddriverquery64` → prefix upgrades on `compatdata/0`). Symptoms:
`Too many open files` in the journal, PipeWire `can't splice`, YouTube
audio dying while scrolling the Steam store.

Shipped (user stow, no root):

```
stow/systemd/.config/systemd/user.conf.d/99-modern-nofile.conf
→ ~/.config/systemd/user.conf.d/99-modern-nofile.conf
DefaultLimitNOFILE=524288:524288
```

After stow: `systemctl --user daemon-reexec` (or log out/in), then restart
Steam. On a system without a systemd user instance, raise `nofile` in
`/etc/security/limits.d/` yourself; ModernOS ships no file for that.

### Too many Proton tools

Keep **one** GE build (plus Steam’s Proton Experimental) under
`~/.local/share/Steam/compatibilitytools.d/`. Extra GE-11-5/11-6/Latest
and UMU copies make Steam re-run GPU probes and upgrade `compatdata/0`
on every startup — that alone can spike load averages into the tens and
starve PipeWire. Park unused tools outside `compatibilitytools.d` (or
delete them).

## `kernel.split_lock_mitigate`

The kernel's split-lock mitigation can add large stalls on some games.
The staged sysctl sets `kernel.split_lock_mitigate = 0`. Measure frame
times before and after; this is a throughput trade against a class of
buggy userspace, not a free lunch. It only takes effect once you copy
the staged sysctl file; `config.json` has no switch for it.

## HDR environment variables

**Do not export these for the whole Hyprland session** — `ENABLE_HDR_WSI=1`
on every child (Steam CEF, browsers) causes lag and video crashes.
`env.lua` intentionally leaves them unset.

Enable **Settings → Gaming → HDR for games** ("HDR für Spiele",
`gaming.hdrSession`)
so `scripts/battlenet` exports them into that Proton prefix (WoW/WC3
inherit them). For Steam titles, paste the same vars into each game’s
launch options. Also turn **HDR on for the display** under Settings →
Displays. Battle.net itself stays on XWayland
(`PROTON_ENABLE_WAYLAND=0`) so its UI does not white-screen.

```
DXVK_HDR=1
ENABLE_HDR_WSI=1
PROTON_ENABLE_HDR=1
# gamescope --hdr-enabled --hdr-debug-force-output -- %command%
```

Do not set `gaming.protonWayland` / `PROTON_ENABLE_WAYLAND=1` session-wide
while using Battle.net’s Chromium UI.
## AMD environment presets

These are **not** injected by `scripts/game-profile.sh`. Paste only the
ones a given title needs:

```
# RADV / Mesa
RADV_PERFTEST=gpl          # graphics pipeline library; try if compile stutters
AMD_VULKAN_ICD=RADV        # force RADV over amdvlk if both are installed
mesa_glthread=true         # GL; ignore for pure Vulkan titles

# DXVK / vkd3d (Proton)
DXVK_ASYNC=1               # legacy; prefer a DXVK build that does not need it
VKD3D_CONFIG=dxr           # raytracing path; title-specific
```

## OptiScaler

[OptiScaler](https://github.com/OptiScaler-Releases/OptiScaler) is
dropped next to a game's EXE as a DXGI (or other) proxy DLL. This repo
never deletes the game's own `dxgi.dll`: `scripts/optiscaler.sh apply`
copies the original into `GAME_DIR/.modern-optiscaler-backup/` first.

```bash
scripts/optiscaler.sh fetch                 # GitHub latest → ~/.local/share/modern/optiscaler/<tag>/
scripts/optiscaler.sh list
scripts/optiscaler.sh games                 # Steam library folders from ~/.steam/steam/steamapps/libraryfolders.vdf
scripts/optiscaler.sh apply GAME_DIR [dxgi] # proxy name without .dll
scripts/optiscaler.sh remove GAME_DIR       # restore backup
```

Needs `curl` and `jq`. A failed network fetch prints a clear error and
leaves the game directory untouched.

## modern game CLI

`scripts/modern-game` is the alias wrapper (`modern game` in
`scripts/modern` execs it):

```bash
modern-game optiscaler fetch
modern-game optiscaler list
modern-game optiscaler apply GAME_DIR [proxy]
modern-game optiscaler remove GAME_DIR
modern-game optiscaler games
```

Launch-option string (no AMD env — see above):

```bash
scripts/game-profile.sh --gamemode --gamescope --mangohud
# → gamemoderun gamescope -- mangohud %command%
```

## Automatic fullscreen and per-window optimize

Hyprland matches Steam (`steam_app_*`), `gamescope`, Wine `*.exe`,
Minecraft, Proton’s `proton-game` window tag, and native titles such as
Project Zomboid (`ProjectZomboid*`, window title `Project Zomboid`) —
see `gaming.matchClass`, `gaming.matchTitle`, and `gaming.matchXdgTag`
in `config.json`. The class the window had when it opened counts too.
Settings → Gaming → Open windows can remember another class
(`gaming.extraClasses`). Launchers stay windowed. The same test fills
**Open now**. Those game windows get:

- **Fullscreen once it can be identified.** A game that already
  covers the screen (exclusive) is left alone. A windowed-fullscreen
  game only asks to be maximized, so the bar stays up; that one is
  covered without telling the client it entered exclusive mode, which
  would drop it back to a tile. A game that is still tiled gets
  fullscreen. The client is told it is borderless, not exclusive:
  exclusive fullscreen on X11 maps the cursor across every monitor, so
  clicks miss the buttons. The check repeats for a few seconds, because
  Proton and native launchers often set the video mode after the
  window maps. The window is sized to the monitor
  (`layout_aware = false`). XWayland's primary output is that same
  monitor. The game's own fullscreen request is suppressed, so
  `SUPER+F` can leave and the window does not flip back on the next
  frame. Client maximize is honored for games;
  browsers still ignore the maximize echo that stuck them fullscreen
  (`windowrules.lua`). Java/LWJGL titles (Project Zomboid) often map
  tiled first and rename after boot. Listeners re-read
  `gaming.autoFullscreen` so the Settings toggle still stops new
  windows from being forced. The bar hides while the focused window is
  exclusive fullscreen; HUD binds and `SUPER+F` set `dont_inhibit` and
  `allow_input_capture` so the game cannot swallow them.
- **Tearing** (`immediate`) — only that window, and only while it is
  exclusive fullscreen. Variable refresh turns off on that window only;
  other monitors keep it. Other clients stay vsync.
- **No blur / no shadow / opaque / content: game** on the game surface
  (no compositor titlebar). The game is drawn as opaque RGB, at a fixed
  size, without the desktop border, corner radius, dim, or glow.

While any of those windows is open, the processor uses its performance
profile (`power-profiles-daemon`) and notifications stay quiet. Both
return when the last one closes. GameMode still applies on top for
titles that ask for it.

`general.allow_tearing` is the master switch; it does not tear browsers
or terminals. Blur and animations stay on for everything else.

If `gamemoded` is installed it is started at login. Steam/Lutris titles
that call GameMode raise the CPU governor for the game's lifetime, then
restore the previous policy.

Settings → Gaming can turn fullscreen or optimize off. An old
`windowRules` entry named `steam-game` is ignored (it used to send games
to `special:game` and hide them). That name is no longer in the defaults.

Fullscreen games cover the bar, so AI (`SUPER + A`) and the taskbar
open as Overlay layer-shell windows — the same path as the launcher and
control panel — instead of bar-anchored popups. The Taskmanager
(`SUPER + DELETE`) is a normal window. It takes the game out of
fullscreen first, so a hung game can still be ended.

## Slow hardware

Settings → Gaming → Performance → "Drop effects for speed" ("Effekte für
Tempo weglassen"). The switch defaults off; it turns on
`gaming.autoOptimize` and `gaming.browserLight` together.

Steam starts from its own launcher entry, unwrapped. Its first start
bootstraps `~/.local/share/Steam`, and anything in front of it (extra
flags, edits to its config files) has stopped that bootstrap before.
For a game that stutters, use its launch options instead, e.g.
`gamemoderun %command%`; `gamemoded` is already started at login. Steam
also needs a 32-bit Vulkan driver for this GPU, which
`install/manifests/30-hw-gpu-*.txt` adds.

`gaming.browserLight` is for the same kind of processor when Vivaldi
takes several seconds to open. The switch runs the graphics thread
inside the browser and drops blur and shadows on Vivaldi windows.
Mail, calendar, and WhatsApp are app windows of that same browser, so
a link in one of them opens a tab there instead of a second profile.
Quit Vivaldi and open it again after toggling. Links and the browser
shortcut go through `modern vivaldi`.

## Battle.net / World of Warcraft (no Lutris)

Preferred stack: **the newest Proton already installed with Steam
(Experimental, otherwise the highest numbered Proton) + XWayland**, with
a stowed `.desktop` so Super+Space lists Battle.net. The system update
does not download a separate runner. Battle.net's Chromium UI under
Proton Wayland often white-screens on Hyprland, so the launcher keeps
Wayland off.

### Packages

- `steam`, `gamemode`, `gamescope`, `umu-launcher` (`30-apps.txt`, every profile)
- `lib32-gamemode` (`50-gaming.txt`)
- `protonup-qt` (AUR, `50-gaming.aur.txt`), for other titles.
- AMD: `vulkan-radeon` + `lib32-vulkan-radeon` (RADV). Prefer RADV over
  `amdvlk` if both are installed (`AMD_VULKAN_ICD=RADV`).

### One-time host tweaks (gated)

```bash
sudo cp install/system/sysctl.d/99-modern-gaming.conf /etc/sysctl.d/
sudo sysctl --system
```

Raises `vm.max_map_count` and optionally disables split-lock mitigation
(see sections above). Raise `nofile` if Wine hits EMFILE.

### Install and launch

Select **Battle.net** in the launcher (`modern battlenet`). No setup file
is needed:

1. `scripts/battlenet` looks for `Battle.net Launcher.exe` in this
   desktop's prefix (`~/.local/share/modern/battlenet/pfx`), in any Steam
   `compatdata/<id>/pfx`, and in a Lutris `~/Games/battlenet` prefix.
2. With none found, the first start downloads Blizzard's
   `Battle.net-Setup.exe` into `~/.cache/modern/` and runs it in this
   desktop's prefix; the next start finds the installed client.
3. The client runs via `umu-run` with the newest Proton Steam has
   already installed. `PROTONPATH` in `battlenet.env` overrides it.
   Without `umu-run`, the same choice is passed to `proton
   waitforexitandrun`. GameMode + RADV + XWayland. No gamescope or
   MangoHud by default.

Started from the app list there is no terminal, so every failure (no
runner, download failed, client died within 30 s) is a notification. The
runner's output is in `~/.local/state/modern/battlenet.log`.

Install **World of Warcraft on NVMe/SSD** (HDD streaming hitching is
common).

`~/.config/modern/battlenet.env` (gitignored, see
`stow/modern/.config/modern/battlenet.env.example`) is optional: it pins
`BATTLENET_EXE`, `WINEPREFIX` or `PROTONPATH` when several installs
exist. `STEAM_APPID` (`steam://rungameid/`) is only used when no
`Battle.net Launcher.exe` is found — Non-Steam AppIDs often fail with
“game configuration is not available” on Linux.

**Battle.net and the games it starts** use that same installed Proton.
A `PROTONPATH` line in `battlenet.env` still selects a different build.

### Hyprland behaviour

- **Battle.net:** excluded from `games.lua` auto-fullscreen/optimize so
  it stays a normal window. Default `windowRules` entry
  `battlenet-launcher` floats, centers, and sizes to `1280 800`.
- **World of Warcraft / Warcraft III:** matched by title (and common
  Proton classes) for Settings → Gaming `autoFullscreen` +
  `autoOptimize` — exclusive FS, tearing, direct scanout, opaque game
  content. The same switch also drops blur, shadows, and wobble on the
  whole desktop for slow laptops (`modules/light_effects.lua`).
  Relaunch the game after a Hyprland reload if an older session still
  maps them windowed.
- **HDR:** enable Settings → Gaming → HDR for games (and Displays
  HDR on the panel). Restart Battle.net so the Proton prefix inherits
  `DXVK_HDR` / `ENABLE_HDR_WSI` / `PROTON_ENABLE_HDR`. Turn HDR on in
  the game’s graphics menu when available.

Existing machines that already have a `windowRules` array must **merge**
`battlenet-launcher` into live `config.json` (JsonAdapter does not
deep-merge rule arrays). Then reload Hyprland / `modern config restore`
is not enough for this key alone — edit or paste the rule.

After first launch, confirm with `hyprctl clients` if the title/class
differs; tighten the rule. WoW’s title must not match Battle.net.

### In-client

- Battle.net: disable **hardware acceleration** if the UI is black/white
  (Settings, or set `"HardwareAcceleration": "false"` in
  `…/AppData/Roaming/Battle.net/Battle.net.config`). The wrapper also
  passes `--in-process-gpu` by default.
- WoW: DirectX 12, exclusive fullscreen, match monitor refresh.
- Optional stutter experiment only: `RADV_PERFTEST=gpl` (not default).

### App manager

- Desktop and icon ship only when the installer Programs tick is on
  (`iso/airootfs/usr/lib/modern/battlenet/`). They are not in `stow/`,
  so an install that leaves the tick off does not get a launcher entry.
- After restow: Super+Space → **Battle.net**
