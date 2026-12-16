# Lot 1 : epiceas (A/B/C) et meleze (A/B), LOD0 <= 3k tri, LOD1 <= 600 tri (FBX separe suffixe _LOD1).  Usage : python3 make_trees.py [nom...]
import sys
from lib_ski import *

def trunk_pts(h, w, seed, top=0.97, n=6, wob=0.25):
    pts = []
    for i in range(n + 1):
        t = i / n; z = h * top * t
        pts.append(V((wob * noise.noise(V((seed, t * 2.1, 0))) * (t ** 1.5) * w * 0.12, wob * noise.noise(V((t * 2.3, seed, 5))) * (t ** 1.5) * w * 0.12, z)))
    return pts

def trunk(h, w, seed, r0, r1, key="ecorce", hexc="9C8670", seg=8, n=6, top=0.97):
    pts = trunk_pts(h, w, seed, top, n)
    for i in range(n):
        t0 = i / n; t1 = (i + 1) / n
        rod("Tronc", hexc, key, pts[i] - V((0, 0, 0.05 if i == 0 else 0)), pts[i + 1], r0 + (r1 - r0) * t0, r0 + (r1 - r0) * t1, seg=seg, caps=(i == 0 or i == n - 1))
    return pts

def spruce(name, w, h, seed, tiers, K, lod=0, snowthick=0.4):
    reset(); rnd = random.Random(seed)
    trunk(h, w, seed, w * 0.085, w * 0.012, seg=8 if not lod else 6, n=5 if not lod else 3, top=0.98)
    bm = bmesh.new(); bm2 = bmesh.new()
    for i in range(tiers):
        t = i / (tiers - 1)
        top = h * (0.34 + 0.65 * t ** 0.9) if i < tiers - 1 else h
        hi = h * (0.30 - 0.15 * t) if i < tiers - 1 else h * 0.13
        R = (w / 2) * (1.0 - t * 0.93) ** 0.8 * (0.95 + 0.1 * rnd.random()); R = max(R, w * 0.08)
        zb = top - hi; rot = rnd.random() * 6.28
        if i == 0: zb = h * 0.07; hi = top - zb
        bmx = bm if i % 2 == 0 else bm2
        apex = bmx.verts.new((0, 0, top)); n2 = 2 * K
        rA = []; rB = []; rC = []; ctr = bmx.verts.new((0, 0, zb + hi * 0.25))
        for k in range(n2):
            a = rot + 2 * math.pi * k / n2 + (rnd.random() - 0.5) * 0.14
            tip = (k % 2 == 0); j = 0.9 + 0.2 * rnd.random(); c, s_ = math.cos(a), math.sin(a)
            rA.append(bmx.verts.new((c * R * 0.34, s_ * R * 0.34, top - hi * 0.38)))
            rB.append(bmx.verts.new((c * R * (0.78 if tip else 0.55) * j, s_ * R * (0.78 if tip else 0.55) * j, top - hi * (0.70 if tip else 0.62) + (rnd.random() - 0.5) * hi * 0.06)))
            rC.append(bmx.verts.new((c * R * (1.0 if tip else 0.66) * j, s_ * R * (1.0 if tip else 0.66) * j, zb - (hi * 0.04 if tip else -hi * 0.10) + (rnd.random() - 0.5) * hi * 0.06)))
        for k in range(n2):
            k2 = (k + 1) % n2
            bmx.faces.new((apex, rA[k], rA[k2]))
            bmx.faces.new((rA[k], rB[k], rB[k2], rA[k2]))
            bmx.faces.new((rB[k], rC[k], rC[k2], rB[k2]))
            bmx.faces.new((ctr, rC[k2], rC[k]))
    fol2 = reg(bm2, "Feuillage2", "4A7A55", "aiguilles", 75, None)
    fol = reg(bm, "Feuillage", "5B8F64", "aiguilles", 75, None)
    bpy.ops.object.select_all(action="DESELECT"); c1 = fol.copy(); c1.data = fol.data.copy(); c2 = fol2.copy(); c2.data = fol2.data.copy()
    for c in (c1, c2): bpy.context.collection.objects.link(c); c.select_set(True)
    bpy.context.view_layer.objects.active = c1; bpy.ops.object.join(); fj = bpy.context.view_layer.objects.active
    sn = snow_on(fj, thr=0.30 if not lod else 0.42, thick=snowthick, seed=seed, patch=0.3, minz=h * 0.14, lump=0.5)
    if sn: sn["pname"] = "Neige"
    bpy.data.objects.remove(fj)
    return fol

def make_spruce(name, w, h, seed, tiers, K, lod=0):
    spruce(name, w, h, seed, tiers, K, lod, snowthick=0.42 if not lod else 0.4)
    export(name, (w, h, w))

