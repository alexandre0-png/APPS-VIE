# Rodeo V7 (« ameliore le DETAIL des animaux », test v114) : briques communes aux lots v7 (animaux de base, felins, autres).
# Reprend la boite a outils v5/v6 (v5_kit_animaux_base : loft, limb, hoof_leg, shell, join...) et ajoute des details LISIBLES
# A DISTANCE de course (150-250 studs, animal ~12 % de l'ecran) sans depasser 80 pieces / 3 500 triangles :
#   - yeux en trois pieces FUSIONNEES gauche+droite (Oeil = liseré clair, Pupille, Reflet) : -1 a -3 pieces par animal ;
#   - naseaux fusionnes (« Narine »), trait de bouche (« Levre_Trait ») ;
#   - sabots fendus (deux onglons dans une piece), touffes etagees (meches en goutte orientees vers l'arriere/le bas),
#     oreilles creuses (coque + interieur), marques collees a la surface (shell).
# Les pieces decoratives immobiles d'une meme couleur sont fusionnees (join) ; les noms suivent les mots-cles d'AnimGroups
# (tete : oeil, pupille, reflet, narine, levre, corne, joue... ; corps : tache, rayure, pli, ventre, dos ; jambe : sabot...).
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import v5_kit_animaux_base as KB
from v5_kit_animaux_base import *  # noqa: F401,F403
from v5_kit_animaux_base import _cr, _new_obj  # noqa: F401
import bmesh  # noqa: E402
from mathutils import Vector, Matrix, Euler  # noqa: E402

PUPIL = "1B1712"


def basis(look):
    """Repere (x cote, y haut, z = look) : matrice et euler XYZ pour orienter un ellipsoide face a `look`."""
    z = Vector(look).normalized()
    up = Vector((0, 0, 1)) if abs(z.z) < 0.95 else Vector((0, 1, 0))
    x = up.cross(z).normalized()
    y = z.cross(x).normalized()
    m = Matrix((x, y, z)).transposed()
    return m, m.to_euler("XYZ")


def eyes7(cx, cy, cz, dx, r, look=(0.7, -0.7, 0.0), rim=None, rim_k=1.32, flat=0.6, pupil=PUPIL, seg=(7, 4), hl=0.36,
          origin=None, white=None, surf=None, sink=0.3):
    """Paire d'yeux lisibles de loin : liseré clair (rim, optionnel) + pupille noire bombee + reflet blanc, chaque couche
    FUSIONNEE gauche+droite (3 pieces au lieu de 4 a 6). look = direction du regard pour l'oeil gauche (+X) ; miroir a droite.
    white : blanc de l'oeil visible autour de la pupille (oiseaux, primates) : remplace le liseré.
    surf : piece(s) de tete sur laquelle POSER l'oeil (lancer de rayon le long de -look ; sink = enfoncement en rayons)."""
    rims, pups, refs = [], [], []
    o = origin or (cx, cy, cz)
    for k in (1, -1):
        lk = Vector((look[0] * k, look[1], look[2])).normalized()
        m, eu = basis(lk)
        base = Vector((cx + k * dx, cy, cz))
        if surf:
            h = hit(surf, base + lk * 3.0, -lk)
            if h is not None:
                base = h - lk * r * sink
        rc = white or rim
        if rc:
            rk = 1.22 if white else rim_k
            rims.append(ell("o", rc, tuple(base - lk * r * 0.12), (r * rk, r * rk * 1.05, r * 0.55), seg=seg[0], rings=seg[1], rot=tuple(eu)))
        pups.append(ell("p", pupil, tuple(base + lk * r * (0.2 if rc else 0.0)), (r, r * 1.1, r * flat), seg=seg[0], rings=seg[1], rot=tuple(eu)))
        side = m.col[0]; upv = m.col[1]
        # reflet : en haut, vers l'avant de l'animal (meme cote pour les deux yeux : lumiere commune)
        fwd = Vector((0, -1, 0))
        hp = base + lk * (r * (flat + (0.2 if rc else 0.0)) * 0.95) + upv * r * 0.42 + (fwd - lk * fwd.dot(lk)).normalized() * r * 0.28 \
            if abs(lk.y) < 0.98 else base + lk * r * flat + upv * r * 0.42 + side * r * 0.25
        refs.append(ell("r", "FFFFFF", tuple(hp), (r * hl, r * hl, r * hl * 0.6), seg=6, rings=4, rot=tuple(eu)))
    if rims:
        join("Oeil", white or rim, rims, origin=o)
    join("Pupille", pupil, pups, origin=o)
    join("Reflet", "FFFFFF", refs, origin=o)


