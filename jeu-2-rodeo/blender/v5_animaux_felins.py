# Rodeo ART BIBLE V3, lot « animaux felins » (savane) : Leopard, Hyene, Guepard, refaits en Blender (remplacent les v4).
# Meme style et meme boite a outils que le lot « animaux autres » (v5_kit_autres : volumes par LOFT, couleur par piece
# Nom__RRGGBB, origine des pieces mobiles a l'articulation, avant = -Y, hauteur normalisee a 1 a l'export).
# Palettes : « variants » (palettes dessinees, comme le lot autres) + « palettes » (cles de Variants.lua, lues par
# tools/blender/gen_variant_palettes.py -> VariantPalettes.lua).
# Usage : /tmp/bpyenv/bin/python blender/v5_animaux_felins.py art/out/animaux_felins --preview art/out/preview/animaux_felins [animal_xxx ...]
import os, sys, re, math, random
import bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import v5_kit_autres as K
from v5_kit_autres import *

MINE = ["animal_leopard", "animal_hyena", "animal_cheetah"]
# Les briques du lot « autres » sont reutilisees ; on restreint ONLY a nos modeles AVANT l'import pour qu'aucun animal
# du lot autres ne soit reconstruit.
if not K.ONLY:
    K.ONLY.extend(MINE)
from v5_animaux_autres import body, head, snout, tail, nose, legs4, neck  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))


# ---------------------------------------------------------------- palettes Variants.lua (source unique des cles)
def _read_variants():
    src = open(os.path.join(ROOT, "src", "ReplicatedStorage", "WildRush", "Variants.lua"), encoding="utf-8").read()
    out, cur = {}, None
    for line in src.splitlines():
        m = re.match(r"^\t(\w+) = \{\s*$", line)
        if m:
            cur = m.group(1); out[cur] = []; continue
        m = re.match(r'^\t\t\{ "(\w+)", "[^"]*", "(\w+)", \{ (\d+), (\d+), (\d+) \}, \{ (\d+), (\d+), (\d+) \} \},', line)
        if m and cur:
            g = m.groups()
            out[cur].append((g[0], g[1], tuple(int(v) for v in g[2:5]), tuple(int(v) for v in g[5:8])))
    return out


VARIANTS = _read_variants()


def _hx(rgb):
    return "%02X%02X%02X" % tuple(max(0, min(255, int(round(v)))) for v in rgb)


def _mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def palettes(name, species, roles):
    """roles : {hexBase: role (main, dark, light, mid, keep)} -> manifest[name].palettes = {cle Variants.lua: {hexBase: hexVariante}}."""
    out = {}
    for key, rarity, main, dark in VARIANTS.get(species, []):
        col = {"main": main, "dark": dark, "light": _mix(main, (255, 250, 240), 0.55), "mid": _mix(main, dark, 0.5)}
        mp = {}
        for hb, role in roles.items():
            mp[hb.upper()] = hb.upper() if (key == "Base" or role == "keep") else _hx(col[role])
        out[key] = mp
    K.EXTRA.setdefault(name, {})["palettes"] = out


# ---------------------------------------------------------------- marquages poses SUR la surface du corps
def _hit(objs, origin, direction):
    best = None
    for o in objs:
        loc = o.location
        ok, hit, nrm, idx = o.ray_cast(origin - loc, direction)
        if ok:
            d = (hit + loc - origin).length
            if best is None or d < best[0]:
                best = (d, hit + loc, nrm.normalized())
    return best


def marks(name, col, targets, size, flat=0.32, seed=1, ring=None, surfaces=("Corps",)):
    """Taches/rosettes posees par lancer de rayons sur les pieces `surfaces`. targets = [(y, angle, echelle)] : angle autour de
    l'axe long (0 = flanc gauche +X, pi/2 = dos, pi = flanc droit). ring = couleur du centre (rosette du leopard)."""
    objs = [o for o in K.REG if o.name.split("__")[0] in surfaces]
    rnd = random.Random(seed)
    placed = []
    for (y, th, sc) in targets:
        zc = None
        for o in objs:
            bb = [o.matrix_world @ V(c) for c in o.bound_box]
            zc = (min(p.z for p in bb) + max(p.z for p in bb)) / 2
        d = V((math.cos(th), 0, math.sin(th)))
        h = _hit(objs, V((0, y, zc)) + d * 3.0, -d)
        if h is None:
            continue
        placed.append((h[1], h[2], sc * rnd.uniform(0.85, 1.15)))

    def build(bm):
        for c, n, sc in placed:
            rot = n.to_track_quat("Z", "Y").to_euler()
            r = size * sc
            ell_bm(bm, c - n * r * 0.12, (r, r * 0.8, r * flat), seg=7, rings=3, rot=rot)  # 7 cotes : taches rondes, plus hexagonales
    if placed:
        make(name, col, build, pivot=(0, 0, placed[0][0].z))
    if ring and placed:
        def build2(bm):
            for c, n, sc in placed:
                rot = n.to_track_quat("Z", "Y").to_euler()
                r = size * sc * 0.55
                ell_bm(bm, c + n * size * sc * flat * 0.25, (r, r * 0.8, r * flat * 0.8), seg=6, rings=3, rot=rot)
        make(name + "Centre", ring, build2, pivot=(0, 0, placed[0][0].z))


