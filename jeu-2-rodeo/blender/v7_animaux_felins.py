# Rodeo V7 (test v114 « Ameliore le DETAIL des animaux ») : lot « animaux felins » (Leopard, Hyene, Guepard), passe de
# detail sur les modeles v6 (blender/v5_animaux_felins.py) : pattes ARTICULEES (coude en arriere, poignet, jarret marque :
# fini les pattes droites a 12 % d'ecran), cou fondu dans le poitrail (plus de marche a la collerette), rosettes du leopard
# en anneaux ouverts a centre fauve, yeux a liseré + reflet FUSIONNES gauche/droite, trait de bouche, doigts, dos plus fonce
# (2-3 tons : dos / flancs / ventre). Memes noms de pieces pour le rig, origines aux articulations, budget <= pieces v6 + 10 %.
# Usage : /tmp/bpyenv/bin/python blender/v7_animaux_felins.py art/out/animaux_felins --preview <dossier> [animal_xxx ...]
import os, sys, math, random
import bpy, bmesh
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import v5_kit_autres as K
from v5_kit_autres import *  # noqa: F401,F403

# briques v6 (felins + autres) importees SANS reconstruire leurs animaux (ONLY neutralise le temps de l'import)
_ONLY = list(K.ONLY)
K.ONLY[:] = ["__aucun__"]
from v5_animaux_felins import palettes, marks, scatter, measure_back, SIDES, _hit  # noqa: E402
from v5_animaux_autres import body, head, snout, tail, nose, neck  # noqa: E402
K.ONLY[:] = _ONLY


def merge(names, newname, hexc, pivot):
    """Fusionne des pieces deja creees (memes couleur et groupe : yeux G+D, reflets G+D) en une seule piece."""
    bpy.context.view_layer.update()
    objs = [o for o in K.REG if o.name.split("__")[0] in names]
    if not objs:
        return None

    def build(bm):
        for o in objs:
            tmp = bmesh.new(); tmp.from_mesh(o.data)
            bmesh.ops.transform(tmp, matrix=o.matrix_world, verts=tmp.verts)
            K._merge(bm, tmp)
    o = make(newname, hexc, build, pivot=pivot)
    for x in objs:
        K.REG.remove(x); me = x.data; bpy.data.objects.remove(x); bpy.data.meshes.remove(me)
    return o


def eyes_merged(rim=None):
    """Remplace Oeil_G/D + OeilReflet_G/D par « Pupille » + « Reflet » (et un liseré « Oeil » si rim) : -1 a -2 pieces."""
    bpy.context.view_layer.update()
    pup = [o for o in K.REG if o.name.split("__")[0] in ("Oeil_G", "Oeil_D")]
    if rim:
        def build(bm):
            for o in pup:
                bb = [o.matrix_world @ V(c) for c in o.bound_box]
                c = sum(bb, V()) / 8
                r = max((bb[6] - bb[0]).x, (bb[6] - bb[0]).z) * 0.5
                ell_bm(bm, c + V((0, 0.006, 0)), (r * 1.3, r * 0.8, r * 1.3), seg=7, rings=4)
        make("Oeil", rim, build, pivot=(0, 0, 0))
    hx = pup[0].name.split("__")[1]
    merge(("Oeil_G", "Oeil_D"), "Pupille", hx, (0, 0, 0))
    merge(("OeilReflet_G", "OeilReflet_D"), "Reflet", "FFFFFF", (0, 0, 0))


