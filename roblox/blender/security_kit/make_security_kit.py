# Modules de securite OPTIONNELS (achetes via l'economie du jeu) : laser, camera, alarme, poste de garde, cloture electrique.
import sys, os
from lib_tex2 import *
import lib_tex2
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
def new(): reset(); lib_tex2._m.clear()
new(); [C("Poteau", "3A3A42", (s * 4.0, 0, 2.6), 0.4, 5.2, "metal", v=10) for s in (-1, 1)]; [B("Emetteur", "C8CCD6", (s * 4.0, 0.5, 3.2), (0.5, 0.5, 0.8), "metal") for s in (-1, 1)]
[B("Laser", "FF2020", (0, 0, z), (7.6, 0.08, 0.08)) for z in (1.0, 2.2, 3.4)]; finish(os.path.join(OUT, "sec_laser_gate.fbx"))
new(); B("Support", "3A3A42", (0, 0.2, 0.3), (0.3, 0.8, 0.3), "metal"); B("Camera", "3A3A42", (0, -0.5, 0.5), (0.7, 1.2, 0.6), "metal"); S("Lentille", "2A6AE0", (0, -1.15, 0.5), 0.22); finish(os.path.join(OUT, "sec_camera.fbx"))
new(); C("Mat", "3A3A42", (0, 0, 1.6), 0.15, 3.2, "metal", v=8); S("Alarme", "FF3030", (0, 0, 3.4), 0.45, (1, 1, 1.2)); finish(os.path.join(OUT, "sec_alarm.fbx"))
new(); B("Garde", "96622C", (0, 0, 2.4), (5, 5, 4.8), "bois"); B("GardeToit", "C46E50", (0, 0, 5.2), (6.2, 6.2, 0.5), "tuile"); B("Vitre", "9CC8E8", (0, -2.55, 3.0), (2.4, 0.1, 1.6)); C("SlotMob", "FF0000", (0, -3.5, 0.05), 0.9, 0.1, v=12); finish(os.path.join(OUT, "sec_guard_post.fbx"))
new(); [C("Poteau", "6E4C2E", (x, 0, 1.4), 0.3, 2.8, "ecorce", v=8) for x in (-2, 2)]; [B("FilElectrique", "FFE040", (0, 0, z), (4.0, 0.06, 0.06)) for z in (1.0, 1.8, 2.6)]; [S("Isolant", "FFFFFF", (x, -0.3, 2.0), 0.15) for x in (-2, 2)]; finish(os.path.join(OUT, "sec_electric_fence.fbx"))
