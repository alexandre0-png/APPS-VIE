# Visuels de publication Roblox du Rodeo (icone 512, miniatures 1920x1080) composes avec les FBX approuves.
# Usage : /tmp/bpyenv/bin/python blender/v8_publication.py <dossier_brut> [scene ...]
#   PUB_PCT=25 (apercu rapide), PUB_SAMPLES=48. Le ciel, le logo et la mise au format sont poses ensuite par
#   blender/v8_publication_post.py (Pillow). Rien n'est televerse.
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v8_kit_publication import (  # noqa: E402
    box,
    deck_z,
    dust,
    ground,
    hex_lin,
    lasso,
    load,
    render,
    reset,
    rider,
    setup,
    sphere,
    variant_recolor,
)

GRASS = hex_lin("B9C46A")
PEN_FLOOR = 1.5  # hauteur du sol des habitats (objet « Dessus » des FBX pen_*), echelle 1
TRACK = hex_lin("D9B77C")


def savanna_set(seed=3, length=260, width=7.0, trees=26, rocks=18, x_span=60):
    rnd = random.Random(seed)
    ground(GRASS)
    box((0, 60, 0.02), (width * 2, length, 0.04), TRACK)
    for i in range(trees):
        side = -1 if i % 2 == 0 else 1
        x = side * rnd.uniform(width + 3, x_span)
        y = rnd.uniform(-20, length - 40)
        load(rnd.choice(["decor/decor_acacia_a", "decor/decor_acacia_b", "decor/decor_baobab"]), (x, y, 0),
             rnd.uniform(0, 360), rnd.uniform(0.45, 0.7))
    for i in range(rocks):
        side = -1 if i % 2 == 0 else 1
        x = side * rnd.uniform(width + 1.0, x_span * 0.7)
        y = rnd.uniform(-15, length - 40)
        load(rnd.choice(["decor/decor_rock_small", "decor/decor_rock_big", "decor/decor_termite_m", "decor/decor_bush",
                         "decor/decor_grass_tuft", "decor/decor_termite_s"]), (x, y, 0), rnd.uniform(0, 360),
             rnd.uniform(0.5, 0.9))


# 1. Bateau-zoo et ses habitats en trois-quarts -------------------------------------------------------------------------
def scene_bateau(out):
    reset()
    load("bateau/boat_s3", (0, 0, 0), 0, 1.0)
    rnd = random.Random(5)
    pens = ["pen_savanna_3", "pen_plains_2", "pen_lake_2", "pen_jungle_2", "pen_ruins_2", "pen_arctic_2",
            "pen_meadow_2", "pen_mountain_2", "pen_savanna_2", "pen_taiga_2"]
    animals = ["animal_buffalo", "animal_zebra", "animal_hippo", "animal_gorilla", "animal_lion", "animal_rhino",
               "animal_giraffe", "animal_ostrich", "animal_elephant", "animal_tiger"]
    # pont : 16 studs de large (x -8 a 8), de y -9 (proue) a y 40 (maison) ; 2 colonnes x 5 rangees d'habitats
    k = 0
    for y in (0.0, 7.6, 15.2, 22.8, 30.4):
        for x in (-4.0, 4.0):
            load("decor/" + pens[k], (x, y, 0.0), 0, 0.66)
            za = PEN_FLOOR * 0.66
            name = animals[k]
            load("animaux_base/" + name, (x + 0.5, y - 0.5, za), rnd.uniform(150, 220),
                 0.95 if name not in ("animal_elephant", "animal_giraffe") else 0.75)
            k += 1
    for rel, p, sc in [
        ("bateau/islet_grass", (-30, 44, -10), 3.0), ("bateau/islet_sand", (27, -4, -14), 2.4),
        ("bateau/farship_a", (30, 50, 8), 2.0), ("bateau/cloud_c", (-14, -20, -14), 2.4),
    ]:
        load(rel, p, rnd.uniform(0, 360), sc)
    setup(cam_loc=(34, -22, 30), target=(0, 15, -1), lens=36, sun_rot=(42, 8, 30), sun_e=4.0)
    return render(os.path.join(out, "bateau.png"))


# 2. Course : buffle monte + zebre sur la piste de savane ---------------------------------------------------------------
def scene_course(out):
    reset()
    savanna_set(seed=3)
    load("animaux_base/animal_buffalo", (0, 0, 0), 0, 1.4)
    rider((0, 0.25, 1.55), 0, 0.62)
    lasso((-0.75, 0.25, 3.85), 0.6)
    load("animaux_base/animal_zebra", (4.2, -3.2, 0), -8, 1.4)
    load("animaux_base/animal_zebra", (-4.5, 6.0, 0), 6, 1.35)
    load("animaux_base/animal_buffalo", (-2.6, 14, 0), 4, 1.35)
    load("animaux_base/animal_giraffe", (5.5, 22, 0), -5, 1.3)
    dust((0, 2.4, 0.2), n=7, spread=1.2, size=0.42, seed=2)
    dust((4.2, -0.8, 0.2), n=5, spread=1.0, size=0.38, seed=4)
    dust((-4.5, 8.4, 0.2), n=5, spread=1.0, size=0.38, seed=6)
    setup(cam_loc=(-6.4, -10.5, 3.6), target=(0.8, 2.0, 1.9), lens=32, sun_rot=(52, 0, -40), sun_e=4.4)
    return render(os.path.join(out, "course.png"))


