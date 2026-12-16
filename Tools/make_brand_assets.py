# SPDX-License-Identifier: GPL-2.0-or-later
"""Builds PhantomSign's app icon and logo from the brand artwork.

Usage:  python Tools/make_brand_assets.py
Needs:  numpy (BSD-3-Clause) and Pillow (MIT-CMU), only on the machine that
        regenerates the images. The generated PNGs are committed, so the
        GitHub build does not need this script.

Input:  Design/brand-reference.png (1536 x 1024). The left half is the icon
        artwork: a hooded phantom with violet eyes holding an APK file,
        drawn inside a glowing rounded frame on black.

Output:
  App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
      Square, opaque, full-bleed 1024 x 1024 icon. The drawn frame is cut
      away and the corners are darkened, because iOS applies its own
      rounded-corner mask.
  App/Resources/Assets.xcassets/BrandGlyph.imageset/BrandGlyph.png
      The phantom logo on a transparent background (for the loading screen,
      Home, Settings and About). Transparency comes from brightness, so the
      glow blends into any dark background.
"""
from __future__ import annotations

import pathlib

import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Design" / "brand-reference.png"
ASSETS = ROOT / "App" / "Resources" / "Assets.xcassets"

# Inside of the drawn frame in the reference image (left, top, right, bottom).
ICON_BOX = (129, 158, 806, 835)
# Inner corner radius of the drawn frame, in source pixels.
FRAME_RADIUS = 115.0
ICON_SIZE = 1024
GLYPH_SIZE = 768


def corner_distance(size: int, radius: float) -> np.ndarray:
    """Signed distance to a rounded square of the given size (negative = inside)."""
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float64) + 0.5
    half = size / 2.0
    qx = np.abs(xs - half) - (half - radius)
    qy = np.abs(ys - half) - (half - radius)
    outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    inside = np.minimum(np.maximum(qx, qy), 0)
    return outside + inside - radius


def make_icon(crop: Image.Image) -> Image.Image:
    pixels = np.asarray(crop, dtype=np.float64)
    size = crop.size[0]
    # Darken everything near or outside the frame's rounded corners, so no
    # part of the drawn frame can show inside the system mask.
    distance = corner_distance(size, FRAME_RADIUS + 10)
    keep = np.clip(-distance / 14.0, 0.0, 1.0)[..., None]
    dark = np.median(pixels[size // 2 - 40:size // 2 + 40, 20:60].reshape(-1, 3), axis=0)
    cleaned = pixels * keep + dark * (1 - keep)
    image = Image.fromarray(np.clip(cleaned, 0, 255).astype(np.uint8), "RGB")
    image = image.resize((ICON_SIZE, ICON_SIZE), Image.LANCZOS)
    return image.filter(ImageFilter.UnsharpMask(radius=1.6, percent=45, threshold=2))


def make_glyph(crop: Image.Image) -> Image.Image:
    image = crop.resize((GLYPH_SIZE, GLYPH_SIZE), Image.LANCZOS)
    image = image.filter(ImageFilter.UnsharpMask(radius=1.4, percent=40, threshold=2))
    rgb = np.asarray(image, dtype=np.float64) / 255.0
    # Brightness becomes opacity: black turns transparent, the glow stays.
    alpha = np.clip((rgb.max(axis=2) - 0.035) / 0.965, 0.0, 1.0)
    # Fade out the background waves and the frame glow towards the edges.
    ys, xs = np.mgrid[0:GLYPH_SIZE, 0:GLYPH_SIZE].astype(np.float64) / GLYPH_SIZE
    radius = np.hypot((xs - 0.50) / 0.50, (ys - 0.50) / 0.50)
    fade = np.clip((0.96 - radius) / 0.22, 0.0, 1.0)
    fade = fade * fade * (3 - 2 * fade)
    alpha = alpha * fade
    safe = np.maximum(alpha, 1e-6)[..., None]
    colour = np.clip(rgb * fade[..., None] / safe, 0.0, 1.0)
    rgba = np.dstack([colour, alpha])
    return Image.fromarray((rgba * 255).round().astype(np.uint8), "RGBA")


def main() -> None:
    source = Image.open(SOURCE).convert("RGB")
    crop = source.crop(ICON_BOX)
    if crop.size[0] != crop.size[1]:
        raise SystemExit(f"icon box is not square: {crop.size}")

    icon_path = ASSETS / "AppIcon.appiconset" / "AppIcon-1024.png"
    make_icon(crop).save(icon_path, optimize=True)
    glyph_path = ASSETS / "BrandGlyph.imageset" / "BrandGlyph.png"
    make_glyph(crop).save(glyph_path, optimize=True)
    for path in (icon_path, glyph_path):
        print(f"wrote {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
