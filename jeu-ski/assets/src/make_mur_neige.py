# Murs de neige sculptés de l'arène : deux segments réutilisables, Mur_Neige_A et Mur_Neige_B (posés bout à bout par DecorSwap, DecorFit.wallTiles).
# Usage : <python avec bpy> assets/src/make_mur_neige.py [--rendu <dossier>] [--sans-fbx]
# Repère : 1 unité = 1 stud, longueur sur X. Pavé de jeu nominal habillé : 13 x 4 x 5 (L x épaisseur x H), base à z = 0 ici ; le modèle descend à -0,4
# (DecorFit.WALL_DROP) pour rester planté dans la neige. Les murs réels (hauteurs 4 à 6, longueurs 12 à 76) s'obtiennent par échelle sur L et H.
# Équité : le modèle ENTOURE le pavé (rien en deçà), sans le dépasser de plus de 0,3 stud, crête comprise, à toutes les échelles ; congère de pied <= 0,6 x 0,5.
# Raccords : les deux bouts ont le même profil (blocs à cheval, crête, congère) dans A et B, donc aucun ressaut entre deux segments.
import sys, os
from lib_ski import *
import make_village2 as v2

L, H, D, BAS = 13.0, 5.0, 2.0, -0.4
BLOC, JOINT = "E6EDF5", "A6BACF"
RANGS = [BAS, 1.28, 2.6, 3.83, 4.96]  # lits de pose
ETIRE = 1.2  # échelle verticale maximale (mur de 6)
bruit = lambda a, b, c: noise.noise(V((a * 1.37 + 0.31, b * 2.11 + 0.17, c * 1.73 + 0.53)))  # -1..1 environ
fen = lambda x: min(1.0, (L / 2 - abs(x)) / 1.6)  # variations nulles aux bouts (raccord)

def lit(k, x, cote):
    """hauteur du lit k, légèrement ondulée"""
    return RANGS[k] + (0.0 if k in (0, 4) else 0.17 * fen(x) * bruit(x * 0.45, k * 3.1, cote * 5.0))

def bloc(F, pts, saillies, biseaux, us=(0.0, 0.0, 0.0, 0.0)):
    """bloc taillé : face avant (4 coins en 2D, saillie et usure par coin) et chanfreins ; F(u, z, d) place un point à la distance d du pavé"""
    c = 0.17; (u0, z0), (u1, z1), (u2, z2), (u3, z3) = pts  # bas gauche, bas droit, haut droit, haut gauche
    du = [(c + us[j]) * (1 if j in (0, 3) else -1) if biseaux[0 if j in (0, 3) else 1] else 0.0 for j in range(4)]; dz = [(c + us[j] * 0.6) * (1 if j < 2 else -1) for j in range(4)]
    av = [F(p[0] + du[j], p[1] + dz[j], saillies[j]) for j, p in enumerate(pts)]
    ar = [F(u, z, -0.03) for u, z in pts]  # talon noyé dans le noyau : aucun jour
    f = [(0, 1, 2, 3), (4, 5, 1, 0), (6, 7, 3, 2)]
    f += [(7, 4, 0, 3), (5, 6, 2, 1)]
    return av + ar, f

