# Rodeo, lot « graphismes2 » (passe graphique des courses) : 5 petits modeles de decor de course (famille Decor,
# <= 8 pieces apres fusion par couleur), avec repli procedural dans Scenery.lua (memes emprises : la recette reserve la
# place du modele, tests/graphismes2.luau).
#   decor_flower_tuft   (FlowerTuft, plan 1)  : touffe d'herbe fleurie (Savane, Jungle, Olympe, Grande Muraille)
#   decor_rock_back     (BackRock, sommets)   : rocher de fond en strates, chapeau de mousse (Olympe, Grande Muraille)
#   decor_rock_snow     (BackRock, sommets)   : granit en strates enneige (Montagnes glacees, Terrains polaires)
#   decor_ice_crystal   (IceSpike)            : cristaux de glace (Montagnes glacees, Terrains polaires)
#   decor_column_broken (BrokenColumn)        : colonne brisee et tambour tombe (Olympe)
# Usage : /tmp/bpyenv/bin/python blender/v5_graphismes2.py art/out/graphismes2 --preview art/out/preview/graphismes2
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_decor import *
from v5_kit_decor import _disc

MOSS_D = "5F8A3A"
GRANITE, GRANITE_D, GRANITE_L = "7E8798", "626B7C", "A3ABB9"
STRATA_A, STRATA_B, STRATA_C = "B8AC94", "D6CCB4", "9A8E78"
FLOWER_Y, FLOWER_W, FLOWER_P = "FFD23F", "FBF6EA", "F07AA8"


@model("decor_flower_tuft", kind="FlowerTuft", biome="Any", target=1.2)
def _():
    # brins d'herbe (deux tons) et trois fleurs voxel sur tiges : lisible a 200 studs comme une tache claire et gaie
    tuft(0, 0, 0.95, c1=GRASS_D, c2=GRASS_L)
    tuft(0.42, -0.3, 0.7, c1=GRASS_L, c2=GRASS_D)
    for dx, dy, h, c in ((0.38, 0.22, 0.95, FLOWER_Y), (-0.4, -0.18, 0.85, FLOWER_W), (0.05, -0.45, 0.75, FLOWER_P)):
        boxb("Tige", GRASS_D, dx, dy, 0, 0.08, 0.08, h, bev=0.0)
        boxb("Fleur", c, dx, dy, h, 0.34, 0.34, 0.2, bev=0.3)
        boxb("Coeur", FLOWER_Y if c != FLOWER_Y else ORANGE, dx, dy, h + 0.2, 0.14, 0.14, 0.06, bev=0.0)


def strata_rock(c1, c2, c3, cap, cap2, snow=False):
    """Rocher de fond en strates decalees (gradins voxel), chapeau de mousse ou de neige."""
    # strates decalees d'un cote a l'autre (silhouette irreguliere, pas une piece montee), aiguille laterale
    rock("Strate", c1, (0, 0, 0), (5.6, 5.2, 2.4), seed=31, jit=0.06)
    boxb("StrateClaire", c2, -0.5, 0.4, 2.2, 4.4, 4.0, 1.8, bev=0.14)
    boxb("Strate", c3, 0.35, -0.15, 4.0, 3.8, 3.6, 2.6, bev=0.12)
    boxb("StrateClaire", c2, -0.25, 0.45, 6.6, 2.9, 2.7, 1.5, bev=0.14)
    boxb("Strate", c1, 0.1, 0.2, 8.1, 2.3, 2.2, 1.1, bev=0.14)
    rock("Aiguille", c3, (2.15, 0.9, 2.1), (1.1, 1.5, 2.6), seed=33, jit=0.08)
    # chapeau et rebords (mousse ou neige) poses sur les marches exposees : bords eclaires, lisibles de loin
    boxb("Chapeau", cap, 0.1, 0.2, 9.2, 2.6, 2.5, 0.7 if snow else 0.55, bev=0.35)
    boxb("Rebord", cap2, 0.0, -2.05, 2.25, 3.2, 0.9, 0.35, bev=0.35)
    boxb("Rebord", cap2, 1.55, -0.4, 4.0, 0.9, 2.2, 0.3, bev=0.35)
    boxb("Rebord", cap2, -1.2, -0.95, 6.6, 1.1, 0.9, 0.3, bev=0.35)
    if snow:
        boxb("Rebord", cap2, -2.0, 1.2, 4.0, 0.9, 1.6, 0.3, bev=0.35)
        boxb("Rebord", cap2, 2.15, 0.9, 4.7, 1.1, 1.4, 0.3, bev=0.35)