def scatter(n, y0, y1, ths, seed):
    rnd = random.Random(seed)
    out = []
    for i in range(n):
        y = lerp(y0, y1, (i + 0.5) / n) + rnd.uniform(-0.02, 0.02)
        th = rnd.choice(ths) + rnd.uniform(-0.18, 0.18)
        out.append((y, th, rnd.uniform(0.8, 1.2)))
    return out


def measure_back(name):
    """back = haut de la piece Corps / hauteur totale (meme mesure que SeatPose pour le lot de base)."""
    bpy.context.view_layer.update()
    allp = [o.matrix_world @ V(c) for o in K.REG for c in o.bound_box]
    body_ = [o for o in K.REG if o.name.split("__")[0] == "Corps"][0]
    bp = [body_.matrix_world @ V(c) for c in body_.bound_box]
    z0 = min(p.z for p in allp)
    K.EXTRA.setdefault(name, {})["back"] = round((max(p.z for p in bp) - z0) / (max(p.z for p in allp) - z0), 3)


SIDES = [0.15, 0.55, 1.0, 1.57, 2.14, 2.6, 3.0, -0.2, 3.34]


# ---------------------------------------------------------------- tete de felin (grosse tete, style planche cible)
def cat_head(C, Cr, hc, hw, hh, hl, eyecol="2A2016", earsz=1.0, ear_round=False, earcol=None, earin=None, nosecol="C86A6A",
             snout_len=0.08, snout_w=0.11, tears=None, muzzle_col=None, ear_spread=0.68, ear_dir=(0.4, 0.1, 1.0)):
    d = head(C, hc, hw, hh, hl, pitch=0.04, n=14, back=0.62, front=0.74)
    if muzzle_col:
        # museau allonge (hyene) : piece Museau + nez au bout
        heads = [o for o in K.REG if o.name.split("__")[0] == "Tete"]
        hf = _hit(heads, V((0, V(hc).y - 3.0, V(hc).z - hh * 0.25)), V((0, 1, 0)))
        start = (V(hc).y - hf[1].y) - 0.06 if hf else hl * 0.6
        tip = snout(muzzle_col, hc, d, start, snout_len, snout_w, snout_w * 0.7, drop=hh * 0.2, taper=0.8, n=12)
        nose(nosecol, tip + d * 0.01 + V((0, 0, snout_w * 0.35)), (snout_w * 0.45, snout_w * 0.25, snout_w * 0.28))
    else:
        # felin : deux joues claires bombees sous un nez rose (lisible de loin, style planche cible)
        heads = [o for o in K.REG if o.name.split("__")[0] == "Tete"]

        def front(x, zz):
            h = _hit(heads, V((x, V(hc).y - 3.0, zz)), V((0, 1, 0)))
            return h[1] if h else V((x, V(hc).y - hl, zz))
        zj = V(hc).z - hh * 0.32
        rj = (snout_w * 0.62, snout_w * 0.55, snout_w * 0.52)
        for k in (1, -1):
            ell("Joue_" + G(k), Cr, front(k * snout_w * 0.5, zj) + V((0, rj[1] * 0.15, 0)), rj, seg=8, rings=5)
        F = front(0, zj)
        tip = F
        nose(nosecol, front(0, zj + snout_w * 0.5) + V((0, -snout_w * 0.25, 0)), (snout_w * 0.34, snout_w * 0.22, snout_w * 0.2))
    # menton clair
    ell("Menton", Cr, V(hc) + d * hl * 0.6 + V((0, 0, -hh * 0.62)), (snout_w * 0.6, hl * 0.3, hh * 0.2), seg=8, rings=4)
    hc = V(hc)
    for k in (1, -1):
        eye(k, (k * hw * 0.48, hc.y - hl * 0.9, hc.z + hh * 0.22), (hw * 0.2, hw * 0.12, hw * 0.21), col=eyecol, look=(k * 0.3, -1, 0.12))
        base = V((k * hw * ear_spread, hc.y + hl * 0.05, hc.z + hh * 0.72))
        dirv = (k * ear_dir[0], ear_dir[1], ear_dir[2])
        if ear_round:
            ear(k, base, dirv, 0.17 * earsz, 0.2 * earsz, 0.035, earcol or C, inner=earin or Cr, curl=-0.03, p=2.0)
        else:
            ear(k, base, dirv, 0.12 * earsz, 0.14 * earsz, 0.035, earcol or C, inner=earin or Cr, curl=-0.02)
        if tears:
            # « larmes » du guepard : trait noir du coin de l'oeil au coin de la bouche
            e0 = V((k * hw * 0.42, hc.y - hl * 0.95, hc.z + hh * 0.05))
            e1 = V((k * snout_w * 1.0, tip.y + 0.04, tip.z - snout_w * 0.05))
            mid = e0.lerp(e1, 0.5) + V((k * 0.025, -0.02, 0))
            hits = []
            for q in (e0, mid, e1):
                h = _hit([o for o in K.REG if o.name.split("__")[0] in ("Tete", "Museau", "Joue_G", "Joue_D")], q + V((k * 0.6, -0.6, 0)).normalized() * 2,
                         -V((k * 0.6, -0.6, 0)).normalized())
                hits.append(h[1] if h else q)
            loft("Larme_" + G(k), tears, curve(hits, [0.016, 0.014, 0.01]), n=6, dome=0.5)
    return d, tip