def segment(nom, var, joints):
    """joints[côté][rang] = abscisses des joints verticaux (hors bouts : les blocs des bouts sont à cheval sur le raccord)"""
    reset(); vs, fs = [], []
    def pose(r):
        n = len(vs); vs.extend(r[0]); fs.extend([tuple(n + i for i in f) for f in r[1]])
    e = 0.045  # demi-largeur des joints
    for ci, cote in enumerate((-1, 1)):
        F = lambda u, z, d, cote=cote: (u, cote * (D + d), z)
        for k in range(4):
            bornes = [-L / 2] + joints[ci][k] + [L / 2]; bout = 0.15 + 0.05 * bruit(k * 7.0, cote * 3.0, 1.0)  # saillie au raccord : commune à A et B
            for i in range(len(bornes) - 1):
                a, b = bornes[i], bornes[i + 1]; g, dr = i > 0, i < len(bornes) - 2
                ua, ub = a + (e if g else 0), b - (e if dr else 0); pen = [0.13 * bruit(a + var * 9, k, cote + j) for j in range(4)] if g and dr else [0.0] * 4
                sa = [min(0.28, max(0.05, 0.165 + 0.3 * bruit(i * 5.3 + var * 11, k * 4.1 + j * 0.8, cote * 2.0))) for j in range(4)]
                if not g: sa[0] = sa[3] = bout
                if not dr: sa[1] = sa[2] = bout
                q = lambda u, kk, s: (u, lit(kk, u, cote) + s * (e if kk not in (0,) else 0))
                us = [max(0.0, 0.32 * bruit(i * 3.7 + var * 7, k * 2.9 + j * 1.9, cote * 6.0)) if (j in (0, 3) and g) or (j in (1, 2) and dr) else 0.0 for j in range(4)]
                pose(bloc(F, [(ua + pen[0], q(ua, k, 1)[1]), (ub + pen[1], q(ub, k, 1)[1]), (ub + pen[2], q(ub, k + 1, -1)[1]), (ua + pen[3], q(ua, k + 1, -1)[1])], sa, (g, dr), us))
    for cote in (-1, 1):  # bouts : un bloc par rang (visibles aux extrémités du mur, noyés dans le voisin ailleurs)
        F = lambda u, z, d, cote=cote: (cote * (L / 2 + d * 0.8), u, z)
        for k in range(4):
            coupe = [[], [0.7], [-0.5], [0.3]][k] if cote < 0 else [[], [], [0.5], []][k]; bornes = [-D] + coupe + [D]
            for i in range(len(bornes) - 1):
                a, b = bornes[i] + (e if i else 0), bornes[i + 1] - (e if i < len(bornes) - 2 else 0); t = 0.09 * bruit(k * 2.0, i * 3.0, cote * 7.0)
                sa = [min(0.24, max(0.06, 0.14 + 0.2 * bruit(k * 3.0 + j, cote * 4.0 + i, 2.0))) for j in range(4)]; us = [max(0.0, 0.25 * bruit(k * 2.3 + j, i * 5.0 + cote, 4.0)) for j in range(4)]
                if k == 0 and i == 0: sa[0] = 0.24  # saillie maximale tenue aux deux bouts : boîte symétrique
                pose(bloc(F, [(a + (t if i else 0), RANGS[k] + (e if k else 0)), (b + (t if i == 0 and coupe else 0), RANGS[k] + (e if k else 0)), (b - (t if i == 0 and coupe else 0), RANGS[k + 1] - e), (a - (t if i else 0), RANGS[k + 1] - e)], sa, (True, True), us))
    mesh_raw("Neige", BLOC, "neige", vs, fs, smooth=60)
    # crête : bourrelet de neige soufflée qui coiffe le dernier rang
    n = 9; rows = []
    for i in range(n + 1):
        x = -L / 2 + L * i / n; w = fen(x); r = lambda a: bruit(x * 0.55 + var * 13, a, 6.0) * w
        bord = [0.2 + 0.07 * r(1.0), 0.2 + 0.07 * r(9.0)]; zc = 5.17 + 0.075 * r(3.0); x2 = x + (0.25 * r(5.0) if 0 < i < n else math.copysign(0.015, x))  # tranche décollée de celle des blocs
        jy, jz = D - 0.03, 4.58; prof = [(-jy, jz + 0.12 * r(7.0)), (-(D + bord[0]), 4.95), (-1.35, zc - 0.05 + 0.03 * r(2.0)), (0.35 * r(4.0), zc), (1.35, zc - 0.05 + 0.03 * r(8.0)), (D + bord[1], 4.95), (jy, jz + 0.12 * r(6.0))]
        rows.append([(x2, y, z) for y, z in prof])
    m = len(rows[0]); cv = [p for r in rows for p in r]
    cf = [(i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j) for i in range(n) for j in range(m - 1)] + [tuple(range(m)), tuple(n * m + j for j in range(m))]
    mesh_raw("Neige", BLOC, "neige", cv, cf, smooth=60)
    # congère au pied, des deux côtés
    n = 5
    for cote in (-1, 1):
        dv = []
        for i in range(n + 1):
            x = -L / 2 + L * i / n; r = bruit(x * 0.6 + var * 5, cote * 3.0, 8.0) * fen(x); h, l = 0.3 + 0.11 * r, 0.42 + 0.16 * bruit(x * 0.5 + 3, var * 4.0, cote * 2.0) * fen(x)
            if i == 3: l = 0.58  # largeur maximale tenue une fois par côté : boîte symétrique
            if i in (0, n): x += math.copysign(0.015, x)
            dv += [(x, cote * (D + 0.05), h), (x, cote * (D + 0.05 + (l - 0.05) * 0.55), h * 0.55), (x, cote * (D + l), BAS * 0.25)]
        df = [(i * 3 + j, i * 3 + j + 1, (i + 1) * 3 + j + 1, (i + 1) * 3 + j) for i in range(n) for j in range(2)]
        for i in (0, n): dv.append((dv[i * 3][0], cote * (D - 0.05), BAS * 0.25)); df.append((i * 3, i * 3 + 1, i * 3 + 2, len(dv) - 1))  # tranches
        o = mesh_raw("Neige", BLOC, "neige", dv, df, smooth=60, recalc=False)
        bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update(); bmesh.ops.reverse_faces(bm, faces=[f for f in bm.faces if f.normal.z < 0]); bm.to_mesh(o.data); bm.free()
    # noyau visible au fond des joints : enveloppe exacte du pavé
    v2.sans(v2.bx("Neige", JOINT, "neige", -L / 2, L / 2, -D - 0.02, D + 0.02, BAS, 4.99), (0, 0, -1), (0, 0, 1))
    prune()
    for o in PARTS: o["smooth"] = 60
    inverses = 0
    for o in PARTS:  # Roblox n'affiche pas l'envers des faces : toute normale s'éloigne du cœur du mur (coques ouvertes, recalcul automatique non fiable)
        bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update(); mal = []
        for f in bm.faces:
            c = f.calc_center_median(); coeur = V((max(-L / 2 + 0.4, min(L / 2 - 0.4, c.x)), max(-D + 0.4, min(D - 0.4, c.y)), max(BAS, min(H - 0.5, c.z))))
            if f.normal.dot(c - coeur) < 0: mal.append(f)
        inverses += len(mal); bmesh.ops.reverse_faces(bm, faces=mal); bm.to_mesh(o.data); bm.free()
    print("   faces remises à l'endroit :", inverses)
    finalize(None, center=False); n, tris, d, lo, hi = stats()
    print(f"{nom}: {n} pièces, {tris} triangles, boîte ({d.x:.3f}, {d.z:.3f}, {d.y:.3f})", flush=True)
    assert tris <= 700 and abs(lo.x + hi.x) < 1e-3 and abs(lo.y + hi.y) < 0.02 and abs(lo.z) < 1e-3, (tris, tuple(lo), tuple(hi))
    controler(nom)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(filepath=os.path.join(FBXDIR, nom + ".fbx"), use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)