def hit(objs, origin, direction):
    """Premier impact d'un rayon (monde) sur une ou plusieurs pieces ; None si rien."""
    import bpy
    bpy.context.view_layer.update()
    objs = objs if isinstance(objs, (list, tuple)) else [objs]
    best = None
    for o in objs:
        mi = o.matrix_world.inverted()
        ok, loc, nrm, idx = o.ray_cast(mi @ Vector(origin), (mi.to_3x3() @ Vector(direction)).normalized())
        if ok:
            w = o.matrix_world @ loc
            d = (w - Vector(origin)).length
            if best is None or d < best[0]:
                best = (d, w)
    return best[1] if best else None


def nostrils7(hexc, x, y, z, r=0.04, gap=0.08, look=(0, -1, 0.3), name="Narine"):
    """Deux naseaux en une piece (fentes ovales sombres)."""
    lk = Vector(look).normalized()
    parts = []
    for k in (1, -1):
        m, eu = basis(Vector((lk.x + k * 0.25, lk.y, lk.z)))
        parts.append(ell("n", hexc, (x + k * gap, y, z), (r * 0.8, r * 1.15, r * 0.45), seg=6, rings=4, rot=tuple(eu)))
    return join(name, hexc, parts, origin=(x, y, z))


def mouth_line(hexc, pts, r=0.018, name="Levre_Trait", verts=5):
    """Trait de bouche : petit tube sombre le long de la commissure (piece de tete)."""
    return sweep(name, hexc, spline(pts, 2) if len(pts) > 2 else pts, (r, r * 0.8), verts=verts)


def cloven(name, hexc, foot, r, h, gap=0.18, verts=6):
    """Sabot FENDU : deux onglons (demi-cones evases, fente au milieu) dans une seule piece ; origine en haut du sabot."""
    parts = []
    for k in (1, -1):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r * 0.62, radius2=r * 0.5, depth=h)
        for v in bm.verts:
            v.co.y *= 1.35
            v.co.z += h / 2
            # pointe vers l'avant (-Y), talon arrondi
            if v.co.y < 0:
                v.co.x *= 0.8
        o = _new_obj("c", hexc, bm, Vector((foot[0] + k * r * (0.44 + gap * 0.5), foot[1] - r * 0.05, foot[2])))
        parts.append(o)
    return join(name, hexc, parts, origin=(foot[0], foot[1], foot[2] + h))


def hoof_leg7(av, k, hexc, hoofc, top, knee, fetl, foot, r_top, r_knee, r_low, hoof_h=0.12, hoof_r=None, muscle=None,
              verts=8, flare=1.15, split=True, extra=()):
    """Patte d'ongule v6 (hoof_leg) avec sabot fendu (deux onglons) ; extra = volumes fusionnes (muscles)."""
    ex = list(extra)
    if muscle:
        ex.append(ell("m", hexc, muscle[0], muscle[1], seg=7, rings=5))
    pts = [top, knee, fetl, (foot[0], foot[1], foot[2] + hoof_h * 0.9)]
    o = limb("Patte_" + av + G(k), hexc, pts, [r_top, r_knee, r_low, r_low * 0.95], verts=verts, squash=0.92, extra=ex)
    if hoofc:
        hr = hoof_r or r_low * flare
        if split:
            cloven("Sabot_" + av + G(k), hoofc, foot, hr, hoof_h)
        else:
            KB._hoof("Sabot_" + av + G(k), hoofc, foot, hr, hoof_h, verts)
    return o