def paws4(C, Pw, yf, yb, xs, z, rt, rk, ra, kb=0.02, lx_out=0.0, top_up=0.12):
    legs4(C, yf, yb, xs, z, rt, rk, ra, 0.0, paw=(Pw, ra * 1.9), kb=kb, lx_out=lx_out, top_up=top_up)


# ================================================================ LEOPARD (Savane) : dore a rosettes, queue longue relevee
LEO = dict(main="E6B450", cream="FBF0D8", dark="2E2620", ring="C98A34", nose="C86A6A", eye="3A2A14")


@animal
def animal_leopard():
    L = LEO; C, Cr, D = L["main"], L["cream"], L["dark"]
    z = 0.66
    body(C, -0.5, 0.48, z, 0.24, 0.25, hump=0.02, chest=1.05, rump=0.98, sag=0.04, n=14)
    loft("Ventre", Cr, [(V((0, -0.34, z - 0.18)), 0.15, 0.07), (V((0, 0.0, z - 0.21)), 0.18, 0.07), (V((0, 0.3, z - 0.18)), 0.15, 0.06)], n=10, dome=0.4)
    neck(C, [(0, -0.38, z + 0.08), (0, -0.54, z + 0.2), (0, -0.62, z + 0.27)], [0.2, 0.18, 0.16])
    hc = V((0, -0.7, z + 0.33))
    cat_head(C, Cr, hc, 0.25, 0.21, 0.18, eyecol=L["eye"], earsz=0.95, nosecol=L["nose"])
    paws4(C, Cr, -0.34, 0.32, 0.14, z, 0.115, 0.075, 0.066, kb=0.06)
    tail(C, [(0, 0.47, z + 0.12), (0, 0.7, z + 0.02), (0, 0.9, z - 0.08), (0, 1.04, z + 0.02), (0, 1.1, z + 0.16)],
         [0.06, 0.055, 0.05, 0.045, 0.04], tip=D)
    marks("Taches", D, scatter(22, -0.42, 0.42, SIDES, 11), 0.055, ring=L["ring"])
    marks("TeteMouchetures", D, [(-0.82 + 0.03 * i, th, 0.5) for i, th in enumerate([0.9, 2.2, 1.57, 0.6, 2.5])], 0.035, surfaces=("Tete",))
    # quelques taches sur la queue (piece de queue : suivent la queue)
    marks("QueueAnneaux", D, [(0.62, 1.57, 0.8), (0.78, 1.2, 0.8), (0.9, 1.9, 0.7)], 0.03, surfaces=("Queue",))
    variants("animal_leopard", {"main": [C, L["ring"]], "dark": [D], "light": [Cr]}, [
        ("Base", "Léopard", "E6B450", "2E2620", "FBF0D8"),
        ("Noir", "Panthère noire", "34302E", "1A1816", "5A5450"),
        ("Neige", "Léopard des neiges", "E8E6E0", "4A4A52", "FFFFFF"),
        ("Or", "Léopard d'Or", "F2C440", "7A4A10", "FFF4C8"),
    ])
    palettes("animal_leopard", "Leopard", {C: "main", L["ring"]: "mid", D: "dark", Cr: "keep", L["nose"]: "keep"})
    measure_back("animal_leopard")


