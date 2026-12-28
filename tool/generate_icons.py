#!/usr/bin/env python3
"""Genera los iconos PNG de ATV Podcast (iOS y Android legacy).

Marca: círculo morado/magenta con barras blancas tipo ondas sobre
negro, recreada con Pillow a partir del logo ATV PODCAST (mismo
patrón de barras que lib/main.dart y el icono adaptativo XML).

El repo solo guarda texto (snapshot UTF-8), así que los PNG se generan
en CI con este script antes de compilar. Requiere Pillow:
    pip install pillow && python3 tool/generate_icons.py
"""
import json
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent

# Barras blancas en coordenadas 0..1 del círculo: (x, y, ancho, alto).
BARS = [
    (0.08, 0.42, 0.09, 0.16),
    (0.24, 0.28, 0.10, 0.30),
    (0.24, 0.63, 0.10, 0.18),
    (0.44, 0.14, 0.11, 0.13),
    (0.44, 0.32, 0.11, 0.36),
    (0.44, 0.73, 0.11, 0.13),
    (0.64, 0.28, 0.10, 0.24),
    (0.64, 0.57, 0.10, 0.26),
    (0.82, 0.42, 0.09, 0.16),
]

PURPLE = (139, 0, 255)    # #8B00FF
MAGENTA = (192, 38, 211)  # #C026D3


def _gradient_circle(diameter):
    """Círculo con degradado magenta -> morado y barras blancas."""
    s = diameter * 4
    # Degradado en miniatura y escalado (rápido y suave).
    small = 128
    grad = Image.new("RGB", (small, small))
    px = grad.load()
    for y in range(small):
        for x in range(small):
            t = (x + y) / (2 * small)
            px[x, y] = tuple(
                int(MAGENTA[i] + (PURPLE[i] - MAGENTA[i]) * t) for i in range(3)
            )
    grad = grad.resize((s, s), Image.BILINEAR)
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, s, s], fill=255)
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    img.paste(grad, (0, 0), mask)
    d = ImageDraw.Draw(img)
    for bx, by, bw, bh in BARS:
        x0, y0 = bx * s, by * s
        x1, y1 = (bx + bw) * s, (by + bh) * s
        d.rounded_rectangle([x0, y0, x1, y1], radius=(x1 - x0) / 2,
                            fill=(255, 255, 255, 255))
    return img.resize((diameter, diameter), Image.LANCZOS)


def draw_icon(size, rounded=True, transparent_bg=False):
    """Icono completo: fondo negro y círculo de la marca centrado."""
    s = size * 4
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0 if transparent_bg else 255))
    if rounded and not transparent_bg:
        mask = Image.new("L", (s, s), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, s, s], radius=int(s * 0.22), fill=255)
        img.putalpha(mask)
    circle = _gradient_circle(int(s * 0.78))
    offset = (s - circle.width) // 2
    img.alpha_composite(circle, (offset, offset))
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
    # iOS: LaunchImage con la marca sobre transparente.
    launch = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    contents = json.loads((launch / "Contents.json").read_text())
    for item in contents["images"]:
        name = item.get("filename")
        if not name:
            continue
        scale = int(item.get("scale", "1x").replace("x", ""))
        draw_icon(168 * scale, transparent_bg=True).save(launch / name)
    print("Iconos generados")


if __name__ == "__main__":
    main()
