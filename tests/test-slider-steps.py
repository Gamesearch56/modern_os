#!/usr/bin/env python3
"""Every MSlider over a small range sets `decimals`.

MSlider rounds what it reports to `decimals` places, 0 unless set. On a
0..1 range (the Mediaplayer's volume) that left two positions, off and
full; on 1..3 (the face crop zoom) three. A slider whose whole range is
10 or less needs `decimals` written out: > 0 for steps between, or 0
when whole steps are meant.
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                    "stow/shell/.config/quickshell/modern")
fails = []
for dirpath, _, files in os.walk(ROOT):
    for name in files:
        if not name.endswith(".qml") or name == "MSlider.qml":
            continue
        path = os.path.join(dirpath, name)
        text = open(path, encoding="utf-8").read()
        for m in re.finditer(r"\bMSlider\s*\{", text):
            # The slider's own block: up to its matching brace.
            depth, i = 0, m.end() - 1
            while i < len(text):
                depth += {"{": 1, "}": -1}.get(text[i], 0)
                if depth == 0:
                    break
                i += 1
            body = text[m.end():i]
            fr = re.search(r"^\s*from:\s*(-?[0-9.]+)\s*$", body, re.M)
            to = re.search(r"^\s*to:\s*(-?[0-9.]+)\s*$", body, re.M)
            if not (fr and to):
                continue
            span = float(to.group(1)) - float(fr.group(1))
            dec = re.search(r"^\s*decimals:\s*([0-9]+)", body, re.M)
            # decimals: 0 written out is a choice (whole steps, like 1..5 %).
            if span <= 10 and not dec:
                line = text.count("\n", 0, m.start()) + 1
                fails.append("%s:%d: range %g without decimals" % (os.path.relpath(path, ROOT), line, span))
for f in fails:
    print("test-slider-steps: FAIL " + f)
if fails:
    sys.exit(1)
print("test-slider-steps: ok every small-range slider can stop between its ends")
