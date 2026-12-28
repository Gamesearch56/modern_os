#!/usr/bin/env python3
"""Prints a QEMU screendump (PPM) small enough for a CI log.

First line: "ppm-to-log WIDTH HEIGHT", then base64 of zlib of rows with two
pixels per byte, 16 greys, half the size. Usage: ppm-to-log.py FILE
"""

import base64
import sys
import textwrap
import zlib


def small(data: bytes, step: int = 2) -> tuple[int, int, bytes]:
    fields, at = [], 0
    while len(fields) < 4:
        end = at
        while data[end : end + 1] not in (b" ", b"\n", b"\t"):
            end += 1
        fields.append(data[at:end])
        at = end + 1
    if fields[0] != b"P6" or fields[3] != b"255":
        raise SystemExit("ppm-to-log: not a P6 picture")
    width, height = int(fields[1]), int(fields[2])
    cols = width // step // 2 * 2
    rows = height // step
    out = bytearray()
    for y in range(rows):
        line = data[at + y * step * width * 3 : at + (y * step + 1) * width * 3]
        # The brightest of the skipped neighbours, so thin letters stay.
        grey = [
            max(line[(x * step + s) * 3 + c] for s in range(step) for c in range(3)) >> 4
            for x in range(cols)
        ]
        out += bytes(a << 4 | b for a, b in zip(grey[::2], grey[1::2]))
    return cols, rows, bytes(out)


if __name__ == "__main__":
    with open(sys.argv[1], "rb") as handle:
        w, h, pixels = small(handle.read())
    print(f"ppm-to-log {w} {h}")
    print("\n".join(textwrap.wrap(base64.b64encode(zlib.compress(pixels, 9)).decode(), 160)))