def larch(name, w, h, seed, mode, lod=0):
    reset(); rnd = random.Random(seed)
    pts = trunk(h, w, seed, w * 0.075, w * 0.01, key="ecorce", hexc="8E7A66", seg=8 if not lod else 6, n=6 if not lod else 3, top=0.98)
    nbr = 26 if not lod else (9 if mode == 'autumn' else 6)
    needle_hex = "E0A93C" if mode == "autumn" else "C9B58A"
    brs = []; tufts = []
    for i in range(nbr):
        t = 0.18 + 0.78 * (i / (nbr - 1)) ** 0.9; z = h * t
        # point du tronc
        zi = z / (h * 0.98) * (len(pts) - 1); i0 = min(int(zi), len(pts) - 2); f = zi - i0; base = pts[i0] * (1 - f) + pts[i0 + 1] * f
        az = i * 2.39996 + rnd.random() * 0.4
        L = (w / 2) * (1.0 - (t - 0.1)) ** 0.6 * (0.9 + 0.3 * rnd.random()) + w * 0.06
        d = V((math.cos(az), math.sin(az), 0)); droop = 0.10 + 0.14 * (1 - t)
        p1 = base + d * L * 0.5 + V((0, 0, -L * droop)); p2 = base + d * L + V((0, 0, -L * droop * 0.4 + L * 0.08))
        r0 = max(0.05, 0.16 * (1 - t) + 0.05) * w / 9
        brs.append(rod("Branches", "8E7A66", "ecorce", base - d * 0.1, p1, r0 * 1.4, r0, seg=5, caps=False))
        brs.append(rod("Branches", "8E7A66", "ecorce", p1, p2, r0, r0 * 0.4, seg=5, caps=True))
        if mode == "autumn" or i % 2 == 0:
            for s, pp, rr in ((0, p1, 0.45), (1, p2, 0.36)) if mode == "autumn" else ((1, p2, 0.30),):
                if lod and s == 0: continue
                rad = (L * rr * 0.75 + 0.45) * (0.8 + 0.4 * rnd.random()) * (1.0 if mode == "autumn" else 0.8)
                tufts.append((pp, rad * 0.9, rnd.random() * 6.28, d))
    for (pp, rad, rz, dirn) in tufts:
        nsp = 10 if not lod else 4
        bm = bmesh.new()
        for q in range(nsp):
            ang = rz + 6.2832 * q / nsp + rnd.random() * 0.4
            dd = V((math.cos(ang) * 0.8, math.sin(ang) * 0.8, -0.35 - 0.5 * rnd.random())) + dirn * 0.5
            dd.normalize(); ln = rad * (0.75 + 0.5 * rnd.random()) * 2.6; bs = max(0.2, rad * 0.2)
            ax = dd; u = ax.cross(V((0, 0, 1))).normalized(); wv = ax.cross(u)
            ring = [bm.verts.new(pp + u * math.cos(6.2832 * m / 4) * bs + wv * math.sin(6.2832 * m / 4) * bs) for m in range(4)]
            tip = bm.verts.new(pp + ax * ln + V((0, 0, -ln * 0.1)))
            for m in range(4): bm.faces.new((ring[m], ring[(m + 1) % 4], tip))
        reg(bm, "Aiguilles", needle_hex, "aiguilles", 80, None)
    if mode == "winter":
        bobj = None
        # neige sur les branches : on fusionne les rods en un objet temporaire
        bs = [o for o in brs]
        bpy.ops.object.select_all(action="DESELECT")
        tmp = []
        for o in bs:
            c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c); tmp.append(c); c.select_set(True)
        bpy.context.view_layer.objects.active = tmp[0]; bpy.ops.object.join(); jo = bpy.context.view_layer.objects.active
        sn = snow_on(jo, thr=0.35, thick=0.16 * w / 9, seed=seed, patch=0.1, minz=h * 0.2, lump=0.4)
        if sn: sn["pname"] = "Neige"
        bpy.data.objects.remove(jo)
    export(name, (w, h, w))

ALL = {
    "Tree_Spruce_A": lambda: make_spruce("Tree_Spruce_A", 8, 30, 3, 12, 9),
    "Tree_Spruce_B": lambda: make_spruce("Tree_Spruce_B", 10, 36, 7, 13, 10),
    "Tree_Spruce_C": lambda: make_spruce("Tree_Spruce_C", 7, 24, 11, 10, 8),
    "Tree_Spruce_A_LOD1": lambda: make_spruce("Tree_Spruce_A_LOD1", 8, 30, 3, 5, 4, 1),
    "Tree_Spruce_B_LOD1": lambda: make_spruce("Tree_Spruce_B_LOD1", 10, 36, 7, 6, 4, 1),
    "Tree_Spruce_C_LOD1": lambda: make_spruce("Tree_Spruce_C_LOD1", 7, 24, 11, 5, 4, 1),
    "Tree_Larch_A": lambda: larch("Tree_Larch_A", 9, 28, 5, "autumn"),
    "Tree_Larch_B": lambda: larch("Tree_Larch_B", 9, 28, 9, "winter"),
    "Tree_Larch_A_LOD1": lambda: larch("Tree_Larch_A_LOD1", 9, 28, 5, "autumn", 1),
    "Tree_Larch_B_LOD1": lambda: larch("Tree_Larch_B_LOD1", 9, 28, 9, "winter", 1),
}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
