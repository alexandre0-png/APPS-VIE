# Gare haute de la télécabine : halle traversante « Gare_Telecabine_Haute » (remplace l'abri procédural LiftService.stationHut, grand = true).
# Usage : <python avec bpy> assets/src/make_gare_haute.py [--rendu <dossier>] [--sans-fbx] [--detail]   (VUES=avant,arriere,dessous,quai)
# Repère : 1 unité = 1 stud ; +Y = amont, +X = droite de la montée ; z = 0 ici = niveau du quai (Lifts.top.y). Voie montante à x = -4, retour à x = +4
# (DecorFit.placement : décalage de 4 studs, écart LiftLogic.RETURN_OFFSET). L'arrivée des cabines est à y = 0.
# Les pieds descendent à PROF studs sous le quai (DecorFit.TOP_STATION_DEPTH) : relief relevé par tools/monde_terrain.luau, plat en amont,
# -2 à y = -7, -5 à y = -16, -10 à y = -26. Chaîne construire / controler / rendre : make_village2.py.
import make_village2 as v2
from make_village2 import *

NOM, PROF, PENTE = "Gare_Telecabine_Haute", 10.0, 0.1625  # pente de la ligne à l'arrivée : (360 - 4 x 25) / 1600 (Config/Lifts.telecabine_village)
LAMELLE, ACIER_C, ACIER_F, BETON = "9A6E45", "6E747A", "4A4F55", "9C998F"
CADRES = (-23.5, -8.0, 8.0, 23.5); XP = 14.4  # portiques, axe des poteaux
path = lambda y: PENTE * min(0.0, y)

def xs(s, a, b): return sorted((s * a, s * b))

def dalle_x(name, hexc, key, pts, x0, x1): return sans(prism_x(name, hexc, key, pts, x0, x1, smooth=30), (0, 0, -1))

def poteau(s, y, zb):
    """poteau en H sur massif, contrefiche de lamellé vers l'arbalétrier"""
    x = s * XP
    bx("Beton", BETON, "pierre", x - 1.15, x + 1.15, y - 1.15, y + 1.15, zb, 1.5)
    for d in (-0.5, 0.5): sans(bx("Montant", ACIER_C, "metal", x + d - 0.09, x + d + 0.09, y - 0.5, y + 0.5, 1.5, 15.6), (0, 0, 1), (0, 0, -1))
    sans(bx("Montant", ACIER_C, "metal", x - 0.45, x + 0.45, y - 0.07, y + 0.07, 1.5, 15.6), (0, 0, 1), (0, 0, -1), (1, 0, 0), (-1, 0, 0))
    bx("Suspente", ACIER_F, "metal", x - 0.85, x + 0.85, y - 0.85, y + 0.85, 1.48, 1.66)
    pts = [(s * 13.9, 11.0), (s * 13.9, 12.0), (s * 9.7, 17.2), (s * 8.7, 17.4)]
    prism_y("Bras", LAMELLE, "bois", pts if s < 0 else pts[::-1], y - 0.28, y + 0.28, smooth=30)

