#!/usr/bin/env python3
"""Turn one app render into a 1600x1000 clip frame (used by make-clips.sh).

Frame specs:
  window:PATH              a full window render, scaled to cover the frame
  float:PATH               a popover or sheet render, centred on a soft brand-coloured canvas
  sheet:SHEET@WINDOW       a sheet render over a dimmed window render

Usage: compose-frame.py SPEC OUT.png [WIDTH HEIGHT]
Needs Pillow (python3 -m pip install pillow).
"""
import sys
from PIL import Image, ImageDraw, ImageFilter

W, H = 1600, 1000


def cover(img, w, h):
    scale = max(w / img.width, h / img.height)
    resized = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
    left = (resized.width - w) // 2
    top = (resized.height - h) // 2
    return resized.crop((left, top, left + w, top + h))


def canvas(w, h):
    """Light canvas in the app's palette: #F3F5FA with faint cyan, blue and violet light."""
    base = Image.new("RGB", (w, h), (243, 245, 250))
    glow = Image.new("RGB", (w, h), (243, 245, 250))
    draw = ImageDraw.Draw(glow)
    for (cx, cy, r, color) in [(0.12, 0.95, 0.55, (186, 230, 247)), (0.9, 0.1, 0.5, (221, 214, 254)), (0.55, -0.1, 0.45, (205, 222, 254))]:
        x, y, rad = cx * w, cy * h, r * max(w, h)
        draw.ellipse((x - rad, y - rad, x + rad, y + rad), fill=color)
    glow = glow.filter(ImageFilter.GaussianBlur(max(w, h) // 6))
    return Image.blend(base, glow, 0.85)


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius=radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def place(back, item, max_w, max_h, radius):
    scale = min(max_w / item.width, max_h / item.height)
    item = item.resize((round(item.width * scale), round(item.height * scale)), Image.LANCZOS)
    item = rounded(item, round(radius * scale))
    x = (back.width - item.width) // 2
    y = (back.height - item.height) // 2
    shadow = Image.new("RGBA", back.size, (0, 0, 0, 0))
    shape = Image.new("L", item.size, 0)
    ImageDraw.Draw(shape).rounded_rectangle((0, 0, item.width - 1, item.height - 1), radius=round(radius * scale), fill=90)
    shadow.paste((15, 23, 42, 255), (x, y + 24), shape)
    shadow = shadow.filter(ImageFilter.GaussianBlur(36))
    out = back.convert("RGBA")
    out.alpha_composite(shadow)
    out.alpha_composite(item, (x, y))
    return out.convert("RGB")


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    spec, out = sys.argv[1], sys.argv[2]
    w, h = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (W, H)
    kind, _, rest = spec.partition(":")
    if kind == "window":
        frame = cover(Image.open(rest).convert("RGB"), w, h)
    elif kind == "float":
        frame = place(canvas(w, h), Image.open(rest).convert("RGB"), w * 0.86, h * 0.9, 40)
    elif kind == "sheet":
        sheet_path, _, window_path = rest.partition("@")
        back = cover(Image.open(window_path).convert("RGB"), w, h)
        back = Image.blend(back, Image.new("RGB", back.size, (15, 23, 42)), 0.32)
        frame = place(back, Image.open(sheet_path).convert("RGB"), w * 0.8, h * 0.86, 36)
    else:
        sys.exit(f"unknown frame kind: {kind}")
    frame.save(out)


if __name__ == "__main__":
    main()