def cat_legs7(C, Pw, yf, yb, xs, z, rt, rk, ra, zb=None, paw_len=None, toecol=None, xsb=None):
    """Pattes de felin ARTICULEES (kit autres) : avant epaule -> coude recule -> poignet avance -> pied ; arriere hanche ->
    genou avance -> jarret nettement recule -> metatarse incline -> pied. Pied a trois doigts (piece « _Pied »)."""
    zb = zb or z
    pl = paw_len or ra * 1.9
    for k in (1, -1):
        x = k * xs
        f = [(V((x, yf, z + 0.12)), rt * 0.8, rt * 0.9), (V((x, yf + 0.01, z - 0.03)), rt * 1.05, rt * 1.3),
             (V((x, yf + 0.05, z * 0.62)), rt * 0.85, rt), (V((x, yf + 0.06, z * 0.45)), rk, rk * 1.1),
             (V((x, yf - 0.02, z * 0.16)), ra * 0.9, ra), (V((x, yf - 0.03, 0.0)), ra * 1.05, ra)]
        loft("Patte_Av" + G(k), C, f, pivot=(x, yf, z), n=8, p=2.2, dome=0.3)
        _paw("Patte_Av" + G(k) + "_Pied", Pw, x, yf - 0.03, ra, pl)
        xb = k * (xsb or xs)
        b = [(V((xb, yb, zb + 0.12)), rt * 0.85, rt * 0.95), (V((xb, yb - 0.02, zb - 0.03)), rt * 1.12, rt * 1.5),
             (V((xb, yb - 0.07, zb * 0.62)), rt * 0.95, rt * 1.1), (V((xb, yb - 0.04, zb * 0.48)), rk, rk * 1.1),
             (V((xb, yb + 0.13, zb * 0.28)), ra * 0.95, ra * 1.05), (V((xb, yb + 0.04, 0.0)), ra * 1.05, ra)]
        loft("Patte_Ar" + G(k), C, b, pivot=(xb, yb, zb), n=8, p=2.2, dome=0.3)
        _paw("Patte_Ar" + G(k) + "_Pied", Pw, xb, yb + 0.03, ra, pl)


def _paw(name, col, x, y, ra, pl):
    r = ra * 1.25

    def build(bm):
        ell_bm(bm, (x, y - pl * 0.25, r * 0.55), (r * 1.05, pl * 0.62, r * 0.58), seg=8, rings=4)
        for i in (-1, 0, 1):
            ell_bm(bm, (x + i * r * 0.55, y - pl * 0.72, r * 0.42), (r * 0.36, r * 0.4, r * 0.42), seg=5, rings=3)
    make(name, col, build, pivot=(x, y, r * 1.2))


def rosettes(name, col, center_col, targets, size, seed=1, surfaces=("Corps",)):
    """Rosettes : anneau OUVERT (arc en C) sombre + centre fauve, poses par lancer de rayons sur le corps."""
    objs = [o for o in K.REG if o.name.split("__")[0] in surfaces]
    rnd = random.Random(seed)
    placed = []
    for (y, th, sc) in targets:
        bb = [o.matrix_world @ V(c) for o in objs for c in o.bound_box]
        zc = (min(p.z for p in bb) + max(p.z for p in bb)) / 2
        d = V((math.cos(th), 0, math.sin(th)))
        h = _hit(objs, V((0, y, zc)) + d * 3.0, -d)
        if h:
            placed.append((h[1], h[2], sc * rnd.uniform(0.85, 1.15), rnd.uniform(0, 6.28)))

    def ring(bm):
        for c, n, sc, ph in placed:
            u = n.cross(V((0, 0, 1)) if abs(n.z) < 0.9 else V((0, 1, 0))).normalized(); w = n.cross(u).normalized()
            r = size * sc
            pts = [c + n * 0.004 + (u * math.cos(ph + a) + w * math.sin(ph + a)) * r for a in (0.0, 0.95, 1.9, 2.85, 3.8, 4.75)]
            loft_bm(bm, [(p, r * 0.24, r * 0.12) for p in pts], n=3, p=2.0, dome=0.5, upref=tuple(n))

    def fill(bm):
        for c, n, sc, ph in placed:
            r = size * sc * 0.72
            ell_bm(bm, c - n * r * 0.1, (r, r * 0.85, r * 0.22), seg=6, rings=2, rot=n.to_track_quat("Z", "Y").to_euler())
    if placed:
        make(name + "Centre", center_col, fill, pivot=(0, 0, placed[0][0].z))
        make(name, col, ring, pivot=(0, 0, placed[0][0].z))


def mouth(col, pts, r=0.012, name="Levre_Trait"):
    loft(name, col, curve([V(p) for p in pts], [r] * len(pts)), n=5, dome=0.5)


