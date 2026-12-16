# SPDX-License-Identifier: GPL-2.0-or-later
"""Generates PhantomSign's original app icon and brand glyph.

Usage:  python Tools/make_app_icon.py
Needs:  numpy (BSD-3-Clause) and Pillow (MIT-CMU), only on the machine that
        regenerates the images. The generated PNGs are committed, so the
        GitHub build does not need this script.

Design: a stylised phantom silhouette, violet gradient with a soft glow,
with a hand-drawn signature stroke underneath ("phantom" + "sign").
Everything is drawn from simple maths (signed distance functions), so the
artwork is 100% original and reproducible.
"""
from __future__ import annotations

import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App" / "Resources" / "Assets.xcassets"


def hex_rgb(value: int) -> np.ndarray:
    return np.array([(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF], dtype=np.float64) / 255.0


BACKGROUND = hex_rgb(0x07060B)
DEEP_VIOLET = hex_rgb(0x2A1556)
GLYPH_TOP = hex_rgb(0xE4D4FF)
GLYPH_BOTTOM = hex_rgb(0x8A5CFF)
ACCENT = hex_rgb(0x9B6BFF)
EYE = hex_rgb(0x0D0A18)
STROKE = hex_rgb(0xC9A8FF)


def smooth_alpha(sd: np.ndarray, pixel: float) -> np.ndarray:
    """Anti-aliased coverage from a signed distance (negative = inside)."""
    return np.clip(0.5 - sd / pixel, 0.0, 1.0)


def ghost_sd(x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Approximate signed distance of the phantom silhouette (y grows downward)."""
    half_width = 0.40
    head_cy = -0.12
    head = np.sqrt(x**2 + (y - head_cy) ** 2) - half_width
    t = np.clip((x + half_width) / (2 * half_width), 0.0, 1.0)
    bottom = 0.30 + 0.09 * np.sin(3.0 * np.pi * t) ** 2
    body = np.maximum.reduce([np.abs(x) - half_width, head_cy - y, y - bottom])
    return np.minimum(head, body)


def eyes_sd(x: np.ndarray, y: np.ndarray) -> np.ndarray:
    result = None
    for cx in (-0.145, 0.145):
        rx, ry = 0.062, 0.088
        d = (np.sqrt(((x - cx) / rx) ** 2 + ((y + 0.10) / ry) ** 2) - 1.0) * min(rx, ry)
        result = d if result is None else np.minimum(result, d)
    return result


def signature_sd(x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """A flowing, tapering signature stroke below the phantom."""
    x0, x1 = -0.58, 0.62
    xc = np.clip(x, x0, x1)
    f = 0.60 + 0.045 * np.sin(2.6 * np.pi * (xc - x0)) - 0.05 * (xc - x0)
    df = 0.045 * 2.6 * np.pi * np.cos(2.6 * np.pi * (xc - x0)) - 0.05
    dist = np.abs(y - f) / np.sqrt(1.0 + df**2)
    dist = np.sqrt(dist**2 + (x - xc) ** 2)  # round end caps
    progress = (xc - x0) / (x1 - x0)
    thickness = 0.034 * (1.0 - progress) + 0.010 * progress
    return dist - thickness


def render(size: int, with_background: bool, scale: float) -> Image.Image:
    pixel = 2.0 / size / scale
    coords = (np.arange(size) + 0.5) / size * 2.0 - 1.0
    x, y = np.meshgrid(coords / scale, coords / scale)
    y = y + 0.04 / scale  # optical centring

    ghost = ghost_sd(x, y)
    eyes = eyes_sd(x, y)
    sig = signature_sd(x, y)

    ghost_alpha = smooth_alpha(ghost, pixel)
    eye_alpha = smooth_alpha(eyes, pixel) * ghost_alpha
    sig_alpha = smooth_alpha(sig, pixel)

    vertical = np.clip((y + 0.55) / 1.0, 0.0, 1.0)[..., None]
    glyph_color = GLYPH_TOP * (1 - vertical) + GLYPH_BOTTOM * vertical

    glow = np.exp(-np.maximum(np.minimum(ghost, sig), 0.0) * 9.0)[..., None] * 0.55

    if with_background:
        radius = np.sqrt(x**2 + (y + 0.15) ** 2)[..., None] * scale
        base = DEEP_VIOLET * np.clip(1.0 - radius / 1.25, 0.0, 1.0) + BACKGROUND * np.clip(radius / 1.25, 0.0, 1.0)
        color = base + ACCENT * glow * 0.45
        color = color * (1 - ghost_alpha[..., None]) + glyph_color * ghost_alpha[..., None]
        color = color * (1 - eye_alpha[..., None]) + EYE * eye_alpha[..., None]
        color = color * (1 - sig_alpha[..., None]) + STROKE * sig_alpha[..., None]
        rgb = (np.clip(color, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
        return Image.fromarray(rgb, "RGB")

    alpha = np.clip(ghost_alpha - eye_alpha + sig_alpha, 0.0, 1.0)
    color = glyph_color * ghost_alpha[..., None] + STROKE * sig_alpha[..., None]
    color = np.where(alpha[..., None] > 0, color / np.maximum(ghost_alpha + sig_alpha, 1e-6)[..., None], 0.0)
    rgba = np.dstack([np.clip(color, 0.0, 1.0), alpha])
    return Image.fromarray((rgba * 255.0 + 0.5).astype(np.uint8), "RGBA")


def main() -> None:
    icon_dir = ASSETS / "AppIcon.appiconset"
    glyph_dir = ASSETS / "BrandGlyph.imageset"
    icon_dir.mkdir(parents=True, exist_ok=True)
    glyph_dir.mkdir(parents=True, exist_ok=True)

    render(1024, with_background=True, scale=1.0).save(icon_dir / "AppIcon-1024.png", optimize=True)
    render(600, with_background=False, scale=1.18).save(glyph_dir / "BrandGlyph.png", optimize=True)
    print("Wrote", icon_dir / "AppIcon-1024.png")
    print("Wrote", glyph_dir / "BrandGlyph.png")


if __name__ == "__main__":
    main()
