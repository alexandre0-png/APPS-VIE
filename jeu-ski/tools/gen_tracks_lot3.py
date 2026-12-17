#!/usr/bin/env python3
"""Génère les pistes du lot 3 (Mélèzes : rouges, noires, freeride) dans Config/Tracks/*.luau.

Usage : python3 tools/gen_tracks_lot3.py [--measures mesures.json]
Deux passes : (1) sans mesures, `length`/`drop` valent 0 ; (2) `lune run tools/measure_tracks.luau` donne les valeurs
mesurées, passées au script pour régénérer des fichiers valides. Les voies Ouest suivent une droite entre le sommet et la gare ;
les voies Est suivent la ligne du télésiège des Mélèzes décalée de `off` studs (couloir de remontée à plus de 42 studs).
Aucun hasard : la géométrie est entièrement déterminée par les paramètres ci-dessous."""
import json, math, sys, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "ReplicatedStorage", "Config", "Tracks")
LIFT_BOTTOM = (3570, 1925)
LIFT_TOP = (3830, 790)

MELEZE_X = [3420, 3420, 3415, 3395, 3338, 3312, 3348, 3358, 3296, 3240, 3243, 3248, 3220, 3220, 3220]  # trace de bleue_meleze

def lift_x(z):  # abscisse x de la ligne du télésiège à l'altitude de la coordonnée z
    t = (LIFT_BOTTOM[1] - z) / (LIFT_BOTTOM[1] - LIFT_TOP[1])
    return LIFT_BOTTOM[0] + (LIFT_TOP[0] - LIFT_BOTTOM[0]) * t

# w = poids de pente par intervalle (11 intervalles de ~94 studs entre z=770 et z=1800)
TRACKS = [
    dict(id="rouge_panorama", contrast=1.15, file="RougePanorama", name="Panorama des Mélèzes", difficulty="red", sector="melezes", seed=20260411,
         lane=("west", 135), sway=(26, 400, 1.0), halfWidth=32, playable=44,
         w=[0.9, 1.0, 1.25, 1.3, 0.8, 0.7, 1.25, 1.3, 1.0, 0.8, 0.5],
         features=[dict(id="jump1", kind="tabletop", s=520, rampLength=18, tableLength=14, landingLength=28, height=3.2, halfWidth=10, taper=8),
                   dict(id="bump1", kind="bump", s=850, length=24, height=2.4, halfWidth=14, taper=8)],
         zones=[], groomed=True, unmarked=False, scenic=True),
    dict(id="noire_couloir", contrast=1.4, file="NoireCouloir", name="Couloir de l'Aiguille", difficulty="black", sector="aiguille", seed=20260412,
         lane=("east", 750), sway=(26, 400, 1.0), halfWidth=14, playable=26,
         w=[0.5, 0.4, 1.95, 2.05, 0.5, 0.4, 1.9, 2.0, 0.5, 0.4, 0.3],
         features=[dict(id="bump1", kind="bump", s=330, length=18, height=2.0, halfWidth=5, taper=5)],
         zones=[], groomed=False, unmarked=False, narrow=True),
    dict(id="rouge_chamois", contrast=1.1, file="RougeChamois", name="Piste du Chamois", difficulty="red", sector="melezes", seed=20260413,
         lane=("east", 125), sway=(26, 400, 1.0), halfWidth=30, playable=42,
         w=[1.0, 1.1, 1.35, 1.3, 0.9, 0.8, 1.3, 1.35, 1.0, 0.7, 0.4],
         features=[dict(id="jump1", kind="tabletop", s=480, rampLength=18, tableLength=14, landingLength=28, height=3.2, halfWidth=9, taper=8),
                   dict(id="jump2", kind="tabletop", s=900, rampLength=18, tableLength=14, landingLength=28, height=3.0, halfWidth=9, taper=8)],
         zones=[], groomed=True, unmarked=False),
    dict(id="noire_bosses", contrast=1.4, file="NoireBosses", name="Mur des Bosses", difficulty="black", sector="aiguille", seed=20260414,
         lane=("east", 250), sway=(20, 400, 1.0), halfWidth=24, playable=36,
         w=[0.6, 0.5, 2.0, 2.2, 0.6, 0.5, 2.1, 2.2, 0.6, 0.5, 0.3],
         features=[],
         zones=[dict(id="moguls1", kind="moguls", s0=300, s1=450, lat0=-20, lat1=8, roughness=1.6),
                 dict(id="moguls2", kind="moguls", s0=720, s1=860, lat0=-8, lat1=20, roughness=1.6)],
         groomed=False, unmarked=False),
    dict(id="rouge_lac", contrast=1.2, file="RougeLac", name="Descente du Lac", difficulty="red", sector="melezes", seed=20260415,
         lane=("east", 375), sway=(24, 400, 1.0), halfWidth=34, playable=46,
         w=[0.9, 1.0, 1.25, 1.3, 1.0, 0.7, 1.2, 1.3, 1.0, 0.9, 0.5],
         features=[dict(id="bump1", kind="bump", s=420, length=26, height=2.6, halfWidth=16, taper=8),
                   dict(id="jump1", kind="tabletop", s=565, rampLength=18, tableLength=14, landingLength=28, height=3.0, halfWidth=10, taper=8)],
         zones=[], groomed=True, unmarked=False),
    dict(id="freeride_combe", contrast=1.35, file="FreerideCombe", name="Combe Est", difficulty="freeride", sector="face_est", seed=20260416,
         lane=("east", 500), sway=(26, 400, 1.0), halfWidth=44, playable=62,
         w=[0.6, 0.7, 1.9, 2.1, 0.7, 0.6, 1.9, 2.0, 0.7, 0.6, 0.3],
         features=[],
         zones=[dict(id="powder1", kind="deepSnow", s0=240, s1=520, lat0=-30, lat1=6, depth=1.4, intensity=0.8, roughness=1.0),
                 dict(id="rocks1", kind="rocks", s0=640, s1=760, lat0=12, lat1=40, roughness=2.2),
                 dict(id="powder2", kind="deepSnow", s0=820, s1=990, lat0=-6, lat1=30, depth=1.4, intensity=0.8, roughness=1.0)],
         groomed=False, unmarked=True),
    dict(id="freeride_marmottes", contrast=1.5, file="FreerideMarmottes", name="Couloir des Marmottes", difficulty="freeride", sector="face_est", seed=20260417,
         lane=("east", 625), sway=(26, 400, 1.0), halfWidth=36, playable=54,
         w=[0.6, 0.7, 1.9, 2.0, 0.7, 0.6, 1.9, 2.0, 0.7, 0.6, 0.4],
         features=[],
         zones=[dict(id="powder1", kind="deepSnow", s0=300, s1=560, lat0=-26, lat1=4, depth=1.6, intensity=0.9, roughness=1.2),
                 dict(id="rocks1", kind="rocks", s0=700, s1=840, lat0=-34, lat1=-10, roughness=2.4)],
         groomed=False, unmarked=True),
]

