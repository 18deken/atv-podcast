#!/usr/bin/env python3
"""Genera los iconos PNG de ATV Podcast (iOS y Android).

Usa la marca del logo oficial (assets/branding/mark.png: círculo morado
con barras blancas, sacado de logo_original.png con
tool/prepare_logo.py) centrada sobre fondo negro.

Los PNG de iconos no se guardan en el repo: se generan en CI con este
script antes de compilar. Requiere Pillow:
    pip install pillow && python3 tool/generate_icons.py
"""
import json
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
MARK = Image.open(ROOT / "assets/branding/mark.png").convert("RGBA")


def draw_icon(size, mark_fraction=0.78, transparent_bg=False):
    """Icono cuadrado: fondo negro (o transparente) y la marca centrada."""
    bg = (0, 0, 0, 0) if transparent_bg else (0, 0, 0, 255)
    img = Image.new("RGBA", (size, size), bg)
    d = max(1, round(size * mark_fraction))
    mark = MARK.resize((d, d), Image.LANCZOS)
    offset = (size - d) // 2
    img.alpha_composite(mark, (offset, offset))
    return img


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
        draw_icon(px).convert("RGB").save(ios / name)
    # Android: icono legacy y capa frontal del icono adaptativo (108 dp,
    # la marca dentro de la zona segura de 66 dp; el fondo es negro en
    # values/ic_launcher_colors.xml).
    for density, px, fg in [("mdpi", 48, 108), ("hdpi", 72, 162),
                            ("xhdpi", 96, 216), ("xxhdpi", 144, 324),
                            ("xxxhdpi", 192, 432)]:
        folder = ROOT / f"android/app/src/main/res/mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        draw_icon(px).save(folder / "ic_launcher.png")
        draw_icon(fg, mark_fraction=0.58, transparent_bg=True).save(
            folder / "ic_launcher_foreground.png")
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
