# Rodeo / Wild Rush : boite a outils des PICTOGRAMMES (lot pictos). Complete v5_kit_icones.py (meme scene, memes
# lumieres, meme camera orthographique) avec des formes 2D utiles aux pictogrammes : cadre a trou, corde (courbe),
# fleche, rectangle arrondi, ecusson, octogone, sceau a festons, ressort, ile miniature.
# Convention : objet face a -Y (la camera), Z en haut ; polygones 2D donnes en (x, z).
import bpy, bmesh, math
from mathutils import Vector
from v5_kit_icones import *  # noqa
from v5_kit_icones import _fin, _place

PI = math.pi


def rrect_pts(w, h, r, n=8, cx=0.0, cz=0.0):
    """Rectangle arrondi (w x h, rayon r) centre en (cx, cz), sens trigonometrique."""
    pts = []
    for (qx, qz, a0) in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            pts.append((cx + qx + math.cos(a) * r, cz + qz + math.sin(a) * r))
    return pts


def burst_pts(n=10, ro=1.0, ri=0.82, k=6):
    """Sceau a festons : n bosses arrondies (k points par bosse)."""
    pts = []
    for i in range(n * k):
        a = 2 * PI * i / (n * k)
        t = (i % k) / k
        r = ri + (ro - ri) * math.sin(PI * t)
        pts.append((math.cos(a + PI / 2) * r, math.sin(a + PI / 2) * r))
    return pts


def ngon_pts(n, r, rot=90):
    return [(math.cos(math.radians(rot) + 2 * PI * i / n) * r, math.sin(math.radians(rot) + 2 * PI * i / n) * r) for i in range(n)]


def shield_pts(w=1.6, h=1.9, n=20):
    """Ecusson : haut legerement bombe, flancs presque droits en haut qui s'incurvent jusqu'a une pointe en bas."""
    top = h * 0.5
    pts = []
    for i in range(n + 1):  # haut bombe, de droite a gauche
        x = w / 2 - w * i / n
        pts.append((x, top + 0.05 * h * math.cos(PI * x / w)))
    for i in range(1, n):  # flanc gauche, du haut vers la pointe
        t = i / n
        pts.append((-w / 2 * (1 - t ** 2.4), top - h * t))
    pts.append((0.0, -h * 0.5))
    for i in range(n - 1, 0, -1):  # flanc droit
        t = i / n
        pts.append((w / 2 * (1 - t ** 2.4), top - h * t))
    return pts


def arrow_up_pts(w=1.0, h=1.0, shaft=0.42, head=0.5):
    """Fleche vers le haut : largeur totale w, hauteur h, tige de largeur shaft*w, tete de hauteur head*h."""
    hw, sw = w / 2, w * shaft / 2
    zh = h / 2 - h * head
    return [(0, h / 2), (-hw, zh), (-sw, zh), (-sw, -h / 2), (sw, -h / 2), (sw, zh), (hw, zh)]


def scale_pts(pts, s, dx=0.0, dz=0.0):
    return [(x * s + dx, z * s + dz) for x, z in pts]


def poly_holed(hexc, outer, inner, depth, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.04, seg=3, **mk):
    """Plaque percee (cadre) : contour exterieur et trou interieur de meme nombre de points, extrudes le long de Y."""
    assert len(outer) == len(inner)
    bm = bmesh.new()
    n = len(outer)
    fo = [bm.verts.new((x, -depth / 2, z)) for x, z in outer]
    fi = [bm.verts.new((x, -depth / 2, z)) for x, z in inner]
    bo = [bm.verts.new((x, depth / 2, z)) for x, z in outer]
    bi = [bm.verts.new((x, depth / 2, z)) for x, z in inner]
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((fo[i], fo[j], fi[j], fi[i]))  # face avant
        bm.faces.new((bo[j], bo[i], bi[i], bi[j]))  # face arriere
        bm.faces.new((fo[j], fo[i], bo[i], bo[j]))  # flanc exterieur
        bm.faces.new((fi[i], fi[j], bi[j], bi[i]))  # flanc interieur
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("cadre")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("cadre", me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    _place(o, loc, rot)
    return _fin(o, hexc, bevel, seg, angle=40, **mk)


def rope(hexc, pts3d, r, cyclic=False, res=12, **mk):
    """Corde / tube le long d'une polyligne 3D lissee (courbe NURBS a biseau rond), convertie en maillage."""
    cu = bpy.data.curves.new("corde", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 4
    cu.use_fill_caps = True
    cu.resolution_u = res
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts3d) - 1)
    for p, c in zip(sp.points, pts3d):
        p.co = (c[0], c[1], c[2], 1.0)
    sp.use_cyclic_u = cyclic
    sp.use_endpoint_u = not cyclic
    sp.order_u = 3
    o = bpy.data.objects.new("corde", cu)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.active_object
    return _fin(o, hexc, 0, angle=70, **mk)