def controler(nom):
    """règles d'équité, à l'échelle la plus défavorable (mur de 6 studs : hauteurs x 1,2)"""
    from mathutils.bvhtree import BVHTree
    pts = [V((v.co.x, v.co.y, v.co.z + BAS)) for o in bpy.context.scene.objects if o.type == "MESH" for v in o.data.vertices]
    for p in pts:
        ex = max(abs(p.x) - L / 2, abs(p.y) - D, (p.z - H) * ETIRE)
        assert ex <= 0.3 or (p.z * ETIRE <= 0.5 and ex <= 0.6), (nom, "dépasse le pavé", tuple(p), ex)
    # rayons : la crête et les flancs ne rentrent jamais dans le pavé (aucun joueur visible derrière une cible invisible, ni l'inverse)
    vv, ff = [], []
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            n = len(vv); vv += [v.co.copy() for v in o.data.vertices]; ff += [[n + i for i in p.vertices] for p in o.data.polygons]
    t = BVHTree.FromPolygons(vv, ff); mini, maxi = 9.0, -9.0
    for i in range(131):
        x = -L / 2 + 0.001 + (L - 0.002) * i / 130
        for j in range(41):
            y = -D + 0.001 + (2 * D - 0.002) * j / 40; h = t.ray_cast(V((x, y, 20)), V((0, 0, -1)))[0]; z = h.z + BAS - H if h else -9; mini = min(mini, z); maxi = max(maxi, z)
        for s in (-1, 1):
            for k in range(26):
                h = t.ray_cast(V((x, s * 9, 0.01 + 4.97 * k / 25 - BAS)), V((0, -s, 0)))[0]; assert h and abs(h.y) >= D, (nom, "flanc en retrait", x, k, h)
    print(f"   {nom} : crête de {mini:+.3f} à {maxi:+.3f} stud par rapport au sommet du pavé (x {ETIRE} au plus), flancs jamais en retrait", flush=True); assert mini >= -0.25 and maxi <= 0.25

