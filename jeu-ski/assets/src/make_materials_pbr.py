# Textures PBR 1024x1024 tuilables des MaterialVariant du jeu (terrain et modeles) : <nom>_albedo / _normal (OpenGL) / _roughness
# (+ _metalness pour les metaux). Procedural numpy, deterministe (graines fixes) : les images ne sont PAS versionnees (dossier
# assets/textures_pbr/gen/, ignore par git) ; elles se regenerent a l'identique par :
#   python3 assets/src/make_materials_pbr.py assets/textures_pbr/gen
# Les albedos sont CLAIRS ET PEU SATURES : la couleur vient de la teinte du jeu (Terrain:SetMaterialColor, Part.Color = suffixe
# __RRGGBB) qui multiplie la ColorMap. A confirmer dans Studio (docs/REALISME.md) ; sinon regenerer avec des albedos colores.
import sys, os, numpy as np
from PIL import Image

N = 1024
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)
Y, X = np.mgrid[0:N, 0:N] / N  # 0..1, tuilable


def vnoise(c, seed):
    r = np.random.default_rng(seed); g = r.random((c, c))
    x = np.linspace(0, c, N, endpoint=False); i = x.astype(int); f = x - i; s = f * f * (3 - 2 * f)
    a = g[np.ix_(i % c, i % c)]; b = g[np.ix_(i % c, (i + 1) % c)]; cc = g[np.ix_((i + 1) % c, i % c)]; d = g[np.ix_((i + 1) % c, (i + 1) % c)]
    sx = s[None, :]; sy = s[:, None]
    return (a * (1 - sx) + b * sx) * (1 - sy) + (cc * (1 - sx) + d * sx) * sy


def fbm(c, seed, o=5, gain=0.5):
    t = 0; a = 1; tot = 0
    for k in range(o):
        if c * 2 ** k > N // 2: break
        t = t + a * vnoise(c * 2 ** k, seed + k); tot += a; a *= gain
    return t / tot


def aniso(cx, cy, seed, o=3):
    """Bruit etire : cx cellules en X, cy en Y (tuilable)."""
    t = 0; a = 1; tot = 0
    for k in range(o):
        r = np.random.default_rng(seed + k); gx, gy = cx * 2 ** k, cy * 2 ** k
        g = r.random((gy, gx))
        xs = np.linspace(0, gx, N, endpoint=False); ys = np.linspace(0, gy, N, endpoint=False)
        ix = xs.astype(int); iy = ys.astype(int); fx = xs - ix; fy = ys - iy; sx = (fx * fx * (3 - 2 * fx))[None, :]; sy = (fy * fy * (3 - 2 * fy))[:, None]
        v = (g[np.ix_(iy % gy, ix % gx)] * (1 - sx) + g[np.ix_(iy % gy, (ix + 1) % gx)] * sx) * (1 - sy) + (g[np.ix_((iy + 1) % gy, ix % gx)] * (1 - sx) + g[np.ix_((iy + 1) % gy, (ix + 1) % gx)] * sx) * sy
        t = t + a * v; tot += a; a *= 0.5
    return t / tot


def warp(f, dx, dy):
    """Echantillonne f decale de (dx, dy) pixels (bilineaire, tuilable)."""
    yy, xx = np.mgrid[0:N, 0:N]
    x = (xx + dx) % N; y = (yy + dy) % N
    x0 = np.floor(x).astype(int); y0 = np.floor(y).astype(int); fx = x - x0; fy = y - y0
    x1 = (x0 + 1) % N; y1 = (y0 + 1) % N; x0 %= N; y0 %= N
    return (f[y0, x0] * (1 - fx) + f[y0, x1] * fx) * (1 - fy) + (f[y1, x0] * (1 - fx) + f[y1, x1] * fx) * fy


