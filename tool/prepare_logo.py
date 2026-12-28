#!/usr/bin/env python3
"""Prepara los PNG de la marca a partir del logo original de ATV Podcast.

Entrada: assets/branding/logo_original.png (cuadro morado con barras
blancas tipo ondas y "ATV PODCAST" en blanco abajo).

Salida:
- assets/branding/logo.png            logo cuadrado completo (bienvenida).
- assets/branding/mark.png            cuadro morado solo con las barras
                                      (avatar, portada por defecto).
- assets/branding/bars.png            barras blancas sobre transparente
                                      (capa frontal del icono de Android).
- assets/branding/wordmark_dark.png   "ATV PODCAST" en blanco (tema oscuro).
- assets/branding/wordmark_light.png  "ATV PODCAST" en morado (tema claro).
- android/app/src/main/res/drawable/ic_stat_atv.xml
                                      icono de la notificación (vector).

Solo hace falta volver a correrlo si cambia el logo original:
    pip install pillow numpy && python3 tool/prepare_logo.py
"""
import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
BRAND = ROOT / "assets/branding"


def _components(mask, axis_gap=3):
    """Agrupa índices consecutivos (separados por más de axis_gap)."""
    idx = np.where(mask)[0]
    groups, start, prev = [], idx[0], idx[0]
    for i in idx[1:]:
        if i - prev > axis_gap:
            groups.append((start, prev))
            start = i
        prev = i
    groups.append((start, prev))
    return groups


def main():
    src = Image.open(BRAND / "logo_original.png").convert("RGB")
    rgb = np.asarray(src).astype(float)
    h, w, _ = rgb.shape
    white = rgb.min(axis=2) > 200
    bg = np.median(rgb[: h // 10, : w // 10].reshape(-1, 3), axis=0)
    bg_color = tuple(int(round(c)) for c in bg)

    # Separar barras (arriba) y texto (abajo) por la franja vacía.
    rows = _components(white.any(axis=1), axis_gap=20)
    bars_rows, text_rows = rows[0], rows[-1]
    bars_mask = np.zeros_like(white)
    bars_mask[bars_rows[0]:bars_rows[1] + 1] = True
    text_mask = np.zeros_like(white)
    text_mask[text_rows[0]:text_rows[1] + 1] = True

    # Alfa del blanco sobre el morado (el verde del fondo es casi 0).
    alpha = np.clip((rgb[..., 1] - bg[1]) / (255 - bg[1]), 0, 1)

    def crop_layer(mask, color, pad_frac):
        ys, xs = np.where(white & mask)
        pad = int(pad_frac * max(ys.max() - ys.min(), xs.max() - xs.min()))
        y0, y1 = ys.min() - pad, ys.max() + pad + 1
        x0, x1 = xs.min() - pad, xs.max() + pad + 1
        a = (alpha * mask)[y0:y1, x0:x1]
        layer = np.zeros((y1 - y0, x1 - x0, 4), dtype=np.uint8)
        layer[..., :3] = color
        layer[..., 3] = np.round(a * 255).astype(np.uint8)
        return Image.fromarray(layer, "RGBA")

    # 1) Logo completo.
    src.resize((768, 768), Image.LANCZOS).save(BRAND / "logo.png",
                                               optimize=True)

    # 2) Barras sobre transparente.
    bars = crop_layer(bars_mask, (255, 255, 255), 0.0)
    bars.save(BRAND / "bars.png", optimize=True)

    # 3) Cuadro morado solo con las barras, centradas (66 % del alto).
    size = 512
    tile = Image.new("RGBA", (size, size), bg_color + (255,))
    bh = int(size * 0.66)
    bw = round(bars.width * bh / bars.height)
    b = bars.resize((bw, bh), Image.LANCZOS)
    tile.alpha_composite(b, ((size - bw) // 2, (size - bh) // 2))
    tile.convert("RGB").save(BRAND / "mark.png", optimize=True)

    # 4) Texto ATV PODCAST en blanco y en el morado del logo.
    crop_layer(text_mask, (255, 255, 255), 0.02).save(
        BRAND / "wordmark_dark.png", optimize=True)
    crop_layer(text_mask, bg_color, 0.02).save(
        BRAND / "wordmark_light.png", optimize=True)

    # 5) Icono de notificación: cada barra como píldora en un vector 24 dp.
    ys, xs = np.where(white & bars_mask)
    bx0, by0, bx1, by1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    scale = 20.0 / max(bx1 - bx0, by1 - by0)
    ox = 12 - (bx1 - bx0) * scale / 2
    oy = 12 - (by1 - by0) * scale / 2
    paths = []
    for cx0, cx1 in _components((white & bars_mask).any(axis=0)):
        col = (white & bars_mask)[:, cx0:cx1 + 1].any(axis=1)
        for ry0, ry1 in _components(col):
            x = ox + (cx0 - bx0) * scale
            y = oy + (ry0 - by0) * scale
            pw = (cx1 + 1 - cx0) * scale
            ph = (ry1 + 1 - ry0) * scale
            r = pw / 2
            paths.append(
                f'    <path android:fillColor="#FFFFFF" android:pathData="'
                f"M{x + r:.2f},{y:.2f} a{r:.2f},{r:.2f} 0 0,1 {r:.2f},{r:.2f} "
                f"v{ph - 2 * r:.2f} a{r:.2f},{r:.2f} 0 0,1 {-r:.2f},{r:.2f} "
                f"a{r:.2f},{r:.2f} 0 0,1 {-r:.2f},{-r:.2f} v{-(ph - 2 * r):.2f} "
                f'a{r:.2f},{r:.2f} 0 0,1 {r:.2f},{-r:.2f}z"/>')
    xml = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<!-- Generado por tool/prepare_logo.py: barras del logo ATV PODCAST\n"
        "     para el icono pequeño de la notificación del reproductor. -->\n"
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="24dp"\n'
        '    android:height="24dp"\n'
        '    android:viewportWidth="24"\n'
        '    android:viewportHeight="24">\n'
        + "\n".join(paths) + "\n</vector>\n")
    out = ROOT / "android/app/src/main/res/drawable/ic_stat_atv.xml"
    out.write_text(xml)
    print("Logo preparado. Fondo:", "#%02X%02X%02X" % bg_color,
          "· barras:", len(paths))


if __name__ == "__main__":
    main()