# ================================================================ HYENE (Savane) : dos en pente, grandes oreilles rondes, crete
HYE = dict(main="B89A6E", dark="4A3C2E", muzzle="3A302A", cream="E6D8BC", crest="5A4634", eye="2A1E14", nose="241C18")


@animal
def animal_hyena():
    H = HYE; C, D, Cr = H["main"], H["dark"], H["cream"]
    zf, zb = 0.84, 0.58
    # corps : poitrail haut et massif, croupe basse (silhouette caracteristique)
    secs = [(V((0, -0.52, zf + 0.04)), 0.12, 0.13), (V((0, -0.44, zf + 0.03)), 0.24, 0.27), (V((0, -0.24, zf - 0.02)), 0.26, 0.28),
            (V((0, 0.02, (zf + zb) / 2)), 0.235, 0.24), (V((0, 0.26, zb + 0.02)), 0.21, 0.21), (V((0, 0.42, zb + 0.02)), 0.14, 0.14)]
    loft("Corps", C, secs, pivot=(0, -0.05, (zf + zb) / 2), n=14, p=2.3, dome=0.55)
    loft("Ventre", Cr, [(V((0, -0.36, zf - 0.21)), 0.14, 0.07), (V((0, -0.05, (zf + zb) / 2 - 0.2)), 0.16, 0.06), (V((0, 0.22, zb - 0.15)), 0.12, 0.05)], n=10, dome=0.4)
    neck(C, [(0, -0.44, zf + 0.1), (0, -0.58, zf + 0.2), (0, -0.66, zf + 0.24)], [0.2, 0.18, 0.165])
    # crete hirsute le long de la nuque et du dos (piece du corps : « Dos »)
    path = [V((0, -0.62, zf + 0.37)), V((0, -0.5, zf + 0.33)), V((0, -0.36, zf + 0.3)), V((0, -0.16, zf + 0.25)), V((0, 0.06, (zf + zb) / 2 + 0.22))]
    def crest(bm):
        for i in range(len(path) - 1):
            for t in (0.0, 0.5):
                q = path[i].lerp(path[i + 1], t)
                ln = (path[i + 1] - path[i]).length
                ell_bm(bm, q, (0.03, ln * 0.45, 0.065 - 0.006 * i), seg=6, rings=4, rot=(-0.5, 0, 0))
    make("Dos_Hirsute", H["crest"], crest, pivot=path[0])
    hc = V((0, -0.74, zf + 0.26))
    d, tip = cat_head(C, Cr, hc, 0.22, 0.19, 0.17, eyecol=H["eye"], earsz=1.1, ear_round=True, earin="8A6A5A", nosecol=H["nose"],
                      snout_len=0.12, snout_w=0.1, muzzle_col=H["muzzle"], ear_spread=0.6, ear_dir=(0.35, 0.15, 1.0))
    # pattes : avant plus longues que l'arriere
    for k in (1, -1):
        leg("Patte_Av" + G(k), C, (k * 0.14, -0.36, zf), -0.37, 0.02, 0.11, 0.075, 0.062, 0.0, paw=(D, 0.12), top_up=0.12)
        leg("Patte_Ar" + G(k), C, (k * 0.13, 0.28, zb), 0.3, 0.06, 0.12, 0.072, 0.06, 0.0, paw=(D, 0.12), hind=True, top_up=0.1)
    tail(C, [(0, 0.42, zb + 0.08), (0, 0.55, zb), (0, 0.64, zb - 0.12)], [0.05, 0.05, 0.045], tip=D, tipn=2)
    # touffe sombre au bout de la queue (plus volumineuse)
    ell("QueueTouffe", D, (0, 0.68, zb - 0.2), (0.07, 0.07, 0.1), pivot=(0, 0.42, zb + 0.08), seg=8, rings=5)
    marks("Taches", D, scatter(22, -0.38, 0.34, [0.2, 0.6, 1.0, 2.14, 2.55, 2.95, -0.15, 3.3], 5), 0.045)
    variants("animal_hyena", {"main": [C], "dark": [D, H["crest"]], "light": [Cr]}, [
        ("Base", "Hyène tachetée", "B89A6E", "4A3C2E", "E6D8BC"),
        ("Rayee", "Hyène rayée", "C8B898", "3A3430", "F0E8D8"),
        ("Brune", "Hyène brune", "6A5444", "2E241E", "B8A48A"),
        ("Ombre", "Hyène des Ombres", "4A4A5A", "1E1E2A", "9A9AB0"),
    ])
    palettes("animal_hyena", "Hyena", {C: "main", D: "dark", H["crest"]: "mid", Cr: "keep", H["muzzle"]: "keep"})
    measure_back("animal_hyena")


