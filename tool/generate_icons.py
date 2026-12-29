#!/usr/bin/env python3
"""Genera los iconos PNG de ATV Podcast (Android y, si se reactiva, iOS).

Parte de la marca preparada con tool/prepare_logo.py:
- logo.png: cuadro morado con barras y "ATV PODCAST" (icono clásico e iOS).
- bars.png: barras blancas (capa frontal del icono adaptativo de Android;
  el fondo morado está en values/ic_launcher_colors.xml). El texto no va
  en el adaptativo porque las máscaras redondas de Android lo cortarían.

Los PNG de iconos no se guardan en el repo: se generan en CI con este
script antes de compilar. Requiere Pillow:
    pip install pillow && python3 tool/generate_icons.py
"""
import json
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
BRAND = ROOT / "assets/branding"
LOGO = Image.open(BRAND / "logo.png").convert("RGBA")
BARS = Image.open(BRAND / "bars.png").convert("RGBA")
MARK = Image.open(BRAND / "mark.png").convert("RGBA")


def logo_icon(size, rounded=False):
    """Logo cuadrado completo; con esquinas redondeadas para Android."""
    img = LOGO.resize((size, size), Image.LANCZOS)
    if rounded:
        s = size * 4
        mask = Image.new("L", (s, s), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, s, s], radius=int(s * 0.18), fill=255)
        img.putalpha(mask.resize((size, size), Image.LANCZOS))
    return img


def bars_layer(size, height_fraction):
    """Barras blancas centradas sobre transparente."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bh = max(1, round(size * height_fraction))
    bw = max(1, round(BARS.width * bh / BARS.height))
    bars = BARS.resize((bw, bh), Image.LANCZOS)
    img.alpha_composite(bars, ((size - bw) // 2, (size - bh) // 2))
    return img


def main():
    # Android: icono clásico y capa frontal del adaptativo (108 dp, las
    # barras dentro de la zona segura de 66 dp).
    for density, px, fg in [("mdpi", 48, 108), ("hdpi", 72, 162),
                            ("xhdpi", 96, 216), ("xxhdpi", 144, 324),
                            ("xxxhdpi", 192, 432)]:
        folder = ROOT / f"android/app/src/main/res/mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        logo_icon(px, rounded=True).save(folder / "ic_launcher.png")
        bars_layer(fg, 0.50).save(folder / "ic_launcher_foreground.png")
    # iOS (en pausa en CI): asset catalog sin transparencia.
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    contents = json.loads((ios / "Contents.json").read_text())
    for item in contents["images"]:
        name = item.get("filename")
        if not name:
            continue
        px = round(float(item["size"].split("x")[0])
                   * float(item["scale"].replace("x", "")))
        logo_icon(px).convert("RGB").save(ios / name)
    launch = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    contents = json.loads((launch / "Contents.json").read_text())
    for item in contents["images"]:
        name = item.get("filename")
        if not name:
            continue
        scale = int(item.get("scale", "1x").replace("x", ""))
        MARK.resize((168 * scale, 168 * scale), Image.LANCZOS).save(
            launch / name)
    # Web (voxa.atvapp.cc): favicon, iconos de la PWA y maskable (con
    # margen para que Android pueda recortarlo en círculo).
    web = ROOT / "web"
    (web / "icons").mkdir(parents=True, exist_ok=True)
    logo_icon(32, rounded=True).save(web / "favicon.png")
    for px in (192, 512):
        logo_icon(px, rounded=True).save(web / f"icons/Icon-{px}.png")
        mask = Image.new("RGBA", (px, px), (139, 0, 255, 255))
        inner = round(px * 0.8)
        mask.alpha_composite(logo_icon(inner), ((px - inner) // 2,) * 2)
        mask.save(web / f"icons/Icon-maskable-{px}.png")
    print("Iconos generados")


if __name__ == "__main__":
    main()
