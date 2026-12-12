#!/usr/bin/env python3
"""The shortcut sheet (SUPER + K, Settings → Keyboard) lists every shortcut.

- Every keybind in config.default.json is in CheatsheetModel.shipped with
  the same combo, so it shows even when an older config.json lacks it.
- Every keybind has a cheatsheet category and a label in en and de.
- Every action keybinds.lua can bind is a shipped keybind.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QS = os.path.join(ROOT, "stow/shell/.config/quickshell/modern")
fail = 0


def err(msg):
    global fail
    print("test-cheatsheet: FAIL " + msg, file=sys.stderr)
    fail = 1


defaults = json.load(open(os.path.join(ROOT, "stow/modern/.config/modern/config.default.json")))["keybinds"]
binds = {k: v for k, v in defaults.items() if not k.startswith("_")}
model = open(os.path.join(QS, "Services/CheatsheetModel.qml"), encoding="utf-8").read()
block = model[model.index("readonly property var shipped: ({"):]
block = block[:block.index("})")]
shipped = dict(re.findall(r'^\s+(\w+): "([^"]*)"', block, re.M))
if shipped != binds:
    err("shipped differs from config.default.json keybinds: %s" % sorted(set(shipped.items()) ^ set(binds.items())))
cats = set(re.findall(r'(\w+): "(?:applications|system|screenshots|media|windowManagement|workspaces|mouse)"', model))
for k in binds:
    if k != "gameMode" and k not in cats:
        err("no cheatsheet category for " + k)
for lang in ("en", "de"):
    t = json.load(open(os.path.join(ROOT, "stow/modern/.config/modern/translations/%s.json" % lang)))["cheatsheet"]["action"]
    for k in list(binds) + re.findall(r'action: "(\w+)"', model):
        if k != "gameMode" and k not in t:
            err("%s: no cheatsheet.action.%s" % (lang, k))
lua = open(os.path.join(ROOT, "stow/hypr/.config/hypr/modules/keybinds.lua"), encoding="utf-8").read()
table = lua[lua.index("local bindings = {"):]
table = table[:table.index("\n}\n")]
for k in re.findall(r"^\s{4}(\w+)\s*=", table, re.M):
    if k not in binds:
        err("keybinds.lua binds %s but it has no default combo" % k)
if not fail:
    print("test-cheatsheet: ok every shortcut is on the sheet, labelled, in both languages")
sys.exit(fail)