N_INT = 11
Z0, Z1 = 770.0, 1800.0
Y_TOP, Y_BOT = 700, 480

def build_trace(t):
    zs = [710.0, 770.0] + [Z0 + (Z1 - Z0) * i / N_INT for i in range(1, N_INT + 1)] + [1860.0, 1910.0]
    raw = t["w"]
    sm = [(raw[max(i - 1, 0)] * 0.25 + raw[i] * 0.5 + raw[min(i + 1, len(raw) - 1)] * 0.25) for i in range(len(raw))]  # pentes adoucies (pas de cassure brutale)
    mean = sum(sm) / len(sm)
    k = t.get("contrast", 1.0)
    sm = [max(0.15, mean + (w - mean) * k) for w in sm]  # contraste : paliers plus plats, murs plus raides
    tw = sum(sm)
    ys = [700, 700]
    acc = 0.0
    for w in sm:
        acc += w
        ys.append(round(Y_TOP - (Y_TOP - Y_BOT) * acc / tw))
    ys += [480, 482]
    amp, lam, phase = t["sway"]
    lane = t["lane"]
    def center(z):
        if lane[0] == "west":
            return 0.0  # voies Ouest : x de bleue_meleze décalé de `off` (mêmes lacets : écart constant de 110 studs)
        return lift_x(max(Z0, min(Z1, z))) + lane[1]
    pts = []
    for i, z in enumerate(zs):
        u = (z - Z0) / (Z1 - Z0)
        env = math.sin(math.pi * max(0.0, min(1.0, u)))  # lacets nuls au départ et à l'arrivée
        if lane[0] == "west":
            x = MELEZE_X[i] - lane[1]
        else:
            x = center(z) + amp * env * math.sin(2 * math.pi * (z - Z0) / lam + phase)
        pts.append((round(x), ys[i], round(z)))
    return pts

