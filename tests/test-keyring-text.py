#!/usr/bin/env python3
"""lib/keyring_text.py reads a keyring that GNOME Keyring itself no longer
loads: a line break in a secret split it over two lines."""

import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts" / "lib"))
from keyring_text import is_text, read_items  # noqa: E402

BROKEN = """[keyring]
display-name=Login
ctime=0
mtime=0
lock-on-idle=false
lock-after=false

[2]
item-type=0
display-name=a\\sb
secret={"key":"x
y=1
[z]"}
mtime=1798457340
ctime=1798457340

[2:attribute0]
name=service
type=string
value=Proton

[2:attribute1]
name=number
type=uint32
value=7

[1]
item-type=0
display-name=plain
secret=one
two
mtime=1
ctime=1

[3]
item-type=0
display-name=bytes
binary-secret=00ff
mtime=1
ctime=1

[4]
item-type=0
display-name=nothing stored
mtime=1
ctime=1
"""

with tempfile.TemporaryDirectory() as folder:
    path = Path(folder) / "login.keyring"
    assert not is_text(path)
    path.write_bytes(b"GnomeKeyring\n\r\0\n")
    assert not is_text(path)
    path.write_text(BROKEN)
    assert is_text(path)
    items = read_items(path)

assert [i["label"] for i in items] == ["plain", "a b", "bytes"], items
assert items[0]["secret"] == b"one\ntwo", items[0]
assert items[1]["secret"] == b'{"key":"x\\ny=1\\n[z]"}', items[1]
assert items[1]["attributes"] == {"service": "Proton", "number": "7"}, items[1]
assert items[2]["secret"] == b"\x00\xff", items[2]
print("test-keyring-text: ok")