def cat_head7(C, Cr, hc, hw, hh, hl, eyecol="2A2016", earsz=1.0, earcol=None, earin=None, nosecol="C86A6A", snout_w=0.11,
              tears=None, rim=None, ear_spread=0.68, ear_dir=(0.4, 0.1, 1.0), earback=None):
    """Tete de felin v6 (cat_head) + bouche, yeux fusionnes a liseré, dos d'oreille sombre (leopard/guepard)."""
    from v5_animaux_felins import cat_head
    d, tip = cat_head(C, Cr, hc, hw, hh, hl, eyecol=eyecol, earsz=earsz, earcol=earback or earcol, earin=earin, nosecol=nosecol,
                      snout_w=snout_w, tears=tears, ear_spread=ear_spread, ear_dir=ear_dir)
    hc = V(hc)
    zj = hc.z - hh * 0.32
    mouth(K_DARK[0], [(-snout_w * 0.75, hc.y - hl * 0.92, zj - snout_w * 0.42), (0, hc.y - hl * 1.04, zj - snout_w * 0.3),
                      (snout_w * 0.75, hc.y - hl * 0.92, zj - snout_w * 0.42)])
    eyes_merged(rim)
    return d, tip


K_DARK = ["2E2620"]


def neck7(C, pts, radii, chest):
    """Cou fondu dans le poitrail : premiere section dans le corps, aussi large que le poitrail (plus de marche)."""
    p0 = V(pts[0])
    neck(C, [(p0.x, p0.y + 0.12, p0.z - 0.04)] + list(pts), [chest] + list(radii))


# ================================================================ LEOPARD (Savane) : dore a rosettes, queue longue relevee
LEO = dict(main="E6B450", cream="FBF0D8", dark="2E2620", ring="C98A34", nose="C86A6A", eye="3A2A14", back="D8A040", rim="B88A2E")


@animal
def animal_leopard():
    L = LEO; C, Cr, D = L["main"], L["cream"], L["dark"]
    K_DARK[0] = D
    z = 0.66
    body(C, -0.5, 0.48, z, 0.24, 0.25, hump=0.02, chest=1.05, rump=0.98, sag=0.04, n=12)
    loft("Ventre", Cr, [(V((0, -0.34, z - 0.18)), 0.15, 0.07), (V((0, 0.0, z - 0.21)), 0.18, 0.07), (V((0, 0.3, z - 0.18)), 0.15, 0.06)], n=10, dome=0.4)
    neck7(C, [(0, -0.38, z + 0.08), (0, -0.54, z + 0.2), (0, -0.62, z + 0.27)], [0.2, 0.18, 0.16], 0.23)
    hc = V((0, -0.7, z + 0.33))
    cat_head7(C, Cr, hc, 0.25, 0.21, 0.18, eyecol=L["eye"], earsz=0.95, nosecol=L["nose"], rim=L["rim"], earback=C, earin=Cr)
    cat_legs7(C, Cr, -0.34, 0.32, 0.14, z, 0.115, 0.075, 0.066)
    tail(C, [(0, 0.47, z + 0.12), (0, 0.7, z + 0.02), (0, 0.9, z - 0.08), (0, 1.04, z + 0.02), (0, 1.1, z + 0.16)],
         [0.06, 0.055, 0.05, 0.045, 0.04], tip=D)
    rosettes("Taches", D, L["ring"], scatter(18, -0.42, 0.42, SIDES, 11), 0.056)
    marks("TeteMouchetures", D, [(-0.82 + 0.03 * i, th, 0.5) for i, th in enumerate([0.9, 2.2, 1.57, 0.6, 2.5])], 0.035, surfaces=("Tete",))
    marks("QueueAnneaux", D, [(0.62, 1.57, 0.8), (0.78, 1.2, 0.8), (0.9, 1.9, 0.7)], 0.03, surfaces=("Queue",))
    variants("animal_leopard", {"main": [C, L["ring"]], "dark": [D], "light": [Cr]}, [
        ("Base", "Léopard", "E6B450", "2E2620", "FBF0D8"),
        ("Noir", "Panthère noire", "34302E", "1A1816", "5A5450"),
        ("Neige", "Léopard des neiges", "E8E6E0", "4A4A52", "FFFFFF"),
        ("Or", "Léopard d'Or", "F2C440", "7A4A10", "FFF4C8"),
    ])
    palettes("animal_leopard", "Leopard", {C: "main", L["ring"]: "mid", D: "dark", Cr: "keep", L["nose"]: "keep", L["rim"]: "mid"})
    measure_back("animal_leopard")


