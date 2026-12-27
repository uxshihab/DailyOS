#!/usr/bin/env python3
"""Draws the app icon, the sun friend above the water, in every size the Mac and Windows apps need.

Usage: make-app-icon.py            (needs Pillow; writes into the repository)
Every cell of the picture is a whole number of pixels in every size, so it stays sharp; the sky and
the water fill what's left. The small sizes have a drawing of their own with fewer cells.
"""
import pathlib

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
SKY, WATER, SUN, LIGHT, BASE, INK = "#8FD0FF", "#2F86FF", "#FFC21F", "#FFE07A", "#FF9A2E", "#14203D"

# (cells across, the row where the water starts, [(x, y, width, height, colour)])
LARGE = (18, 13, [
    (8, 3, 2, 2, SUN), (4, 4, 1, 1, SUN), (5, 5, 1, 1, SUN), (13, 4, 1, 1, SUN), (12, 5, 1, 1, SUN),
    (7, 6, 4, 1, SUN), (5, 7, 8, 1, SUN), (4, 8, 10, 1, SUN), (3, 9, 12, 3, SUN),
    (7, 6, 2, 1, LIGHT), (5, 7, 2, 1, LIGHT), (4, 8, 1, 1, LIGHT), (3, 12, 12, 1, BASE),
    (6, 9, 1, 2, INK), (11, 9, 1, 2, INK), (5, 14, 8, 1, SUN), (7, 16, 4, 1, SUN)])
SMALL = (16, 11, [
    (7, 3, 2, 1, SUN), (3, 4, 1, 1, SUN), (12, 4, 1, 1, SUN),
    (7, 5, 2, 1, SUN), (5, 6, 6, 1, SUN), (4, 7, 8, 1, SUN), (3, 8, 10, 2, SUN), (3, 10, 10, 1, BASE),
    (6, 8, 1, 2, INK), (9, 8, 1, 2, INK), (5, 13, 6, 1, SUN)])


def tile(size, drawing, cell, corner, lift=0):
    """The picture on a rounded square."""
    across, water, parts = drawing
    left = (size - across * cell) // 2
    top = left - lift
    image = Image.new("RGB", (size, size), SKY)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, top + water * cell, size, size), WATER)
    for x, y, width, height, colour in parts:
        draw.rectangle((left + x * cell, top + y * cell, left + (x + width) * cell - 1, top + (y + height) * cell - 1), colour)
    big = Image.new("L", (size * 8, size * 8))
    ImageDraw.Draw(big).rounded_rectangle((0, 0, size * 8 - 1, size * 8 - 1), corner * 8, 255)
    image.putalpha(big.resize((size, size), Image.LANCZOS))
    return image


def on_mac(size):
    """The tile with the margins and the shadow every Mac icon has."""
    inside, drawing, cell = {16: (14, SMALL, 1), 32: (28, SMALL, 2), 64: (52, LARGE, 3), 128: (104, LARGE, 6),
                             256: (206, LARGE, 11), 512: (412, LARGE, 23), 1024: (824, LARGE, 46)}[size]
    picture = Image.new("RGBA", (size, size))
    place = (size - inside) // 2
    picture.paste(tile(inside, drawing, cell, inside * 0.225), (place, place))
    if size >= 64:
        shadow = Image.new("L", (size, size))
        shadow.paste(picture.getchannel("A"), (0, round(size * 0.012)))
        shadow = shadow.filter(ImageFilter.GaussianBlur(size * 0.0137)).point(lambda value: int(value * 0.3))
        under = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        under.putalpha(shadow)
        picture = Image.alpha_composite(under, picture)
    return picture


def on_windows(size):
    drawing, cell = {16: (SMALL, 1), 20: (SMALL, 1), 24: (SMALL, 2), 32: (SMALL, 2), 40: (LARGE, 2), 48: (SMALL, 3),
                     64: (SMALL, 4), 128: (LARGE, 7), 256: (LARGE, 14)}[size]
    return tile(size, drawing, cell, size * 0.225, lift=size == 24)


if __name__ == "__main__":
    folder = ROOT / "DailyOS/Resources/Assets.xcassets/AppIcon.appiconset"
    for points in (16, 32, 128, 256, 512):
        on_mac(points).save(folder / f"icon_{points}x{points}.png", optimize=True)
        on_mac(points * 2).save(folder / f"icon_{points}x{points}@2x.png", optimize=True)
    assets = ROOT / "Windows/src/DailyOS/Assets"
    sizes = (16, 20, 24, 32, 40, 48, 64, 128, 256)
    pictures = [on_windows(size) for size in sizes]
    pictures[-1].save(assets / "Dayglim.png", optimize=True)
    pictures[-1].save(assets / "Dayglim.ico", sizes=[(size, size) for size in sizes], append_images=pictures[:-1])
