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
def _rotz(o, ang):
    """tourne l'objet autour de l'origine monde (Z) : applique d'abord la position, puis la rotation."""
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.rotation_euler = (0, 0, ang); bpy.ops.object.transform_apply(rotation=True); return o
def _bool(o, cut, op="DIFFERENCE"):
    m = o.modifiers.new("b", "BOOLEAN"); m.operation = op; m.object = cut; m.solver = "EXACT"; m.use_self = True
    bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="b")
def colosseum():
    """v2 : murs d'un seul tenant (anneau + decoupes d'arcades booleennes), corniches et arc d'entree SOUDES au mur (union),
    aucune piece flottante ; pierre claire (texture pierre_clair, tint plus clair)."""
    lib_tex2.TILE["pierre_clair"] = 6; PK = "pierre_clair"
    N = 24; Ro = 34.9; T = 4.2; Ri = Ro - T; Hh = 20.1; da = 2 * math.pi / N; ent = -6
    WALL, CORN, GRAD = "E6D8B8", "D2C29C", "F0E4C4"
    # anneau de mur plein
    wall = lathe("Murs", WALL, PK, [(Ri, 0), (Ro, 0), (Ro, Hh), (Ri, Hh)], seg=96)
    def cutters(cz0, aw, ah, portal_only=None):
        objs = []
        for k in range(N):
            w, h = (aw, ah)
            if portal_only is not None: w, h = (portal_only if k == ent else (aw, ah))
            cb = B("cut", "FFFFFF", (Ro - T / 2, 0, cz0 + (h - w / 2) / 2), (T * 3, w, h - w / 2)); cc = C("cut", "FFFFFF", (Ro - T / 2, 0, cz0 + h - w / 2), w / 2, T * 3, v=16, rot=(0, math.pi / 2, 0))
            objs += [_rotz(cb, k * da), _rotz(cc, k * da)]
        return objs
    # arcades basses (portail d'entree sur -Y plus grand), puis fenetres hautes
    low = join(cutters(0.0, 4.6, 6.8, portal_only=(7.4, 9.6)), "cutL", "FFFFFF"); _bool(wall, low); bpy.data.objects.remove(low, do_unlink=True)
    up = join(cutters(9.2, 4.2, 6.2), "cutU", "FFFFFF"); _bool(wall, up); bpy.data.objects.remove(up, do_unlink=True)
    # corniches, couronnement, arc d'entree : union avec le mur
    parts = []
    ring = lambda z, h, r0, r1, nm_: lathe(nm_, CORN, PK, [(r0, z), (r1, z), (r1, z + h), (r0, z + h)], seg=96)
    parts += [ring(8.2, 1.0, Ri + 0.2, Ro + 0.5, "Arcs"), ring(15.4, 0.9, Ri + 0.2, Ro + 0.5, "Arcs"), ring(Hh - 0.2, 1.1, Ri - 0.2, Ro + 0.5, "Arcs")]
    for sx in (-1, 1): parts.append(B("Arcs", CORN, (sx * 5.3, -(Ro - 0.1), 5.0), (1.6, 2.2, 10.4), PK))
    parts.append(B("Arcs", CORN, (0, -(Ro - 0.1), 10.6), (12.2, 2.2, 1.4), PK))
    for p in parts: _bool(wall, p, "UNION")
    for p in parts: bpy.data.objects.remove(p, do_unlink=True)
    wall.name = "Murs__%s__%s" % (WALL, PK); wall.data.name = wall.name
    bpy.context.view_layer.objects.active = wall; bpy.ops.object.shade_smooth(); T_ = lib_tex2.T; T_(wall, PK)
    # gradins : escalier circulaire, coupure sur l'entree (+/- 7 deg autour de -90 deg)
    gap = math.radians(14); a0 = -math.pi / 2 + gap / 2; a1 = a0 + 2 * math.pi - gap
    steps = 9; sw = (Ri - 0.1 - 17.5) / steps
    prof = [(Ri - 0.1, 0.0), (Ri - 0.1, 1.2 * steps)]
    for i in range(steps, 0, -1):
        rin = 17.5 + sw * (i - 1); prof.append((rin, 1.2 * i)); prof.append((rin, 1.2 * (i - 1)))
    lathe("Gradins", GRAD, PK, prof, seg=72, a0=a0, a1=a1)
    lathe("Sable", "E8D8A8", "terre", [(0, 0.0), (17.6, 0.0), (17.6, 0.15), (0, 0.15)], seg=48)

import os as _os
_only = _os.environ.get("ONLY", "").split(",")
for n, f in [("hub_dome", hub_dome), ("arena_colosseum", colosseum)]:
    if _only != [""] and n not in _only: continue
    item(n, f)
