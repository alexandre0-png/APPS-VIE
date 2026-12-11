# Bestiaire semi-realiste : generateur parametrique par plan de corps. usage: make_bestiary.py OUT [fichiers...]
# Devant = -Y, pivot au sol, hauteur normalisee a 1 x scale. Pieces <=40. Neon uniquement : Yeux, Lueur, Aureole.
import sys, os, math
from pets_lib import *
from blender_lib import torus
OUT = sys.argv[1]; ONLY = sys.argv[2:]; os.makedirs(OUT, exist_ok=True)
SPEC = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bestiary_spec.txt")).read().strip().splitlines()
def lighten(h, f=.5):
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return "%02X%02X%02X" % tuple(int(v + (255 - v) * f) for v in (r, g, b))
def darken(h, f=.55):
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return "%02X%02X%02X" % tuple(int(v * f) for v in (r, g, b))
class Sp: pass
def eyes(hc, rx, ry, rz, col="1A1A1E", s=.2, glow=False, spread=.5, up=.3, fwd=.82):
    for sx in (-1, 1):
        ell("Yeux", col, None, (hc[0] + sx * rx * spread, hc[1] - ry * fwd, hc[2] + rz * up), (rx * s * .8, rx * s * .55, rx * s))
def ears(sp, hc, rx, ry, rz, kind, c, k):
    for sx in (-1, 1):
        x = hc[0] + sx * rx * .7
        if kind == "round": ell("Oreilles", c, k, (x, hc[1] + ry * .15, hc[2] + rz * .85), (rx * .42, rx * .22, rx * .42))
        elif kind == "point": CN("Oreilles", c, (x, hc[1] + ry * .15, hc[2] + rz * 1.15), rx * .45, rx * .03, rz * .9, k, v=6, rot=(0, sx * .12, 0))
        elif kind == "long": ell("Oreilles", c, k, (hc[0] + sx * rx * .45, hc[1] + ry * .3, hc[2] + rz * 1.9), (rx * .28, rx * .16, rz * 1.15), rot=(0, sx * .12, 0))
        elif kind == "floppy": ell("Oreilles", c, k, (hc[0] + sx * rx * 1.0, hc[1] + ry * .15, hc[2] + rz * .1), (rx * .22, rx * .4, rz * .7), rot=(0, sx * -.15, 0))
def tail(kind, y, z, c, a, k, r=.1):
    if kind == "none": return
    if kind == "short": ell("Queue", c, k, (0, y + r, z), (r, r, r)); return
    if kind == "bush":
        for i in range(3): ell("Queue", c if i < 2 else a, k, (0, y + r * (1 + i * 1.5), z + r * (.3 + i * .15)), (r * (1.3 - i * .1), r * 1.5, r * (1.3 - i * .1)))
        return
    if kind == "thin":
        for i in range(2): seg((0, y + r * 2 * i, z + i * r * .5), (0, y + r * 2 * (i + 1), z + (i + 1) * r * .5), r * (.7 - i * .2), r * (.5 - i * .2), c, k, "Queue")
        return
    if kind == "croc":
        for i in range(4): seg((0, y + r * 2.2 * i, z - i * r * .15), (0, y + r * 2.2 * (i + 1), z - (i + 1) * r * .15), r * (2.2 - i * .4), r * (1.8 - i * .4), c, k, "Queue")