def drop(hexc, p, d, size, seg=6, rings=4, w=0.55):
    """Meche en goutte : ellipsoide allonge de `size` dans la direction d, pose a partir de p."""
    d = Vector(d).normalized()
    _, eu = basis(d)
    return ell("t", hexc, tuple(Vector(p) + d * size * 0.5), (size * w * 0.5, size * w * 0.42, size * 0.5), seg=seg, rings=rings, rot=tuple(eu))


def lock(hexc, p, d, length, r0, curl=0.0, verts=5, bend=(0, 0, -1)):
    """Meche effilee courbee (cone lisse) : racine p, direction d, se courbe vers `bend` (gravite)."""
    d = Vector(d).normalized(); b = Vector(bend).normalized()
    pts = [Vector(p), Vector(p) + d * length * 0.5 + b * length * curl * 0.3, Vector(p) + d * length * 0.9 + b * length * curl]
    return sweep("l", hexc, [tuple(q) for q in pts], [r0, r0 * 0.7, r0 * 0.12], verts=verts)


def ring_band(src, hexc, p, axis, half, d=0.012):
    """Anneau colle a une piece (src) entre deux plans perpendiculaires a axis autour de p."""
    a = Vector(axis).normalized(); p = Vector(p)
    return shell(src, "b", hexc, [(tuple(p - a * half), tuple(-a)), (tuple(p + a * half), tuple(a))], d=d)


def toes(name, hexc, x, y, r, n=3, spread=None, z=None, origin=None, rz=None, seg=6):
    """Ongles / doigts poses a l'avant d'un pied (une piece)."""
    sp = spread or r * 0.9
    zz = z if z is not None else r * 0.9
    parts = [ell("o", hexc, (x + (i - (n - 1) / 2) * sp, y, zz), (r * 0.55, r * 0.6, rz or r * 0.7), seg=seg, rings=4) for i in range(n)]
    return join(name, hexc, parts, origin=origin or (x, y, zz))