# ================================================================ GUEPARD (Savane) : fin, longues pattes, petite tete, larmes
CHE = dict(main="EAB85E", cream="FBF2DE", dark="231C18", eye="3A2A10", nose="2A201C")


@animal
def animal_cheetah():
    Q = CHE; C, Cr, D = Q["main"], Q["cream"], Q["dark"]
    z = 0.8
    # corps elance : poitrail profond, taille fine (sag negatif = ventre rentre via la piece Ventre)
    secs = [(V((0, -0.5, z + 0.03)), 0.1, 0.12), (V((0, -0.42, z + 0.02)), 0.2, 0.25), (V((0, -0.24, z)), 0.21, 0.25),
            (V((0, 0.02, z + 0.02)), 0.17, 0.18), (V((0, 0.26, z + 0.03)), 0.18, 0.19), (V((0, 0.44, z + 0.04)), 0.12, 0.12)]
    loft("Corps", C, secs, pivot=(0, 0.0, z), n=14, p=2.3, dome=0.55)
    loft("Ventre", Cr, [(V((0, -0.36, z - 0.2)), 0.13, 0.06), (V((0, -0.1, z - 0.17)), 0.12, 0.05), (V((0, 0.2, z - 0.13)), 0.1, 0.04)], n=10, dome=0.4)
    neck(C, [(0, -0.42, z + 0.08), (0, -0.56, z + 0.18), (0, -0.64, z + 0.24)], [0.16, 0.14, 0.13])
    hc = V((0, -0.72, z + 0.28))
    cat_head(C, Cr, hc, 0.2, 0.17, 0.15, eyecol=Q["eye"], earsz=0.8, nosecol=Q["nose"], snout_len=0.06, snout_w=0.09, tears=D,
             ear_spread=0.62, ear_dir=(0.5, 0.15, 0.9))
    for k in (1, -1):
        leg("Patte_Av" + G(k), C, (k * 0.12, -0.36, z), -0.37, 0.02, 0.095, 0.06, 0.05, 0.0, paw=(Cr, 0.1), top_up=0.12)
        leg("Patte_Ar" + G(k), C, (k * 0.12, 0.3, z), 0.33, 0.07, 0.11, 0.06, 0.05, 0.0, paw=(Cr, 0.1), hind=True, top_up=0.12)
    tp = [(0, 0.44, z + 0.08), (0, 0.66, z - 0.04), (0, 0.86, z - 0.2), (0, 1.0, z - 0.26), (0, 1.1, z - 0.2)]
    tail(C, tp, [0.045, 0.042, 0.04, 0.036, 0.032], tip=Cr)
    marks("QueueAnneaux", D, [(0.82, 1.57, 1.0), (0.82, 0.4, 1.0), (0.82, 2.7, 1.0), (0.94, 1.57, 1.0), (0.94, 0.4, 1.0), (0.94, 2.7, 1.0)],
          0.034, surfaces=("Queue",))
    marks("Taches", D, scatter(40, -0.42, 0.42, SIDES, 3), 0.03, flat=0.3)
    variants("animal_cheetah", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Guépard", "EAB85E", "231C18", "FBF2DE"),
        ("Royal", "Guépard royal", "E2A848", "3A2416", "FFF0D4"),
        ("Pale", "Guépard pâle", "F2DEB0", "8A6A4A", "FFFFFF"),
        ("Eclair", "Guépard Éclair", "F2D23A", "1A2A6A", "FFFBE0"),
    ])
    palettes("animal_cheetah", "Cheetah", {C: "main", D: "dark", Cr: "keep", Q["nose"]: "keep"})
    measure_back("animal_cheetah")


if __name__ == "__main__":
    finish("manifest_animaux_felins")
