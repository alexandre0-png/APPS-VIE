# Wild Rush (Jeu 2) : IDENTITE DES MENUS « affiche de rodeo / billet de fete foraine du Far West ».
# Boite a outils Pillow + numpy partagee par v9_identite.py : dessin sur-echantillonne (SS), bruit periodique (tuiles sans
# couture), relief (emboss) a partir d'un masque, degrades, formes a coins en encoche. Aucune dependance Roblox / Blender.
# Les textures sont rendues a 2x leur taille affichee (SliceScale = 0.5 cote Roblox) pour rester nettes sur ecran dense.
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops

SS = 3  # sur-echantillonnage du dessin avant reduction (anti-crenelage)

# ---- palette (reprise par Theme.lua : une seule source de verite cote code, ici les teintes de rendu) ----
BOIS = (112, 74, 46)
BOIS_CLAIR = (150, 104, 66)
BOIS_SOMBRE = (66, 42, 26)
CUIR = (44, 28, 19)
CUIR_CLAIR = (84, 56, 36)
LAITON = (214, 164, 64)
LAITON_CLAIR = (255, 224, 140)
LAITON_SOMBRE = (128, 88, 28)
PAPIER = (246, 232, 200)
PAPIER_OMBRE = (214, 192, 150)
ENCRE = (58, 36, 22)
ROUGE = (178, 52, 40)
ROUGE_SOMBRE = (104, 26, 22)
CREME = (255, 240, 200)


def arr(img):
    return np.asarray(img).astype(np.float32)


def to_img(a, mode="RGBA"):
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), mode)


def down(img, f=SS):
    return img.resize((img.width // f, img.height // f), Image.LANCZOS)


def canvas(w, h, ss=SS, color=(0, 0, 0, 0)):
    return Image.new("RGBA", (w * ss, h * ss), color)


def mask_of(size, draw_fn, ss=SS):
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    draw_fn(d)
    return m


def pnoise(h, w, sx, sy, seed=0, periodic=True):
    """Bruit gaussien filtre (ecart sx horizontal, sy vertical, en px), periodique : tuile sans couture. Valeurs ~ N(0,1)."""
    rng = np.random.default_rng(seed)
    n = rng.standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    filt = np.exp(-2 * (math.pi ** 2) * ((fx * sx) ** 2 + (fy * sy) ** 2))
    out = np.real(np.fft.ifft2(np.fft.fft2(n) * filt))
    out -= out.mean()
    out /= out.std() + 1e-9
    return out


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def vgrad(w, h, top, bottom):
    t = np.linspace(0, 1, h)[:, None, None]
    top = np.array(top, np.float32)[None, None, :]
    bottom = np.array(bottom, np.float32)[None, None, :]
    g = top + (bottom - top) * t
    return np.repeat(g, w, axis=1)


def emboss(mask, base, depth=6.0, light=(-0.55, -0.8), ambient=0.62, gain=0.9, spec=0.35, spec_pow=18, blur=None):
    """Relief d'une forme : `mask` (L) -> image RGBA de couleur `base` (rgb ou tableau HxWx3) eclairee par la gauche/haut.
    depth = rayon de lissage du masque (px) : plus grand = bord plus arrondi. Renvoie RGBA (alpha = masque)."""
    m = arr(mask) / 255.0
    sm = arr(mask.filter(ImageFilter.GaussianBlur(blur if blur is not None else depth))) / 255.0
    gy, gx = np.gradient(sm)
    mag = depth * 2.2
    nx, ny = -gx * mag, -gy * mag
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / ln, ny / ln, nz / ln
    lx, ly = light
    lz = 0.75
    ll = math.sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / ll, ly / ll, lz / ll
    diff = np.clip(nx * lx + ny * ly + nz * lz, 0, 1)
    shade = ambient + gain * (diff - lz) * 1.6
    shade = np.clip(shade, 0.25, 1.6)
    hx, hy, hz = lx, ly, lz + 1
    hl = math.sqrt(hx * hx + hy * hy + hz * hz)
    sp = np.clip((nx * hx + ny * hy + nz * hz) / hl, 0, 1) ** spec_pow * spec
    if isinstance(base, tuple):
        col = np.ones(m.shape + (3,), np.float32) * np.array(base, np.float32)
    else:
        col = base.astype(np.float32)
    rgb = col * shade[:, :, None] + 255 * sp[:, :, None]
    out = np.dstack([rgb, m * 255.0])
    return to_img(out)


def shadow(mask, offset=(0, 4), blur=6, alpha=0.5, color=(20, 10, 4)):
    """Ombre portee d'un masque (L) : image RGBA a composer SOUS la forme."""
    sh = Image.new("L", mask.size, 0)
    sh.paste(mask, offset)
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    a = (arr(sh) * alpha).astype(np.float32)
    rgb = np.ones(a.shape + (3,), np.float32) * np.array(color, np.float32)
    return to_img(np.dstack([rgb, a]))


def over(base, layer, pos=(0, 0)):
    base.alpha_composite(layer, pos)
    return base


def tinted(mask, color, alpha=1.0):
    a = (arr(mask) * alpha)
    rgb = np.ones(a.shape + (3,), np.float32) * np.array(color, np.float32)
    return to_img(np.dstack([rgb, a]))


def rrect_mask(size, box, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m


def ticket_mask(size, box, bite, r=0):
    """Rectangle a coins en ENCOCHE (billet) : quart de disque retire a chaque coin."""
    x0, y0, x1, y1 = box
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle(box, r, fill=255) if r else d.rectangle(box, fill=255)
    for cx, cy in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        d.ellipse((cx - bite, cy - bite, cx + bite, cy + bite), fill=0)
    return m


def grain_wood(h, w, seed, vertical=True, base=BOIS, var=0.16):
    """Texture de bois (HxWx3) : veines allongees, nuances, quelques noeuds."""
    if vertical:
        veins = pnoise(h, w, 1.3, 38, seed)
        fine = pnoise(h, w, 0.7, 7, seed + 1)
        big = pnoise(h, w, 22, 120, seed + 2)
    else:
        veins = pnoise(h, w, 38, 1.3, seed)
        fine = pnoise(h, w, 7, 0.7, seed + 1)
        big = pnoise(h, w, 120, 22, seed + 2)
    t = 1 + var * (0.55 * veins + 0.25 * fine + 0.5 * big)
    col = np.array(base, np.float32)[None, None, :] * t[:, :, None]
    return col


def stroke_poly(d, pts, width, fill):
    d.line(pts, fill=fill, width=width, joint="curve")
