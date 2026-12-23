#!/usr/bin/env python3
"""Écrit le bloc Ambiences.SkyTextures de Config/Ambiences.luau à partir de assets/sky/ids.json (docs/REALISME.md).
Le bloc est délimité par les repères `-- <ciels>` et `-- </ciels>`. Usage (depuis jeu-ski/) : python3 assets/src/gen_sky_config.py [--check]
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "src/ReplicatedStorage/Config/Ambiences.luau"
IDS = ROOT / "assets/sky/ids.json"
AMBIENCES = ["day", "high_altitude", "sunset", "night", "fog", "snowfall"]
FACES = ["Bk", "Dn", "Ft", "Lf", "Rt", "Up"]

ids = json.loads(IDS.read_text())
lines = ["-- <ciels> (généré par assets/src/gen_sky_config.py, ne pas modifier à la main)", "Ambiences.SkyTextures = {"]
for a in AMBIENCES:
    parts = []
    for f in FACES:
        e = ids.get(f"{a}_{f}")
        if not e or not e.get("id"):
            sys.exit(f"face non téléversée : {a}_{f}")
        parts.append(f'Skybox{f} = "rbxassetid://{e["id"]}"')
    lines.append("\t" + a + " = {\n\t\t" + ",\n\t\t".join(parts) + ",\n\t},")
lines += ["}", "-- </ciels>"]
block = "\n".join(lines)
src = CONFIG.read_text(encoding="utf-8")
if "-- <ciels>" in src:
    new = re.sub(r"-- <ciels>.*?-- </ciels>", lambda _: block, src, flags=re.S)
else:
    new = src.replace("Ambiences.SkyTextures = {}", block, 1)
if new == src and "-- <ciels>" not in src:
    sys.exit("repère introuvable dans Config/Ambiences.luau")
if "--check" in sys.argv:
    sys.exit(0 if new == src else "Config/Ambiences.luau : SkyTextures pas à jour")
CONFIG.write_text(new, encoding="utf-8")
print("SkyTextures écrit :", len(AMBIENCES), "ambiances")