# 3. L'elephant (heros) ------------------------------------------------------------------------------------------------
def scene_elephant(out):
    reset()
    savanna_set(seed=11, trees=30)
    load("animaux_base/animal_elephant", (0, 0, 0), 28, 2.0)
    load("animaux_base/animal_elephant", (-7, 12, 0), 10, 1.2)
    load("animaux_base/animal_zebra", (6, 9, 0), -20, 1.3)
    load("decor/decor_baobab", (11, 20, 0), 30, 0.7)
    dust((0.5, 3.0, 0.2), n=6, spread=1.6, size=0.6, seed=9)
    setup(cam_loc=(-6.5, -13.5, 3.0), target=(0.6, 1.5, 2.6), lens=32, sun_rot=(58, 0, -55), sun_e=4.6,
          sun_col=(1.0, 0.8, 0.58))
    return render(os.path.join(out, "elephant.png"))


# 4. Le zoo plein de variantes -------------------------------------------------------------------------------------------
VARIANTS = [
    # (fichier, recolorations Variants.lua, fichier d'habitat)
    ("animal_buffalo", {"6E5038": (226, 176, 48), "5C4230": (226, 176, 48), "54402F": (255, 224, 110)}, "pen_savanna_3"),
    ("animal_zebra", {"EEEBE0": (250, 250, 255), "26221F": (200, 70, 230)}, "pen_plains_3"),
    ("animal_elephant", {"8E8F96": (235, 170, 185), "6E6F77": (190, 100, 125), "7A7B83": (190, 100, 125)}, "pen_lake_3"),
    ("animal_lion", {"DCA44A": (235, 70, 40), "8C4E1E": (255, 200, 60), "A9622A": (255, 200, 60)}, "pen_ruins_3"),
    ("animal_tiger", {"EC8A2E": (235, 185, 80), "231C18": (120, 75, 30)}, "pen_jungle_3"),
    ("animal_buffalo", {"6E5038": (190, 225, 245), "5C4230": (190, 225, 245), "54402F": (110, 160, 210)}, "pen_arctic_3"),
    ("animal_zebra", {"EEEBE0": (40, 45, 60), "26221F": (70, 230, 240)}, "pen_meadow_3"),
    ("animal_rhino", None, "pen_mountain_3"),
    ("animal_giraffe", None, "pen_savanna_2"),
]


