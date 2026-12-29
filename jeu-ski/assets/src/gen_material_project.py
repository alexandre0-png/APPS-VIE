#!/usr/bin/env python3
"""Génère MaterialService et ReplicatedStorage.TreeSurfaces dans default.project.json (docs/REALISME.md).

Source : src/ReplicatedStorage/Config/Materials.luau (catalogue des variantes) et assets/textures_pbr/ids.json (ids des cartes
téléversées par pbr_upload_ski.py). Les cartes d'une MaterialVariant ne sont pas scriptables en jeu (PluginSecurity) : seul le
fichier de place peut les porter. À relancer après toute modification du catalogue ou un nouveau téléversement.

Usage (depuis jeu-ski/) : python3 assets/src/gen_material_project.py [--check]
  --check : n'écrit rien, sort en erreur si le projet n'est pas à jour.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "src/ReplicatedStorage/Config/Materials.luau"
IDS = ROOT / "assets/textures_pbr/ids.json"
PROJECT = ROOT / "default.project.json"

ENTRY = re.compile(r"^\s*(Ski_\w+)\s*=\s*\{(.*)\},?\s*$")


def catalog():
    out = {}
    inside = False
    for line in CATALOG.read_text(encoding="utf-8").splitlines():
        if line.startswith("Materials.Variants"):
            inside = True
            continue
        if inside and line.startswith("}"):
            break
        m = ENTRY.match(line) if inside else None
        if not m:
            continue
        body = m.group(2)
        field = lambda k: re.search(k + r'\s*=\s*("?)([\w.]+)\1', body)
        out[m.group(1)] = {
            "base": field("base").group(2),
            "texture": field("texture").group(2),
            "tile": float(field("tile").group(2)),
            "organic": field("organic").group(2) == "true",
            "metal": bool(field("metal")) and field("metal").group(2) == "true",
        }
    if not out:
        sys.exit("catalogue vide : format de Config/Materials.luau inattendu")
    return out


def asset(name):
    e = json.loads(IDS.read_text()).get(name)
    if not e or not e.get("id"):
        sys.exit(f"carte non téléversée : {name} (relancer pbr_upload_ski.py)")
    return f"rbxassetid://{e['id']}"


def surfaces():
    """SurfaceAppearance des branches (Materials.Surfaces) : même règle que les variantes, cartes portées par le fichier de place."""
    block = re.search(r"^Materials\.Surfaces = \{\n(.*?)^\}", CATALOG.read_text(encoding="utf-8"), re.M | re.S)
    node = {"$className": "Folder"}
    for name, tex, alpha in re.findall(r'^\s*(Ski_\w+) = \{ texture = "(\w+)", alpha = "(\w+)" \},$', block.group(1), re.M):
        node[name] = {"$className": "SurfaceAppearance", "$properties": {"AlphaMode": alpha, "ColorMap": asset(tex + "_albedo"), "NormalMap": asset(tex + "_normal"), "RoughnessMap": asset(tex + "_roughness")}}
    if len(node) == 1:
        sys.exit("Materials.Surfaces vide : format inattendu")
    return node


def tree():
    node = {"$className": "MaterialService"}
    for name, v in sorted(catalog().items()):
        props = {
            "BaseMaterial": v["base"],
            "ColorMap": asset(v["texture"] + "_albedo"),
            "NormalMap": asset(v["texture"] + "_normal"),
            "RoughnessMap": asset(v["texture"] + "_roughness"),
            "StudsPerTile": int(v["tile"]) if v["tile"] == int(v["tile"]) else v["tile"],
            "MaterialPattern": "Organic" if v["organic"] else "Regular",
        }
        if v["metal"]:
            props["MetalnessMap"] = asset(v["texture"] + "_metalness")
        node[name] = {"$className": "MaterialVariant", "$properties": props}
    return node


def main():
    project = json.loads(PROJECT.read_text(encoding="utf-8"))
    new, surf = tree(), surfaces()
    if "--check" in sys.argv:
        if project["tree"].get("MaterialService") != new or project["tree"]["ReplicatedStorage"].get("TreeSurfaces") != surf:
            sys.exit("default.project.json : MaterialService ou TreeSurfaces pas à jour (python3 assets/src/gen_material_project.py)")
        print(f"MaterialService à jour : {len(new) - 1} variantes")
        return
    project["tree"]["MaterialService"] = new
    project["tree"]["ReplicatedStorage"]["TreeSurfaces"] = surf
    PROJECT.write_text(json.dumps(project, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"MaterialService écrit : {len(new) - 1} variantes")


if __name__ == "__main__":
    main()