def fmt_features(fs):
    out = []
    for f in fs:
        out.append("\t\t{ " + ", ".join(f"{k} = {json.dumps(v)}" for k, v in f.items()) + " },")
    return "\n".join(out)

def fmt_zones(zs):
    out = []
    for z in zs:
        out.append("\t\t{ " + ", ".join(f"{k} = {json.dumps(v)}" for k, v in z.items()) + " },")
    return "\n".join(out)

def luau_name(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')

def write(t, meas):
    pts = build_trace(t)
    m = meas.get(t["id"], {})
    length = m.get("length", 0)
    drop = m.get("drop", 0)
    avg = m.get("avg", 30)
    gold, silver, bronze = m.get("gold", 20), m.get("silver", 30), m.get("bronze", 45)
    pw, play = t["halfWidth"], t["playable"]
    cpw = min(pw + 4, play)
    start_hw = min(16, pw)
    desc = {"red": "piste rouge", "black": "piste noire", "freeride": "itinéraire freeride (hors piste, non balisé, non damé)"}[t["difficulty"]]
    lines = [
        "--!strict",
        f"-- {t['name']} : {desc} du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).",
        "-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).",
        "return {",
        f'\tid = "{t["id"]}",',
        f'\tname = "{luau_name(t["name"])}",',
        f'\tnameKey = "track.{t["id"]}.name",',
        f'\tdifficulty = "{t["difficulty"]}",',
        f'\tsector = "{t["sector"]}",',
        "\tloadAtStart = true,",
        f"\tseed = {t['seed']},",
    ]
    if not t.get("groomed", True):
        lines.append("\tgroomed = false, -- neige non damée")
    if t.get("unmarked"):
        lines.append("\tunmarked = true, -- pas de piquets de bord de piste : seuls l'entrée et les limites sont signalées")
    lines += [
        "",
        f"\tlength = {length}, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)",
        f"\tdrop = {drop},",
        f"\tavgTimeSec = {avg},",
        "",
        "\ttrace = {",
    ]
    for (x, y, z) in pts:
        lines.append(f"\t\t{{ x = {x}, y = {y}, z = {z} }},")
    lines += [
        "\t},",
        f"\tstart = {{ pointIndex = 2, halfWidth = {start_hw} }},",
        f"\tfinish = {{ pointIndex = 13, halfWidth = {pw} }},",
        "",
        "\tbounds = {",
        f"\t\tpisteHalfWidth = {pw},",
        f"\t\tplayableHalfWidth = {play},",
        "\t\tsideBank = 3,",
        "\t\tridgeHeight = 30,",
        "\t\tridgeRamp = 14,",
        '\t\toutOfBounds = "respawnLastCheckpoint",',
        "\t},",
        "",
        "\tminCheckpointGap = 60,",
        "\tcheckpoints = {",
        f'\t\t{{ id = "cp1", s = 300, halfWidth = {cpw} }},',
        f'\t\t{{ id = "cp2", s = 600, halfWidth = {cpw} }},',
        f'\t\t{{ id = "cp3", s = 900, halfWidth = {cpw} }},',
        "\t},",
        "",
        "\tfeatures = {",
        fmt_features(t["features"]),
        "\t},",
        "\tzones = {",
        fmt_zones(t["zones"]),
        "\t},",
        "",
        "\tobjectives = {",
        '\t\t{ id = "finish", kind = "finish" },',
        '\t\t{ id = "allCheckpoints", kind = "checkpoints" },',
        '\t\t{ id = "medal", kind = "time" },',
        "\t},",
        f"\tmedals = {{ gold = {gold}, silver = {silver}, bronze = {bronze} }},",
        '\treward = { key = "descent" },',
        "",
        "\tdecor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },",
        "}",
    ]
    text = "\n".join(l for l in lines if l is not None) + "\n"
    text = text.replace("\n\n\n", "\n\n")
    with open(os.path.join(ROOT, t["file"] + ".luau"), "w", encoding="utf-8") as f:
        f.write(text)

if __name__ == "__main__":
    meas = {}
    if "--measures" in sys.argv:
        meas = json.load(open(sys.argv[sys.argv.index("--measures") + 1], encoding="utf-8"))
    for t in TRACKS:
        write(t, meas)
    print("écrit", len(TRACKS), "pistes")
