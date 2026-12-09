# Chipe-Oeufs B3 : kiosque central. 1 unite = 1 stud, pivot = centre du socle au sol, PanneauBoutique vers -Y (Blender) = -Z Roblox.
import sys, os, math
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
reset()
cyl("Socle", "B0A082", (0, 0, 0.4), 7.7, 0.8, v=32)
# toit repris des dimensions du repli procedural (Kiosk.lua:264-273)
for i, (x, y) in enumerate([(5.4, 5.4), (-5.4, 5.4), (5.4, -5.4), (-5.4, -5.4)]):
    box("Pilier", "E2D6BE", (x, y, 0.8 + 4.3), (0.9, 0.9, 8.6))
cyl("Toit", "C46E50", (0, 0, 9.5), 7.2, 0.7, v=32)
cyl("ToitHaut", "B06046", (0, 0, 10.5), 4.2, 1.3, v=24)
sph("Pointe", "FFD678", (0, 0, 12.0), 0.75, seg=12, rings=8)
# centre refait : piedestal, grand oeuf dore, anneau, lueur
cyl("Piedestal", "C4B494", (0, 0, 1.9), 2.0, 2.2, v=24)
cyl("PiedestalHaut", "B0A082", (0, 0, 3.05), 2.3, 0.15, v=24)
sph("OeufCentre", "FFCD46", (0, 0, 4.55), 1.0, (0.95, 0.95, 1.5), seg=20, rings=14)
torus("Anneau", "C8CCD6", (0, 0, 4.7), 1.9, 0.12)
sph("Lueur", "FFE9A8", (0, 0, 6.9), 0.45, seg=10, rings=7)
# 4 comptoirs arrondis + panneaux plans tournes vers l'exterieur
for nom, (dx, dy) in [("Boutique", (0, -1)), ("Calendrier", (1, 0)), ("Proba", (0, 1)), ("Classement", (-1, 0))]:
    R = 5.9
    cyl("Comptoir", "96622C", (dx * R, dy * R, 0.8 + 0.9), 1.7, 1.8, v=20)
    cyl("ComptoirDessus", "C4B494", (dx * R, dy * R, 0.8 + 1.85), 1.8, 0.15, v=20)
    size = (5, 0.4, 3.2) if dx == 0 else (0.4, 5, 3.2)
    box("Panneau" + nom, "3A2C24", (dx * 5.2, dy * 5.2, 0.8 + 4.4), size)
n, t = export(os.path.join(OUT, "hub_kiosk.fbx"))
print("PARTS", n, "TRIS", t)
