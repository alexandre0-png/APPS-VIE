#!/usr/bin/env python3
# Genere src/ReplicatedStorage/WildRush/VariantPalettes.lua (donnees pures) a partir des palettes de variantes ecrites par
# blender/v5_animaux_base.py (art/out/animaux_base/manifest_animaux_base.json) et blender/v5_animaux_felins.py
# (art/out/animaux_felins/manifest_animaux_felins.json ; Variants.lua n'y a encore que la variante Base).
# Format : Palettes[Espece][CleVariante] = { ["HEXBASE"] = "HEXVARIANTE", ... } (seules les couleurs qui changent).
# Usage : python3 tools/blender/gen_variant_palettes.py
import json, os

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MANS = [os.path.join(ROOT, "art", "out", "animaux_base", "manifest_animaux_base.json"),
        os.path.join(ROOT, "art", "out", "animaux_felins", "manifest_animaux_felins.json")]
OUT = os.path.join(ROOT, "src", "ReplicatedStorage", "WildRush", "VariantPalettes.lua")
SPECIES = {"buffalo": "Buffalo", "zebra": "Zebra", "elephant": "Elephant", "giraffe": "Giraffe", "lion": "Lion",
           "rhino": "Rhino", "hippo": "Hippo", "ostrich": "Ostrich", "crocodile": "Crocodile", "gorilla": "Gorilla",
           "tiger": "Tiger", "leopard": "Leopard", "hyena": "Hyena", "cheetah": "Cheetah"}

man = {}
for path in MANS:
    man.update(json.load(open(path)))
lines = [
    "-- VariantPalettes : DONNEES GENEREES par tools/blender/gen_variant_palettes.py (ne pas editer a la main).",
    "-- Sources : art/out/animaux_base/manifest_animaux_base.json et art/out/animaux_felins/manifest_animaux_felins.json",
    "-- (palettes de blender/v5_animaux_base.py et v5_animaux_felins.py, couleurs de",
    "-- Variants.lua). Palettes[Espece][CleVariante] = { [hexBase] = hexVariante } : seules les couleurs qui changent.",
    "-- Lu par VariantPalette.apply (recoloration par piece des modeles approuves, voir VariantPalette.lua).",
    "return {",
]
for mid in sorted(man):
    sp = SPECIES.get(mid.replace("animal_", ""))
    pal = man[mid].get("palettes") or {}
    if not sp or not pal:
        continue
    lines.append("\t%s = {" % sp)
    for key in sorted(pal):
        changes = {a: b for a, b in pal[key].items() if a != b}
        if not changes:
            lines.append("\t\t%s = {}," % key)
            continue
        lines.append("\t\t%s = {" % key)
        for a in sorted(changes):
            lines.append('\t\t\t["%s"] = "%s",' % (a, changes[a]))
        lines.append("\t\t},")
    lines.append("\t},")
lines.append("}")
open(OUT, "w").write("\n".join(lines) + "\n")
print("ecrit", OUT)
