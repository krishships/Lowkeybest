#!/usr/bin/env python3
"""Draw a top-down map of a generated world (logs/world.json -> map.png).

Used because the sandbox has no GPU: this shows the layout the generator chose
(roads, hubs, sightline POIs, slope biomes) without opening Godot.

    python3 tools/render_map.py logs/world.json docs/map.png
"""
import json
import sys
from PIL import Image, ImageDraw

SIZE = 1100
PAD = 60

PROP_COLORS = {
    "tree": (34, 92, 40),
    "grass": (86, 140, 66),
    "bush": (54, 104, 58),
    "scrub": (110, 120, 66),
    "fern": (48, 96, 54),
    "rock": (128, 128, 132),
    "boulder": (108, 106, 112),
    "cliff_rock": (92, 90, 96),
    "ledge": (140, 132, 120),
    "ruin": (176, 170, 152),
    "mushroom": (196, 120, 96),
    "log": (104, 78, 54),
    "korok_rock": (158, 152, 140),
}


def terrain_color(h, s, hmin, hmax):
    t = (h - hmin) / max(1e-6, (hmax - hmin))
    if h < 5.0:
        base = (150, 140, 104)
    elif s > 35:
        base = (96, 92, 98) if h < 70 else (206, 210, 216)
    elif s >= 15:
        base = (112, 104, 88)
    elif h > 82:
        base = (196, 200, 206)
    else:
        base = (62, 112, 52)
    # light by height so ridges read
    k = 0.72 + 0.55 * t
    return tuple(min(255, int(c * k)) for c in base)


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else "logs/world.json"
    dst = sys.argv[2] if len(sys.argv) > 2 else "docs/map.png"
    d = json.load(open(src))
    g = d["grid"]
    heights = d["heights"]
    slopes = d["slopes"]
    world = d["world_size"]
    hmin, hmax = min(heights), max(heights)

    scale = (SIZE - 2 * PAD) / (g - 1)
    img = Image.new("RGB", (SIZE, SIZE), (12, 14, 18))
    px = img.load()
    for z in range(g):
        for x in range(g):
            c = terrain_color(heights[z * g + x], slopes[z * g + x], hmin, hmax)
            X, Y = PAD + x * scale, PAD + z * scale
            for dy in range(int(scale) + 1):
                for dx in range(int(scale) + 1):
                    xx, yy = int(X + dx), int(Y + dy)
                    if 0 <= xx < SIZE and 0 <= yy < SIZE:
                        px[xx, yy] = c
    dr = ImageDraw.Draw(img, "RGBA")

    def to_px(wx, wz):
        return (PAD + (wx + world / 2) / world * (SIZE - 2 * PAD),
                PAD + (wz + world / 2) / world * (SIZE - 2 * PAD))

    # roads
    for cx, cz in d["roads"]:
        wx = cx * (world / (g - 1)) - world / 2
        wz = cz * (world / (g - 1)) - world / 2
        x, y = to_px(wx, wz)
        dr.ellipse([x - 3.2, y - 3.2, x + 3.2, y + 3.2], fill=(238, 226, 196, 235))

    # scattered props
    for kind, wx, wz in d["props"]:
        col = PROP_COLORS.get(kind)
        if not col:
            continue
        x, y = to_px(wx, wz)
        r = 1.9 if kind in ("tree", "bush") else 1.4
        dr.ellipse([x - r, y - r, x + r, y + r], fill=col + (215,))

    # medium ridge blockers
    for wx, wz, _h in d["blockers"]:
        x, y = to_px(wx, wz)
        dr.polygon([(x, y - 5), (x - 4.5, y + 3), (x + 4.5, y + 3)], outline=(250, 240, 210, 210))

    # camps
    for wx, wz, _h in d["camps"]:
        x, y = to_px(wx, wz)
        dr.rectangle([x - 5, y - 5, x + 5, y + 5], outline=(255, 150, 90, 255), width=2)

    # hubs
    for i, (wx, wz, _h) in enumerate(d["hubs"]):
        x, y = to_px(wx, wz)
        dr.ellipse([x - 13, y - 13, x + 13, y + 13], outline=(120, 200, 255, 255), width=3)
        dr.text((x + 15, y - 6), "H%d" % (i + 1), fill=(190, 230, 255, 255))

    # large landmarks
    for wx, wz, _h in d["landmarks"]:
        x, y = to_px(wx, wz)
        dr.polygon([(x, y - 16), (x - 13, y + 11), (x + 13, y + 11)],
                   outline=(255, 255, 255, 255), width=3)

    # shrines (cyan diamond) and towers (gold triangle)
    for wx, wz, _h in d["shrines"]:
        x, y = to_px(wx, wz)
        dr.polygon([(x, y - 9), (x + 9, y), (x, y + 9), (x - 9, y)],
                   fill=(120, 225, 255, 255), outline=(255, 255, 255, 255))
    for wx, wz, _h in d["towers"]:
        x, y = to_px(wx, wz)
        dr.polygon([(x, y - 10), (x - 9, y + 7), (x + 9, y + 7)],
                   fill=(255, 214, 110, 255), outline=(60, 45, 20, 255))

    # frame, title, legend
    dr.rectangle([PAD - 2, PAD - 2, SIZE - PAD + 2, SIZE - PAD + 2], outline=(90, 80, 60, 255), width=2)
    rep = d["report"]
    dr.text((PAD, 18), "TRIANGLE FIELDS  |  seed %d  |  %d m across" % (d["seed"], world),
            fill=(235, 225, 200, 255))
    dr.text((PAD, 36),
            "hubs %d   roads %d cells   landmarks %d   shrines %d   towers %d   camps %d   props %d   clusters %d"
            % (rep["hubs"], rep["road_cells"], rep["landmarks"], rep["shrines"],
               rep["towers"], rep["camps"], rep["props"], rep["clusters"]),
            fill=(190, 185, 170, 255))
    ly = SIZE - PAD + 8
    items = [((120, 200, 255), "hub (valley minimum)"), ((238, 226, 196), "road"),
             ((120, 225, 255), "shrine"), ((255, 214, 110), "tower"),
             ((255, 255, 255), "landmark peak"), ((255, 150, 90), "camp")]
    x = PAD
    for col, label in items:
        dr.ellipse([x, ly + 3, x + 9, ly + 12], fill=col + (255,))
        dr.text((x + 14, ly), label, fill=(200, 195, 180, 255))
        x += 30 + 8 * len(label)
    img.save(dst)
    print("wrote", dst)


if __name__ == "__main__":
    main()