@model("decor_rock_back", kind="BackRock", biome="Olympus", target=10.4)
def _(): strata_rock(STRATA_A, STRATA_B, STRATA_C, MOSS, MOSS_D)


@model("decor_rock_snow", kind="BackRock", biome="Glacier", target=10.4)
def _(): strata_rock(GRANITE, GRANITE_L, GRANITE_D, SNOW, SNOW, snow=True)


@model("decor_ice_crystal", kind="IceSpike", biome="Glacier", target=8.0)
def _():
    # socle de neige, grand cristal hexagonal pointe, deux cristaux inclines (glace claire / profonde)
    _disc("Neige", SNOW, 0, 0, 1.9, 1.7, 0, 0.35, sides=10)
    for (x, y, r, h, tilt, c) in ((0, 0, 0.75, 6.2, (0, 0, 0), ICE), (0.95, 0.5, 0.55, 4.0, (0.0, 0.28, 0.4), ICE_D),
                                  (-0.85, -0.45, 0.5, 3.4, (0.25, -0.3, 0.0), "C8E8F8"), (0.3, -0.95, 0.4, 2.4, (-0.3, 0.1, 0.0), ICE_D)):
        body = h * 0.8
        o = cyl("Cristal", c, (0, 0, body / 2), r, body, sides=6, bev=0.0)
        p = cone("Pointe", c, (0, 0, body + h * 0.1), r, h * 0.2, sides=6)
        for ob in (o, p):
            ob.data.transform(Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[1], 4, "Y"))
            ob.data.transform(Matrix.Translation((x, y, 0.2)))


@model("decor_column_broken", kind="BrokenColumn", biome="Olympus", target=7.5)
def _():
    boxb("Socle", STONE_D, 0, 0, 0, 3.8, 3.8, 0.8, bev=0.15)
    boxb("Socle", STONE, 0, 0, 0.8, 3.2, 3.2, 0.4, bev=0.15)
    cyl("Colonne", STONE, (0, 0, 1.2 + 2.6), 1.15, 5.2, sides=10, bev=0.04)
    # cassure : eclats irreguliers au sommet (blocs inclines) et cannelures sombres
    boxb("Eclat", STONE, 0.3, 0.2, 6.4, 1.3, 1.1, 0.9, rot=(0.25, 0.15, 0.3), bev=0.15)
    boxb("Eclat", STONE_D, -0.45, -0.3, 6.3, 0.9, 0.8, 0.6, rot=(-0.2, 0.3, 0.1), bev=0.15)
    for k in range(5):
        a = k * 2 * math.pi / 5
        boxb("Cannelure", STONE_D, math.cos(a) * 1.12, math.sin(a) * 1.12, 1.4, 0.12, 0.12, 4.6, rot=(0, 0, a), bev=0.0)
    # tambour tombe et mousse
    cyl("Tambour", STONE, (2.0, 1.25, 0.65), 0.65, 1.3, sides=10, rot=(math.pi / 2, 0, 0.4), bev=0.05)
    boxb("Mousse", MOSS, -1.1, 1.0, 1.2, 1.2, 1.0, 0.22, bev=0.4)
    boxb("Mousse", MOSS, 1.2, -1.05, 1.2, 0.9, 0.9, 0.22, bev=0.4)
    boxb("Mousse", MOSS, 0.2, 0.1, 6.75, 0.8, 0.7, 0.18, bev=0.4)


finish("graphismes2")