def gare_haute():
    reset()
    # ---- quai affleurant (niveau de la neige et du plancher des cabines), rampe qui suit le talus en aval, banquettes latérales
    dalle_x("Quai", "A7A49C", "pierre", [(8.6, -3.0), (8.6, 0.24), (0.0, 0.24), (-9.0, -2.05), (-9.0, -6.0)], -8.5, 8.5)
    bx("Tapis", "2B2D30", "caoutchouc", -7.3, 7.3, 1.0, 8.2, 0.2, 0.31)
    for s in (-1, 1):
        dalle_x("Quai", "A7A49C", "pierre", [(8.6, -3.0), (8.6, 1.0), (-9.0, 1.0), (-9.0, -7.0)], *xs(s, 8.5, 15.2))
        bx("Peint", "C79A2B", None, *xs(s, 8.52, 8.86), -8.9, 8.5, 0.99, 1.03)
        # murs de soutènement en pierre au-dessus du talus aval, couvertine en béton, bourrelet de neige
        dalle_x("Soubassement", PIERRE, "pierre", [(-9.0, -7.0), (-9.0, 1.0), (-25.4, 1.0), (-25.4, -PROF)], *xs(s, 13.5, 15.3))
        bx("Beton", BETON, "pierre", *xs(s, 13.3, 15.5), -25.6, -9.0, 1.0, 1.28)
    # ---- portiques : poteaux d'acier, arbalétriers de lamellé, entraits et poinçons
    hw, ze, zr, t, y1 = 16.35, 17.3, 21.5, 0.22, 25.75
    sous = lambda x: zr - (zr - ze) * abs(x) / hw - t - 0.16  # sous-face de la volige
    for y in CADRES:
        for s in (-1, 1):
            poteau(s, y, -PROF if y < -20 else -3.0 if y > 0 else -6.0)
            a = [(0, sous(0) - 0.62), (s * 16.0, sous(16.0) - 0.62), (s * 16.0, sous(16.0) - 1.3), (s * XP, sous(XP) - 1.95), (0, sous(0) - 2.0)]
            prism_y("Bras", LAMELLE, "bois", a if s < 0 else a[::-1], y - 0.36, y + 0.36, smooth=30)
        zt = 15.95
        for d in (-0.5, 0.5): rod("Suspente", ACIER_F, "metal", (-13.9, y + d, zt), (13.9, y + d, zt), 0.1, seg=6, caps=False)
        rod("Suspente", ACIER_F, "metal", (0, y, zt), (0, y, sous(0) - 1.9), 0.13, seg=6, caps=False)
    # ---- pannes, volige, tôle, rives, neige de toit
    for x in (-15.4, -10.4, -5.2, 0.0, 5.2, 10.4, 15.4): z = sous(x); sans(bx("Chevrons", LAMELLE, "bois", x - 0.24, x + 0.24, -y1 + 0.1, y1 - 0.1, z - 0.66, z + 0.03), (0, 0, 1))
    toit_y("Toit", "4C5158", hw, -y1, y1, ze, zr, t, neige_ep=0.75, seed=211, cell=4.6, deb=0.1)
    for sg in (-1, 1):
        sans(prism_y("Plancher", "A67B50", "bois", [(0, zr - t), (sg * hw, ze - t), (sg * hw, ze - t - 0.16), (0, zr - t - 0.16)][::sg], -y1 + 0.05, y1 - 0.05, smooth=30), (0, 1, 0), (0, -1, 0))
        rod("Tole", ACIER_C, "metal", (sg * hw, -y1, ze - t), (sg * hw, y1, ze - t), 0.15, seg=8)
        for s in (-1, 1):
            prism_y("Linteau", DARK, "bois", [(0, zr + 0.05), (sg * hw, ze + 0.05), (sg * hw, ze - 0.95), (0, zr - 0.95)][::sg], *sorted((s * y1, s * (y1 + 0.25))), smooth=30)
        for i in range(12):  # chevrons courts débordants à l'égout
            y = -24.6 + i * 49.2 / 11; a = [(sg * 14.6, sous(14.6)), (sg * 16.2, sous(16.2)), (sg * 16.2, sous(16.2) - 0.42), (sg * 14.6, sous(14.6) - 0.42)]
            sans(prism_y("Chevrons", LAMELLE, "bois", a[::sg], y - 0.15, y + 0.15, smooth=30), (-sg, 0, 0))
    # ---- pignons : bardage et verrière centrale au-dessus de l'entrait
    bas = lambda x: sous(x) - 2.0 + 0.05 * abs(x) / XP
    for y in (CADRES[0], CADRES[3]):
        for s in (-1, 1): prism_y("Pignon", "8A6240", "rondins", [(s * 13.2, 16.1), (s * 4.5, 16.1), (s * 4.5, bas(4.5) + 0.1), (s * 13.2, bas(13.2) + 0.35)][::-s], y - 0.12, y + 0.12, smooth=30)
        prism_y("Fenetres", GLOW, None, [(-4.4, 16.1), (4.4, 16.1), (4.4, bas(4.4) + 0.1), (0, bas(0) + 0.1), (-4.4, bas(4.4) + 0.1)], y - 0.05, y + 0.05, smooth=30)
        bx("Cadre", OLD, "bois", -13.3, 13.3, y - 0.22, y + 0.22, 15.98, 16.3)
        for x in (-4.45, -1.5, 1.5, 4.45): bx("Cadre", OLD, "bois", x - 0.13, x + 0.13, y - 0.2, y + 0.2, 16.2, bas(x) + 0.12)
    # ---- parois des deux travées aval : bardage, bandeau vitré, poteaux de bois ; travée amont ouverte
    for s in (-1, 1):
        a, b = xs(s, 14.2, 14.58)
        for ya, yb, nb in ((-22.95, -8.55, 3), (-7.45, 7.45, 3)):
            sans(bx("MursBas", "8A6240", "rondins", a, b, ya, yb, 1.2, 5.6), (0, 1, 0), (0, -1, 0), (0, 0, -1)); sans(bx("MursBas", "8A6240", "rondins", a, b, ya, yb, 10.9, 15.7), (0, 1, 0), (0, -1, 0))
            sans(bx("Fenetres", GLOW, None, s * 14.4 - 0.05, s * 14.4 + 0.05, ya, yb, 5.6, 10.9), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))
            for z in (5.62, 10.72): bx("Appui", OLD, "bois", s * 14.4 - 0.36, s * 14.4 + 0.36, ya, yb, z - 0.14, z + 0.2)
            for i in range(nb + 1):
                y = ya + 0.15 + (yb - ya - 0.3) * i / nb; bx("Poteau", OLD, "bois", s * 14.4 - 0.3, s * 14.4 + 0.3, y - 0.17, y + 0.17, 1.2, 15.7)
            sans(bx("Appui", OLD, "bois", s * 14.4 - 0.12, s * 14.4 + 0.12, ya, yb, 8.2, 8.4), (0, 1, 0), (0, -1, 0))
            coussin(*xs(s, 14.72, 15.44), ya + 0.2, yb - 0.2, 1.0 if ya > -9 else 1.26, 1.75, 0.2)
    # ---- roue de renvoi entre les deux voies, dans le plan du câble (z = 11,5), motoréducteur suspendu
    zc = 11.5
    lathe("Roue", ACIER_C, "metal", [(3.5, zc - 0.22), (3.95, zc - 0.22), (4.1, zc - 0.15), (3.98, zc), (4.1, zc + 0.15), (3.95, zc + 0.22), (3.5, zc + 0.22), (3.5, zc - 0.22)], seg=24)
    for k in range(8): g = k * math.pi / 4 + 0.2; rod("Suspente", ACIER_F, "metal", (0.5 * math.cos(g), 0.5 * math.sin(g), zc), (3.55 * math.cos(g), 3.55 * math.sin(g), zc), 0.14, seg=6, caps=False)
    cyl("Suspente", ACIER_F, "metal", (0, 0, zc), 0.75, 0.7, seg=14); cyl("Traverse", ACIER_C, "metal", (0, 0, 12.5), 0.34, 1.4, seg=10, caps=False)
    cyl("Capot", "50606A", None, (0, 0, 13.35), 1.3, 0.9, seg=16); bx("Capot", "50606A", None, 1.5, 4.2, -0.75, 0.75, 13.0, 14.1); rod("Suspente", ACIER_F, "metal", (1.1, 0, 13.5), (1.6, 0, 13.5), 0.35, seg=8, caps=False)
    for x in (-1.75, 1.35): sans(bx("Traverse", ACIER_C, "metal", x - 0.2, x + 0.2, -8.0, 8.0, 13.9, 14.5), (0, 1, 0), (0, -1, 0))
    for y in (-8.0, 8.0):
        for za, zb, e in ((14.5, 14.62, 0.42), (15.38, 15.5, 0.42), (14.62, 15.38, 0.07)): sans(bx("Traverse", ACIER_C, "metal", -13.9, 13.9, y - e, y + e, za, zb), (1, 0, 0), (-1, 0, 0))
        for x in (-10.5, -5.5, 5.5, 10.5): sans(bx("Traverse", ACIER_C, "metal", x - 0.05, x + 0.05, y - 0.38, y + 0.38, 14.62, 15.38), (0, 0, 1), (0, 0, -1))
    # ---- convoyeurs à pneus au-dessus des toits de cabine, inclinés comme la ligne, suspendus aux traverses
    for s in (-1, 1):
        x = s * 5.5
        prism_x("Traverse", ACIER_C, "metal", [(-24.4, path(-24.4) + 10.95), (0, 10.95), (3.4, 10.95), (3.4, 11.55), (0, 11.55), (-24.4, path(-24.4) + 11.55)], x - 0.13, x + 0.13, smooth=30)
        for i in range(9): y = -23.0 + i * 3.1; sans(cyl("Galet", "2A2C2F", "caoutchouc", (x - s * 0.38, y, path(y) + 10.75), 0.5, 0.42, seg=8, rot=(0, math.pi / 2, 0)), (s, 0, 0))
        for y, z in ((-23.5, 15.95), (-8.0, 14.5), (3.2, 14.2)): rod("Suspente", ACIER_F, "metal", (x, y, path(y) + 11.5), (x if y < 0 else s * 1.6, y, z), 0.1, seg=6, caps=False)
    # ---- éclairage sous les traverses
    for y in (-8.0, 8.0):
        for s in (-1, 1): sans(bx("Lanterne", "3A3D42", "metal", *xs(s, 6.6, 12.2), y - 0.2, y + 0.2, 14.3, 14.5), (0, 0, 1)); sans(bx("Lueur", GLOW, None, *xs(s, 6.7, 12.1), y - 0.13, y + 0.13, 14.22, 14.31), (0, 0, 1))
    # ---- garde-corps des banquettes, côté voies et au-dessus du talus
    for s in (-1, 1):
        for y in (-8.7, -6.2, -3.7, -1.2): rod("Garde-corps", ACIER_C, "metal", (s * 9.1, y, 1.0), (s * 9.1, y, 4.2), 0.1, seg=6, caps=False)
        for z in (2.6, 4.2): rod("Garde-corps", ACIER_C, "metal", (s * 9.1, -8.7, z), (s * 9.1, -1.2, z), 0.09, seg=6); rod("Garde-corps", ACIER_C, "metal", (s * 9.1, -8.7, z), (s * 13.6, -8.7, z), 0.09, seg=6, caps=False)
    # ---- poste de conduite vitré, à droite du retour (hors des voies et du chemin des joueurs)
    x0, x1, ya, yb, z0, zh = 9.9, 14.1, -1.0, 7.2, 1.0, 8.4
    for x in (x0 + 0.1, x1 - 0.1): sans(bx("MursBas", "7D5838", "rondins", x - 0.1, x + 0.1, ya + 0.1, yb - 0.1, z0, 4.2), (0, 0, -1))
    for y in (ya + 0.1, yb - 0.1): sans(bx("MursBas", "7D5838", "rondins", x0 + 0.2, x1 - 0.2, y - 0.1, y + 0.1, z0, 4.2), (0, 0, -1))
    for y in (ya + 0.12, 1.7, 4.45, yb - 0.12): bx("Poteau", OLD, "bois", x0 - 0.06, x0 + 0.3, y - 0.18, y + 0.18, z0, zh)
    for y in (ya, yb): bx("Poteau", OLD, "bois", x1 - 0.3, x1, y - 0.18, y + 0.18, z0, zh)
    bx("Vitre", "B9CCD4", None, x0 + 0.08, x0 + 0.14, ya + 0.2, yb - 0.2, 4.3, zh); bx("Appui", OLD, "bois", x0 - 0.18, x0 + 0.3, ya - 0.1, yb + 0.1, 4.12, 4.34); bx("Cadre", OLD, "bois", x0 - 0.08, x0 + 0.3, ya, yb, zh - 0.3, zh)
    for y in (ya + 0.1, yb - 0.1): bx("Vitre", "B9CCD4", None, x0 + 0.2, x1 - 0.2, y - 0.03, y + 0.03, 4.3, zh); bx("Appui", OLD, "bois", x0 + 0.2, x1 - 0.2, y - 0.2, y + 0.2, 4.12, 4.34); bx("Cadre", OLD, "bois", x0 + 0.2, x1 - 0.2, y - 0.17, y + 0.17, zh - 0.3, zh)
    bx("Porte", "5B4634", "bois", x0 + 1.3, x0 + 3.3, yb - 0.02, yb + 0.12, z0 + 0.1, 7.6); bx("Vitre", "B9CCD4", None, x0 + 1.6, x0 + 3.0, yb + 0.1, yb + 0.16, 4.6, 7.2)
    bx("Linteau", DARK, "bois", x0 - 0.5, x1 + 0.1, ya - 0.45, yb + 0.45, zh, zh + 0.45)
    bx("Lanterne", "3A3D42", "metal", x0 + 0.45, x0 + 1.4, 0.3, 5.6, 1.1, 4.5); cyl("Assise", "2A2C30", "toile", (x0 + 2.4, 2.8, 3.1), 0.62, 0.25, seg=10)
    # ---- neige soufflée au pied des massifs amont et le long des banquettes
    for s in (-1, 1):
        congere(*xs(s, 12.7, 15.9), 20.3, 22.6, "-y", 0.95, 220 + s); congere(*xs(s, 15.2, 16.3), 0.4, 8.4, "+x" if s > 0 else "-x", 1.1, 230 + s)
    return NOM, None