# ================================================================ HYENE (Savane) : dos en pente, grandes oreilles rondes, crete
HYE = dict(main="B89A6E", dark="4A3C2E", muzzle="3A302A", cream="E6D8BC", crest="5A4634", eye="2A1E14", nose="241C18", rim="8A6A4A")


@animal
def animal_hyena():
    H = HYE; C, D, Cr = H["main"], H["dark"], H["cream"]
    K_DARK[0] = H["nose"]
    zf, zb = 0.84, 0.58
    secs = [(V((0, -0.52, zf + 0.04)), 0.12, 0.13), (V((0, -0.44, zf + 0.03)), 0.24, 0.27), (V((0, -0.24, zf - 0.02)), 0.26, 0.28),
            (V((0, 0.02, (zf + zb) / 2)), 0.235, 0.24), (V((0, 0.26, zb + 0.02)), 0.21, 0.21), (V((0, 0.42, zb + 0.02)), 0.14, 0.14)]
    loft("Corps", C, secs, pivot=(0, -0.05, (zf + zb) / 2), n=12, p=2.3, dome=0.55)
    loft("Ventre", Cr, [(V((0, -0.36, zf - 0.21)), 0.14, 0.07), (V((0, -0.05, (zf + zb) / 2 - 0.2)), 0.16, 0.06), (V((0, 0.22, zb - 0.15)), 0.12, 0.05)], n=10, dome=0.4)
    neck7(C, [(0, -0.44, zf + 0.1), (0, -0.58, zf + 0.2), (0, -0.66, zf + 0.24)], [0.2, 0.18, 0.165], 0.25)
    path = [V((0, -0.62, zf + 0.37)), V((0, -0.5, zf + 0.33)), V((0, -0.36, zf + 0.3)), V((0, -0.16, zf + 0.25)), V((0, 0.06, (zf + zb) / 2 + 0.22))]

    def crest(bm):
        for i in range(len(path) - 1):
            for t in (0.0, 0.5):
                q = path[i].lerp(path[i + 1], t)
                ln = (path[i + 1] - path[i]).length
                ell_bm(bm, q, (0.03, ln * 0.45, 0.07 - 0.006 * i), seg=5, rings=4, rot=(-0.5, 0, 0))
    make("Dos_Hirsute", H["crest"], crest, pivot=path[0])
    hc = V((0, -0.74, zf + 0.26))
    from v5_animaux_felins import cat_head
    cat_head(C, Cr, hc, 0.22, 0.19, 0.17, eyecol=H["eye"], earsz=1.1, ear_round=True, earin="8A6A5A", nosecol=H["nose"],
             snout_len=0.12, snout_w=0.1, muzzle_col=H["muzzle"], ear_spread=0.6, ear_dir=(0.35, 0.15, 1.0))
    eyes_merged(H["rim"])
    # pattes : avant plus longues que l'arriere, articulees ; doigts sombres
    cat_legs7(C, D, -0.36, 0.28, 0.14, zf, 0.11, 0.075, 0.062, zb=zb, xsb=0.13)
    tail(C, [(0, 0.42, zb + 0.08), (0, 0.55, zb), (0, 0.64, zb - 0.12)], [0.05, 0.05, 0.045], tip=D, tipn=2)
    ell("QueueTouffe", D, (0, 0.68, zb - 0.2), (0.07, 0.07, 0.1), pivot=(0, 0.42, zb + 0.08), seg=7, rings=4)
    marks("Taches", D, scatter(22, -0.38, 0.34, [0.2, 0.6, 1.0, 2.14, 2.55, 2.95, -0.15, 3.3], 5), 0.045)
    variants("animal_hyena", {"main": [C], "dark": [D, H["crest"]], "light": [Cr]}, [
        ("Base", "Hyène tachetée", "B89A6E", "4A3C2E", "E6D8BC"),
        ("Rayee", "Hyène rayée", "C8B898", "3A3430", "F0E8D8"),
        ("Brune", "Hyène brune", "6A5444", "2E241E", "B8A48A"),
        ("Ombre", "Hyène des Ombres", "4A4A5A", "1E1E2A", "9A9AB0"),
    ])
    palettes("animal_hyena", "Hyena", {C: "main", D: "dark", H["crest"]: "mid", Cr: "keep", H["muzzle"]: "keep", H["rim"]: "mid"})
    measure_back("animal_hyena")


