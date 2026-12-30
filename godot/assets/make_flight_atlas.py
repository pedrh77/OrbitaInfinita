"""Bake transparent sprite masks for the Godot 2D atlas, without asset dependencies."""
import math
import struct
import zlib
from pathlib import Path

TILE = 64
WIDTH = TILE * 3
HEIGHT = TILE


def circle(x, y, cx, cy, radius):
    return max(0.0, min(1.0, radius + 0.5 - math.hypot(x - cx, y - cy)))


def planet(x, y):
    alpha = circle(x, y, 32, 32, 31)
    lit = circle(x, y, 26.4, 25.8, 22.6)
    crater = circle(x, y, 44.1, 41.0, 6.2)
    highlight = circle(x, y, 21.8, 21.1, 4.3)
    value = round((0.62 + 0.38 * lit - 0.18 * crater + 0.22 * highlight) * 255)
    return min(255, value), alpha


def speck(x, y):
    return 255, circle(x, y, 32, 32, 28)


def crystal(x, y):
    return 255, max(0.0, min(1.0, 30.5 - abs(x - 32) - abs(y - 32)))


def chunk(kind, content):
    return struct.pack(">I", len(content)) + kind + content + struct.pack(">I", zlib.crc32(kind + content))


if __name__ == "__main__":
    rows = bytearray()
    for y in range(HEIGHT):
        rows.append(0)
        for sprite in (planet, speck, crystal):
            for x in range(TILE):
                value, alpha = sprite(x + 0.5, y + 0.5)
                rows.extend((value, value, value, round(alpha * 255)))
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(rows, 9))
    png += chunk(b"IEND", b"")
    Path(__file__).with_name("flight_atlas.png").write_bytes(png)
