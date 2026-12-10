# Bibliotheque de textures tuilables (512x512) pour Chipe-Oeufs. Usage : python3 make_textures.py <dossier>
import sys, os, numpy as np
from PIL import Image
N = 512
rng = np.random.default_rng(7)
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)

def vnoise(cells, seed):
    r = np.random.default_rng(seed)
    g = r.random((cells, cells))
    x = np.linspace(0, cells, N, endpoint=False); xi = x.astype(int); xf = x - xi
    s = xf * xf * (3 - 2 * xf)
    def at(ix, iy): return g[np.ix_(ix % cells, iy % cells)]
    a = at(xi, xi); b = at(xi + 1, xi); c = at(xi, xi + 1); d = at(xi + 1, xi + 1)
    sx = s[:, None]; sy = s[None, :]
    return (a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy

def fbm(base, seed, oct=4):
    t = 0; amp = 1; tot = 0
    for i in range(oct):
        t = t + amp * vnoise(base * 2 ** i, seed + i); tot += amp; amp *= 0.5
    return t / tot

def col(h, a, b):
    a = np.array(a) / 255.0; b = np.array(b) / 255.0
    return a[None, None, :] * (1 - h[..., None]) + b[None, None, :] * h[..., None]

def save(name, img):
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + ".png"))

yy, xx = np.mgrid[0:N, 0:N]

def bricks(rows, cols, mortar, seed, jitter=0.0):
    """retourne (masque pierre 0/1, valeur aleatoire par pierre)"""
    ph = N / rows; pw = N / cols
    row = (yy // ph).astype(int)
    off = np.where(row % 2 == 0, 0, pw / 2)
    cx = ((xx + off) // pw).astype(int)
    fy = (yy % ph) / ph; fx = ((xx + off) % pw) / pw
    inside = (fy > mortar / ph * 1.0) & (fx > mortar / pw * 1.0)
    r = np.random.default_rng(seed)
    tab = r.random((rows, cols + 1))
    v = tab[row % rows, cx % (cols + 1)]
    return inside, v, fx, fy

# tuile terre cuite (ecailles en rangees)
inside, v, fx, fy = bricks(8, 8, 6, 1)
shade = 0.75 + 0.25 * fy
h = fbm(8, 3)
t = col(v * 0.7 + h * 0.3, (150, 62, 40), (214, 120, 78)) * shade[..., None]
t = np.where(inside[..., None], t, t * 0.45)
save("tuile", t)
# pierre taillee grise
inside, v, fx, fy = bricks(6, 4, 8, 2)
h = fbm(16, 5)
p = col(v * 0.5 + h * 0.5, (96, 98, 108), (160, 162, 170))
p = p * (0.85 + 0.15 * np.minimum(fy, 1 - fy)[..., None] * 3)
p = np.where(inside[..., None], p, np.array([60, 60, 66])[None, None] / 255.0)
save("pierre", p)
# crepi creme
h = fbm(24, 9, 5)
save("crepi", col(h, (226, 214, 190), (246, 238, 220)))
# bois (planches verticales)
pw = N / 8
pl = (xx // pw).astype(int)
r = np.random.default_rng(11); tone = r.random(8)
grain = fbm(4, 13)[:, :] * 0 + np.sin((xx * 0.12 + fbm(6, 14) * 9) ) * 0.5 + 0.5
b = col(tone[pl % 8] * 0.5 + grain * 0.35 + fbm(40, 15) * 0.15, (108, 70, 40), (170, 118, 70))
gap = ((xx % pw) < 3)[..., None]
save("bois", np.where(gap, b * 0.4, b))
# herbe
h = fbm(32, 21, 5)
save("herbe", col(h, (62, 130, 52), (120, 196, 80)))
# terre / chemin
h = fbm(20, 31, 5)
save("terre", col(h, (150, 112, 74), (208, 170, 120)))
# metal brosse
h = fbm(6, 41) * 0.3 + (np.sin(yy * 0.6 + fbm(10, 42) * 6) * 0.5 + 0.5) * 0.15
save("metal", col(h * 2, (132, 138, 150), (206, 210, 220)))
# tissu tisse
wv = ((xx // 4 + yy // 4) % 2).astype(float) * 0.25 + fbm(48, 51) * 0.4
save("tissu", col(wv, (170, 50, 50), (222, 90, 80)))
# coquille d'oeuf (tachetee) : base creme + points
h = fbm(30, 61, 5)
sp = (fbm(60, 62, 2) > 0.62).astype(float) * 0.25
save("coquille", col(np.clip(h - sp, 0, 1), (238, 226, 200), (252, 246, 232)))
# rocher
h = fbm(10, 71, 5); veins = (np.abs(np.sin(xx * 0.03 + fbm(5, 72) * 8)) < 0.04) * 0.15
save("rocher", col(np.clip(h - veins, 0, 1), (104, 104, 112), (170, 168, 172)))
# ecorce
h = np.sin(xx * 0.09 + fbm(8, 81, 3) * 10) * 0.5 + 0.5
save("ecorce", col(h * 0.7 + fbm(30, 82) * 0.3, (84, 58, 38), (134, 98, 66)))
h = fbm(28, 91, 5); lf = (np.sin(xx * 0.2 + fbm(9, 92) * 7) * np.sin(yy * 0.2 + fbm(9, 93) * 7)) * 0.5 + 0.5
save("feuille", col(np.clip(h * 0.6 + lf * 0.4, 0, 1), (150, 150, 150), (232, 232, 232)))
# fourrure neutre (poils), laine neutre (boucles), ecailles neutres
fur = np.sin((xx * 0.35 + fbm(30, 101, 3) * 12)) * 0.5 + 0.5
save("fourrure", col(np.clip(fbm(40, 102) * 0.6 + fur * 0.4, 0, 1), (120, 120, 120), (235, 235, 235)))
cur = (np.sin(xx * 0.13 + fbm(12, 103, 3) * 6) * np.sin(yy * 0.13 + fbm(12, 104, 3) * 6)) * 0.5 + 0.5
save("laine", col(np.clip(cur * 0.7 + fbm(36, 105) * 0.3, 0, 1), (170, 170, 170), (250, 250, 250)))
inside, v, fx, fy = bricks(10, 10, 4, 106)
e = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy))
save("ecailles", col(np.clip(v * 0.3 + e * 1.4 + fbm(20, 107) * 0.2, 0, 1), (110, 110, 110), (240, 240, 240)))
print("OK")
