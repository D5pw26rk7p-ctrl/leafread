"""Generate a 1024x1024 opaque app icon using only the Python standard library.

Used by CI because binary assets cannot be pushed through the GitHub API tool.
No third-party dependencies required.
"""
import math
import struct
import sys
import zlib

SIZE = 1024
default_out = "LeafRead/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
out = sys.argv[1] if len(sys.argv) > 1 else default_out


def chunk(tag: bytes, data: bytes) -> bytes:
    return (
        struct.pack(">I", len(data))
        + tag
        + data
        + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    )


raw = bytearray()
for y in range(SIZE):
    ny = y / (SIZE - 1)
    row = bytearray([0])  # PNG filter type: none
    for x in range(SIZE):
        nx = x / (SIZE - 1)
        # Deep green diagonal gradient background
        r = int(30 - 14 * ny + 6 * nx)
        g = int(92 - 40 * ny + 8 * nx)
        b = int(74 - 30 * ny + 5 * nx)
        # Rotated ellipse -> almond/leaf shape, plus a thin central vein
        ox, oy = nx - 0.50, ny - 0.50
        major = (ox + oy) * 0.7071
        minor = (oy - ox) * 0.7071
        leaf = (major / 0.32) ** 2 + (minor / 0.135) ** 2 < 1.0
        if leaf:
            shade = 1.0 - 0.18 * ny
            r, g, b = int(238 * shade), int(250 * shade), int(232 * shade)
            if abs(minor) < 0.008 and abs(major) < 0.28:
                r, g, b = int(r * 0.62), int(g * 0.68), int(b * 0.64)
        row.extend((max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b))))
    raw.extend(row)

png = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
    + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    + chunk(b"IEND", b"")
)
with open(out, "wb") as f:
    f.write(png)
print("wrote", out, len(png), "bytes")
