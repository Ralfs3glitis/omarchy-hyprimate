"""Draw the Swarm sprite sheets in sprites/ (original art, under this plugin's license).

hyprimate's license doesn't cover the sprites in its repository, so
bin/hyprimate-build replaces them with these before building. Each sheet is
hyprimate's format: 4 x 2 square frames of an 8-frame walk cycle, a black
silhouette on transparency, facing up.

    python3 -I tools/draw-sprites.py
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw

SIDE = 444  # one frame, as in hyprimate's sheets
SCALE = 2  # drawn larger, then scaled down for smooth edges
FRAMES = 8
OUT = Path(__file__).resolve().parent.parent / "sprites"


def sheet(draw_frame):
    image = Image.new("RGBA", (SIDE * 4, SIDE * 2), (0, 0, 0, 0))
    big = SIDE * SCALE
    for frame in range(FRAMES):
        alpha = Image.new("L", (big, big), 0)
        draw_frame(ImageDraw.Draw(alpha), 2 * math.pi * frame / FRAMES, big)
        alpha = alpha.resize((SIDE, SIDE), Image.LANCZOS)
        tile = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 255))
        tile.putalpha(alpha)
        image.paste(tile, ((frame % 4) * SIDE, (frame // 4) * SIDE))
    return image


def ellipse(d, s, cx, cy, rx, ry):
    d.ellipse(((cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s), fill=255)


def limb(d, s, points, width):
    """A thick polyline with round joints, in frame fractions."""
    px = [(x * s, y * s) for x, y in points]
    d.line(px, fill=255, width=int(width * s), joint="curve")
    for x, y in px:
        r = width * s / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)


def polar(x, y, length, degrees):
    a = math.radians(degrees)
    return x + length * math.cos(a), y + length * math.sin(a)


def spider(d, phase, s):
    ellipse(d, s, 0.5, 0.64, 0.14, 0.18)  # abdomen
    ellipse(d, s, 0.5, 0.40, 0.095, 0.105)  # head and thorax
    for side in (-1, 1):
        limb(d, s, [(0.5 + side * 0.03, 0.31), (0.5 + side * 0.045, 0.255)], 0.026)  # palps
        # Front to back: where each leg's knee points, and its foot beyond.
        for leg, (knee, foot, y) in enumerate([(-125, -100, 0.34), (-160, -150, 0.38), (165, 155, 0.43), (130, 110, 0.47)]):
            # Alternating tetrapod gait: legs 1 and 3 on one side move with 2 and 4 on the other.
            swing = 14 * math.sin(phase + math.pi * ((leg + (side > 0)) % 2))
            base = (0.5 + side * 0.07, y)
            mirror = lambda a: 180 - a if side > 0 else a  # noqa: E731
            k = polar(*base, 0.17, mirror(knee + swing))
            f = polar(*k, 0.16, mirror(foot + swing * 1.3))
            limb(d, s, [base, k, f], 0.034)


def cat(d, phase, s):
    ellipse(d, s, 0.5, 0.55, 0.12, 0.21)  # body
    ellipse(d, s, 0.5, 0.40, 0.13, 0.08)  # shoulders
    ellipse(d, s, 0.5, 0.25, 0.095, 0.085)  # head
    for side in (-1, 1):  # ears
        d.polygon([((0.5 + side * 0.035) * s, 0.21 * s), ((0.5 + side * 0.095) * s, 0.13 * s),
                   ((0.5 + side * 0.095) * s, 0.24 * s)], fill=255)
    # Paws: diagonal pairs step together.
    for side in (-1, 1):
        for end, y in ((0, 0.40), (1, 0.70)):
            step = 0.05 * math.sin(phase + math.pi * ((end + (side > 0)) % 2))
            limb(d, s, [(0.5 + side * 0.07, y), (0.5 + side * 0.12, y - step)], 0.06)
    # The tail sways a little behind the stride.
    tail = []
    for k in range(9):
        t = k / 8
        tail.append((0.5 + 0.09 * t * math.sin(phase * 1 - 0.8 + t * 2.4), 0.74 + 0.2 * t))
    limb(d, s, tail, 0.042)


def bird(d, phase, s):
    ellipse(d, s, 0.5, 0.50, 0.065, 0.16)  # body
    ellipse(d, s, 0.5, 0.32, 0.055, 0.06)  # head
    d.polygon([(0.475 * s, 0.29 * s), (0.5 * s, 0.205 * s), (0.525 * s, 0.29 * s)], fill=255)  # beak
    d.polygon([(0.47 * s, 0.62 * s), (0.42 * s, 0.81 * s), (0.5 * s, 0.78 * s), (0.58 * s, 0.81 * s), (0.53 * s, 0.62 * s)], fill=255)  # tail
    # Seen from above, a wingbeat shortens the wings and sweeps their tips back.
    span = 0.39 * (0.62 + 0.38 * math.cos(phase))
    sweep = 0.06 * (1 - math.cos(phase))
    for side in (-1, 1):
        x = lambda v: (0.5 + side * v) * s  # noqa: E731
        d.polygon([
            (x(0.04), 0.42 * s), (x(0.04 + span * 0.5), (0.385 + sweep * 0.5) * s),
            (x(0.04 + span), (0.41 + sweep) * s),
            (x(0.04 + span * 0.55), (0.50 + sweep * 0.6) * s), (x(0.04), 0.56 * s),
        ], fill=255)


def main():
    OUT.mkdir(exist_ok=True)
    for name, draw in (("spider", spider), ("cat", cat), ("bird", bird)):
        sheet(draw).save(OUT / f"{name}.png", optimize=True)
        print(OUT / f"{name}.png")


if __name__ == "__main__":
    main()
