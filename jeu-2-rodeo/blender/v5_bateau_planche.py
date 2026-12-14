# Planche contact du lot « bateau » (rendus deja produits par v5_bateau.py) -> art/out/preview/bateau/bateau_planche.png
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_bateau import sheet

D = sys.argv[1] if len(sys.argv) > 1 else "art/out/preview/bateau"
names = [
    "boat_s1_jeu", "boat_s2_jeu", "boat_s3_jeu", "boat_s2_proue", "boat_s3_profil",
    "launch_cannon_3q", "launch_cannon_profil", "launch_cannon_arriere", "farship_a_3q", "farship_b_3q",
    "farship_c_3q", "islet_sand_3q", "islet_grass_3q", "islet_ice_3q", "islet_water_3q",
]
sheet([os.path.join(D, n + ".png") for n in names if os.path.exists(os.path.join(D, n + ".png"))], os.path.join(D, "bateau_planche.png"), cols=5)
print("ok")
