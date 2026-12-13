# Keybinds

Every default keyboard and mouse shortcut in ModernOS, for end users,
plus where developers find and change them. The in-session cheatsheet
(`SUPER + K`) shows the same list.

Combos are strings in `config.json` → `keybinds`, in Hyprland Lua
`hl.bind()` form (`SUPER + SHIFT + T`). Settings > Keyboard **lists**
that object; it does not write combos. `Modules/Cheatsheet` reads the
same table. Hyprland's Lua reader binds them. The Settings app never
rewrites Lua.

Defaults (also in `stow/modern/.config/modern/config.default.json`):

| Combo | Action | IPC |
|-------|--------|-----|
| `SUPER + SPACE` | Launcher | `qs -c modern ipc call launcher toggle` |
| `SUPER + A` | AI chat | `qs -c modern ipc call ai toggle` |
| `SUPER + M` | Power menu | `qs -c modern ipc call powermenu toggle` |
| `SUPER + N` | Control panel | `qs -c modern ipc call notifications toggle` |
| `SUPER + L` | Lock screen | `qs -c modern ipc call session lock` |
| `SUPER + SHIFT + M` | Exit compositor | `hyprctl dispatch "hl.dsp.exit()"` |
| `SUPER + K` | Cheatsheet | `qs -c modern ipc call cheatsheet toggle` |
| `SUPER + #` | Report a problem | `modern report` |
| `SUPER + Y` | ModernOS Manual | `scripts/modern-manual` |
| `SUPER + I` | System Settings (Hyprland window) | `qs -c modern ipc call settings toggle` |
| `SUPER + W` | Wallpaper picker | `qs -c modern ipc call wallpaper toggle` |
| `SUPER + DELETE` | Taskmanager (keybind id `taskbar`; leaves a fullscreen window first) | `scripts/modern-taskmanager` |
| `SUPER + TAB` | Overview | `qs -c modern ipc call overview toggle` |
| `SUPER + SHIFT + L` | Cycle the focused workspace's layout (dwindle → master → scrolling), saved as `windows.workspaceLayouts` | `qs -c modern ipc call layout cycle` |
| `ALT + TAB` / `ALT + SHIFT + TAB` | Switch windows: a tap goes to the last window, holding Alt opens the Overview on it; releasing Alt switches | `qs -c modern ipc call switcher next` / `prev`, release bind → `commit` |
| `SUPER + T` | Terminal | Configured `apps.defaults.terminal` via `modern-launch` |
| `SUPER + RETURN` | Emergency terminal | `/usr/bin/kitty` (always bound; not in `config.json`) |
| `SUPER + B` | Browser | Configured `apps.defaults.browser` via `modern-launch` |
| `SUPER + SHIFT + B` | Browser private window | Same desktop id, with `--incognito` or `--private-window` |
| `SUPER + E` | File manager | ModernOS File Manager (`modern.files`) via `apps.defaults.fileManager` |
| `SPACE` | File preview. If Nautilus is installed, its own preview owns Space there | `modern filepreview` |
| `SUPER + R` | Spotify | `modern-launch --on-active spotify-launcher` (moves an open window here) |
| `SUPER + Q` | Close HUD/popup/control panel, else focused window | `modern window close` |
| `SUPER + F` | Fullscreen | |
| `SUPER + V` | Toggle floating | `hl.dsp.window.float({ action = "toggle" })` |
| `SUPER + P` | Pseudo-tile | `hl.dsp.window.pseudo()` |
| `SUPER + J` | Arrange: Tiles flips the split, Main window swaps with the main window, Columns steps the column width | |
| `PRINT` | Screenshot region (HUD: still or video) | `modern screenshot region` → stills `~/Pictures/Screenshots`, recordings `~/Videos/Recordings` |
| `SHIFT + PRINT` | Screenshot window | `modern screenshot window` |
| `SUPER + PRINT` | Screenshot full; stops an active recording | `modern screenshot full` |
| `SUPER + LEFT` / `RIGHT` / `UP` / `DOWN` | Move focus | `hl.dsp.focus({ direction })` |
| `SUPER + SHIFT + LEFT` / `RIGHT` / `UP` / `DOWN` | Move the focused window in that direction | `hl.dsp.window.move({ direction })` |
| `SUPER + mouse 272 / 273` | Drag / resize window | |
| Hold back side button (MB4), then move | Move window | `modules/mouse_windows.lua` |
| Hold forward side button (MB5), then move | Resize window | |
| Back + forward side button | Close window (same as `SUPER + Q`) | `modern window close` |
| Back side button + middle click | Toggle floating | |
| Forward side button + middle click | Toggle fullscreen, also in games | |
| Side button click | Back / forward in the app, as before | `scripts/mouse-replay` |
| Middle click / middle drag | Unchanged in every app | |
| Middle click on an Applications entry | Close that window | |
| Window edge + drag | Resize window | |
| Volume, mute, microphone, play, pause, next, previous | Those hardware keys | `modern volume` / `modern media` |
| Brightness up / down | Those hardware keys | `modern brightness` |
| Applications right-click | Float, fullscreen, togglesplit, close | |
| `SUPER + SHIFT + C` | Color picker | |
| `SUPER + SHIFT + V` | Clipboard history | Overlay; `qs ipc call clipboard toggle` |

Gaming mode is a switch in Settings, not a shortcut. Scrolling with Super held does not change workspace.

