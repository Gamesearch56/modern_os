# Taskmanager

ModernOS Taskmanager shows what the computer is doing and ends apps that
hang. SUPER + DELETE opens it, and so does the button beside "Leistung"
in the control panel.

## Pages

- **Leistung** (Performance): one card each for the processor, memory,
  graphics card, storage and network. Each card has a small graph. Pick
  one to see its graph for the last 60 seconds and all its figures:
  clock, temperature, load, video memory, power draw, read and write,
  download and upload. The graphics card is left out when the driver
  reports nothing.
- **Apps**: every running app with its CPU, GPU, memory and disk use. Click a
  column to sort by it, and click again to reverse the order. The figures
  update every two seconds. Rows only move every six seconds, or when you
  pick a column, so they do not jump around while you aim at one. "End" asks
  first, then ends the app the same way the Applications panel does
  (`Taskbar.close`). Below the apps are two rows that cannot be ended:
  the ModernOS desktop (the shell, its helpers and this window) and
  background services (PipeWire, portals, Hyprland and the rest).

Ctrl+1 and Ctrl+2 switch pages. Escape closes the confirm step, or the window.

## Keyboard and screen readers

Everything works without a mouse. The window opens with the keyboard on
the side list: Up and Down switch the pages, Right goes into the page,
Left comes back. Tab also moves between the pages, the cards, the column
names and the app list. Up and Down walk the cards and the rows. Enter or Space picks a card or sorts by a column. Delete
ends the app in the focused row, after the same confirm step as the ×
button. A screen reader hears each row as one sentence ("Steam: CPU 4 %,
GPU 17 %, memory 625 MB, disk 31 KB/s"), each graph with its part and
current value, each figure with its label, and each column name with its
sort order.

## How it works

- `taskmanager.qml` runs in its own `qs -p` process with the window class
  `modern.taskmanager`. It is started by `scripts/modern-taskmanager`,
  which brings an open window forward instead of opening a second one.
  The shortcut passes `--toggle`: pressed while the Taskmanager is the
  focused window, it closes it.
  Because it is its own process, it still opens when the shell is busy.
- If the focused window is fullscreen (a hung game), SUPER + DELETE
  leaves fullscreen first so the Taskmanager is not hidden behind it
  (`keybinds.lua` `task_manager`).
- `scripts/lib/taskmgr.py` writes one sample a second while the window is
  open. A sample holds `hw_live.py`'s figures, CPU and GPU use, disk usage,
  and every process except kernel threads, each marked as this user's or
  not (pid, parent, CPU share of the whole
  machine, private memory (`RssAnon`, not RSS, which counts shared pages
  again in every process), disk rate, GPU). GPU per process comes from the DRM
  client stats in `/proc/PID/fdinfo`: the busiest engine. A client that
  several processes share is counted once. amdgpu, i915, xe and nouveau
  report these; where nothing does (the NVIDIA driver), the column shows
  "–". Which fds are GPU fds is rechecked every five seconds, and for new
  processes. The script only reads `/proc` and `/sys`.
- `Services/taskmgrModel.js` splits the processes into apps. Each app owns
  its own pids and everything started below them. A program started from
  a terminal stays its own app when it has its own window. A Chromium web
  app window (class with `__`) shares its browser's processes. The
  browser's own row owns them when it is open; the web app's row says
  where it runs. Each process is
  counted once. A process of another user that an app started (a `sudo`
  ISO build in a terminal) counts for that app; its disk and GPU use
  cannot be read. Other users' processes that no app started (root
  daemons) form the "System processes" row. Settings, Files and the Store are windows of the shell,
  so their rows show no figures of their own, and ending one closes the
  window instead of the shell.
- Ending an app is `TaskManager.confirm()` → `Taskbar.close()` →
  `scripts/kill-app.sh`. That script never signals the shell, Hyprland,
  PipeWire, D-Bus or the portals.

Tests: `tests/test-taskmanager.sh`, which covers the model, the sampler on
a made-up `/proc`, the safety rules and how the window opens.
