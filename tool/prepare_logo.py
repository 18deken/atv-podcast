#!/usr/bin/env python3
"""Prepara los PNG de la marca a partir del logo original de ATV Podcast.

Entrada: assets/branding/logo_original.png (letras ATV blancas, círculo
morado con barras blancas y PODCAST en morado, sobre negro).

Salida (en assets/branding/):
- logo_dark.png   logo completo con fondo transparente (tema oscuro).
- logo_light.png  igual, con las letras ATV en casi negro (tema claro).
- mark.png        solo el círculo morado con barras (iconos y avatar).

Solo hace falta volver a correrlo si cambia el logo original:
    pip install pillow numpy && python3 tool/prepare_logo.py
"""
import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
BRAND = ROOT / "assets/branding"
DARK_TEXT = np.array([17, 17, 17])  # #111111 para las letras en tema claro


def _alpha_from_black(rgb):
    """Quita el fondo negro: opaco en lo que tiene color, borde suave."""
    mx = rgb.max(axis=2)
    alpha = np.clip((mx - 24) / 56.0, 0, 1)
    safe = np.maximum(alpha, 1e-6)[..., None]
    # El original está compuesto sobre negro: color = pixel / alpha.
    color = np.clip(rgb / safe, 0, 255)
    color = np.where(alpha[..., None] > 0, color, 0)
    return color, alpha


def _circle(rgb):
    """Centro y radio del círculo morado (lado derecho del logo)."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    purple = (b > 120) & (r > 60) & (g < 80)
    h, w = purple.shape
    cols = np.arange(w)[None, :]
    rows = np.arange(h)[:, None]
    # El círculo está arriba a la derecha; PODCAST queda abajo.
    region = purple & (cols > w * 0.6) & (rows < h * 0.62)
    ys, xs = np.where(region)
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    radius = max(xs.max() - xs.min(), ys.max() - ys.min()) / 2
    return cx, cy, radius


def _save(color, alpha, path):
    rgba = np.dstack([color, alpha * 255]).round().astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(path, optimize=True)


def main():
    src = Image.open(BRAND / "logo_original.png").convert("RGB")
    rgb = np.asarray(src).astype(float)
    cx, cy, radius = _circle(rgb)
    color, alpha = _alpha_from_black(rgb)

    # Recorte al contenido con un pequeño margen.
    ys, xs = np.where(alpha > 0.05)
    pad = int(0.03 * (ys.max() - ys.min()))
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, rgb.shape[0])
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad + 1, rgb.shape[1])
    crop = (slice(y0, y1), slice(x0, x1))
    _save(color[crop], alpha[crop], BRAND / "logo_dark.png")

    # Tema claro: lo blanco fuera del círculo (letras ATV) pasa a casi negro.
    h, w = alpha.shape
    yy, xx = np.mgrid[0:h, 0:w]
    outside = (xx - cx) ** 2 + (yy - cy) ** 2 > (radius * 1.02) ** 2
    sat = color.max(axis=2) - color.min(axis=2)
    whiteish = outside & (sat < 60)
    light = color.copy()
    light[whiteish] = DARK_TEXT
    _save(light[crop], alpha[crop], BRAND / "logo_light.png")

    # Marca: solo el círculo, recortado cuadrado y con máscara circular.
    r = int(np.ceil(radius)) + 2
    box = (slice(int(cy) - r, int(cy) + r), slice(int(cx) - r, int(cx) + r))
    mark_color = color[box]
    mark_alpha = alpha[box].copy()
    my, mx_ = np.mgrid[0:2 * r, 0:2 * r]
    dist = np.sqrt((mx_ - (cx - (int(cx) - r))) ** 2
                   + (my - (cy - (int(cy) - r))) ** 2)
    mark_alpha *= np.clip(radius + 0.5 - dist, 0, 1)
    _save(mark_color, mark_alpha, BRAND / "mark.png")
    print("Logo preparado:", BRAND)


if __name__ == "__main__":
    main()
