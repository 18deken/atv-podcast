#!/usr/bin/env python3
"""Genera los iconos PNG de ATV Podcast (iOS y Android legacy).

El repo solo guarda texto (snapshot UTF-8), así que los PNG se generan
en CI con este script antes de compilar. Requiere Pillow:
    pip install pillow && python3 tool/generate_icons.py
"""
import json
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent


def draw_icon(size, rounded=True, transparent_bg=False):
    s = size * 4
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if not transparent_bg:
        for y in range(s):
            t = y / s
            d.line([(0, y), (s, y)],
                   fill=(int(47 + 20 * t), int(111 - 30 * t),
                         int(222 - 60 * t), 255))
        if rounded:
            mask = Image.new("L", (s, s), 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                [0, 0, s, s], radius=int(s * 0.22), fill=255)
            img.putalpha(mask)
            d = ImageDraw.Draw(img)
    cx = s // 2
    mw, mh, top = int(s * 0.16), int(s * 0.34), int(s * 0.20)
    d.rounded_rectangle([cx - mw // 2, top, cx + mw // 2, top + mh],
                        radius=mw // 2, fill=(255, 255, 255, 255))
    r = int(s * 0.20)
    cy = top + mh - int(s * 0.06)
    d.arc([cx - r, cy - r, cx + r, cy + r], start=15, end=165,
          fill=(255, 255, 255, 255), width=int(s * 0.035))
    d.line([(cx, cy + r), (cx, cy + r + int(s * 0.09))],
           fill=(255, 255, 255, 255), width=int(s * 0.035))
    d.line([(cx - int(s * 0.11), cy + r + int(s * 0.09)),
            (cx + int(s * 0.11), cy + r + int(s * 0.09))],
           fill=(255, 255, 255, 255), width=int(s * 0.035))
    for rr, alpha in [(0.30, 200), (0.40, 120)]:
        rad = int(s * rr)
        cyy = int(s * 0.42)
        d.arc([cx - rad, cyy - rad, cx + rad, cyy + rad], start=-55, end=55,
              fill=(255, 255, 255, alpha), width=int(s * 0.03))
        d.arc([cx - rad, cyy - rad, cx + rad, cyy + rad], start=125, end=235,
              fill=(255, 255, 255, alpha), width=int(s * 0.03))
    return img.resize((size, size), Image.LANCZOS)


def main():
    # iOS: todos los tamaños del asset catalog (sin transparencia).
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    contents = json.loads((ios / "Contents.json").read_text())
    for item in contents["images"]:
        name = item.get("filename")
        if not name:
            continue
        px = round(float(item["size"].split("x")[0])
                   * float(item["scale"].replace("x", "")))
        draw_icon(px, rounded=False).convert("RGB").save(ios / name)
    # Android: mipmaps legacy (el adaptativo es vectorial XML).
    for density, px in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                        ("xxhdpi", 144), ("xxxhdpi", 192)]:
        folder = ROOT / f"android/app/src/main/res/mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        draw_icon(px).save(folder / "ic_launcher.png")
    # iOS: LaunchImage (transparente, como la plantilla).
    launch = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    contents = json.loads((launch / "Contents.json").read_text())
    for item in contents["images"]:
        name = item.get("filename")
        if not name:
            continue
        scale = int(item.get("scale", "1x").replace("x", ""))
        Image.new("RGBA", (scale, scale), (0, 0, 0, 0)).save(launch / name)
    print("Iconos generados")


if __name__ == "__main__":
    main()