# ================================================================ GUEPARD (Savane) : fin, longues pattes, petite tete, larmes
CHE = dict(main="EAB85E", cream="FBF2DE", dark="231C18", eye="3A2A10", nose="2A201C", rim="C89A3A")


@animal
def animal_cheetah():
    Q = CHE; C, Cr, D = Q["main"], Q["cream"], Q["dark"]
    K_DARK[0] = D
    z = 0.8
    secs = [(V((0, -0.5, z + 0.03)), 0.1, 0.12), (V((0, -0.42, z + 0.02)), 0.2, 0.25), (V((0, -0.24, z)), 0.21, 0.25),
            (V((0, 0.02, z + 0.02)), 0.17, 0.18), (V((0, 0.26, z + 0.03)), 0.18, 0.19), (V((0, 0.44, z + 0.04)), 0.12, 0.12)]
    loft("Corps", C, secs, pivot=(0, 0.0, z), n=12, p=2.3, dome=0.55)
    loft("Ventre", Cr, [(V((0, -0.36, z - 0.2)), 0.13, 0.06), (V((0, -0.1, z - 0.17)), 0.12, 0.05), (V((0, 0.2, z - 0.13)), 0.1, 0.04)], n=10, dome=0.4)
    neck7(C, [(0, -0.42, z + 0.08), (0, -0.56, z + 0.18), (0, -0.64, z + 0.24)], [0.16, 0.14, 0.13], 0.2)
    hc = V((0, -0.72, z + 0.28))
    cat_head7(C, Cr, hc, 0.2, 0.17, 0.15, eyecol=Q["eye"], earsz=0.8, nosecol=Q["nose"], snout_w=0.09, tears=D, rim=Q["rim"],
              ear_spread=0.62, ear_dir=(0.5, 0.15, 0.9), earin=Cr)
    cat_legs7(C, Cr, -0.36, 0.3, 0.12, z, 0.1, 0.062, 0.05)
    tp = [(0, 0.44, z + 0.08), (0, 0.66, z - 0.04), (0, 0.86, z - 0.2), (0, 1.0, z - 0.26), (0, 1.1, z - 0.2)]
    tail(C, tp, [0.045, 0.042, 0.04, 0.036, 0.032], tip=Cr)
    marks("QueueAnneaux", D, [(0.82, 1.57, 1.0), (0.82, 0.4, 1.0), (0.82, 2.7, 1.0), (0.94, 1.57, 1.0), (0.94, 0.4, 1.0), (0.94, 2.7, 1.0)],
          0.034, surfaces=("Queue",))
    marks("Taches", D, scatter(38, -0.42, 0.42, SIDES, 3), 0.032, flat=0.3)
    variants("animal_cheetah", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Guépard", "EAB85E", "231C18", "FBF2DE"),
        ("Royal", "Guépard royal", "E2A848", "3A2416", "FFF0D4"),
        ("Pale", "Guépard pâle", "F2DEB0", "8A6A4A", "FFFFFF"),
        ("Eclair", "Guépard Éclair", "F2D23A", "1A2A6A", "FFFBE0"),
    ])
    palettes("animal_cheetah", "Cheetah", {C: "main", D: "dark", Cr: "keep", Q["nose"]: "keep", Q["rim"]: "mid"})
    measure_back("animal_cheetah")


if __name__ == "__main__":
    finish("manifest_animaux_felins")