def scene_zoo(out):
    reset()
    ground(hex_lin("8FBF5E"))
    step = 12.5
    for i, (name, rec, pen) in enumerate(VARIANTS):
        cx = (i % 3 - 1) * step
        cy = (i // 3) * step
        load("decor/" + pen, (cx, cy, 0), 0, 1.0)
        ax, ay = cx + 0.8, cy - 1.6
        z = PEN_FLOOR  # sol des habitats (dessus a 1,5 studs dans les FBX d'habitat)
        load("animaux_base/" + name, (ax, ay, z), 205, 1.5, recolor=variant_recolor(rec) if rec else None)
    # allees
    box((0, 12.5, 0.03), (40, 2.0, 0.06), hex_lin("E3CFA0"))
    box((-6.25, 12.5, 0.03), (2.0, 40, 0.06), hex_lin("E3CFA0"))
    box((6.25, 12.5, 0.03), (2.0, 40, 0.06), hex_lin("E3CFA0"))
    setup(cam_loc=(-22, -20, 25), target=(0, 11, 0), lens=35, sun_rot=(48, 0, -30), sun_e=4.2)
    return render(os.path.join(out, "zoo.png"))


# 5. Carte : les 5 iles (le reste est pose par le post-traitement : chemin, pictos d'ile) ------------------------------
ISLES = [("bateau/islet_sand", (-26, 0, -3)), ("bateau/islet_grass", (-13, 9, 1)), ("bateau/islet_ice", (0, -2, -1)),
         ("bateau/islet_ice", (13, 9, 1)), ("bateau/islet_water", (26, -1, -2))]


def scene_carte(out):
    reset()
    for i, (rel, p) in enumerate(ISLES):
        load(rel, p, 20 + i * 37, 2.9)
    cam = setup(cam_loc=(0, -70, 30), target=(0, 3, 8), lens=34, sun_rot=(50, 0, -25), sun_e=4.0)
    # position a l'ecran du sommet de chaque ile (0-1, origine en haut a gauche) pour le chemin et les pictos
    import json

    import bpy
    from bpy_extras.object_utils import world_to_camera_view
    from mathutils import Vector

    bpy.context.view_layer.update()
    pts = []
    for _, p in ISLES:
        v = world_to_camera_view(bpy.context.scene, cam, Vector((p[0], p[1], p[2] + 3.7 * 2.9)))
        pts.append([round(v.x, 4), round(1 - v.y, 4)])
    with open(os.path.join(out, "carte.json"), "w") as f:
        json.dump(pts, f)
    return render(os.path.join(out, "carte.png"))


# 6. Le lion (boss de la savane) ----------------------------------------------------------------------------------------
def scene_lion(out):
    reset()
    savanna_set(seed=21, trees=18, rocks=30, x_span=40)
    load("decor/decor_rock_big", (0.2, 0.6, 0), 0, 0.9)
    load("animaux_base/animal_lion", (0, 0, deck_z(0.0, 0.0, 30.0) - 0.15), 22, 2.0)
    load("decor/decor_rock_small", (4.0, -2.5, 0), 20, 1.2)
    load("decor/decor_acacia_a", (8, 12, 0), 40, 0.8)
    setup(cam_loc=(-6.5, -13.0, 1.6), target=(0.4, 0.8, 3.2), lens=34, sun_rot=(62, 0, -70), sun_e=4.6,
          sun_col=(1.0, 0.76, 0.52))
    return render(os.path.join(out, "lion.png"))


# 7. La jungle ----------------------------------------------------------------------------------------------------------
def scene_jungle(out):
    reset()
    rnd = random.Random(31)
    ground(hex_lin("4F9A3A"))
    box((0, 60, 0.02), (11, 240, 0.04), hex_lin("B59A62"))
    for i in range(90):
        side = -1 if i % 2 == 0 else 1
        x = side * rnd.uniform(6.5, 40)
        y = rnd.uniform(-10, 150)
        load(rnd.choice(["decor/decor_palm", "decor/decor_palm", "decor/decor_bush", "decor/decor_acacia_b"]),
             (x, y, 0), rnd.uniform(0, 360), rnd.uniform(0.5, 0.85))
    load("animaux_base/animal_gorilla", (-1.2, 0, 0), 12, 1.7)
    load("animaux_base/animal_tiger", (3.4, 4.5, 0), -15, 1.6)
    load("animaux_base/animal_hippo", (-4.0, 11, 0), 5, 1.5)
    load("decor/decor_rock_big", (6.5, 1.0, 0), 30, 0.6)
    load("animaux_autres/animal_toucan", (6.5, 1.0, deck_z(6.5, 1.0, 30.0) - 0.1), 40, 1.3)
    load("animaux_autres/animal_parrot", (-6.0, 4.0, 0.0), 20, 1.3)
    dust((-1.2, 2.0, 0.2), n=5, spread=1.0, size=0.4, col="B6A06A", seed=3)
    setup(cam_loc=(-7.0, -13.5, 4.2), target=(0.5, 3.0, 1.8), lens=32, sun_rot=(55, 0, -35), sun_e=4.0,
          sun_col=(1.0, 0.88, 0.7))
    return render(os.path.join(out, "jungle.png"))


# 8. Fond du logo plein cadre : troupeau en ruee, vu de face (le logo est pose au post-traitement) ---------------------
def scene_logo(out):
    reset()
    savanna_set(seed=41, trees=30, rocks=20)
    rnd = random.Random(8)
    herd = ["animal_buffalo", "animal_zebra", "animal_buffalo", "animal_elephant", "animal_zebra", "animal_giraffe",
            "animal_rhino", "animal_ostrich", "animal_buffalo"]
    for i, name in enumerate(herd):
        x = (i % 5 - 2) * 3.4 + rnd.uniform(-0.6, 0.6)
        y = (i // 5) * 6 + rnd.uniform(0, 2.0)
        load("animaux_base/" + name, (x, y, 0), rnd.uniform(-8, 8), 1.4)
        dust((x, y + 2.0, 0.2), n=4, spread=1.1, size=0.4, seed=i)
    setup(cam_loc=(0, -17, 2.4), target=(0, 4, 2.2), lens=30, sun_rot=(55, 0, -30), sun_e=4.2)
    return render(os.path.join(out, "logo_fond.png"))


# Icone 512 : un buffle de face (le logo est pose au post-traitement) --------------------------------------------------
def scene_icone(out):
    reset()
    ground(GRASS)
    load("animaux_base/animal_buffalo", (0, 0, 0), 24, 1.0)
    rider((0.05, 0.2, 1.08), 24, 0.45)
    dust((0, 1.6, 0.1), n=6, spread=0.9, size=0.3, seed=12)
    setup(res=(1024, 1024), cam_loc=(-3.1, -8.0, 0.95), target=(0.0, 0.0, -0.75), lens=50, sun_rot=(50, 0, -35),
          sun_e=4.4)
    return render(os.path.join(out, "icone.png"))


SCENES = {
    "bateau": scene_bateau,
    "course": scene_course,
    "elephant": scene_elephant,
    "zoo": scene_zoo,
    "carte": scene_carte,
    "lion": scene_lion,
    "jungle": scene_jungle,
    "logo": scene_logo,
    "icone": scene_icone,
}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    names = sys.argv[2:] or list(SCENES)
    for n in names:
        print("[pub] scene", n, "->", SCENES[n](out))
