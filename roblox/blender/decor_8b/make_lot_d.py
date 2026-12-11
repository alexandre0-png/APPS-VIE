# (f) hub_dome 36x36x15 sur 8 piliers ; arena_colosseum 70,8 x 21, OUVERTURE d'entree sur -Y Blender (= -Z Roblox)
from lib8 import *
def hub_dome():
    R = 18.0; H = 15.0; ph = 6.6; rp = 15.6          # hauteur totale 15 : piliers 6,6 + corniche + dome
    # socle circulaire + dalle
    lathe("Socle", "C4B8A0", "pierre", [(0, 0), (18.0, 0), (18.0, 0.4), (16.8, 0.4), (0, 0.4)], seg=32)
    objs_p, objs_b, objs_c = [], [], []
    for i in range(8):
        a = i * math.pi / 4 + math.pi / 8; x, y = math.cos(a) * rp, math.sin(a) * rp
        objs_p.append(C("Pilier", "D8CCB0", (x, y, 0.4 + ph / 2), 0.95, ph, "pierre", v=14))
        objs_b.append(C("Base", "B0A890", (x, y, 0.7), 1.35, 0.6, "pierre", v=14))
        objs_c.append(C("Chapiteau", "B0A890", (x, y, 0.4 + ph - 0.3), 1.35, 0.6, "pierre", v=14))
    join(objs_p, "Piliers", "D8CCB0", "pierre"); join(objs_b, "Bases", "B0A890", "pierre"); join(objs_c, "Chapiteaux", "B0A890", "pierre")
    z0 = 0.4 + ph                                   # 7,0 : dessus des piliers
    lathe("Architrave", "B0A890", "pierre", [(14.2, z0), (17.9, z0), (17.9, z0 + 1.0), (14.2, z0 + 1.0)], seg=48)
    lathe("Bague", "FFD678", None, [(17.4, z0 + 1.0), (17.9, z0 + 1.0), (17.9, z0 + 1.35), (17.4, z0 + 1.35)], seg=48)
    zb = z0 + 1.35                                  # 8,35 : naissance du dome
    hd = H - zb - 1.2                                # hauteur de la coupole (finial 0,9 compris)
    import numpy as np
    prof = [(0, zb)] + [(16.9 * math.cos(t), zb + hd * math.sin(t)) for t in np.linspace(0, math.pi / 2 - 0.0, 13)]
    prof = [(0, zb), (16.9, zb)] + [(16.9 * math.cos(t), zb + hd * math.sin(t)) for t in np.linspace(0.12, math.pi / 2, 12)]
    lathe("Dome", "B05A46", "tuile", prof, seg=32)
    # nervures dorees (8) sur la coupole
    rb = []
    for i in range(8):
        a = i * math.pi / 4
        pts = []
        o = None
    rib = []
    for i in range(8):
        a = i * math.pi / 4
        for k, t in enumerate(np.linspace(0.18, 1.5, 7)):
            r = 16.9 * math.cos(t) * 1.0; z = zb + hd * math.sin(t)
            if k == 6: continue
        # nervure = prisme fin le long du profil
        pts = [(16.9 * math.cos(t) * 1.012, zb + hd * math.sin(t) * 1.012) for t in np.linspace(0.12, math.pi / 2, 12)]
        vs = []
        me = bpy.data.meshes.new("n"); ob = bpy.data.objects.new("n", me); bpy.context.collection.objects.link(ob)
        bm = bmesh.new(); w = 0.35
        rows = []
        for (r, z) in pts:
            rows.append((bm.verts.new((r * math.cos(a) - w * math.sin(a), r * math.sin(a) + w * math.cos(a), z)), bm.verts.new((r * math.cos(a) + w * math.sin(a), r * math.sin(a) - w * math.cos(a), z))))
        for j in range(len(rows) - 1):
            bm.faces.new((rows[j][0], rows[j][1], rows[j + 1][1], rows[j + 1][0]))
        bm.to_mesh(me); bm.free(); ob.name = "Nervure"; rib.append(ob)
    join(rib, "Nervures", "FFD678"); 
    S("Finial", "FFD678", (0, 0, H - 0.85), 0.55, (1, 1, 1.3))
    C("Lanterneau", "FFD678", (0, 0, H - 1.7), 0.55, 0.9, v=12)