A side press shorter than 250 ms is always a click, even while the mouse is moving; only a held side button starts a move or resize. The middle button is only taken while a side button is held. The side buttons stay plain back/forward in games and fullscreen windows; forward + middle still toggles fullscreen there. Settings → Keyboard → "Mouse control" ("Maussteuerung") turns the side-button controls off (`input.mouseSideButtons`). `tests/test-mouse-windows-live.py` checks them against the running session with a virtual mouse.

Workspace `SUPER + 1`…`0` and `SUPER + SHIFT + 1`…`0` (move window to
that workspace) match the cheatsheet categories. Three fingers up or
down on the trackpad fade the overview with the swipe; two fingers
then move between the windows. Three fingers sideways still change
workspace.

## Texteditor

Inside a Texteditor window (`docs/EDITOR.md`); the menus show the same keys.

| Combo | Action |
|---|---|
| `CTRL + N` / `CTRL + SHIFT + N` | New document / new window |
| `CTRL + O` / `CTRL + S` / `CTRL + SHIFT + S` | Open / save / save as |
| `CTRL + W` | Close the window (asks about unsaved changes) |
| `CTRL + Z` / `CTRL + Y` | Undo / redo |
| `CTRL + F` / `F3` / `SHIFT + F3` | Find / next / previous |
| `CTRL + H` / `CTRL + G` | Replace / go to line |
| `F5` | Insert time and date |
| `ALT + Z` | Word wrap |
| `CTRL + +` / `CTRL + -` / `CTRL + 0`, `CTRL + wheel` | Zoom in / out / reset |

## Imageviewer

Inside an Imageviewer window (`docs/VIEWER.md`); the menu shows the same keys.

| Combo | Action |
|---|---|
| `→` `SPACE` `PAGE DOWN` `N` / `←` `BACKSPACE` `PAGE UP` `P` | Next / previous picture (wraps) |
| `HOME` `G G` / `END` `SHIFT + G` | First / last picture |
| `↑` `+` `=` `I` / `↓` `-` `O`, wheel, pinch | Zoom in / out around the pointer |
| `R` `CTRL + 0` / `A` `1` / `S` | Fit / actual size / switch scaling (shrink, fit, 1:1) |
| double-click | Toggle fit and 100 % |
| `H` `J` `K` `L`, drag | Move the zoomed view |
| `SHIFT + R` `]` / `CTRL + SHIFT + R` `[` | Turn right / left (view only) |
| `CTRL + S` | Save the turn into the file |
| `F` `F11` / `ESC` | Fullscreen / leave fullscreen or stop the slideshow |
| `T` / `CTRL + SPACE` / `D` `CTRL + I` | Slideshow / pause animation / details |
| `CTRL + O` / `CTRL + N` / `CTRL + E` | Open / new window / show in Files |
| `CTRL + C` / `CTRL + SHIFT + C` | Copy picture / copy path |
| `X` / `DEL` | Remove from the list / move to trash (asks) |
| `Q` `CTRL + W` | Close |
| `E` | Edit mode: mark up, pixelate, crop |

In edit mode the keys above are off, so letters go into a text mark:

| Combo | Action |
|---|---|
| `CTRL + Z` / `CTRL + SHIFT + Z` `CTRL + Y` | Undo / redo a mark |
| `CTRL + S` | Save a copy beside the picture (also copied to the clipboard) |
| `ENTER` | Keep the text being typed |
| `ESC` | Drop the text being typed; otherwise leave edit mode (asks when marks would be lost) |

## Mediaplayer

Inside a Mediaplayer window (`docs/PLAYER.md`); the menu shows the same keys. Keys follow mpv.

| Combo | Action |
|---|---|
| `SPACE` `K` `P`, click | Play / pause |
| `→` / `←` | Forward / back by `player.seekSeconds` (5 s) |
| `↑` / `↓` | Jump forward / back by `player.jumpSeconds` (60 s) |
| `.` / `,` | Next / previous frame (pauses) |
| `]` / `[` / `BACKSPACE` | Faster / slower / normal speed |
| `0` `*` `CTRL + ↑` / `9` `/` `CTRL + ↓`, wheel | Louder / quieter |
| `M` | Mute |
| `CTRL` + wheel, pinch / drag | Zoom around the pointer / pan while zoomed |
| `J` `V` / `#` | Next subtitles (then off) / next audio track |
| `>` `N` `PAGE DOWN` / `<` `SHIFT + N` `PAGE UP` | Next / previous file (wraps) |
| `SHIFT + L` | Repeat the file |
| `S` | Save the frame to Pictures/Screenshots |
| `SHIFT + R` / `CTRL + SHIFT + R` | Turn the picture right / left (view only) |
| `F` `F11`, double-click / `ESC` | Fullscreen / leave fullscreen |
| `CTRL + O` / `CTRL + N` / `CTRL + E` / `CTRL + SHIFT + C` | Open / new window / show in Files / copy path |
| `Q` `CTRL + W` | Close |
| `E` | Edit mode: marks on the video |

In edit mode the keys above are off, so letters go into a text mark:

| Combo | Action |
|---|---|
| `SPACE` | Play / pause (find the next spot) |
| `CTRL + Z` / `CTRL + SHIFT + Z` `CTRL + Y` | Undo / redo a mark |
| `CTRL + S` | Save an MP4 copy beside the video (also copied to the clipboard as a file) |
| `ENTER` | Keep the text being typed |
| `ESC` | Drop the text being typed; otherwise leave edit mode (asks when marks would be lost) |

Live list: press `SUPER + K`. Media lists the hardware keys. Mouse lists Super+mouse and the window edge. CLI: `scripts/modern <target> <function>`
(`qs -c modern ipc` wrapper).
