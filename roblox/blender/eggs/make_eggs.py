# Chipe-Oeufs DA semi-realiste : 10 oeufs par rarete (ref5). Textures oeuf_r1..r10.png (512x512, tuilables en u) + modeles oeuf_r1..r10.fbx.
# Usage : python3 make_eggs.py <dossier_sortie>   (ecrit aussi les PNG dans <sortie>/textures)
import sys, os, math, numpy as np
from PIL import Image
OUT = sys.argv[1]; os.makedirs(OUT + "/textures", exist_ok=True)
N = 512; yy, xx = np.mgrid[0:N, 0:N]
def vn(cells, seed):
    g = np.random.default_rng(seed).random((cells, cells)); x = np.linspace(0, cells, N, endpoint=False); xi = x.astype(int); xf = x - xi; s = xf * xf * (3 - 2 * xf)
    at = lambda a, b: g[np.ix_(a % cells, b % cells)]
    A, Bq, Cq, D = at(xi, xi), at(xi + 1, xi), at(xi, xi + 1), at(xi + 1, xi + 1); sx, sy = s[:, None], s[None, :]
    return (A * (1 - sx) + Bq * sx) * (1 - sy) + (Cq * (1 - sx) + D * sx) * sy
def fbm(b, seed, o=4):
    t = 0; a = 1; tot = 0
    for i in range(o): t = t + a * vn(b * 2 ** i, seed + i); tot += a; a *= .5
    return t / tot
def col(h, a, b):
    a = np.array(a) / 255.0; b = np.array(b) / 255.0
    return a[None, None] * (1 - h[..., None]) + b[None, None] * h[..., None]
def scales(rows, cols, seed=0):
    ph = N / rows; pw = N / cols; row = (yy // ph).astype(int); off = np.where(row % 2 == 0, 0, pw / 2)
    fx = ((xx + off) % pw) / pw - .5; fy = (yy % ph) / ph - .5
    d = np.sqrt((fx / .5) ** 2 + (fy / .5) ** 2); return np.clip(1 - d, 0, 1), d
def veins(base, seed, thr=.035):
    n = fbm(base, seed, 3); return np.clip(1 - np.abs(n - .5) / thr, 0, 1)
def save(i, img): Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/textures/oeuf_r{i}.png")
sp = (fbm(70, 5, 2) > .66).astype(float)
# r1 commun : creme tachete
save(1, col(fbm(30, 1), (236, 222, 196), (252, 246, 232)) * (1 - .18 * sp[..., None]))
# r2 : bleu pale tachete
save(2, col(fbm(30, 2), (150, 196, 232), (214, 236, 252)) * (1 - .22 * sp[..., None]))
# r3 : vert a ecailles douces
s, d = scales(10, 8); save(3, col(np.clip(s * 1.4, 0, 1), (28, 90, 52), (110, 196, 110)) * (.75 + .25 * fbm(20, 3)[..., None]))
# r4 : violet veine d'or
v = veins(10, 4); save(4, col(fbm(12, 4), (60, 24, 110), (150, 80, 210)) * (1 - v[..., None]) + np.array([240, 200, 110])[None, None] / 255 * v[..., None])
# r5 : or sur brun, ecailles
s, d = scales(9, 7); save(5, col(np.clip(s * 1.6, 0, 1), (40, 22, 10), (236, 170, 50)) * (.8 + .2 * fbm(24, 5)[..., None]))
# r6 : lave : roche sombre, fissures orange
v = veins(8, 6, .05); base = col(fbm(16, 6), (44, 16, 12), (96, 36, 24))
save(6, base * (1 - v[..., None]) + col(fbm(20, 66), (255, 120, 20), (255, 220, 80)) * v[..., None])
# r7 : cristal turquoise
s, d = scales(8, 6); e = np.clip((1 - d) * 3, 0, 1); save(7, col(e, (10, 80, 80), (80, 230, 200)) * (.8 + .2 * fbm(16, 7)[..., None]) + .25 * (d > .85)[..., None] * np.array([1, 1, 1])[None, None])
# r8 : galaxie
g = fbm(6, 8, 5); st = (vn(90, 9) > .86).astype(float); img = col(g, (14, 8, 50), (150, 60, 190)) + col(fbm(10, 88), (0, 0, 0), (60, 20, 70)) * .6
save(8, img + st[..., None] * .9)
# r9 : noir et filigrane or
v = veins(7, 10, .06); v2 = veins(14, 11, .03); save(9, col(fbm(10, 10), (14, 12, 16), (40, 36, 44)) * (1 - np.maximum(v, v2)[..., None]) + np.array([255, 205, 90])[None, None] / 255 * np.maximum(v, v2)[..., None])
# r10 : irise nacre
h = (fbm(5, 12, 4) * 2 + yy / N * 1.5) % 1.0
rgb = np.stack([np.sin(h * 6.28) * .5 + .5, np.sin(h * 6.28 + 2.1) * .5 + .5, np.sin(h * 6.28 + 4.2) * .5 + .5], -1)
save(10, .45 * rgb + .55 * col(fbm(16, 13), (240, 240, 250), (255, 255, 255)))

import bpy
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
SC = {3: .12, 5: .14, 7: .1}
for i in range(1, 11):
    reset()
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=40, radius=1, location=(0, 0, 0)); o = bpy.context.active_object
    # ovoide : plus etroit en haut
    for v in o.data.vertices:
        z = v.co.z; k = 1.0 - 0.18 * max(0.0, z)
        v.co.x *= .8 * k; v.co.y *= .8 * k; v.co.z = z * 1.15 + 1.15
    if i in SC:
        t = bpy.data.textures.new("v", "VORONOI"); t.noise_scale = 0.45; t.distance_metric = "DISTANCE_SQUARED"
        d = o.modifiers.new("d", "DISPLACE"); d.texture = t; d.strength = SC[i]; d.mid_level = 0.35; d.texture_coords = "OBJECT"
        bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.shade_smooth()
    o.name = f"Coquille__FFFFFF__oeuf_r{i}"; o.data.name = o.name
    m = bpy.data.materials.new(f"oeuf_r{i}"); m.use_nodes = True; n = m.node_tree.nodes; im = n.new("ShaderNodeTexImage")
    im.image = bpy.data.images.load(f"{OUT}/textures/oeuf_r{i}.png"); m.node_tree.links.new(im.outputs[0], n["Principled BSDF"].inputs["Base Color"])
    n["Principled BSDF"].inputs["Roughness"].default_value = .25 if i >= 3 else .5
    o.data.materials.append(m)
    print(f"oeuf_r{i}", *export(f"{OUT}/oeuf_r{i}.fbx"))