v2.MODELES[NOM] = gare_haute; v2.LIMITE[NOM] = 4950
# rendus : relief réel (RELIEF = sortie de tools/monde_terrain.luau -- 3150 1900 40 4) et trois cabines à leur place de jeu
v2.VUES.update({"dessous": (24, 3)})
v2.POSES.update({"quai": ((-6.5, 27, PROF + 6.2), (0, -6, PROF + 6), 20), "aval": ((9, -58, PROF + 4), (0, 0, PROF + 6), 34)})

def decor(sc, sol):
    import apercu_realisme as ap
    f = os.environ.get("RELIEF")
    if not f: return
    l = open(f).read().split("\n"); _, cx, cz, pas, n = l[0].split("|"); pas, n = float(pas), int(n); sol.hide_render = True
    g = [[float(c.split(":")[0]) - 480.0 for c in r.split(" ")] for r in l[1:2 * n + 2]]
    vs = [((i - n) * pas - 4.0, -(k - n) * pas, g[i][k] + PROF) for i in range(2 * n + 1) for k in range(2 * n + 1)]; m = 2 * n + 1
    me = bpy.data.meshes.new("relief"); me.from_pydata(vs, [], [(i * m + k, i * m + k + 1, (i + 1) * m + k + 1, (i + 1) * m + k) for i in range(m - 1) for k in range(m - 1)]); me.shade_smooth()
    o = bpy.data.objects.new("relief", me); sc.collection.objects.link(o); me.materials.append(sol.data.materials[0])
    for x, y in ((-4, 0), (-4, -31), (4, -16)):
        av = set(sc.objects); bpy.ops.import_scene.fbx(filepath=str(FINAL.parent / "fbx_v2" / "Gondola_Cabin.fbx") if not (FINAL / "Gondola_Cabin.fbx").exists() else str(FINAL / "Gondola_Cabin.fbx")); ob = [q for q in sc.objects if q not in av and q.type == "MESH"]
        looks, var = ap.resolve_all(sorted({("Gondola_Cabin", ap.game_part_name(q.name)) for q in ob}))
        for q in ob: p = ap.game_part_name(q.name); q.data.materials.clear(); q.data.materials.append(ap.mat_after(looks[("Gondola_Cabin", p)], ap.name_color(p), var)); q.location += V((x, y, PROF + path(y) + 0.2))
