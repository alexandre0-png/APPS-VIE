"""Fonds en rayons + halo, composition Pillow (fonds de couleur de rareté/thème)."""
import numpy as np
from PIL import Image, ImageFilter

def _rgb(h): h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)

def burst(size, col, rays=16, light=.42, dark=.58, halo=True, seed=0):
    n = size
    y, x = np.mgrid[0:n, 0:n]; cx = cy = (n - 1) / 2
    dx, dy = (x - cx) / n, (y - cy) / n
    r = np.sqrt(dx ** 2 + dy ** 2) * 2 / 1.0
    ang = np.arctan2(dy, dx)
    c = _rgb(col)
    centre = c + (255 - c) * light; edge = c * (1 - dark * .55)
    t = np.clip(r / 1.15, 0, 1)[..., None] ** 1.15
    img = centre * (1 - t) + edge * t
    ray = (np.sin(ang * rays + .3) > 0).astype(float)
    k = (ray * 0.10 * np.clip(r * 1.3, .15, 1))[..., None]
    img = img * (1 - k) + 255 * k
    if halo:
        g = np.exp(-(r / .52) ** 2 * 2.0)[..., None] * .30
        img = img * (1 - g) + 255 * g
    return Image.fromarray(np.clip(img, 0, 255).astype('uint8')).convert('RGBA')

def compose(fg_path, out, col, size=512, **kw):
    fg = Image.open(fg_path).convert('RGBA')
    bg = burst(fg.width, col, **kw)
    bg.alpha_composite(fg)
    bg = bg.convert('RGB').resize((size, size), Image.LANCZOS)
    bg.save(out)
    return bg
