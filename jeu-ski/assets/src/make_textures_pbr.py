# Textures PBR 1024x1024 tuilables (albedo, normal OpenGL, roughness, metalness) : acier, peinture vernie, caoutchouc, beton.
# Usage : python3 make_textures_pbr.py ../../textures_pbr
import sys, os, numpy as np
from PIL import Image
N = 1024; OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)

def vnoise(c, seed):
    r = np.random.default_rng(seed); g = r.random((c, c))
    x = np.linspace(0, c, N, endpoint=False); i = x.astype(int); f = x - i; s = f * f * (3 - 2 * f)
    a = g[np.ix_(i % c, i % c)]; b = g[np.ix_(i % c, (i + 1) % c)]; cc = g[np.ix_((i + 1) % c, i % c)]; d = g[np.ix_((i + 1) % c, (i + 1) % c)]
    sx = s[None, :]; sy = s[:, None]
    return (a * (1 - sx) + b * sx) * (1 - sy) + (cc * (1 - sx) + d * sx) * sy

def fbm(c, seed, o=5):
    t = 0; a = 1; tot = 0
    for k in range(o): t = t + a * vnoise(c * 2 ** k, seed + k); tot += a; a *= 0.5
    return t / tot

def normal_from_height(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    n = np.dstack([-gx, gy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5

def save(name, albedo, height, rough, metal, k):
    f = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    f(albedo).save(f"{OUT}/{name}_albedo.png", optimize=True)
    f(normal_from_height(height, k)).save(f"{OUT}/{name}_normal.png", optimize=True)
    f(np.clip(rough, 0, 1)).save(f"{OUT}/{name}_roughness.png", optimize=True)
    f(np.clip(metal, 0, 1)).save(f"{OUT}/{name}_metalness.png", optimize=True)

yy = np.mgrid[0:N, 0:N][0] / N
# acier galvanise : grain brosse horizontal + taches d'oxydation legeres
br = np.repeat(vnoise(1, 3)[:1, :], N, 0) * 0 + np.tile(fbm(2, 5)[0:1, :], (N, 1)); grain = 0.5 * br + 0.5 * fbm(64, 9, 2)
ox = fbm(5, 21)
alb = np.dstack([0.55 + 0.1 * grain + 0.12 * ox, 0.57 + 0.1 * grain + 0.05 * ox, 0.60 + 0.1 * grain - 0.04 * ox])
save("acier", alb, grain * 0.4, 0.38 + 0.25 * ox + 0.1 * grain, np.full((N, N), 0.92) - 0.35 * np.clip(ox - 0.6, 0, 1), 6)
# peinture vernie : peau d'orange fine + rayures ; albedo neutre claire (teinte par Color3)
po = fbm(180, 33, 2); sc = np.clip((fbm(40, 41, 3) - 0.78) * 6, 0, 1)
save("peinture", np.dstack([0.88 - 0.1 * sc] * 3), po * 0.15 + sc * 0.2, 0.22 + 0.2 * sc + 0.05 * po, np.zeros((N, N)), 5)
# caoutchouc : grain mat, sculptures fines
g1 = fbm(96, 51, 3)
save("caoutchouc_pbr", np.dstack([0.12 + 0.05 * g1] * 3), g1 * 0.5, 0.82 + 0.12 * g1, np.zeros((N, N)), 4)
# beton : pores, coulures, banchage
b = fbm(8, 61, 5); pores = np.clip((fbm(120, 71, 2) - 0.7) * 5, 0, 1); pan = (np.abs((yy * 4) % 1 - 0.5) > 0.495).astype(float)
save("beton", np.dstack([0.58 + 0.15 * b - 0.2 * pores - 0.15 * pan] * 3), b * 0.5 - pores * 0.3 - pan * 0.4, 0.88 - 0.1 * b + 0.1 * pores, np.zeros((N, N)), 8)