def helix(hexc, r, h, turns, wire, loc=(0, 0, 0), n=24, **mk):
    pts = []
    tot = int(turns * n)
    for i in range(tot + 1):
        a = 2 * PI * i / n
        pts.append((loc[0] + math.cos(a) * r, loc[1] + math.sin(a) * r, loc[2] + h * i / tot))
    return rope(hexc, pts, wire, **mk)


def lasso(hexc, loc=(0, 0, 0), R=0.8, wire=0.09, tilt=0.35, tail=True, **mk):
    """Lasso : boucle ovale inclinee vers la camera + noeud + corde qui pend."""
    x0, y0, z0 = loc
    loop = []
    n = 16
    for i in range(n):
        a = 2 * PI * i / n
        x = math.cos(a) * R
        z = math.sin(a) * R * 0.78
        loop.append((x0 + x, y0 + z * math.sin(tilt) * -0.6, z0 + z))
    rope(hexc, loop, wire, cyclic=True, **mk)
    # noeud (honda) en bas a droite de la boucle
    kx, kz = x0 + math.cos(-1.1) * R, z0 + math.sin(-1.1) * R * 0.78
    sph(hexc, (kx, y0 - 0.05, kz), wire * 1.9, (1.0, 0.8, 1.3), **mk)
    if tail:
        rope(hexc, [(kx, y0 - 0.05, kz), (kx + 0.25, y0 - 0.1, kz - 0.35), (kx + 0.1, y0 - 0.1, kz - 0.7), (kx + 0.4, y0 - 0.12, kz - 1.0),
                    (kx + 0.75, y0 - 0.1, kz - 0.95)], wire, **mk)


def island_base(top_hex, side_hex, pts, h=0.45, loc=(0, 0, 0), top_h=0.12):
    """Ile miniature vue de 3/4 : socle de terre (prisme vertical du contour pts en (x, y)) + tapis du dessus."""
    def prism(hexc, ps, z0, z1, bevel, **mk):
        bm = bmesh.new()
        lo = [bm.verts.new((x + loc[0], y + loc[1], z0 + loc[2])) for x, y in ps]
        hi = [bm.verts.new((x + loc[0], y + loc[1], z1 + loc[2])) for x, y in ps]
        bm.faces.new(list(reversed(lo)))
        bm.faces.new(hi)
        n = len(ps)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new("ile")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("ile", me)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        return _fin(o, hexc, bevel, 3, angle=35, **mk)
    shrink = [(x * 0.93, y * 0.93) for x, y in pts]
    prism(side_hex, shrink, -h, 0.0, 0.05, rough=0.7)
    prism(top_hex, pts, -0.02, top_h, 0.05, rough=0.6)


def blob_pts(r, bumps, amp, n=64, rot=0.0, sx=1.0, sy=1.0):
    """Contour organique (x, y) : cercle module par quelques bosses."""
    return [((r + amp * math.sin(bumps * (2 * PI * i / n) + rot)) * math.cos(2 * PI * i / n) * sx,
             (r + amp * math.sin(bumps * (2 * PI * i / n) + rot)) * math.sin(2 * PI * i / n) * sy) for i in range(n)]
