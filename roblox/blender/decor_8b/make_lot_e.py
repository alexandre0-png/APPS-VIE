# Lot Chipe-Oeufs D : conveyor_belt_wide, conveyor_end (tapis d'eclosion) et grand_oeuf (runes neon). Usage : python3 make_lot_e.py <dossier de sortie> ; ONLY=conveyor_end,grand_oeuf pour un seul modele.
# Axes : devant = -Y Blender, 1 unite = 1 stud, pivot au sol. Tapis : 12 long (X) x 8 large (Y) x 1,3 haut, dessus du tapis a z = 1,0.
from lib8 import *
lib_tex2.TILE["pierre_clair"] = 6; PK = "pierre_clair"
STEEL, DARK, AMBER, ROLL = "343842", "262A32", "FFC440", "5A6070"

def prism_xz(name, hexc, pts, y0, y1):
    """prisme : polygone (x,z) extrude de y0 a y1"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); a = [bm.verts.new((x, y0, z)) for x, z in pts]; b = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[j], a[i], b[i], b[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.name = f"{name}__{hexc}"; me.name = o.name; bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_flat(); return o

def tapis_plane(x0, x1, y0, y1, ztop, th=0.08, hexc=STEEL, z_end=None):
    """Plaque plane `Tapis` : la face du dessus a des UV 0..1 (u le long de X, v le long de Y) pour animer la texture (TextureOffset / Texture.OffsetStudsU)."""
    name = "Tapis"; me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); zb = ztop - th
    v = [bm.verts.new(p) for p in [(x0, y0, zb), (x1, y0, zb), (x1, y1, zb), (x0, y1, zb), (x0, y0, ztop), (x1, y0, ztop), (x1, y1, ztop), (x0, y1, ztop)]]
    top = bm.faces.new((v[4], v[5], v[6], v[7])); others = [bm.faces.new(q) for q in [(v[3], v[2], v[1], v[0]), (v[0], v[1], v[5], v[4]), (v[1], v[2], v[6], v[5]), (v[2], v[3], v[7], v[6]), (v[3], v[0], v[4], v[7])]]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            p = l.vert.co
            l[uv].uv = (((p.x - x0) / (x1 - x0)), ((p.y - y0) / (y1 - y0))) if f is top else (0.0, 0.0)
    bm.to_mesh(me); bm.free(); o.name = f"{name}__{hexc}"; me.name = o.name
    bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_flat(); return o

def belt_common(end=False):
    """chassis, pieds, rouleaux, tapis, rails. end=True : bout cote bac (rouleau d'attaque + goulotte inclinee, rails descendants)."""
    xl, xr = -6.0, 6.0; xe = 3.4 if end else 5.4            # fin du plan du tapis (le rouleau d'extremite est centre ici)
    # chassis : caisson d'acier sous le tapis
    B("Chassis", STEEL, ((xl + xe + .4) / 2, 0, .6), ((xe + .4) - xl, 7.0, .6))
    # pieds : 3 paires de pieds courts + semelles
    legs = []
    for x in ((-5.0, 0.0, 2.8) if end else (-5.0, 0.0, 5.0)):
        for sy in (-1, 1): legs.append(B("Pied", DARK, (x, sy * 3.0, .22), (.9, .9, .44)))
    join(legs, "Pieds", DARK)
    # rouleaux d'extremite (axe Y) ; le dessus du rouleau affleure le tapis (z = 1,0)
    rl = [C("Rouleau", ROLL, (xl + .5, 0, .72), .28, 6.2, v=16, rot=(1.5708, 0, 0)), C("Rouleau", ROLL, (xe, 0, .5 if end else .72), .5 if end else .28, 6.2, v=20 if end else 16, rot=(1.5708, 0, 0))]
    join(rl, "Rouleaux", ROLL)
    tapis_plane(xl + .5, xe, -3.1, 3.1, 1.0)
    # rails ambres : profil (x,z) extrude en Y ; bout de tapis = profil qui descend vers le bac
    for sy in (-1, 1):
        y0, y1 = (sy * 3.1, sy * 4.0) if sy > 0 else (sy * 4.0, sy * 3.1)
        if end: pts = [(xl, .3), (xr, .3), (xr, .6), (4.4, .75), (3.2, 1.3), (xl, 1.3)]
        else: pts = [(xl, .3), (xr, .3), (xr, 1.3), (xl, 1.3)]
        prism_xz("Rails", AMBER, pts, y0, y1)
    join([o for o in bpy.context.scene.objects if o.type == "MESH" and o.name.startswith("Rails__")], "Rails", AMBER)
    if end:
        # goulotte inclinee vers le bac (prolonge le tapis jusqu'a x = 6)
        prism_xz("Goulotte", STEEL, [(xe - .3, .72), (xe + .3, 1.0 - .08), (xr, .36), (xr, .3), (xe + .3, .5)], -3.1, 3.1)
        B("Plaque", DARK, (xr - .1, 0, .75), (.2, 6.2, .9))        # joue de fond (retient les oeufs avant le bac) : plaque basse
def conveyor_belt_wide(): belt_common(False)
def conveyor_end(): belt_common(True)

# ---------- grand oeuf ----------
def egg_r(t, R):  # t in [0,1] bas -> haut ; oeuf plus fin en haut
    th = math.pi * t; return R * math.sin(th) * (1 + .13 * math.cos(th))
def stroke(p0, p1, w, z0, z1):
    (x0, y0), (x1, y1) = p0, p1; dx, dy = x1 - x0, y1 - y0; L = math.hypot(dx, dy); nx, ny = -dy / L * w / 2, dx / L * w / 2
    ex, ey = dx / L * w * .35, dy / L * w * .35     # un peu de recouvrement aux jonctions
    return [(x0 - ex + nx, y0 - ey + ny), (x1 + ex + nx, y1 + ey + ny), (x1 + ex - nx, y1 + ey - ny), (x0 - ex - nx, y0 - ey - ny)]
GLYPHS = [  # 6 glyphes distincts (runes stylisees) en coordonnees locales (x droite, y vers l'exterieur), hauteur ~1,4
    [((0, -.7), (0, .7)), ((0, .0), (-.5, .7)), ((0, .0), (.5, .7))],                                                  # Algiz
    [((-.2, -.7), (-.2, .7)), ((-.2, .4), (.35, .0)), ((.35, .0), (-.2, -.3))],                                         # Thurisaz
    [((0, .7), (.5, .15)), ((.5, .15), (0, -.4)), ((0, -.4), (-.5, .15)), ((-.5, .15), (0, .7)), ((-.5, .15), (-.35, -.7)), ((.5, .15), (.35, -.7))],  # Othala
    [((-.5, -.6), (.5, .6)), ((-.5, .6), (.5, -.6))],                                                                   # Gebo
    [((.3, .7), (-.3, .15)), ((-.3, .15), (.3, -.15)), ((.3, -.15), (-.3, -.7))],                                       # Sowilo
    [((-.5, .6), (-.5, -.6)), ((.5, .6), (.5, -.6)), ((-.5, .6), (.5, -.6)), ((-.5, -.6), (.5, .6))],                   # Dagaz
]
TICKS = [[((0, -.22), (0, .22))], [((-.12, .0), (.12, .0)), ((0, -.22), (0, .22))], [((.1, .22), (-.1, .0)), ((-.1, .0), (.1, -.22))]]
def place(pts, ang, rad, sc, z0, z1, rot_extra=0.0):
    """transforme des points locaux : y local = direction radiale sortante, puis place a (ang, rad)"""
    ca, sa = math.cos(ang), math.sin(ang); out = []
    for x, y in pts:
        x, y = x * sc, y * sc; rx, ry = (rad + y), x      # radial / tangentiel
        out.append((rx * ca - ry * sa, rx * sa + ry * ca))
    return out
def grand_oeuf():
    HEIGHT = 15.7; Z0 = 1.0; ZT = 0.95
    # socle en deux gradins (largeur totale 13,6)
    lathe("Socle", "B0A890", PK, [(0, 0), (6.8, 0), (6.8, .5), (0, .5)], seg=48)
    lathe("Socle", "9A927C", PK, [(0, .5), (6.4, .5), (6.4, Z0), (0, Z0)], seg=48)
    # oeuf de pierre (h 14,75 au-dessus du socle, R 4,9)
    n = 36; zt = lambda t: ZT + (HEIGHT - ZT) * (1 - math.cos(math.pi * t)) / 2     # t = angle/pi : z suit un cosinus (oeuf arrondi, pas en goutte)
    prof = [(.02, ZT)] + [(egg_r(i / n, 4.9), zt(i / n)) for i in range(1, n)] + [(.02, HEIGHT)]
    NOEGG = os.environ.get("NOEGG")   # debug : apercu des runes sans l'oeuf
    if not NOEGG: lathe("Oeuf", "B0A890", PK, prof, seg=48)
    # bandes sculptees autour de l'oeuf
    for t in (() if NOEGG else (.28, .5, .72)):
        z = zt(t); r = egg_r(t, 4.9)
        lathe("Bandes", "8A826C", PK, [(r - .35, z - .12), (r + .16, z - .12), (r + .16, z + .12), (r - .35, z + .12)], seg=48)
    # runes neon : cercle (2 anneaux + 18 petites marques)
    zr0, zr1 = Z0, Z0 + .07
    parts = [lathe("r", AMBER, None, [(6.12, zr0), (6.24, zr0), (6.24, zr1), (6.12, zr1)], seg=64), lathe("r", AMBER, None, [(4.86, zr0), (4.98, zr0), (4.98, zr1), (4.86, zr1)], seg=64)]
    gl_ang = [math.radians(30 + 60 * k) for k in range(6)]; ti = 0
    for k in range(24):
        a = math.radians(15 * k)
        if min(abs((a - g + math.pi) % (2 * math.pi) - math.pi) for g in gl_ang) < math.radians(10): continue
        for p0, p1 in TICKS[ti % 3]: parts.append(poly("r", AMBER, None, _seg_world(p0, p1, a, 5.55, .9, .09), zr0, zr1))
        ti += 1
    join(parts, "Runes", "FF9640")
    for i, g in enumerate(GLYPHS):
        a = gl_ang[i]; ps = [poly("g", "FF9640", None, _seg_world(p0, p1, a, 5.55, .75, .15), zr0, zr0 + .1) for p0, p1 in g]
        join(ps, "Runes_G%d" % (i + 1), "FF9640")
def _seg_world(p0, p1, a, rad, sc, w):
    q0, q1 = place([p0], a, rad, sc, 0, 0)[0], place([p1], a, rad, sc, 0, 0)[0]
    return stroke(q0, q1, w, 0, 0)

ALL = [("conveyor_belt_wide", conveyor_belt_wide), ("conveyor_end", conveyor_end), ("grand_oeuf", grand_oeuf)]
_only = os.environ.get("ONLY", "").split(",")
for n, f in ALL:
    if _only != [""] and n not in _only: continue
    item(n, f)
