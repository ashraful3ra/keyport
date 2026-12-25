#!/usr/bin/env python3
"""Draws the Windows installer artwork in KeyPort's colors.

Outputs to build/installer/: sidebar.bmp (164x314, welcome and finish pages),
header.bmp (150x57, top of the other pages) and build/icon.ico.
Run: python3 scripts/make-win-art.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'build' / 'installer'
ICON = ROOT / 'resources' / 'icon.png'
FONT_DIRS = ['/usr/share/fonts/truetype/noto', 'C:/Windows/Fonts']
S = 4  # draw at 4x, then downscale for smooth edges

INK = (11, 15, 23)
INK_DEEP = (8, 11, 18)
BRAND = (23, 200, 174)
BRAND_LIGHT = (62, 227, 200)
TEXT = (232, 237, 245)
MUTED = (139, 150, 168)


def font(bold, size):
    for d in FONT_DIRS:
        p = Path(d) / ('NotoSans-Bold.ttf' if bold else 'NotoSans-Regular.ttf')
        if p.exists():
            return ImageFont.truetype(str(p), size * S)
    return ImageFont.load_default()


def glow(size, center, radius, color, alpha):
    layer = Image.new('RGBA', size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x, y = center
    d.ellipse([x - radius, y - radius, x + radius, y + radius], fill=color + (alpha,))
    return layer.filter(ImageFilter.GaussianBlur(radius * 0.45))


def gradient(size, top, bottom):
    w, h = size
    img = Image.new('RGB', size, top)
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return img


def centered(d, w, y, text, f, fill):
    tw = d.textlength(text, font=f)
    d.text(((w - tw) / 2, y), text, font=f, fill=fill)


def sidebar():
    w, h = 164 * S, 314 * S
    img = gradient((w, h), INK, INK_DEEP).convert('RGBA')
    img.alpha_composite(glow((w, h), (w // 2, 96 * S), 70 * S, BRAND, 70))
    img.alpha_composite(glow((w, h), (w, h), 90 * S, BRAND, 28))

    logo = Image.open(ICON).convert('RGBA').resize((72 * S, 72 * S), Image.LANCZOS)
    img.alpha_composite(logo, ((w - logo.width) // 2, 58 * S))

    d = ImageDraw.Draw(img)
    centered(d, w, 142 * S, 'KeyPort', font(True, 20), TEXT)
    centered(d, w, 172 * S, 'Your keys. Your ports.', font(False, 9), MUTED)
    centered(d, w, 185 * S, 'Your servers.', font(False, 9), MUTED)

    # accent line
    d.rounded_rectangle([(w // 2 - 14 * S), 210 * S, (w // 2 + 14 * S), 212 * S], radius=S, fill=BRAND_LIGHT)

    centered(d, w, 270 * S, 'Free and open source', font(False, 8), MUTED)
    centered(d, w, 284 * S, 'by Ashraful Islam', font(True, 8), BRAND_LIGHT)
    return img.convert('RGB').resize((164, 314), Image.LANCZOS)


def header():
    w, h = 150 * S, 57 * S
    img = Image.new('RGBA', (w, h), INK + (255,))
    img.alpha_composite(glow((w, h), (w - 10 * S, h // 2), 40 * S, BRAND, 60))
    logo = Image.open(ICON).convert('RGBA').resize((34 * S, 34 * S), Image.LANCZOS)
    img.alpha_composite(logo, (w - logo.width - 12 * S, (h - logo.height) // 2))
    return img.convert('RGB').resize((150, 57), Image.LANCZOS)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sidebar().save(OUT / 'sidebar.bmp')
    header().save(OUT / 'header.bmp')
    Image.open(ICON).convert('RGBA').save(ROOT / 'build' / 'icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print('wrote', OUT / 'sidebar.bmp', OUT / 'header.bmp', ROOT / 'build' / 'icon.ico')


if __name__ == '__main__':
    main()
