# Préparation Blender (scripts batch)

Les modèles 3D viennent des scripts `blender/make_*.py` (requièrent `bpy`, dépendent de `scripts/blender_lib.py` ou de `blender/rodeo_kit.py`) et de `tools/blender/make_islands_v1.py` (îles 3 à 5). Chaque script indique son usage en en-tête, par exemple :

`blender --background --python blender/make_structures.py -- <dossier_sortie> [modele ...]`

- `make_structures.py` : bateau (3 étapes), enclos, canon.
- `make_animals.py`, `make_lion_map.py`, `make_jungle_v1.py`, `make_desert_v1.py`, `make_canyon_v1.py`, `make_snow_v1.py`, `tools/blender/make_islands_v1.py` : animaux et carte de l'île 1.
- `make_visitors_decor.py` : visiteurs, décor de savane.
- Téléversement : `blender/upload_models.py` (îles 1 et 2) et `tools/blender/upload_islands.py` (îles 3 à 5) ; ids d'assets dans `art/out/assets_ids*.json`.
Blender n'est pas installé dans l'environnement de travail courant.
