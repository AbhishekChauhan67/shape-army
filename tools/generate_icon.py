#!/usr/bin/env python3
"""Draws the 1024px app icon with no dependencies:  python3 tools/generate_icon.py"""
import zlib, struct, math
N = 1024
def poly(cx, cy, r, n, rot): return [(cx + r * math.cos(rot + k * 2 * math.pi / n), cy + r * math.sin(rot + k * 2 * math.pi / n)) for k in range(n)]
def dist(p, x, y):
    """Signed distance to a convex polygon (negative inside)."""
    d = -1e9
    for i in range(len(p)):
        (ax, ay), (bx, by) = p[i], p[(i + 1) % len(p)]
        l = math.hypot(bx - ax, by - ay)
        d = max(d, ((x - ax) * (by - ay) - (y - ay) * (bx - ax)) / l)
    return d
shapes = [(poly(330, 512, 190, 6, 0), (64, 156, 255)), (poly(330, 262, 120, 3, 0), (64, 200, 255)), (poly(330, 762, 120, 24, 0), (64, 200, 255)),
          (poly(700, 512, 180, 4, 0), (255, 96, 72)), (poly(710, 270, 125, 4, math.pi / 4), (255, 140, 60)), (poly(710, 758, 125, 5, math.pi), (255, 140, 60))]
rows = []
for y in range(N):
    row = bytearray([0])
    for x in range(N):
        qx, qy = max(abs(x - 512) - 232, 0), max(abs(y - 512) - 232, 0)
        a = max(0, min(1, 180 - math.hypot(qx, qy) + .5))
        c = [26 + y * 14 / N, 34 + y * 16 / N, 44 + y * 12 / N]
        if a > 0:
            for p, col in shapes:
                d = dist(p, x, y)
                if d < 14:
                    o = max(0, min(1, 14 - d)); c = [v * (1 - o) + 10 * o for v in c]
                    f = max(0, min(1, .5 - d)); c = [v * (1 - f) + w * f for v, w in zip(c, col)]
        row += bytes([int(c[0]), int(c[1]), int(c[2]), int(a * 255)])
    rows.append(bytes(row))
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open("assets/textures/icon.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))