# joints verticaux [avant, arrière][rang] : appareil irrégulier, jamais alignés d'un rang à l'autre
SEGMENTS = {
    "Mur_Neige_A": (0, [[[-4.6, -1.2, 2.3, 5.2], [-5.3, -2.7, 0.9, 3.9], [-4.1, -0.4, 2.9, 5.5], [-5.0, -1.9, 1.5, 4.5]], [[-5.1, -1.7, 1.4, 4.4], [-4.0, -0.7, 2.6, 5.4], [-5.4, -2.4, 0.5, 3.6], [-4.4, -1.1, 2.0, 5.0]]]),
    "Mur_Neige_B": (1, [[[-5.2, -2.0, 0.7, 4.0], [-4.3, -0.9, 1.8, 5.0], [-5.4, -2.9, 0.2, 3.5], [-4.2, -1.3, 2.4, 5.3]], [[-4.4, -0.8, 2.2, 5.3], [-5.0, -2.2, 1.1, 4.1], [-4.0, -1.5, 1.9, 4.9], [-5.3, -2.6, 0.6, 3.8]]]),
}

def rendre(dossier, vues):
    """un mur entier comme en jeu (26 x 5, puis un abri de 12 x 4) avec les matériaux du jeu"""
    import apercu_realisme as ap
    sc, cam, sol = ap.setup_scene(int(os.environ.get("SAMPLES", "40"))); sc.render.threads = int(os.environ.get("THREADS", "2")); avant = set(sc.objects)
    # (segment, x, y, échelle L, échelle H, tourné)
    for nom, x, y, sl, sh in (("Mur_Neige_A", -6.5, 0, 1, 1), ("Mur_Neige_B", 6.5, 0, 1, 1), ("Mur_Neige_A", 3, 13, 12 / 13, 0.8), ("Mur_Neige_B", -11.5, 20, 12.667 / 13, 1.2), ("Mur_Neige_A", -24.17, 20, 12.667 / 13, 1.2)):
        deja = set(sc.objects); bpy.ops.import_scene.fbx(filepath=os.path.join(FBXDIR, nom + ".fbx"))
        for o in [o for o in sc.objects if o not in deja]: o.matrix_world = Matrix.Translation((x, y, BAS * sh)) @ Matrix.Diagonal((sl, 1, sh, 1)) @ o.matrix_world
    objs = [o for o in sc.objects if o not in avant and o.type == "MESH"]; parts = {o: ap.game_part_name(o.name) for o in objs}; looks, var = ap.resolve_all(sorted({("Mur_Neige_A", p) for p in parts.values()}))
    for o in objs:
        p = parts[o]; c = ap.name_color(p); o.data.materials.clear(); o.data.materials.append(ap.cached(("mur", p), lambda: ap.mat_pbr(ap.SNOW_TEX, ap.SNOW_TILE, c)))
    # silhouette d'un joueur (5 studs) pour l'échelle
    ref = v2.box("ref", "3A4A66", None, (9.5, -4.5, 2.5), (1.6, 0.9, 5.0), bev=0.1); PARTS.clear(); m = bpy.data.materials.new("ref"); m.diffuse_color = (0.05, 0.08, 0.15, 1); m.use_nodes = True; m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.05, 0.1, 1); ref.data.materials.append(m)
    sc.view_settings.exposure = -1.1; sc.render.resolution_x, sc.render.resolution_y = 1100, 700  # neige sur neige : exposition baissée
    for k in vues:
        pos, cible, foc = {"avant": ((-14, -26, 8.5), (0, 3, 2.5), 32), "joueur": ((16, -11, 5.2), (0, 2, 2.6), 26), "raccord": ((-4, -10, 4.2), (1.5, 0, 2.6), 35), "bout": ((21, -9, 6), (11, 0, 2.6), 40), "dessus": ((10, -12, 15), (0, 1, 2), 32)}[k]
        cam.location = pos; cam.rotation_euler = (V(cible) - V(pos)).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = foc
        sc.render.filepath = os.path.join(dossier, "Mur_Neige_" + k + ".png"); bpy.ops.render.render(write_still=True); print("   ", sc.render.filepath, flush=True)

if __name__ == "__main__":
    if "--sans-fbx" not in sys.argv:
        for nom, (var, joints) in SEGMENTS.items(): segment(nom, var, joints)
    if "--rendu" in sys.argv: d = sys.argv[sys.argv.index("--rendu") + 1]; os.makedirs(d, exist_ok=True); rendre(d, os.environ.get("VUES", "avant,joueur,bout").split(","))