def voronoi(g, seed, jitter=0.9, sx=1.0):
    """Cellules de Voronoi tuilables sur une grille g x g : (F1, F2 - F1, id aleatoire 0..1 par cellule). sx etire les cellules en X."""
    r = np.random.default_rng(seed)
    px = (np.arange(g)[None, :] + 0.5 + (r.random((g, g)) - 0.5) * jitter) / g
    py = (np.arange(g)[:, None] + 0.5 + (r.random((g, g)) - 0.5) * jitter) / g
    ids = r.random((g, g))
    cx = np.floor(X * g).astype(int); cy = np.floor(Y * g).astype(int)
    f1 = np.full((N, N), 9.0); f2 = np.full((N, N), 9.0); idm = np.zeros((N, N))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            jx = (cx + ox) % g; jy = (cy + oy) % g
            dx = (px[jy, jx] - X + 0.5) % 1 - 0.5; dy = (py[jy, jx] - Y + 0.5) % 1 - 0.5
            d = np.sqrt((dx / sx) ** 2 + dy ** 2) * g
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d)); idm = np.where(closer, ids[jy, jx], idm); f1 = np.where(closer, d, f1)
    return f1, f2 - f1, idm


def normal_from_height(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    n = np.dstack([-gx, gy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def iso(f, level, w):
    """Ligne fine la ou le champ f croise `level` (fissures naturelles : contours d'un bruit, jamais de cellules)."""
    g = np.hypot(np.roll(f, -1, 1) - np.roll(f, 1, 1), np.roll(f, -1, 0) - np.roll(f, 1, 0)) / 2 + 1e-6
    return np.exp(-(((f - level) / g) / w) ** 2)  # largeur ~ w pixels, constante quelle que soit la pente du champ


def ridged(c, seed, o=5):
    t = 0; a = 1; tot = 0
    for k in range(o):
        if c * 2 ** k > N // 2: break
        t = t + a * (1 - np.abs(2 * vnoise(c * 2 ** k, seed + k) - 1)) ** 2; tot += a; a *= 0.5
    return t / tot


def rgb(lum, warm=0.0):
    """Gris clair `lum` avec derive chaude (+) / froide (-) `warm` (champ ou scalaire)."""
    return np.dstack([lum * (1 + 0.5 * warm), lum * (1 + 0.1 * warm), lum * (1 - 0.6 * warm)])


def save(name, albedo, height, rough, k, metal=None):
    if ONLY and name not in ONLY: return
    f = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    if albedo.ndim == 2: albedo = np.dstack([albedo] * 3)
    f(albedo).save(f"{OUT}/{name}_albedo.png", optimize=True)
    f(normal_from_height(height, k)).save(f"{OUT}/{name}_normal.png", optimize=True)
    f(rough).convert("L").save(f"{OUT}/{name}_roughness.png", optimize=True)
    if metal is not None: f(metal).convert("L").save(f"{OUT}/{name}_metalness.png", optimize=True)
    print(name, "albedo moyen %.2f" % float(np.mean(albedo)), "rugosite moyenne %.2f" % float(np.mean(rough)))


def smooth(t):
    t = np.clip(t, 0, 1); return t * t * (3 - 2 * t)


# ================= TERRAIN =================
# Poudreuse (16 studs par tuile) : rides de vent (sastrugi) douces, grain fin, paillettes (points tres lisses dans la rugosite).
rip = aniso(6, 22, 101, 3); rip = warp(rip, 30 * (fbm(3, 102) - 0.5), 0)
soft = fbm(4, 103, 4); grain = fbm(160, 104, 2)
spark = (np.random.default_rng(105).random((N, N)) > 0.992).astype(float)
h = 0.55 * soft + 0.35 * rip + 0.05 * grain
save("poudreuse", rgb(0.93 + 0.05 * soft + 0.02 * grain, -0.035 * (1 - rip)), h, 0.86 - 0.08 * grain - 0.55 * spark, 7)

# Neige damee (12 studs = une passe de dameuse) : velours cotele le long de V (stries verticales dans l'image), 48 stries par passe,
# legerement ondulees, eclats arraches, bourrelet de bord de passe sur les bords gauche et droit de la tuile.
def corduroy(seed, depth, chips):
    wob = 5.0 * (aniso(3, 2, seed, 2) - 0.5)
    ph = X * 48 + wob / 48.0
    ridge = np.abs((ph % 1) * 2 - 1)  # 0 au creux, 1 a la crete : profil en dents (pas un sinus : cretes vives)
    ridge = ridge ** 0.8
    ch = np.clip((aniso(90, 14, seed + 5, 2) - 0.70) * 5, 0, 1) * chips  # eclats le long des stries
    berm = np.exp(-((np.minimum(X, 1 - X)) / 0.012) ** 2)  # bourrelet entre deux passes
    lowf = fbm(3, seed + 9, 3)
    return depth * ridge * (1 - 0.8 * ch) + 0.5 * berm + 0.25 * lowf, ridge, ch, berm


h, ridge, ch, berm = corduroy(201, 0.5, 1.0)
alb = 0.945 + 0.025 * ridge - 0.03 * ch + 0.02 * fbm(120, 207, 2) + 0.015 * berm + 0.02 * (fbm(3, 206, 3) - 0.5)
rough_d = 0.72 - 0.06 * ridge + 0.12 * ch + 0.04 * fbm(140, 208, 2)
save("damee", rgb(alb, -0.02 * (1 - ridge)), h, rough_d, 4.5)
if not ONLY or "damee_T" in ONLY:  # meme texture tournee de 90 degres (si les stries sortent en travers des pistes dans Studio)
    save("damee_T", np.rot90(rgb(alb, -0.02 * (1 - ridge))), np.rot90(h), np.rot90(rough_d), 4.5)

# Damee dure (bandes « glacees ») : velours ecrase, plaques polies par les carres (rugosite basse), plus bleue.
h, ridge, ch, berm = corduroy(221, 0.28, 0.5)
pol = smooth((fbm(5, 227, 4) - 0.42) * 5)  # plaques polies
scr = np.clip((aniso(4, 70, 228, 2) - 0.66) * 6, 0, 1)  # rayures de carres en travers des stries
save("dameedure", rgb(0.88 + 0.05 * ridge * (1 - pol) - 0.05 * pol - 0.03 * scr, -0.06 - 0.05 * pol), h * (1 - 0.7 * pol) - 0.05 * scr, 0.55 - 0.33 * pol - 0.06 * ridge + 0.1 * scr, 3.5)

# Glace vive : lisse, longues fissures fines (contours de bruit), voiles blancs, bulles ; ondulations douces.
fa = warp(fbm(3, 301, 4), 40 * (fbm(5, 302) - 0.5), 40 * (fbm(5, 303) - 0.5)); fb = fbm(4, 304, 4)
crack = iso(fa, 0.5, 1.6) * smooth((fbm(3, 305, 2) - 0.35) * 4) + 0.6 * iso(fb, 0.42, 1.0) * smooth((fbm(4, 306, 2) - 0.5) * 5)
veil = smooth((fbm(4, 307, 5) - 0.45) * 3)
bub = (np.random.default_rng(308).random((N, N)) > 0.997).astype(float)
save("glace", rgb(0.82 + 0.13 * veil + 0.10 * crack, -0.10 + 0.06 * veil), 0.5 * fbm(4, 309, 4) - 0.25 * crack + 0.1 * bub, 0.10 + 0.22 * veil + 0.35 * crack, 5)

# Roche (24 studs) : gneiss fracture. Strates deformees, relief plisse (bruit a aretes), diaclases fines, lichen clair.
st = aniso(2, 26, 401, 4); st = warp(st, 0, 70 * (fbm(3, 402, 3) - 0.5))
rd = ridged(4, 403, 6); big = fbm(3, 410, 4); rgh = fbm(40, 409, 4)
# diaclases : segments fins quasi paralleles aux strates + une famille oblique (cisaillement d'un tour complet : reste tuilable)
wy = 70 * (fbm(3, 402, 3) - 0.5)
j1 = np.clip((warp(aniso(3, 46, 404, 2), 0, wy) - 0.70) * 9, 0, 1)
j2 = np.clip((warp(aniso(34, 3, 405, 2), Y * N + 25 * (fbm(5, 406) - 0.5), 0) - 0.72) * 9, 0, 1)
j3 = np.clip((warp(aniso(4, 110, 407, 2), 0, wy) - 0.74) * 8, 0, 1) * 0.6
joint = j1 + j2 + j3
joint = np.clip(joint, 0, 1)
facet = warp(fbm(5, 412, 2), 30 * (fbm(6, 405) - 0.5), 30 * (fbm(6, 406) - 0.5))  # plages de teinte differente
lich = smooth((fbm(9, 411, 4) - 0.62) * 6) * 0.5
rd = (rd - rd.min()) / (rd.max() - rd.min())
h = 0.35 * big + 0.6 * rd + 0.25 * st + 0.12 * rgh + 0.3 * facet - 0.6 * joint
lum = 0.74 + 0.22 * (st - 0.5) + 0.20 * (rd - 0.5) + 0.22 * (facet - 0.5) + 0.12 * (rgh - 0.5) - 0.36 * joint + 0.22 * lich
save("roche", rgb(lum, 0.10 * (facet - 0.5) + 0.07 * (st - 0.5) - 0.05 * lich), h, 0.88 - 0.10 * rgh + 0.08 * joint - 0.06 * st, 13)

# Schiste (24 studs) : feuillets fins plisses, casse en marches, rares cassures obliques.
fo = aniso(2, 48, 501, 3); fo = warp(fo, 0, 55 * (fbm(2, 502, 3) - 0.5))
step = np.floor(fo * 11) / 11 + 0.3 * (fo * 11 % 1) / 11  # marches : paliers plats et ressauts
cut = iso(warp(fbm(3, 503, 3), 60 * (fbm(4, 504) - 0.5), 0), 0.5, 1.8) * smooth((fbm(3, 505, 2) - 0.4) * 4)
fine = aniso(3, 220, 506, 2)
h = 0.9 * step + 0.10 * fine - 0.4 * cut + 0.2 * fbm(4, 507, 4)
lum = 0.70 + 0.22 * (step - 0.5) + 0.12 * (fine - 0.5) - 0.28 * cut + 0.06 * (fbm(30, 508, 3) - 0.5)
save("schiste", rgb(lum, -0.04 + 0.06 * (fbm(5, 509, 3) - 0.5)), h, 0.78 - 0.20 * smooth((fine - 0.55) * 6) + 0.1 * cut, 16)

# Eboulis / terre gelee (12 studs) : cailloux anguleux de tailles melees (faces planes inclinees, pas de galets ronds), terre fine, givre.
def stones(g, seed, bevel):
    f1, e, idc = voronoi(g, seed, 0.95)
    dx = 6 * (fbm(g * 2, seed + 1) - 0.5); dy = 6 * (fbm(g * 2, seed + 2) - 0.5)
    e = warp(e, dx, dy); idc = warp(idc, dx, dy)
    top = np.clip(e / bevel, 0, 1)  # plateau a bords abrupts
    tilt = 0.22 * np.sin(2 * np.pi * (X * g * np.cos(idc * 91.7) + Y * g * np.sin(idc * 91.7)) * 0.5 + idc * 40)  # face inclinee propre a chaque caillou
    return top * (0.55 + 0.45 * idc + tilt), idc, top


d1, i1, t1 = stones(6, 601, 0.22); d2, i2, t2 = stones(15, 611, 0.25); d3, i3, t3 = stones(38, 621, 0.3)
keep1 = (i1 > 0.72).astype(float); keep2 = (i2 > 0.5).astype(float)
hgt = np.maximum.reduce([d1 * keep1, 0.6 * d2 * keep2, 0.3 * d3])
which = np.where(d1 * keep1 >= 0.6 * d2 * keep2, i1, np.where(0.6 * d2 * keep2 >= 0.3 * d3, i2, i3))
soil = fbm(60, 631, 3); mott = fbm(24, 633, 3)
frost = smooth((hgt - 0.4) * 3) * smooth((fbm(6, 632, 3) - 0.35) * 4)
lum = 0.50 + 0.26 * np.clip(hgt, 0, 1) + 0.20 * (which - 0.5) + 0.06 * (soil - 0.5) + 0.08 * (mott - 0.5) + 0.25 * frost
save("eboulis", rgb(lum, 0.12 * (which - 0.5) - 0.12 * frost), hgt + 0.05 * soil + 0.04 * mott, 0.92 - 0.10 * np.clip(hgt, 0, 1) - 0.15 * frost, 11)

# ================= MODELES =================
# Bardage (6 studs) : 6 planches horizontales, veinage long, noeuds, joints en retrait, bords uses.
def planks(n, seed, vertical=False, gap=0.045, knots=True):
    U, V = (Y, X) if vertical else (X, Y)
    row = np.floor(V * n); fr = V * n - row
    off = np.random.default_rng(seed).random(n)[row.astype(int) % n]
    tone = np.random.default_rng(seed + 1).random(n)[row.astype(int) % n]
    base = aniso(3, 90, seed + 2, 3) if vertical else aniso(90, 3, seed + 2, 3).T.T
    if not vertical: base = aniso(3, 90, seed + 2, 3).T
    shift = (off * N).astype(int)
    grain = base.copy()
    # decale le veinage par planche (le long de la planche) pour casser la repetition
    idx = np.arange(N)
    if vertical:
        yy = (idx[:, None] + shift) % N; grain = base[yy, idx[None, :]]
    else:
        xx = (idx[None, :] + shift) % N; grain = base[idx[:, None], xx]
    ring = np.abs(((grain * 9 + 0.6 * fbm(5, seed + 3, 3)) % 1) * 2 - 1)
    joint = smooth((np.minimum(fr, 1 - fr)) / gap)
    kn = np.zeros((N, N))
    if knots:
        f1, _, idc = voronoi(5, seed + 4, 0.9, 1.0 if vertical else 1.0)
        kn = np.exp(-(f1 / 0.09) ** 2) * (idc > 0.72)
    hgt = 0.75 * joint + 0.12 * ring + 0.08 * (tone - 0.5) - 0.2 * kn
    lum = 0.74 + 0.16 * (tone - 0.5) + 0.12 * (ring - 0.5) - 0.38 * (1 - joint) - 0.30 * kn + 0.05 * (fbm(80, seed + 6, 2) - 0.5)
    return lum, hgt, ring, joint, tone, kn


lum, hgt, ring, joint, tone, kn = planks(6, 701)
weather = fbm(4, 709, 4)
save("bardage", rgb(lum - 0.08 * (weather - 0.5), 0.05 * (tone - 0.5) - 0.06 * (weather - 0.5)), hgt, 0.80 - 0.12 * ring + 0.08 * (1 - joint), 10)

# Bois vieux (4 studs) : planches verticales grisees, fentes de sechage, veinage creuse (volets, balcons, poutres, portes).
lum, hgt, ring, joint, tone, kn = planks(5, 721, vertical=True, gap=0.03)
split = np.clip((aniso(60, 3, 727, 2) - 0.72) * 7, 0, 1)
save("boisvieux", rgb(lum - 0.22 * split, 0.03 * (tone - 0.5)), hgt - 0.35 * split - 0.1 * ring, 0.86 - 0.08 * ring + 0.06 * split, 12)

# Rondins (6 studs) : 4 rondins horizontaux empiles (profil rond), ecorce enlevee, fentes, joint d'etoupe sombre.
n = 4; row = np.floor(Y * n); fr = Y * n - row
prof = np.sqrt(np.clip(1 - (2 * fr - 1) ** 2, 0, 1))
g = aniso(90, 4, 741, 3).T if False else aniso(4, 90, 741, 3).T
tone = np.random.default_rng(742).random(n)[row.astype(int) % n]
ring = np.abs(((g * 7) % 1) * 2 - 1)
chk = np.clip((aniso(4, 50, 743, 2).T - 0.74) * 8, 0, 1)
save("rondins", rgb(0.60 + 0.24 * prof + 0.10 * (tone - 0.5) + 0.08 * (ring - 0.5) - 0.2 * chk, 0.05 * (tone - 0.5)), prof + 0.06 * ring - 0.25 * chk, 0.78 - 0.1 * ring + 0.1 * (1 - prof), 16)

# Pierre (8 studs) : moellons de maconnerie en assises irregulieres, joints de mortier clairs en retrait, faces bosselees.
rows = 7; rowi = np.floor(Y * rows); fr = Y * rows - rowi
rr = np.random.default_rng(801)
lum = np.zeros((N, N)); hgt = np.zeros((N, N)); tw = np.zeros((N, N))
for r in range(rows):
    m = rowi == r
    k = rr.integers(3, 6); cuts = np.sort(np.concatenate([[0], rr.random(k - 1) * 0.8 + 0.1, [1]])); cuts = (cuts + rr.random()) % 1
    cuts = np.sort(cuts)
    d = np.full((N, N), 9.0); idn = np.zeros((N, N))
    for c in cuts:
        dd = np.abs((X - c + 0.5) % 1 - 0.5)
        d = np.minimum(d, dd)
    seg = np.searchsorted(cuts, X[0], side="right") % len(cuts)
    tones = rr.random(len(cuts)); warms = rr.random(len(cuts))
    tone_row = np.tile(tones[seg][None, :], (N, 1)); warm_row = np.tile(warms[seg][None, :], (N, 1))
    edge = np.minimum(d * 8 / rows * rows, np.minimum(fr, 1 - fr) * 1.0)  # distance au joint (unites de hauteur d'assise)
    jn = smooth(np.minimum(d * rows, np.minimum(fr, 1 - fr)) / 0.10)
    lum = np.where(m, tone_row, lum); tw = np.where(m, warm_row, tw); hgt = np.where(m, jn, hgt)
bump = fbm(14, 805, 4); pit = fbm(70, 806, 3)
face = hgt * (0.7 + 0.5 * (bump - 0.5)) + 0.08 * pit
alb = (0.60 + 0.26 * (lum - 0.5) + 0.12 * (bump - 0.5) + 0.06 * (pit - 0.5)) * hgt + (0.86 + 0.06 * pit) * (1 - hgt)
save("pierre", rgb(alb, 0.10 * (tw - 0.5) * hgt), face, 0.90 - 0.08 * pit - 0.05 * hgt, 14)

# Crepi (8 studs) : enduit taloche a gros grain, micro-fissures, coulures sombres sous les appuis.
gr = fbm(110, 821, 3); gr2 = fbm(36, 822, 3); wav = fbm(4, 823, 4)
f1, e, _ = voronoi(4, 824); crk = np.exp(-(warp(e, 40 * (fbm(6, 825) - 0.5), 40 * (fbm(6, 826) - 0.5)) / 0.012) ** 2) * (fbm(3, 827) > 0.55)
streak = smooth((aniso(40, 2, 828, 2) - 0.6) * 4) * 0.5
save("crepi", rgb(0.86 + 0.08 * (gr - 0.5) + 0.05 * (wav - 0.5) - 0.20 * crk - 0.08 * streak, 0.03 * (wav - 0.5)), 0.5 * gr + 0.35 * gr2 + 0.2 * wav - 0.5 * crk, 0.92 - 0.06 * gr, 9)

# Tole (6 studs) : bac acier nervure (8 nervures trapezoidales le long de V), laque satinee, rayures, salissures de ruissellement.
ph = (X * 8) % 1
rib = smooth((0.5 - np.abs(ph - 0.5) - 0.28) / 0.07)  # nervure trapezoidale
dirt = smooth((aniso(30, 2, 842, 3) - 0.5) * 3) * 0.5; scr = np.clip((aniso(3, 80, 843, 2) - 0.8) * 8, 0, 1)
po = fbm(150, 844, 2)
save("tole", rgb(0.84 + 0.05 * rib - 0.10 * dirt - 0.05 * scr, -0.02), rib + 0.02 * po - 0.03 * scr, 0.34 + 0.25 * dirt + 0.12 * scr + 0.05 * po, 18, metal=0.75 - 0.5 * dirt)

# Bardeaux / tavaillons (6 studs) : tuiles de bois en rangs decales, largeur variable, bord inferieur epais, grisaille.
rows = 9; rowi = np.floor(Y * rows); fr = Y * rows - rowi
rr = np.random.default_rng(861); lum = np.zeros((N, N)); hgt = np.zeros((N, N)); gapm = np.ones((N, N))
for r in range(rows):
    m = rowi == r; k = 9
    cuts = np.sort((np.arange(k) / k + (rr.random(k) - 0.5) * 0.06 + (0.5 / k if r % 2 else 0)) % 1)
    seg = np.searchsorted(cuts, X[0], side="right") % k
    d = np.full(N, 9.0)
    for c in cuts: d = np.minimum(d, np.abs((X[0] - c + 0.5) % 1 - 0.5))
    tones = rr.random(k); lifts = rr.random(k)
    lum = np.where(m, np.tile(tones[seg][None, :], (N, 1)), lum)
    hgt = np.where(m, np.tile(lifts[seg][None, :], (N, 1)), hgt)
    gapm = np.where(m, np.tile(smooth(d * k / 0.06)[None, :], (N, 1)), gapm)
slope = fr  # chaque rang recouvre le suivant : epais en bas (fr = 1), mince en haut
gv = aniso(120, 3, 865, 2)
h = (0.25 + 0.75 * slope) * gapm + 0.12 * hgt * gapm + 0.06 * gv
alb = (0.66 + 0.22 * (lum - 0.5) + 0.10 * (gv - 0.5) - 0.18 * (1 - slope) ** 3) * (0.55 + 0.45 * gapm)
save("bardeaux", rgb(alb, 0.04 * (lum - 0.5)), h, 0.86 - 0.06 * gv, 14)

# Lauze (8 studs) : dalles de pierre en rangs, bords casses irreguliers, feuilletage, lichen.
rows = 6; rowi = np.floor(Y * rows); fr = Y * rows - rowi
rr = np.random.default_rng(881); lum = np.zeros((N, N)); gapm = np.ones((N, N)); tilt = np.zeros((N, N))
edge_w = 18 * (fbm(24, 882, 2) - 0.5) / N
for r in range(rows):
    m = rowi == r; k = int(rr.integers(4, 7))
    cuts = np.sort((np.arange(k) / k + (rr.random(k) - 0.5) * 0.12 + rr.random()) % 1)
    Xw = (X + edge_w) % 1
    seg = np.searchsorted(cuts, Xw.ravel(), side="right").reshape(N, N) % k
    d = np.full((N, N), 9.0)
    for c in cuts: d = np.minimum(d, np.abs((Xw - c + 0.5) % 1 - 0.5))
    tones = rr.random(k); tl = rr.random(k)
    lum = np.where(m, tones[seg], lum); tilt = np.where(m, tl[seg], tilt); gapm = np.where(m, smooth(d * k / 0.05), gapm)
frw = np.clip(fr + 0.06 * (fbm(20, 883, 2) - 0.5), 0, 1)
fol = aniso(3, 160, 884, 2).T
h = (0.2 + 0.8 * frw) * gapm + 0.15 * tilt * gapm + 0.08 * fol
lich = smooth((fbm(10, 885, 4) - 0.6) * 6) * 0.4
alb = (0.62 + 0.24 * (lum - 0.5) + 0.10 * (fol - 0.5) + 0.2 * lich - 0.2 * (1 - frw) ** 3) * (0.5 + 0.5 * gapm)
save("lauze", rgb(alb, 0.05 * (lum - 0.5) - 0.04 * lich), h, 0.84 - 0.08 * fol + 0.05 * lich, 14)

# Ecorce (4 studs) : ecailles d'epicea petites et irregulieres, sillons verticaux, relief fin.
f1, e, idc = voronoi(22, 901, 0.98, 0.6)  # petites ecailles un peu allongees verticalement
dx = 9 * (fbm(12, 902) - 0.5); dy = 9 * (fbm(12, 903) - 0.5)
ew = warp(e, dx, dy); idw = warp(idc, dx, dy)
plate = smooth(ew / 0.55); fine = aniso(90, 8, 904, 3); mid = fbm(30, 906, 3)
furrow = np.clip((aniso(26, 3, 905, 3) - 0.55) * 4, 0, 1)  # sillons verticaux
save("ecorce", rgb(0.70 + 0.10 * plate + 0.14 * (idw - 0.5) + 0.12 * (fine - 0.5) + 0.10 * (mid - 0.5) - 0.26 * furrow, 0.06 * (idw - 0.5)), 0.45 * plate * (0.6 + 0.4 * idw) + 0.25 * fine + 0.2 * mid - 0.6 * furrow, 0.92 - 0.06 * plate, 12)

# Aiguilles (5 studs) : rameaux d'epicea. Chaque rameau = un axe et des aiguilles en aretes de poisson ; rameaux superposes en tous sens.
rr = np.random.default_rng(921); hgt = np.zeros((N, N)); lum = np.full((N, N), 0.0)
def stroke(cx, cy, ang, ln, wd, lev):
    r0 = int(ln) + 3
    xs = np.arange(int(cx) - r0, int(cx) + r0 + 1); ys = np.arange(int(cy) - r0, int(cy) + r0 + 1)
    gx, gy = np.meshgrid(xs - cx, ys - cy)
    u = gx * np.cos(ang) + gy * np.sin(ang); v = -gx * np.sin(ang) + gy * np.cos(ang)
    prof = np.clip(1 - (v / wd) ** 2, 0, 1) * np.clip(1 - (np.abs(u) / ln) ** 4, 0, 1)
    val = prof * lev
    ix = np.ix_(ys % N, xs % N)
    upd = val > hgt[ix]
    hgt[ix] = np.where(upd, val, hgt[ix]); lum[ix] = np.where(upd, 0.55 + 0.45 * lev * prof ** 0.4, lum[ix])


for i in range(1500):
    cx, cy = rr.random() * N, rr.random() * N; ang = rr.random() * 2 * np.pi; ln = rr.uniform(45, 95); lev = rr.uniform(0.3, 1.0)
    bend = rr.uniform(-0.006, 0.006)
    steps = int(ln / 3.2)
    for k in range(steps):
        t = k / steps; a2 = ang + bend * k * 3.2
        px = cx + np.cos(a2) * k * 3.2; py = cy + np.sin(a2) * k * 3.2
        nl = (9 + 7 * rr.random()) * (1 - 0.6 * t)  # aiguilles plus courtes vers la pointe
        for side in (-1, 1):
            na = a2 + side * (0.95 + 0.25 * rr.random())
            stroke(px + np.cos(na) * nl * 0.5, py + np.sin(na) * nl * 0.5, na, nl * 0.5, 1.15, lev * (0.8 + 0.2 * rr.random()))
tuft = fbm(6, 925, 3)
deep = fbm(20, 926, 3)  # fond : profondeur de la ramure (jamais un aplat)
save("aiguilles", rgb(np.where(lum > 0, 0.42 + 0.56 * lum * (0.8 + 0.4 * (tuft - 0.5)), 0.30 + 0.2 * deep), 0.12 * (tuft - 0.5)), hgt * (0.7 + 0.6 * tuft) + 0.15 * deep * (lum == 0), 0.60 + 0.28 * (1 - lum), 13)

# ================= METAUX, PEINTURE, BETON (repris de make_textures_pbr.py, memes recettes) =================
br = np.tile(fbm(2, 5)[0:1, :], (N, 1)); grain = 0.5 * br + 0.5 * fbm(64, 9, 2); ox = fbm(5, 21)
save("acier", rgb(0.80 + 0.10 * grain + 0.06 * ox, -0.02 + 0.05 * (ox - 0.5)), grain * 0.4, 0.38 + 0.25 * ox + 0.1 * grain, 6, metal=0.92 - 0.35 * np.clip(ox - 0.6, 0, 1))
po = fbm(180, 33, 2); sc = np.clip((fbm(40, 41, 3) - 0.78) * 6, 0, 1)
save("peinture", rgb(0.90 - 0.1 * sc, 0), po * 0.15 + sc * 0.2, 0.24 + 0.2 * sc + 0.05 * po, 5)
g1 = fbm(96, 51, 3)
save("caoutchouc", rgb(0.72 + 0.2 * g1, 0), g1 * 0.5, 0.82 + 0.12 * g1, 4)
b = fbm(8, 61, 5); pores = np.clip((fbm(120, 71, 2) - 0.7) * 5, 0, 1); pan = (np.abs((Y * 4) % 1 - 0.5) > 0.495).astype(float)
save("beton", rgb(0.82 + 0.12 * (b - 0.5) - 0.2 * pores - 0.15 * pan, 0.02 * (b - 0.5)), b * 0.5 - pores * 0.3 - pan * 0.4, 0.88 - 0.1 * b + 0.1 * pores, 8)
