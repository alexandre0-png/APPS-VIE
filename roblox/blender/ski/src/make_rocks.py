# Lot 1 : falaises / blocs enneiges.  Usage : python3 make_rocks.py [nom...]
import sys
from lib_ski import *

def stack(bm, cx, cy, W, D, H, nl, seed, taper=0.3, nang=20, bulge=1.03, z0=0.0):
    """empilement de strates irregulieres (ledges pour la neige) : retourne les anneaux superieurs"""
    rnd = random.Random(seed); hs = [0.6 + rnd.random() for _ in range(nl)]; tot = sum(hs); z = z0; prev = None
    for i in range(nl):
        t = i / max(1, nl - 1); hz = H * hs[i] / tot
        sc = (1.0 - taper * t ** 1.3) * (0.97 + 0.07 * rnd.random()) * (1.1 if i == 0 else 1.0)
        rings = []
        for lv, (dz, rk) in enumerate(((0.0, 1.0 if i else 0.98), (0.5, bulge), (1.0, 0.97))):
            ring = []
            for k in range(nang):
                a = 2 * math.pi * k / nang
                nz = noise.noise(V((math.cos(a) * 1.4 + seed * 3.1 + i * 2.3, math.sin(a) * 1.4 + seed, i * 0.9 + lv * 0.2)))
                n2 = noise.noise(V((math.cos(a) * 4.1 + seed, math.sin(a) * 4.1 + i, lv * 0.5)))
                r = sc * rk * (1.0 + 0.16 * nz + 0.09 * n2)
                zz = z + hz * dz + hz * 0.10 * noise.noise(V((math.cos(a) * 2 + i, math.sin(a) * 2, seed)))
                ring.append(bm.verts.new((cx + math.cos(a) * r * W / 2, cy + math.sin(a) * r * D / 2, zz)))
            rings.append(ring)
        for lv in range(2):
            for k in range(nang):
                k2 = (k + 1) % nang; bm.faces.new((rings[lv][k], rings[lv][k2], rings[lv + 1][k2], rings[lv + 1][k]))
        if i == 0: bm.faces.new(rings[0][::-1])
        top = rings[2]
        if i == nl - 1:
            c = bm.verts.new((cx, cy, z + hz + hz * 0.25))
            for k in range(nang): bm.faces.new((top[k], top[(k + 1) % nang], c))
        else:
            # le dessus de la strate est un replat (la strate suivante repart de la, un peu en retrait)
            inner = []
            nxt = 0.955
            for k in range(nang):
                p = top[k].co; inner.append(bm.verts.new((cx + (p.x - cx) * nxt, cy + (p.y - cy) * nxt, p.z + hz * 0.04 * noise.noise(V((k * 0.7, i, seed))))))
            for k in range(nang):
                k2 = (k + 1) % nang; bm.faces.new((top[k], top[k2], inner[k2], inner[k]))
            # on repart de l'anneau interieur : reutilise comme base de la strate suivante par recouvrement
        z += hz

def cliff(name, dims, seed, masses, snow_thick=0.7, scree=0):
    reset(); W, H, D = dims; bm = bmesh.new()
    for (cx, cy, fw, fd, fh, nl, sd, tap) in masses:
        stack(bm, cx * W, cy * D, W * fw, D * fd, H * fh, nl, seed + sd, tap)
    r = reg(bm, "Roche", "B3ADA3", "rocher", None, None)
    rnd = random.Random(seed)
    for k in range(scree):
        a = rnd.random() * 6.28; rr = 0.5 + 0.12 * rnd.random()
        rock("Roche", "B3ADA3", "rocher", (math.cos(a) * W * rr * 0.92, math.sin(a) * D * rr * 0.92, 0), (W * (0.06 + 0.05 * rnd.random()), D * (0.07 + 0.05 * rnd.random()), H * (0.07 + 0.06 * rnd.random())), seed=seed + k, sub=2, amp=0.35, boxy=0.8, smooth=None)
    if scree:
        bpy.ops.object.select_all(action="DESELECT")
        for o in [o for o in bpy.context.scene.objects if o.get("pname") == "Roche"]: o.select_set(True)
        bpy.context.view_layer.objects.active = r; bpy.ops.object.join(); prune(); r = bpy.context.view_layer.objects.active
    sn = snow_on(r, thr=0.72, thick=snow_thick * 0.7, seed=seed, patch=0.1, nscale=0.1, lump=0.5, smooth=60, minz=H * 0.04)
    if sn: sn["pname"] = "Neige"
    split_faces(r, lambda c, n: c.z < H * 0.15, "RocheBase", "85817C")
    export(name, dims)

ALL = {
 "Rock_Cliff_A": lambda: cliff("Rock_Cliff_A", (20, 14, 16), 4, [(0, 0, 0.82, 0.82, 1.0, 6, 1, 0.3), (-0.3, -0.25, 0.38, 0.42, 0.5, 4, 2, 0.25)], 0.55, 4),
 "Rock_Cliff_B": lambda: cliff("Rock_Cliff_B", (32, 22, 24), 9, [(0, 0.02, 0.8, 0.8, 1.0, 8, 1, 0.35), (-0.3, -0.25, 0.4, 0.42, 0.55, 5, 2, 0.3), (0.32, -0.2, 0.34, 0.38, 0.45, 4, 3, 0.3)], 0.85, 5),
 "Rock_Cliff_C": lambda: cliff("Rock_Cliff_C", (12, 8, 10), 13, [(0, 0, 0.85, 0.85, 1.0, 5, 1, 0.3)], 0.4, 3),
}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