def colosseum():
    N = 24; Ro = 34.9; T = 4.2; Ri = Ro - T; Hh = 20.1; da = 2 * math.pi / N
    def arch(cz0, aw, ah, zt, cutlen):
        """decoupe : boite + demi-cylindre (axe radial X), ouverture aw large de cz0 a cz0+ah"""
        cb = B("cut", "FFFFFF", (Ro - T / 2, 0, cz0 + (ah - aw / 2) / 2), (cutlen, aw, ah - aw / 2)); 
        cc = C("cut", "FFFFFF", (Ro - T / 2, 0, cz0 + ah - aw / 2), aw / 2, cutlen, v=16, rot=(0, math.pi / 2, 0))
        return cb, cc
    def bay(k, portal):
        a0 = -da / 2 * 1.012; a1 = da / 2 * 1.012
        pts = [(Ri * math.cos(a0), Ri * math.sin(a0)), (Ro * math.cos(a0), Ro * math.sin(a0)), (Ro * math.cos(a1), Ro * math.sin(a1)), (Ri * math.cos(a1), Ri * math.sin(a1))]
        o = poly("Murs", "D2C1A0", "pierre", pts, 0, Hh)
        cuts = []
        cuts += arch(0.0, 7.4 if portal else 4.6, 9.6 if portal else 6.8, 0, T * 3)
        cuts += arch(9.2, 4.2, 6.2, 0, T * 3)
        for c in cuts:
            m = o.modifiers.new("b", "BOOLEAN"); m.operation = "DIFFERENCE"; m.object = c; m.solver = "EXACT"
            bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="b")
        for c in cuts: bpy.data.objects.remove(c, do_unlink=True)
        # arc de pierre en relief (archivolt) autour de chaque ouverture haute et basse : tores partiels fins -> bandeau
        o.rotation_euler = (0, 0, k * da); bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
        bpy.ops.object.transform_apply(rotation=True); return o
    # entree : baie centree sur -Y (angle -90 deg) => k = -6 (N=24) ; ouverture sur -Y Blender = -Z Roblox
    ent = -6
    bays = [bay(k, k == ent) for k in range(N)]
    # fusion par 6 secteurs (4 baies) pour limiter les pieces ; secteur de l'entree isole
    groups = {}
    for k, o in zip(range(N), bays):
        g = 0 if k == ent else 1 + ((k - ent - 1) % N) // 6
        groups.setdefault(g, []).append(o)
    for g, lst in groups.items(): join(lst, "Murs", "D2C1A0", "pierre")
    # corniches (anneaux) : entre etages, sous attique, couronnement
    ring = lambda z, h, r0, r1, col, key, nm_: lathe(nm_, col, key, [(r0, z), (r1, z), (r1, z + h), (r0, z + h)], seg=96)
    ring(8.2, 1.0, Ri + 0.2, Ro + 0.5, "B8A884", "pierre", "Arcs")
    ring(15.4, 0.9, Ri + 0.2, Ro + 0.5, "B8A884", "pierre", "Arcs")
    ring(Hh, 0.9, Ri - 0.2, Ro + 0.5, "B8A884", "pierre", "Arcs")
    # piliers en demi-colonnes sur l'attique : creneaux decoratifs
    # gradins : escalier circulaire, coupure sur l'entree (+/- 7 deg autour de -90 deg)
    gap = math.radians(14); a0 = -math.pi / 2 + gap / 2; a1 = a0 + 2 * math.pi - gap
    prof = [(17.5, 0)]
    r = 17.5; z = 0.0
    prof = [(16.5, 0.0), (Ri - 0.1, 0.0)]
    steps = 9; rr = 16.5; sw = (Ri - 0.1 - 17.5) / steps
    prof = [(Ri - 0.1, 0.0), (Ri - 0.1, 1.2 * steps + 1.0)]
    for i in range(steps, 0, -1):
        rr0 = 17.5 + sw * (i - 1)
        prof += [(rr0 + sw, 1.2 * i + 1.0 - 0.0), (rr0, 1.2 * i + 1.0), (rr0, 1.2 * (i - 1) + 1.0)] if False else []
    prof = [(Ri - 0.1, 0.0), (Ri - 0.1, 1.2 * steps + 0.8)]
    for i in range(steps, 0, -1):
        rout = 17.5 + sw * i; rin = 17.5 + sw * (i - 1); top = 0.8 + 1.2 * (i - 1) + 0.0
        top = 1.2 * i - 0.4
        prof += [(rin, top)] if False else []
    # profil explicite (r, z) de l'exterieur vers l'interieur : chaque marche monte de 1,2
    prof = [(Ri - 0.1, 0.0), (Ri - 0.1, 1.2 * steps)]
    for i in range(steps, 0, -1):
        rin = 17.5 + sw * (i - 1)
        prof.append((rin, 1.2 * i)); prof.append((rin, 1.2 * (i - 1)))
    prof.append((17.5, 0.0))
    lathe("Gradins", "E0D2B0", "pierre", prof[:-1] + [(17.5, 0.0)], seg=72, a0=a0, a1=a1)
    # sable de l'arene
    lathe("Sable", "E8D8A8", "terre", [(0, 0.0), (17.6, 0.0), (17.6, 0.15), (0, 0.15)], seg=48)
    # arc triomphal en saillie sur l'entree (-Y) : deux pilastres + linteau
    for sx in (-1, 1): B("Arcs", "B8A884", (sx * 5.3, -(Ro + 0.2), 5.0), (1.6, 1.4, 10.4), "pierre")
    B("Arcs", "B8A884", (0, -(Ro + 0.2), 10.6), (12.2, 1.4, 1.4), "pierre")
for n, f in [("hub_dome", hub_dome), ("arena_colosseum", colosseum)]:
    item(n, f)
