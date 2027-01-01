"""Writes Resources/VieTy.icns: white letters VT on green. Needs only Python and macOS's iconutil.

The menu bar icon has its own script, make-menu-icon.py. Both use the same letter shapes.
"""
import itertools, math, pathlib, struct, subprocess, tempfile, zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOP, BOTTOM = (24, 150, 118), (8, 92, 78)
BODY = 824 / 1024          # share of the canvas that Apple's icon grid gives the shape
LETTERS = 0.60             # letter width as a share of the shape
SMALL_LETTERS = 0.78       # the same up to 32 pixels, where thin strokes blur
ROWS = 8                   # samples per pixel vertically; horizontally the coverage is exact

# 16 x 16 pt, y up, as in make-menu-icon.py.
V = [(0.4, 13), (2.5, 13), (4.05, 6.2), (5.6, 13), (7.7, 13), (5.05, 3), (3.05, 3)]
T = [(8.7, 13), (15.7, 13), (15.7, 11.2), (13.15, 11.2), (13.15, 3), (11.25, 3), (11.25, 11.2), (8.7, 11.2)]


def squircle(size):
    half = size * BODY / 2

    def point(step):
        angle = step * math.tau / 720
        x, y = math.cos(angle), math.sin(angle)
        return (size / 2 + half * math.copysign(abs(x) ** 0.4, x),
                size / 2 + half * math.copysign(abs(y) ** 0.4, y))
    return [point(step) for step in range(720)]


def letter(shape, size):
    scale = size * BODY * (SMALL_LETTERS if size <= 32 else LETTERS) / 15.3
    return [(size / 2 + (x - 8.05) * scale, size / 2 - (y - 8) * scale) for x, y in shape]


def row_coverage(polygon, row, size):
    """How much of each pixel in the row the polygon covers, 0 to 1."""
    change = [0.0] * (size + 2)
    for sample in range(ROWS):
        y = row + (sample + 0.5) / ROWS
        crossings = sorted(
            ax + (y - ay) * (bx - ax) / (by - ay)
            for (ax, ay), (bx, by) in zip(polygon, polygon[1:] + polygon[:1]) if (ay <= y) != (by <= y))
        for left, right in zip(crossings[::2], crossings[1::2]):
            # An edge at x changes its own pixel in part and every later pixel in full.
            for x, sign in ((left, 1), (right, -1)):
                pixel = int(x)
                change[pixel] += sign * (pixel + 1 - x)
                change[pixel + 1] += sign * (x - pixel)
    return [min(1.0, max(0.0, total / ROWS)) for total in itertools.accumulate(change[:size])]


def png(size):
    body, letters = squircle(size), [letter(V, size), letter(T, size)]
    rows = bytearray()
    for row in range(size):
        rows.append(0)
        shape = row_coverage(body, row, size)
        ink = [max(pair) for pair in zip(*(row_coverage(each, row, size) for each in letters))]
        ground = [a + (b - a) * row / size for a, b in zip(TOP, BOTTOM)]
        for alpha, white in zip(shape, ink):
            rows += bytes(round(c + (255 - c) * white) for c in ground) + bytes([round(alpha * 255)])

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    header = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"sRGB", b"\0")
            + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        iconset = pathlib.Path(folder, "VieTy.iconset")
        iconset.mkdir()
        images = {size: png(size) for size in (16, 32, 64, 256, 512, 1024, 128)}
        for points in (16, 32, 128, 256, 512):
            (iconset / f"icon_{points}x{points}.png").write_bytes(images[points])
            (iconset / f"icon_{points}x{points}@2x.png").write_bytes(images[points * 2])
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", ROOT / "Resources/VieTy.icns"], check=True)