def ear_disc(name, hexc, center, u, v, outline, thick=0.04, cup=0.06, origin=None, inner=0.6, rim_up=0.0):
    """Oreille plate a CONTOUR LISSE (polygone de N points : pas de facettes visibles sur la silhouette), legerement
    creusee (cup) vers l'avant (n = u x v) : coque d'une piece. outline = [(a, b)] dans le repere (u, v) autour de center."""
    C = Vector(center); U = Vector(u).normalized(); Vv = Vector(v).normalized(); N = U.cross(Vv).normalized()
    org = Vector(origin) if origin else C
    bm = bmesh.new()
    P = [C + U * a + Vv * b for a, b in outline]
    cen = sum(P, Vector()) / len(P)
    fr = [bm.verts.new(p + N * thick * 0.5 - org) for p in P]
    bk = [bm.verts.new(p - N * thick * 0.5 - org) for p in P]
    fi = [bm.verts.new(cen.lerp(p, inner) + N * (thick * 0.5 - cup) - org) for p in P]
    bi = [bm.verts.new(cen.lerp(p, inner) - N * (thick * 0.5 + cup * 0.6) - org) for p in P]
    fc = bm.verts.new(cen + N * (thick * 0.5 - cup * 1.2) - org)
    bc = bm.verts.new(cen - N * (thick * 0.5 + cup * 0.9) - org)
    n = len(P)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((fr[i], fr[j], fi[j], fi[i]))
        bm.faces.new((fi[i], fi[j], fc))
        bm.faces.new((bk[j], bk[i], bi[i], bi[j]))
        bm.faces.new((bi[j], bi[i], bc))
        bm.faces.new((fr[j], fr[i], bk[i], bk[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _new_obj(name, hexc, bm, org)


def smooth_outline(pts, per=3):
    """Contour ferme lisse (Catmull-Rom periodique) a partir de points de controle 2D."""
    n = len(pts); out = []
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        for s in range(per):
            t = s / per; t2 = t * t; t3 = t2 * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                    + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(2)))
    return out


def ear_leaf(name, hexc, base, tip_dir, length, width, thick, inner=None, face=(0, -1, 0), curl=0.0, verts=6, origin=None,
             inner_name=None):
    """Oreille en feuille CREUSE : coque (loft aplati base -> pointe) + interieur clair pose sur la face avant (piece
    separee « <name>_Dedans », meme groupe d'oreille). face = direction vers laquelle s'ouvre le creux."""
    b = Vector(base); d = Vector(tip_dir).normalized(); f = Vector(face).normalized()
    f = (f - d * f.dot(d)).normalized()
    fr = [(0.0, 0.42, 1.0), (0.3, 0.5, 0.95), (0.7, 0.34, 0.75), (1.0, 0.06, 0.4)]
    st = []
    for t, w, th in fr:
        p = b + d * length * t + f * curl * length * t * t
        st.append((p.x, p.y, p.z, width * w, thick * th, thick * th))
    o = loft(name, hexc, st, verts=verts, n=2.0, per=2, dome=(0.2, 0.3), origin=origin or tuple(b))
    if inner:
        ist = []
        for t, w, th in fr[:-1] + [(0.92, 0.1, 0.4)]:
            p = b + d * length * (0.06 + t * 0.9) + f * (thick * th * 0.55 + curl * length * t * t)
            ist.append((p.x, p.y, p.z, width * w * 0.62, thick * th * 0.4, thick * th * 0.4))
        loft(inner_name or (name.replace("Oreille", "Oreille_Dedans")), inner, ist, verts=verts, n=2.0, per=1, dome=(0.2, 0.3),
             origin=origin or tuple(b))
    return o


def cat_body(c, y0, y1, z, w, h, chest=1.18, waist=0.86, verts=12):
    """Corps de felin v6 (feline_body) avec un nombre de cotes reglable (budget de triangles)."""
    L = y1 - y0
    return loft("Corps", c, [(0, y0 - 0.12, z + 0.16, w * 0.5, h * 0.55, h * 0.6), (0, y0, z + 0.03, w * 0.78, h * 0.85, h * 0.9),
                             (0, y0 + L * 0.2, z, w * chest, h * 1.0, h * 1.1), (0, y0 + L * 0.55, z + 0.02, w * waist, h * 0.86, h * 0.76),
                             (0, y0 + L * 0.85, z + 0.02, w, h * 0.92, h * 0.86), (0, y1, z, w * 0.72, h * 0.7, h * 0.7)],
                verts=verts, n=2.2, dome=(0.3, 0.7))


def cat_legs(c, pawc, x, yf, yb, ztop, rf=0.15, rb=0.16, toes_col=None, verts=7, out=None, ztop_b=None):
    """Pattes de felin ARTICULEES (plus raides) : avant epaule -> coude (en arriere) -> poignet (en avant) -> pied ;
    arriere hanche -> genou (en avant) -> jarret (nettement en arriere) -> metatarse incline -> pied. Cuisse et epaule
    musclees fusionnees ; pied ovale a trois doigts (une piece « Pied »)."""
    out = out if out is not None else {}
    zb = ztop_b or ztop
    for k in (1, -1):
        xx = k * x
        # avant
        fp = [(xx, yf, ztop), (xx, yf + 0.07, ztop * 0.58), (xx * 0.98, yf - 0.02, ztop * 0.2), (xx * 0.98, yf - 0.05, rf * 0.62)]
        ex = [ell("m", c, (xx * 0.95, yf + 0.03, ztop * 0.8), (rf * 0.9, rf * 1.3, ztop * 0.28), seg=7, rings=5)]
        out["Av" + G(k)] = limb("Patte_Av" + G(k), c, fp, [rf, rf * 0.72, rf * 0.55, rf * 0.58], verts=verts, squash=0.9, extra=ex)
        _paw("Pied_Av" + G(k), pawc, (xx * 0.98, yf - 0.05), rf * 0.95)
        # arriere : jarret marque
        bp = [(xx, yb, zb), (xx, yb - 0.1, zb * 0.6), (xx * 0.98, yb + 0.14, zb * 0.3), (xx * 0.98, yb + 0.06, rb * 0.6)]
        ex = [ell("m", c, (xx * 0.96, yb - 0.02, zb * 0.78), (rb * 0.95, rb * 1.75, zb * 0.3), seg=7, rings=5)]
        out["Ar" + G(k)] = limb("Patte_Ar" + G(k), c, bp, [rb, rb * 0.75, rb * 0.5, rb * 0.55], verts=verts, squash=0.9, extra=ex)
        _paw("Pied_Ar" + G(k), pawc, (xx * 0.98, yb + 0.02), rb * 0.92)
    return out


def _paw(name, hexc, xy, r):
    """Pied de felin : coussinet ovale + trois doigts ronds a l'avant (une piece, origine a la cheville)."""
    x, y = xy
    parts = [ell("p", hexc, (x, y - r * 0.2, r * 0.55), (r * 0.95, r * 1.15, r * 0.55), seg=7, rings=4)]
    for i in (-1, 0, 1):
        parts.append(ell("d", hexc, (x + i * r * 0.5, y - r * 1.05, r * 0.42), (r * 0.36, r * 0.38, r * 0.4), seg=5, rings=3))
    return join(name, hexc, parts, origin=(x, y, r * 1.1))


def ribbon_bm(bm, pts, widths, thick, waxis, verts=6, org=None, n=2.0):
    """Ruban epais (plume, meche plate) dans un bmesh : sections superellipses (largeur le long de waxis projete, epaisseur
    perpendiculaire) le long de pts ; bouts pointus."""
    P = [Vector(p) for p in pts]; m = len(P); org = Vector(org) if org else Vector()
    W = Vector(waxis)
    rings = []
    for i in range(m):
        t = (P[min(i + 1, m - 1)] - P[max(i - 1, 0)]).normalized()
        w = (W - t * W.dot(t)).normalized()
        th = t.cross(w).normalized()
        r = []
        for j in range(verts):
            a = 2 * math.pi * j / verts
            ca, sa = math.cos(a), math.sin(a)
            ex = math.copysign(abs(ca) ** (2.0 / n), ca); ez = math.copysign(abs(sa) ** (2.0 / n), sa)
            r.append(bm.verts.new(P[i] + w * ex * widths[i] + th * ez * thick * (widths[i] / max(widths)) - org))
        rings.append(r)
    for i in range(m - 1):
        for j in range(verts):
            a, b = rings[i][j], rings[i][(j + 1) % verts]
            c, d = rings[i + 1][(j + 1) % verts], rings[i + 1][j]
            bm.faces.new((a, b, c, d))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def plumes(name, hexc, specs, origin, verts=6):
    """Bouquet de plumes (une piece) : specs = [(racine, direction, longueur, largeur, epaisseur, retombee, axe_largeur)]."""
    bm = bmesh.new()
    for (p0, d, ln, w, th, droop, wax) in specs:
        p0 = Vector(p0); d = Vector(d).normalized()
        pts = [p0 + d * ln * t + Vector((0, 0, -droop * ln * t * t)) for t in (0.0, 0.3, 0.62, 0.88, 1.0)]
        ribbon_bm(bm, pts, [w * 0.35, w * 0.85, w, w * 0.6, w * 0.12], th, wax, verts=verts, org=origin)
    o = _new_obj(name, hexc, bm, Vector(origin))
    return o
