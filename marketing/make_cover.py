"""Build marketing/cover.png (630x500), the store page cover.

Usage: python marketing/make_cover.py <godot executable> [font file]
Needs Pillow and a graphics card (the 3D scene cannot render with --headless).
"""
import math
import pathlib
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
OUT_SIZE = (630, 500)
W, H = 1890, 1500  # drawn at 3x, then shrunk for smooth edges
FONT = "C:/Windows/Fonts/SHOWG.TTF"


def render(godot, folder):
    full, cut = folder / "full.png", folder / "cut.png"
    subprocess.run(
        [godot, "--path", str(HERE.parent), "-s", "res://marketing/cover_scene.gd",
         "--", full.as_posix(), cut.as_posix()],
        check=True, timeout=120)
    return Image.open(full).convert("RGBA"), Image.open(cut).convert("RGBA")


def grow(mask, px):
    """Widen a mask by px with round corners."""
    return mask.filter(ImageFilter.GaussianBlur(px / 2)).point(lambda v: min(255, max(0, (v - 6) * 12)))


def tint(mask, color, strength=1.0):
    layer = Image.new("RGBA", (W, H), color + (0,))
    layer.putalpha(mask.point(lambda v: int(v * strength)))
    return layer


def sunburst():
    """Soft golden rays fanning out from behind the king, fading before the ground."""
    rays = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(rays)
    cx, cy, n = W / 2, 800, 28
    for i in range(0, n, 2):
        a, b = (2 * math.pi * (i + k) / n for k in (-0.5, 0.5))
        d.polygon([(cx, cy), (cx + 2500 * math.cos(a), cy + 2500 * math.sin(a)),
                   (cx + 2500 * math.cos(b), cy + 2500 * math.sin(b))], fill=150)
    fade = Image.linear_gradient("L").resize((W, 1000)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    full = Image.new("L", (W, H), 0)
    full.paste(fade.point(lambda v: min(255, v * 2)), (0, 0))
    return ImageChops.multiply(rays.filter(ImageFilter.GaussianBlur(3)), full)


def word_mask(text, size, cy, font_path, arch):
    """Letters on a gentle arch, each tipped a little, like a cartoon logo."""
    font = ImageFont.truetype(font_path, size)
    mask = Image.new("L", (W, H), 0)
    gap = size * 0.02
    widths = [font.getlength(ch) for ch in text]
    total = sum(widths) + gap * (len(text) - 1)
    x = (W - total) / 2
    for i, ch in enumerate(text):
        mid = x + widths[i] / 2
        off = (mid - W / 2) / (total / 2)
        tile = Image.new("L", (size * 2, size * 2), 0)
        ImageDraw.Draw(tile).text((size, size), ch, font=font, fill=255, anchor="mm")
        tile = tile.rotate(-off * arch * 0.12 + (2.5 if i % 2 else -2.5), Image.Resampling.BICUBIC)
        spot = Image.new("L", (W, H), 0)
        spot.paste(tile, (int(mid - size), int(cy + arch * off * off - size)))
        mask = ImageChops.lighter(mask, spot)
        x += widths[i] + gap
    return mask


def gradient(top, bottom, y0, y1):
    img = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = min(1.0, max(0.0, (y - y0) / (y1 - y0)))
        d.line([(0, y), (W, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)) + (255,))
    return img


def title(img, font_path):
    words = [(word_mask("GARDEN", 310, 180, font_path, 45), (255, 250, 150), (255, 160, 20), 70, 300),
             (word_mask("GUARD", 310, 425, font_path, 45), (215, 255, 120), (40, 180, 60), 320, 560)]
    dark = grow(ImageChops.lighter(words[0][0], words[1][0]), 34)
    for drop in range(0, 25, 4):  # thick 3D edge
        img.alpha_composite(tint(ImageChops.offset(dark, 0, drop), (52, 18, 84)))
    for mask, top, bottom, y0, y1 in words:
        img.alpha_composite(tint(grow(mask, 24), (52, 18, 84)))
        img.alpha_composite(tint(grow(mask, 11), (255, 255, 255)))
        fill = gradient(top, bottom, y0, y1)
        fill.putalpha(mask)
        img.alpha_composite(fill)


def main():
    font_path = sys.argv[2] if len(sys.argv) > 2 else FONT
    with tempfile.TemporaryDirectory() as tmp:
        full, cut = render(sys.argv[1], pathlib.Path(tmp))
    full.load()
    alpha = cut.getchannel("A")
    img = full
    rays = Image.composite(Image.new("RGB", (W, H), (255, 205, 90)), Image.new("RGB", (W, H)), sunburst())
    img = ImageChops.screen(img.convert("RGB"), rays)
    img = ImageEnhance.Color(img).enhance(1.15).convert("RGBA")
    title(img, font_path)
    # Outline the characters, then put them back on top so they overlap the title and rays.
    img.alpha_composite(tint(grow(alpha, 12), (45, 18, 70)))
    people = ImageEnhance.Color(full.convert("RGB")).enhance(1.15).convert("RGBA")
    people.putalpha(alpha)
    img.alpha_composite(people)
    img.convert("RGB").resize(OUT_SIZE, Image.Resampling.LANCZOS).save(HERE / "cover.png", optimize=True)


if __name__ == "__main__":
    main()