v2.DECOR[NOM] = decor

# Volume balayé, par tranches d'un stud le long de la ligne : cabines (8 x 9 x 8, les deux voies), câble de la montée, joueurs (quai et sortie amont).
def libres():
    out = []; z = PROF
    for i in range(-26, 4):
        y0, y1 = float(i), float(i + 1)
        lo, hi = path(max(y0 - 4, -30)), path(y1 + 4)  # cabine de 8 studs de long centrée entre y-4 et y+4
        out.append((f"cabines y={i}", -8.3, 8.3, y0, y1, z + max(lo + 0.35, path(y0) * 1.0 + 0.45), z + hi + 9.35, ()))
        if y1 <= 0: out.append((f"câble y={i}", -4.3, -3.7, y0, y1, z + path(y0) + 11.2, z + path(y1) + 11.8, ("Roue",)))
    out.append(("joueurs (quai)", -8.4, 8.4, 0.0, 9.0, z + 0.45, z + 9.3, ())); out.append(("joueurs (sortie amont)", -12.6, 12.6, 9.0, 26.0, z + 0.05, z + 10.0, ("Neige",)))
    return out
v2.LIBRES[NOM] = libres()

if __name__ == "__main__":
    args = sys.argv[1:]; vues = os.environ.get("VUES", "avant,arriere,dessous").split(",")
    if "--sans-fbx" not in args: construire(NOM)
    controler(NOM)
    if "--rendu" in args: d = args[args.index("--rendu") + 1]; os.makedirs(d, exist_ok=True); rendre(NOM, d, vues)
