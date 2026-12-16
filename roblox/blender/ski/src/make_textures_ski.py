# Textures tuilables 512x512 pour le jeu neige (teinte neutre claire : la teinte RRGGBB du nom de piece est multipliee).
# Usage : python3 make_textures_ski.py ../../textures
import sys, os, numpy as np
from PIL import Image
N = 512
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
yy, xx = np.mgrid[0:N, 0:N]

def vnoise(cx, cy, seed):
    r = np.random.default_rng(seed); g = r.random((cy, cx))
    x = np.linspace(0, cx, N, endpoint=False); y = np.linspace(0, cy, N, endpoint=False)
    xi = x.astype(int); yi = y.astype(int); xf = x - xi; yf = y - yi
    sx = (xf * xf * (3 - 2 * xf))[None, :]; sy = (yf * yf * (3 - 2 * yf))[:, None]
    a = g[np.ix_(yi % cy, xi % cx)]; b = g[np.ix_(yi % cy, (xi + 1) % cx)]
    c = g[np.ix_((yi + 1) % cy, xi % cx)]; d = g[np.ix_((yi + 1) % cy, (xi + 1) % cx)]
    return (a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy

def fbm(cx, cy, seed, oct=4):
    t = 0; amp = 1; tot = 0
    for i in range(oct):
        t = t + amp * vnoise(cx * 2 ** i, cy * 2 ** i, seed + i); tot += amp; amp *= 0.5
    return t / tot

def save(name, rgb):
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + ".png"), optimize=True)

def lerp(a, b, h): a = np.array(a) / 255.0; b = np.array(b) / 255.0; return a[None, None, :] * (1 - h[..., None]) + b[None, None, :] * h[..., None]

# neige : poudreuse grenue, creux bleutes, scintillement fin
h = fbm(6, 6, 11); g = vnoise(128, 128, 21)
base = lerp((214, 224, 238), (252, 253, 255), np.clip(h * 1.3, 0, 1))
sp = (g > 0.93).astype(float) * 0.06
save("neige", base + sp[..., None] + (g[..., None] - 0.5) * 0.03)

# aiguilles : brins fins diriges, nuances de gris (la teinte verte vient du nom)
rng = np.random.default_rng(5); img = np.zeros((N, N)); 
for _ in range(2600):
    x0 = rng.integers(0, N); y0 = rng.integers(0, N); ang = rng.normal(0.9, 0.5); ln = rng.integers(14, 34); v = rng.uniform(0.35, 1.0)
    for t in range(ln):
        xx_ = int(x0 + np.cos(ang) * t) % N; yy_ = int(y0 + np.sin(ang) * t) % N
        img[yy_, xx_] = max(img[yy_, xx_], v * (1 - t / ln * 0.4))
        img[(yy_ + 1) % N, xx_] = max(img[(yy_ + 1) % N, xx_], v * 0.6)
dens = fbm(8, 8, 31)
save("aiguilles", lerp((70, 78, 72), (214, 226, 214), np.clip(img * 0.8 + dens * 0.35, 0, 1)))

# rondins : 4 rondins horizontaux par tuile, fil du bois, joints sombres
row = (yy % (N // 4)) / (N // 4); prof = np.sin(row * np.pi) ** 0.5
gr = fbm(2, 40, 41) * 0.6 + fbm(3, 90, 43) * 0.4
cr = vnoise(2, 5, 47)
wood = lerp((176, 142, 104), (236, 206, 166), np.clip(gr, 0, 1)) * (0.55 + 0.45 * prof)[..., None]
wood *= (0.9 + 0.1 * cr)[..., None]
save("rondins", wood)

# bardeaux : rangees de bardeaux de bois, decalees, usure
rows = 16; ph = N / rows; r = (yy // ph).astype(int); off = np.where(r % 2 == 0, 0, N / 16)
cx = ((xx + off) // (N / 8)).astype(int); fy = (yy % ph) / ph; fx = ((xx + off) % (N / 8)) / (N / 8)
rnd = np.random.default_rng(9).random((rows + 1, 10))[r, cx % 10]
edge = np.minimum(fx, 1 - fx) < 0.025
shade = 0.6 + 0.4 * fy ** 0.7
bd = lerp((120, 112, 102), (206, 190, 170), np.clip(rnd * 0.8 + fbm(20, 20, 51) * 0.4, 0, 1)) * shade[..., None]
bd[edge | (fy < 0.04)] *= 0.45
save("bardeaux", bd)

# caoutchouc : tapis noir, nervures fines
rib = (np.sin(yy / N * 2 * np.pi * 24) * 0.5 + 0.5) ** 2; gn = vnoise(128, 128, 61)
save("caoutchouc", lerp((58, 58, 62), (150, 150, 156), np.clip(rib * 0.6 + gn * 0.35, 0, 1)))

# toile : tissu technique (filet / bache)
wv = ((xx // 3 + yy // 3) % 2) * 0.12 + fbm(10, 10, 71) * 0.25
save("toile", lerp((176, 176, 180), (246, 246, 248), np.clip(wv + 0.35, 0, 1)))
print("ok")