def wings(c, a, k, x0, y0, z0, span, feather=False, s=1):
    for sx in (-1, 1):
        base = Vector((sx * x0, y0, z0)); mid = Vector((sx * (x0 + span * .55), y0 + .02, z0 + span * .45 * s)); tip = Vector((sx * (x0 + span), y0 + .12, z0 + span * .55 * s))
        if feather:
            for i in range(3):
                t = (i + 1) / 3.0; p = base.lerp(tip, t); ell("Aile", c if i < 2 else a, k, (p.x, p.y + .05 * i, p.z - .02 * i), (span * .22, span * .12, span * .05), rot=(0, sx * (.4 + .1 * i), 0))
        else:
            seg(base, mid, .05, .04, a, k, "AileOs"); seg(mid, tip, .04, .02, a, k, "AileOs")
            me = bpy.data.meshes.new("Aile"); o = bpy.data.objects.new("Aile", me); bpy.context.collection.objects.link(o)
            bm = bmesh.new(); vs = [bm.verts.new(v) for v in (base, mid, tip, Vector((sx * (x0 + span * .8), y0 + span * .5, z0 - span * .2)), Vector((sx * (x0 + span * .45), y0 + span * .45, z0 - span * .25)), Vector((sx * x0, y0 + span * .35, z0 - span * .2)))]
            bm.faces.new(vs if sx > 0 else vs[::-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bmesh.ops.solidify(bm, geom=bm.faces[:] + bm.edges[:] + bm.verts[:], thickness=.012); bm.to_mesh(me); bm.free()
            o.name = f"Aile__{lighten(c, .25)}__{k}"; me.name = o.name; bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_smooth(); T(o, k)
def extras(sp, hc, hs, zb, bl, bw, bh, k, wing_y=0.0):
    c, a = sp.c, sp.a
    for ex in (sp.e1, sp.e2):
        if ex == "mane":
            for i in range(6):
                t = i * 6.283 / 6; ell("Criniere", a if a != c else darken(c), k, (hc[0] + math.cos(t) * hs * .8, hc[1] + hs * .55, hc[2] + math.sin(t) * hs * .8), (hs * .5, hs * .45, hs * .5))
        elif ex == "horn" and sp.name in ("Minotaure", "Wendigo"): pass
        elif ex == "horn": CN("Corne", "F2E6C0" if sp.name not in ("Bélier ardent", "Renne", "Renne étoilé") else a, (hc[0], hc[1] - hs * .55, hc[2] + hs * 1.05), hs * .22, .004, hs * 1.7, None, v=6, rot=(-.25, 0, 0))
        elif ex in ("wings", "wings2"):
            if sp.plan == "bird": continue
            wings(c, a, k, bw * .8, wing_y, zb + bh * .5, (bw * 3.0) if sp.plan == "bird" else (.7 if sp.scale >= 1.1 else .55), feather=False)
        elif ex == "crystals":
            for i, (y, x) in enumerate([(-.1, 0), (.1, .1), (.3, -.08), (.45, 0)]): CN("Cristaux", lighten(a, .2), (x, bl * (y * 1.4), zb + bh * 1.0 + .02), bw * .25, .004, bh * 1.0, None, v=5, rot=(0, x * 2, 0))
        elif ex == "halo": torus("Aureole", "FFE680" if sp.glow else a, (hc[0], hc[1] + hs * .3, hc[2] + hs * 2.0), hs * 1.1, hs * .08)
        elif ex == "chains":
            torus("Chaines", "5A5A66", (0, hc[1] + hs * 1.4, hc[2] - hs * .8), hs * 1.4, hs * .12); torus("Chaines", "5A5A66", (0, hc[1] + hs * 1.9, hc[2] - hs * 1.3), hs * 1.4, hs * .12)
        elif ex == "heads3":
            for sx in (-1, 1):
                seg((sx * bw * .5, -bl * .5, zb + bh * .5), (sx * bw * 1.8, hc[1] + hs * .3, hc[2] - hs * .3), bw * .6, hs * 1.2, c, k, "Cuello")
                ell("Tete", c, k, (sx * bw * 1.8, hc[1] - hs * .3, hc[2] - hs * .3), (hs * .85, hs * 1.0, hs * .8)); eyes((sx * bw * 1.8, hc[1] - hs * .3, hc[2] - hs * .3), hs * .85, hs, hs * .8, "FFC020", .2)
        elif ex == "segments" and sp.plan == "quad":
            for i in range(4): ell("Queue", c, k, ((i - 1.5) * .12, bl * 1.15, zb + .15 + (i % 2) * .08), (.06, .22, .06), rot=(0, 0, (i - 1.5) * .35))
    special(sp, hc, hs, zb, bl, bw, bh, k)
def special(sp, hc, hs, zb, bl, bw, bh, k):
    n, c, a = sp.name, sp.c, sp.a; bone = "F2E6C0"
    if n == "Minotaure":
        for sx in (-1, 1):
            CN("Corne", bone, (hc[0] + sx * hs * .95, hc[1], hc[2] + hs * .7), hs * .42, .01, hs * 2.2, None, v=7, rot=(0, sx * 1.15, 0)); CN("Corne", bone, (hc[0] + sx * hs * 2.1, hc[1], hc[2] + hs * 1.45), hs * .3, .008, hs * 1.8, None, v=7, rot=(0, sx * .25, 0))
        torus("Anillo", "C0C0C8", (hc[0], hc[1] - hs * 1.0, hc[2] - hs * .5), hs * .22, hs * .05, rot=(1.57, 0, 0)); ell("Hocico", lighten(c, .3), k, (0, hc[1] - hs * .8, hc[2] - hs * .35), (hs * .5, hs * .45, hs * .4))
    elif n == "Wendigo":
        for sx in (-1, 1):
            for j, (dx, dz, ln) in enumerate([(.5, .8, 1.5), (1.1, 1.5, 1.2), (1.5, 2.1, 1.0)]): CN("Cuerno", bone, (hc[0] + sx * hs * dx, hc[1], hc[2] + hs * dz), hs * .13, .004, hs * ln, None, v=5, rot=(0, sx * (.5 + j * .2), 0))
        ell("Craneo", "E0E0D0", None, (0, hc[1] - hs * .35, hc[2] + hs * .05), (hs * .8, hs * .7, hs * .85))
    elif n == "Faucheur":
        ell("Capucha", "2A2A38", k, (hc[0], hc[1] + hs * .15, hc[2] + hs * .1), (hs * 1.25, hs * 1.2, hs * 1.2)); ell("Cara", "0A0A10", None, (hc[0], hc[1] - hs * .6, hc[2] - hs * .05), (hs * .8, hs * .5, hs * .75))
        seg((bw * 1.9, -.15, .0), (bw * 1.9, -.15, 1.25), .05, .04, "5A3A24", None, "Mango"); ell("Hoja", "C8D0D8", None, (bw * 1.9, -.42, 1.24), (.025, .3, .07), rot=(0, 0, 0)); ell("Hoja", "C8D0D8", None, (bw * 1.9, -.7, 1.17), (.022, .1, .05), rot=(.5, 0, 0))
    elif n == "Cerbère":
        for i in range(4): CN("Lueur", "FF6A1A", (0, -bl * .3 + i * .22, zb + bh * 1.0), bw * .3, .004, bh * 1.2, None, v=5)
    elif n == "Manticore":
        ty = bl * .95 + bw * .45 * 2.2 * 4
        ell("Cola", a, k, (0, ty + .06, zb), (bw * .5, bw * .5, bw * .5)); CN("Aguijon", "E0E0D0", (0, ty + .22, zb + .1), bw * .3, .004, bw * 1.2, None, v=5, rot=(-1.9, 0, 0))
    elif n == "Sphinx":
        for sx in (-1, 1): ell("Tocado", a, k, (sx * hs * .95, hc[1] + hs * .3, hc[2] - hs * .5), (hs * .35, hs * .5, hs * 1.1)); ell("Tocado", "E8C040", None, (sx * hs * .98, hc[1] + hs * .3, hc[2] + hs * .25), (hs * .3, hs * .52, hs * .12))
    elif n == "Dragon squelette":
        for i in range(4): torus("Costillas", "E8E0C8", (0, bl * (-.5 + i * .4), zb), bw * 1.05, bw * .06, rot=(1.57, 0, 0))
    elif n == "Basilic":
        for i in range(5): CN("Corona", "FFD23F", (hc[0] + (i - 2) * hs * .3, hc[1] - hs * .1, hc[2] + hs * 1.0), hs * .15, .004, hs * (1.0 + .3 * (i % 2 == 0)), None, v=5)
    elif n == "Kelpie":
        for sx in (-1, 1): ell("Aleta", "8FE8E0", None, (sx * bw * .95, bl * .2, zb - bh * .2), (.03, .16, .14), rot=(0, 0, sx * .3))
def finish_pet(sp, H):
    if sp.glow and sp.plan not in ("squid",):
        for sx in (-1, 1): ell("Lueur", sp.a, None, (sx * .12, 0, .5), (.05, .05, .05))
    normalise(H * sp.scale); finish(os.path.join(OUT, sp.file + "_v2.fbx"))
# ----- plans
def quad(sp, legh=.32, bl=.5, bw=.26, bh=.26, hs=.17, snout=.12, tl="bush", rept=False, k=None, upright=False, foot=None):
    c, a, k = sp.c, sp.a, k or sp.tex; zb = legh + bh * .85; belly = lighten(c, .5) if a == c else a
    ell("Corps", c, k, (0, .05, zb), (bw, bl, bh), rot=(-.05, 0, 0)); ell("Ventre", belly, k, (0, .05, zb - bh * .5), (bw * .78, bl * .8, bh * .55))
    hy = -(bl * .95 + hs * .35); hz = zb + bh * .55; hc = (0, hy, hz)
    seg((0, -bl * .5, zb + bh * .1), (0, hy + hs * .5, hz - hs * .1), bw * 1.1, hs * 1.5, c, k, "Cuello")
    ell("Tete", c, k, hc, (hs, hs * 1.1, hs * .95), rot=(.15, 0, 0))
    if snout: ell("Museau", belly if not rept else c, k, (0, hy - hs * .85, hz - hs * .28), (hs * .52, snout, hs * .42), rot=(.15, 0, 0)); ell("Nez", "1A1A1E", None, (0, hy - hs * .85 - snout * .95, hz - hs * .22), (hs * .2, hs * .14, hs * .14))
    eyes(hc, hs, hs * 1.1, hs * .95, "FF3030" if sp.name in ("Fenrir", "Cerbère", "Dragon squelette") else "E0A020" if sp.name in ("Loup gris", "Chat", "Panthère d'ombre") else "1A1A1E", .2, spread=.52, up=.28, fwd=.74)
    if sp.ears != "none": ears(sp, hc, hs, hs * 1.1, hs * .95, sp.ears, c if sp.ears != "point" or a == c else c, k)
    for sx in (-1, 1):
        for y, fr in ((-bl * .58, 1), (bl * .7, 0)): leg(sx * bw * .68, y, (0, 0, zb - bh * .3), darken(c, .7), k, w=bw * .55, foot=("Pata" if rept else "Sabot"), fh=foot or darken(c, .6), foot_len=bw * .5)
    tail(tl, bl * .95, zb + bh * .2, c, a, k, r=bw * .45)
    extras(sp, hc, hs, zb, bl, bw, bh, k)
    finish_pet(sp, 1.0)
def biped(sp, k=None, tw=.3, th=.4, hs=.19, arm=.35, legl=.32, tail_=False, big_head=False):
    c, a, k = sp.c, sp.a, k or sp.tex; z0 = legl
    ell("Corps", c, k, (0, 0, z0 + th * .55), (tw, tw * .8, th * .6)); ell("Ventre", lighten(c, .45) if a == c else a, k, (0, -tw * .3, z0 + th * .45), (tw * .7, tw * .6, th * .45))
    hc = (0, -.02, z0 + th * 1.1 + hs * .5); ell("Tete", c, k, hc, (hs, hs, hs * .95)); seg((0, 0, z0 + th), (0, 0, hc[2] - hs * .4), tw * .7, hs * 1.2, c, k, "Cuello")
    eyes(hc, hs, hs, hs, "FF3030" if sp.name in ("Wendigo", "Minotaure") else "FFD23F" if sp.glow else "1A1A1E", .2, spread=.45, up=.2, fwd=.8)
    if sp.ears != "none": ears(sp, hc, hs, hs, hs, sp.ears, c, k)
    for sx in (-1, 1):
        seg((sx * tw * .9, 0, z0 + th * .95), (sx * tw * 1.3, -.1, z0 + th * .4), tw * .5, tw * .4, darken(c, .85), k, "Brazo"); ell("Mano", darken(c, .7), k, (sx * tw * 1.3, -.12, z0 + th * .33), (tw * .25, tw * .25, tw * .25))
        leg(sx * tw * .5, 0, (0, 0, z0 + th * .15), darken(c, .75), k, w=tw * .7, foot="Pie", fh=darken(c, .55), foot_len=tw * .6)
    if tail_: tail("croc", tw * .8, z0 + th * .3, c, a, k, r=tw * .3)
    extras(sp, hc, hs, z0 + th * .2, tw, tw, th * .8, k)
    finish_pet(sp, 1.0)
def bird(sp, bw=.24, bh=.26, hs=.14, legh=.22, beak="short", k=None, neck=0, tl=True, long_legs=False, upright=.15):
    c, a, k = sp.c, sp.a, k or sp.tex; zb = legh + bh
    ell("Corps", c, k, (0, 0, zb), (bw, bw * 1.25, bh), rot=(upright, 0, 0)); ell("Pecho", lighten(c, .5) if a == c else a, k, (0, -bw * .45, zb - bh * .1), (bw * .8, bw * .8, bh * .85))
    hz = zb + bh * .9 + neck; hc = (0, -bw * .65, hz)
    if neck: seg((0, -bw * .5, zb + bh * .5), (0, -bw * .65, hz - hs * .3), bw * .5, hs * 1.2, c, k, "Cuello")
    ell("Tete", c, k, hc, (hs, hs, hs)); bk = hs * (1.2 if beak == "short" else 1.9)
    CN("Pico", a if a != c else "F0A030", (0, hc[1] - hs - bk * .35, hz - hs * .1), hs * .38, hs * .04, bk, None, v=6, rot=(math.pi / 2, 0, 0))
    eyes(hc, hs, hs, hs, "1A1A1E", .2, spread=.6, up=.25, fwd=.7)
    for sx in (-1, 1):
        seg((sx * bw * .45, 0, zb - bh * .5), (sx * bw * .45, 0, .03), .04, .03, "E8A030", None, "Pata"); ell("Pie", "E8A030", None, (sx * bw * .45, -.04, .02), (.05, .08, .02))
        ell("Ala", darken(c, .85), k, (sx * bw * .95, .02, zb + bh * .05), (bw * .22, bw * (1.5 if "wings2" in (sp.e1, sp.e2) else 1.0), bh * (1.1 if "wings2" in (sp.e1, sp.e2) else .75)), rot=(.2, 0, sx * -.15))
    if tl:
        for i in range(3): ell("Cola", c if i != 1 else a, k, ((i - 1) * .06, bw * 1.5, zb - bh * .1 + i % 2 * .02), (.05, .17, .02), rot=(0, 0, (i - 1) * .3))
    ear = {"point": "point"}.get(sp.ears)
    if ear:
        for sx in (-1, 1): CN("Plumas", c, (sx * hs * .6, hc[1] + hs * .2, hz + hs * .95), hs * .3, .004, hs * .9, k, v=5, rot=(0, sx * .3, 0))
    sp.e1 = "none" if sp.e1 in ("beak",) else sp.e1; sp.e2 = "none" if sp.e2 in ("beak",) else sp.e2
    extras(sp, hc, hs, zb, bw * 1.2, bw, bh, k, wing_y=.0)
    finish_pet(sp, 1.0)
def serpent(sp, n=8, amp=.18, th=.2, k=None, dragon=False):
    c, a, k = sp.c, sp.a, k or sp.tex; pts = []
    for i in range(n): t = i / (n - 1.0); pts.append(Vector((math.sin(t * 5.0) * amp, .8 - t * 1.6, th * .5 + .07 + (.0 if i else 0))))
    for i in range(n - 1): seg(pts[i], pts[i + 1], th * (1.15 - i * .11 + (.0)), th * (1.15 - (i + 1) * .11), c if i % 2 == 0 else darken(c, .8), k, "Seg%d" % (i + 1))
    hs = th * .85; hc = (pts[0].x, pts[0].y + hs * .9, th * .5 + hs * .9 + .12)
    seg(pts[0], Vector(hc), th * 1.15, hs * 1.4, c, k, "Cuello"); ell("Tete", c, k, hc, (hs, hs * 1.15, hs * .9)); ell("Mandibula", lighten(c, .4), k, (hc[0], hc[1] - hs * .5, hc[2] - hs * .55), (hs * .7, hs, hs * .25))
    eyes(hc, hs, hs * 1.15, hs * .9, "FFC020" if sp.glow else "1A1A1E", .22, spread=.55, up=.3, fwd=.72)
    for sx in (-1, 1): CN("Aleta", a, (sx * th * .5, pts[2].y, pts[2].z + th * .5), th * .4, .004, th * .8, None, v=5, rot=(0, sx * .5, 0))
    for e in (sp.e1, sp.e2):
        if e in ("wings", "wings2"): wings(c, a, k, th * .5, pts[1].y, pts[1].z + th * .5, .7, s=1)
        if e == "halo": torus("Aureole", "FFE680", (hc[0], hc[1], hc[2] + hs * 2), hs * 1.1, hs * .08)
        if e == "crystals":
            for i in range(4): CN("Cristaux", lighten(a, .2), (pts[i + 1].x, pts[i + 1].y, pts[i + 1].z + th * .8), th * .3, .004, th * .9, None, v=5)
    normalise(sp.H if hasattr(sp, "H") else .85); 
    finish(os.path.join(OUT, sp.file + "_v2.fbx"))
def squid(sp, k=None):
    c, a, k = sp.c, sp.a, k or sp.tex
    ell("Manteau", c, k, (0, .25, .7), (.28, .28, .5), rot=(.3, 0, 0)); ell("Tete", a if sp.glow else lighten(c, .15), k, (0, -.1, .55), (.3, .3, .26))
    for sx in (-1, 1): ell("Yeux", "FFD23F" if sp.glow else "1A1A1E", None, (sx * .16, -.32, .6), (.07, .05, .08)); ell("Nageoire", a, k, (sx * .3, .35, .95), (.16, .2, .04), rot=(0, 0, sx * .5))
    for i in range(8):
        t = i / 8.0 * 6.283; x, y = math.cos(t) * .2, -.05 + math.sin(t) * .2 * .8; ox, oy = math.cos(t) * .45, y + math.sin(t) * .35
        seg((x, y, .42), (ox, oy, .18), .12, .09, c, k, "Tentaculo"); seg((ox, oy, .18), (ox * 1.3, oy * 1.3 - .15, .04), .09, .05, a if i % 2 else c, k, "Tentaculo")
    finish_pet(sp, 1.0)
def bug(sp, shell=False, wings_=True, k=None):
    c, a, k = sp.c, sp.a, k or sp.tex
    ell("Abdomen", a if not shell else c, k, (0, .17, .3), (.2, .28, .18)); ell("Thorax", c, k, (0, -.1, .32), (.18, .16, .16)); ell("Tete", darken(c, .6) if shell else c, k, (0, -.3, .33), (.13, .12, .12))
    eyes((0, -.3, .33), .13, .12, .12, "1A1A1E", .3, spread=.6, up=.2, fwd=.75)
    if shell:
        ell("Elytre", c, k, (0, .1, .38), (.23, .32, .17))
        for i, (x, y) in enumerate([(-.1, .0), (.1, .05), (-.08, .2), (.09, .22)]): ell("Punto", "1E1E1E", None, (x, y, .5), (.04, .04, .02))
    else:
        for i in range(3): ell("Raya", "1E1E1E", None, (0, .0 + i * .13, .42), (.2, .03, .17))
        for sx in (-1, 1): ell("Ala", "DDEEFF", None, (sx * .2, .05, .52), (.18, .1, .015), rot=(0, 0, sx * -.4)); CN("Antena", "1E1E1E", (sx * .06, -.42, .47), .012, .008, .14, None, v=4, rot=(.4, 0, sx * .3))
    for sx in (-1, 1):
        for y in (-.14, .04, .2): seg((sx * .12, y, .3), (sx * .22, y, .03), .035, .025, "1E1E1E", None, "Pata")
    finish_pet(sp, .8)
def shell_(sp, kind, k=None):
    c, a, k = sp.c, sp.a, k or sp.tex
    if kind == "tortue":
        ell("Cuerpo", lighten(c, .3), k, (0, 0, .2), (.3, .42, .1)); ell("Caparazon", a, "coquille", (0, .02, .3), (.36, .5, .24), seg=20, rings=12)
        ell("Cabeza", c, k, (0, -.54, .34), (.11, .13, .1)); seg((0, -.36, .26), (0, -.5, .32), .16, .12, c, k, "Cuello"); eyes((0, -.54, .34), .11, .13, .1, "1A1A1E", .25, spread=.5, fwd=.75)
        for sx in (-1, 1):
            for y in (-.28, .3): ell("Pata", c, k, (sx * .28, y, .09), (.09, .12, .09))
        ell("Cola", c, k, (0, .55, .15), (.04, .08, .04))
    elif kind == "escargot":
        ell("Cuerpo", c, k, (0, -.1, .1), (.13, .5, .1)); seg((0, -.5, .1), (0, -.55, .4), .12, .1, c, k, "Cuello"); ell("Tete", c, k, (0, -.58, .44), (.1, .11, .1))
        eyes((0, -.58, .44), .1, .11, .1, "1A1A1E", .25, spread=.5, fwd=.75)
        for sx in (-1, 1): seg((sx * .05, -.56, .5), (sx * .09, -.6, .7), .02, .018, c, k, "Antena"); ell("Ojo", "1A1A1E", None, (sx * .09, -.6, .72), (.025, .025, .025))
        ell("Concha", a, "coquille", (0, .15, .4), (.18, .32, .3), seg=20, rings=14); torus("Espiral", darken(a, .6), (.19, .15, .4), .13, .02, rot=(0, math.pi / 2, 0))
    else:
        ell("Cuerpo", c, k, (0, -.1, .22), (.22, .34, .18)); ell("Cabeza", c, k, (0, -.4, .22), (.12, .14, .11)); ell("Hocico", lighten(c, .3), k, (0, -.52, .19), (.06, .09, .05)); ell("Nariz", "1A1A1E", None, (0, -.6, .2), (.03, .025, .025))
        eyes((0, -.4, .22), .12, .14, .11, "1A1A1E", .2, spread=.5, fwd=.75)
        for i, (x, y, z) in enumerate([(0, .0, .38), (-.14, .05, .34), (.14, .05, .34), (-.08, .22, .3), (.08, .22, .3), (0, .12, .42)]): CN("Pua", a, (x, y, z), .06, .004, .22, None, v=5, rot=(0 if i == 5 else .2, x * 3, 0))
        for sx in (-1, 1):
            for y in (-.28, .12): leg(sx * .16, y, (0, 0, .2), darken(c, .8), k, w=.07, foot="Pie", fh=darken(c, .6), foot_len=.05)
    extras(sp, (0, -.4, .3), .1, .2, .3, .2, .2, k) if sp.e1 in ("crystals",) else None
    finish_pet(sp, 1.0)
def swimmer(sp, kind, k=None):
    c, a, k = sp.c, sp.a, k or sp.tex; z = .45
    if kind == "requin":
        ell("Corps", c, k, (0, 0, z), (.26, .7, .24)); ell("Vientre", lighten(c, .6), k, (0, -.05, z - .1), (.2, .6, .14)); ell("Hocico", c, k, (0, -.72, z - .02), (.14, .2, .12), rot=(.1, 0, 0))
        CN("Aleta", c, (0, .0, z + .38), .12, .004, .34, None, v=4, rot=(-.4, 0, 0))
        for sx in (-1, 1): CN("Aleta", c, (sx * .3, -.2, z - .15), .08, .004, .35, None, v=4, rot=(.6, 0, sx * -1.2)); eyes((0, -.62, z + .06), .2, .15, .12, "1A1A1E", .25, spread=.85, fwd=.55)
        for i in range(2): seg((0, .55 + i * .22, z - i * .04), (0, .77 + i * .22, z + (.06 if i == 0 else .1)), .2 - i * .1, .1 - i * .06, c, k, "Cola")
        CN("Aleta", c, (0, 1.05, z + .18), .1, .004, .3, None, v=4, rot=(.3, 0, 0))
    elif kind == "baleine":
        ell("Corps", c, k, (0, 0, z + .1), (.38, .75, .34)); ell("Vientre", lighten(c, .55), k, (0, -.05, z - .05), (.3, .65, .22)); ell("Cabeza", c, k, (0, -.68, z + .1), (.3, .25, .28))
        for sx in (-1, 1): ell("Aleta", c, k, (sx * .4, -.2, z - .1), (.28, .1, .04), rot=(0, 0, sx * -.5)); eyes((0, -.78, z + .15), .3, .25, .28, "1A1A1E", .12, spread=.95, fwd=.4)
        for i in range(2): seg((0, .6 + i * .3, z + .1 + i * .1), (0, .9 + i * .3, z + .2 + i * .14), .3 - i * .16, .16 - i * .08, c, k, "Cola")
        for sx in (-1, 1): ell("Cola", c, k, (sx * .2, 1.3, z + .38), (.2, .08, .03), rot=(0, 0, sx * .3))
    elif kind == "morse":
        ell("Corps", c, k, (0, .05, .4), (.38, .6, .34)); ell("Cabeza", c, k, (0, -.55, .5), (.22, .24, .2)); ell("Hocico", lighten(c, .5), k, (0, -.72, .42), (.16, .1, .1)); ell("Nariz", "1A1A1E", None, (0, -.8, .46), (.04, .03, .03))
        eyes((0, -.55, .5), .22, .24, .2, "1A1A1E", .18, spread=.5, fwd=.75)
        for sx in (-1, 1): CN("Colmillo", "F5EBD7", (sx * .08, -.78, .3), .035, .008, .28, None, v=6); ell("Aleta", darken(c, .85), k, (sx * .36, -.25, .2), (.16, .1, .04), rot=(0, 0, sx * -.4)); ell("Aleta", darken(c, .85), k, (sx * .2, .6, .12), (.12, .2, .04))
    elif kind == "phoque":
        ell("Corps", c, k, (0, .05, .3), (.3, .5, .26)); ell("Cabeza", c, k, (0, -.5, .42), (.19, .2, .18)); ell("Hocico", lighten(c, .3), k, (0, -.65, .38), (.1, .08, .08)); ell("Nariz", "1A1A1E", None, (0, -.72, .41), (.035, .025, .025))
        eyes((0, -.5, .42), .19, .2, .18, "1A1A1E", .3, spread=.5, fwd=.75, up=.25)
        for sx in (-1, 1): ell("Aleta", darken(c, .9), k, (sx * .3, -.2, .15), (.14, .1, .04), rot=(0, 0, sx * -.4)); ell("Aleta", darken(c, .9), k, (sx * .1, .6, .1), (.1, .15, .035))
    elif kind == "anguille":
        serpent(sp); return
    finish_pet(sp, .8)
def frog(sp, kind, k=None):
    c, a, k = sp.c, sp.a, k or sp.tex
    if kind == "rana":
        ell("Corps", c, k, (0, 0, .3), (.28, .34, .26), rot=(-.2, 0, 0)); ell("Vientre", lighten(c, .55), k, (0, -.08, .22), (.2, .26, .16)); ell("Cabeza", c, k, (0, -.3, .42), (.26, .15, .14))
        for sx in (-1, 1):
            ell("Ojo", c, k, (sx * .14, -.32, .56), (.07, .07, .07)); ell("Yeux", "1A1A1E", None, (sx * .14, -.38, .58), (.04, .03, .04))
            ell("Muslo", darken(c, .85), k, (sx * .26, .15, .18), (.1, .22, .12)); ell("Pata", darken(c, .85), k, (sx * .3, -.05, .06), (.08, .2, .05)); ell("Brazo", darken(c, .85), k, (sx * .18, -.28, .1), (.05, .05, .1)); ell("Mano", darken(c, .85), k, (sx * .18, -.34, .03), (.07, .06, .025))
    else:
        quad(sp, legh=.2, bl=.45, bw=.2, bh=.18, hs=.14, snout=.1, tl="croc", rept=True); return
    finish_pet(sp, .7)
def arachn(sp, scorpion=False, k=None):
    c, a, k = sp.c, sp.a, k or sp.tex
    if scorpion:
        ell("Corps", c, k, (0, .0, .22), (.26, .3, .14)); ell("Tete", c, k, (0, -.3, .22), (.15, .12, .1)); eyes((0, -.3, .22), .15, .12, .1, "FFC020", .22, spread=.5, up=.4, fwd=.7)
        pts = [(0, .28, .2), (0, .5, .3), (0, .62, .5), (0, .55, .72), (0, .38, .8)]
        for i in range(4): seg(pts[i], pts[i + 1], .16 - i * .02, .14 - i * .02, c if i % 2 == 0 else darken(c, .8), k, "Cola")
        CN("Aguijon", a, (0, .3, .74), .05, .004, .18, None, v=5, rot=(2.0, 0, 0))
        for sx in (-1, 1):
            seg((sx * .15, -.3, .22), (sx * .3, -.55, .2), .09, .08, c, k, "Brazo"); ell("Pinza", a, k, (sx * .3, -.68, .2), (.1, .16, .06), rot=(0, 0, sx * .5))
            for y in (-.12, .0, .12): seg((sx * .2, y, .2), (sx * .42, y, .02), .06, .04, darken(c, .7), k, "Pata")
    else:
        ell("Abdomen", c, k, (0, .3, .4), (.3, .36, .26)); ell("Tete", a if a != c else darken(c, .8), k, (0, -.12, .36), (.18, .18, .14))
        for i, (x, z) in enumerate([(-.07, .08), (.07, .08), (-.11, .0), (.11, .0), (-.04, .14), (.04, .14)]): ell("Yeux", "FF3030" if sp.glow else "1A1A1E", None, (x, -.28, .38 + z), (.035, .02, .035))
        for sx in (-1, 1):
            CN("Colmillo", "F2E6C0", (sx * .06, -.28, .27), .03, .004, .1, None, v=5, rot=(.2, 0, 0))
            for i, y in enumerate((-.2, -.05, .1, .25)): seg((sx * .15, y, .36), (sx * .4, y - .05, .55 - i * .02), .06, .05, c, k, "Pata"); seg((sx * .4, y - .05, .55 - i * .02), (sx * .62, y - .1 + i * .04, .02), .05, .03, darken(c, .7), k, "Pata")
        if sp.e1 == "crystals":
            for i in range(3): CN("Cristaux", lighten(a, .2), (0, .2 + i * .15, .64 - i * .05), .05, .004, .16, None, v=5)
    finish_pet(sp, .8)
def raven(sp, bw=.17, bh=.15, hs=.1):
    """Corbeau : corps horizontal et mince, bec long et épais, ailes repliées longues, longue queue, couronne dorée."""
    c = "1C1E2A"; sh = "3A3F66"; k = sp.tex; legh = .2; zb = legh + bh
    sp.e1 = "" if sp.e1 in ("wings", "wings2") else sp.e1
    ell("Corps", c, k, (0, .02, zb), (bw, bw * 2.3, bh), rot=(.22, 0, 0)); ell("Pecho", sh, k, (0, -bw * 1.2, zb + .01), (bw * .85, bw * 1.1, bh * .9), rot=(.1, 0, 0))
    hc = (0, -bw * 2.35, zb + bh * 1.05); seg((0, -bw * 1.6, zb + bh * .2), (0, hc[1] + hs * .3, hc[2] - hs * .3), bw * 1.1, hs * 1.3, c, k, "Cuello")
    ell("Tete", c, k, hc, (hs, hs * 1.15, hs * .95))
    CN("Pico", "26262E", (0, hc[1] - hs * 1.45, hc[2] - hs * .15), hs * .55, hs * .07, hs * 2.7, None, v=7, rot=(math.pi / 2 + .12, 0, 0))
    eyes(hc, hs, hs * 1.15, hs * .95, "E8E8F0", .2, spread=.62, up=.3, fwd=.72)
    for i in range(5): CN("Corona", "FFD23F", (hc[0] + (i - 2) * hs * .3, hc[1] + hs * .1, hc[2] + hs * .95), hs * .13, .004, hs * (.55 + .25 * (i % 2 == 0)), None, v=5)
    torus("Corona", "FFD23F", (hc[0], hc[1] + hs * .1, hc[2] + hs * .85), hs * .62, hs * .08)
    for sx in (-1, 1):
        ell("Ala", sh, k, (sx * bw * .92, bw * .8, zb + bh * .1), (bw * .2, bw * 3.0, bh * .6), rot=(.1, 0, 0))
        ell("Ala", c, k, (sx * bw * .98, bw * 1.5, zb - bh * .05), (bw * .18, bw * 2.8, bh * .45), rot=(.2, 0, 0))
        seg((sx * bw * .45, 0, zb - bh * .5), (sx * bw * .45, -.02, .04), .035, .025, "2A2A30", None, "Pata"); ell("Pie", "2A2A30", None, (sx * bw * .45, -.06, .02), (.04, .09, .02))
    for i in range(5): ell("Cola", c if i % 2 == 0 else sh, k, ((i - 2) * .035, bw * 4.2, zb - bh * .5 - abs(i - 2) * .01), (.035, .3, .015), rot=(-.28, 0, (i - 2) * .1))
    finish_pet(sp, .9)
def phoenix(sp, bw=.2, bh=.2, hs=.11):
    """Phénix : cou long, crête de plumes, ailes déployées en éventail, longue queue de plumes et de flammes (Lueur)."""
    c, a, k = sp.c, sp.a, sp.tex; legh = .28; zb = legh + bh
    sp.e1 = "" if sp.e1 in ("wings", "wings2") else sp.e1; sp.e2 = "" if sp.e2 in ("beak",) else sp.e2
    ell("Corps", c, k, (0, .05, zb), (bw, bw * 1.5, bh), rot=(.35, 0, 0)); ell("Pecho", lighten(c, .45), k, (0, -bw * .7, zb + bh * .15), (bw * .8, bw * .85, bh * .95), rot=(.3, 0, 0))
    hc = (0, -bw * 1.35, zb + bh * 2.1); seg((0, -bw * .8, zb + bh * .3), (0, hc[1] + hs * .2, hc[2] - hs * .4), bw * .9, hs * 1.1, c, k, "Cuello")
    ell("Tete", c, k, hc, (hs, hs * 1.1, hs)); CN("Pico", "F0A030", (0, hc[1] - hs * 1.2, hc[2] - hs * .15), hs * .38, hs * .04, hs * 1.7, None, v=6, rot=(math.pi / 2, 0, 0))
    eyes(hc, hs, hs * 1.1, hs, "FFE680", .2, spread=.6, up=.3, fwd=.72)
    for i, (dx, ln, rz) in enumerate([(-.5, .9, -.35), (0, 1.3, 0), (.5, .9, .35)]): CN("Cresta", a if i != 1 else c, (hc[0] + dx * hs * .6, hc[1] + hs * .6, hc[2] + hs * (.9 + ln * .35)), hs * .25, .004, hs * ln * 1.3, None, v=5, rot=(.55, 0, rz))
    for sx in (-1, 1):
        for i, (phi, ln, wd) in enumerate([(12, .62, .07), (32, .68, .07), (52, .62, .065), (72, .5, .06)]):
            r = math.radians(phi); bx, bz = sx * bw * .75, zb + bh * .55
            ell("Aile", a if i % 2 == 0 else c, k, (bx + sx * math.cos(r) * ln * .5, .05 - i * .03, bz + math.sin(r) * ln * .5), (ln * .5, .012, wd), rot=(0, -sx * r, 0))
        seg((sx * bw * .45, 0.04, zb - bh * .5), (sx * bw * .45, .0, .04), .035, .025, "E8A030", None, "Pata"); ell("Pie", "E8A030", None, (sx * bw * .45, -.04, .02), (.045, .08, .02))
    for i in range(5):
        d = i - 2; col = c if i % 2 else a
        p0 = (d * .02, bw * 1.5, zb - bh * .2); pm = (d * .09, bw * 1.5 + .45, zb + .14 - abs(d) * .05); p1 = (d * .22, bw * 1.5 + .95, zb - .02 - abs(d) * .1)
        seg(p0, pm, .07, .09, col, k, "Cola"); seg(pm, p1, .09, .012, a if i % 2 else col, k, "Cola")
        if i % 2 == 0: ell("Lueur", a, None, p1, (.035, .06, .035))
    extras(sp, hc, hs, zb, bw * 1.2, bw, bh, k)
    finish_pet(sp, 1.0)
PLAN = {}
def P(plan, names, **kw):
    for n in names.split(","): PLAN[n.strip()] = (plan, kw)
P("bird", "Poussin", bw=.28, bh=.28, hs=.2, legh=.1, tl=False); P("bird", "Hibou", bw=.26, bh=.32, hs=.2, legh=.08, upright=.0); P("bird", "Manchot", bw=.26, bh=.4, hs=.16, legh=.08, upright=0, tl=False)
P("bird", "Canard", bw=.24, bh=.22, hs=.13, legh=.08, neck=.08); P("bird", "Perroquet", bw=.2, bh=.3, hs=.14, legh=.08, upright=.0); P("bird", "Flamant rose", bw=.2, bh=.2, hs=.1, legh=.5, neck=.35, beak="long")
P("bird", "Aigle", bw=.22, bh=.3, hs=.13, legh=.12, upright=.0); P("raven", "Corbeau couronné"); P("phoenix", "Phénix de feu"); P("phoenix", "Phénix solaire"); P("bird", "Oiseau-tonnerre", bw=.24, bh=.32, hs=.14, legh=.15)
P("serpent", "Wyrm astral,Serpent foudre,Léviathan,Dragon céleste,Anguille électrique", n=9)
P("squid", "Kraken,Calmar stellaire"); P("arachn", "Araignée géante"); P("arachn", "Scorpion des abysses", scorpion=True); P("bug", "Abeille"); P("bug", "Coccinelle", shell=True)
P("shell", "Tortue", kind="tortue"); P("shell", "Escargot", kind="escargot"); P("shell", "Hérisson", kind="herisson")
P("swim", "Requin (d'eau)", kind="requin"); P("swim", "Requin éclair", kind="requin"); P("swim", "Baleine des étoiles", kind="baleine"); P("swim", "Morse", kind="morse"); P("swim", "Bébé phoque", kind="phoque")
P("frog", "Grenouille", kind="rana"); P("frog", "Caméléon", kind="croc"); P("frog", "Salamandre", kind="croc"); P("frog", "Crocodile", kind="croc")
P("biped", "Alien", tw=.26, th=.4, hs=.22, tail_=False); P("biped", "T-Rex", tw=.3, th=.45, hs=.2, tail_=True); P("biped", "Golem de pierre", tw=.38, th=.5, hs=.2); P("biped", "Titan de l'orage", tw=.4, th=.55, hs=.2); P("biped", "Démon enchaîné", tw=.3, th=.45, hs=.2); P("biped", "Loup-garou citrouille", tw=.3, th=.45, hs=.2, tail_=False)
P("quad", "Cerbère", legh=.34, bl=.5, bw=.28, bh=.3, hs=.17, snout=.12, tl="thin"); P("quad", "Manticore", legh=.34, bl=.52, bw=.3, bh=.3, hs=.2, snout=.08, tl="croc"); P("quad", "Sphinx", legh=.3, bl=.55, bw=.28, bh=.28, hs=.19, snout=.06, tl="thin"); P("quad", "Dragon squelette", legh=.32, bl=.52, bw=.26, bh=.24, hs=.18, snout=.2, tl="croc", rept=True); P("quad", "Fenrir", legh=.38, bl=.55, bw=.3, bh=.3, hs=.2, snout=.18, tl="bush"); P("quad", "Kelpie", legh=.4, bl=.5, bw=.24, bh=.26, hs=.16, snout=.16, tl="thin"); P("serpent", "Basilic", n=8); P("biped", "Yéti", tw=.4, th=.5, hs=.22); P("biped", "Minotaure", tw=.36, th=.5, hs=.2); P("biped", "Wendigo", tw=.26, th=.6, hs=.18); P("biped", "Faucheur", tw=.28, th=.55, hs=.19)
P("quad", "Hamster", legh=.08, bl=.3, bw=.26, bh=.24, hs=.2, snout=.05, tl="short"); P("quad", "Souris", legh=.08, bl=.28, bw=.18, bh=.17, hs=.14, snout=.1, tl="thin"); P("quad", "Chauve-souris", legh=.12, bl=.25, bw=.2, bh=.2, hs=.15, snout=.05, tl="none")
P("quad", "Panda", legh=.3, bl=.42, bw=.36, bh=.34, hs=.22, snout=.07, tl="short"); P("quad", "Koala", legh=.25, bl=.35, bw=.3, bh=.32, hs=.22, snout=.06, tl="none"); P("quad", "Lapin", legh=.18, bl=.3, bw=.2, bh=.24, hs=.16, snout=.05, tl="short"); P("quad", "Lièvre arctique", legh=.22, bl=.32, bw=.2, bh=.24, hs=.15, snout=.06, tl="short")
P("quad", "Cochon", legh=.2, bl=.42, bw=.3, bh=.3, hs=.2, snout=.08, tl="short"); P("quad", "Chat", legh=.28, bl=.38, bw=.2, bh=.2, hs=.16, snout=.05, tl="thin"); P("quad", "Chien", legh=.3, bl=.42, bw=.2, bh=.22, hs=.16, snout=.12, tl="thin")
P("quad", "Castor", legh=.15, bl=.36, bw=.26, bh=.24, hs=.18, snout=.06, tl="croc"); P("quad", "Écureuil-étincelle", legh=.2, bl=.3, bw=.17, bh=.18, hs=.14, snout=.06, tl="bush"); P("quad", "Renard", legh=.3, bl=.4, bw=.2, bh=.2, hs=.15, snout=.14)
P("quad", "Mammouth", legh=.4, bl=.6, bw=.42, bh=.42, hs=.28, snout=.3, tl="thin"); P("quad", "Ours brun", legh=.3, bl=.5, bw=.38, bh=.36, hs=.22, snout=.14, tl="short")
P("quad", "Dragon", legh=.3, bl=.5, bw=.28, bh=.26, hs=.18, snout=.18, tl="croc", rept=True); P("quad", "Dragon de lave", legh=.3, bl=.5, bw=.28, bh=.26, hs=.18, snout=.18, tl="croc", rept=True); P("quad", "Dragon de cristal", legh=.3, bl=.5, bw=.28, bh=.26, hs=.18, snout=.18, tl="croc", rept=True); P("quad", "Hydre des marais", legh=.25, bl=.55, bw=.32, bh=.28, hs=.17, snout=.14, tl="croc", rept=True)
for line in SPEC + (open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bestiary_spec_mythique.txt")).read().strip().splitlines() if not ONLY or True else []):
    f = line.split("|"); sp = Sp(); sp.file, sp.name, sp.c, sp.a, sp.ears, sp.e1, sp.e2, sp.scale, g = f[:9]; sp.scale = float(sp.scale); sp.glow = g == "G"
    sp.a = sp.a or sp.c; sp.e1 = sp.e1 if sp.e1 != "none" else ""; sp.e2 = sp.e2 or ""
    if ONLY and sp.file not in ONLY: continue
    if not ONLY and sp.name in ('Mouton', 'Loup gris', 'Dragon'): continue
    if sp.name in ('Yéti',): sp.tex = 'fourrure'
    new(); plan, kw = PLAN.get(sp.name, ("quad", {})); kw = dict(kw)
    sp.plan = plan; sp.tex = "ecailles" if plan in ("serpent", "frog", "bug", "swim", "arachn") or kw.get("rept") or sp.name in ("Dragon", "Dragon de lave", "Dragon de cristal", "Kraken", "Calmar stellaire", "Wyrm astral", "T-Rex", "Alien", "Tortue") else ("rocher" if sp.name in ("Golem de pierre", "Titan de l'orage") else ("laine" if sp.name == "Mouton" else "fourrure"))
    if sp.name == "Tortue": sp.tex = "ecailles"
    try:
        if plan == "quad": quad(sp, **kw)
        elif plan == "bird": bird(sp, **kw)
        elif plan == "raven": raven(sp)
        elif plan == "phoenix": phoenix(sp)
        elif plan == "serpent": serpent(sp, **kw)
        elif plan == "squid": squid(sp)
        elif plan == "arachn": arachn(sp, **kw)
        elif plan == "bug": bug(sp, **kw)
        elif plan == "shell": shell_(sp, **kw)
        elif plan == "swim": swimmer(sp, **kw)
        elif plan == "frog": frog(sp, **kw)
        elif plan == "biped": biped(sp, **kw)
    except Exception as e:
        print("ERREUR", sp.file, repr(e))
