# Decor Ski & Snow Battle (Blender bpy headless)
Scripts : `src/make_*.py` (lib `src/lib_ski.py`, `src/bld_lib.py`), textures `src/make_textures_ski.py` -> `roblox/blender/textures/`.
Sorties : `fbx/` (38 FBX, 33 modeles + 5 LOD1 arbres), `apercu/` (rendus Cycles), `MESURES.txt` (mesures apres reimport, `src/measure.py`).
Regenerer : `cd src && python3 make_trees.py` (idem rocks, lift, signs, buildings, stations). Pieces `Nom__RRGGBB[__cle]`, 1 unite = 1 stud, pivot au sol, devant -Y, <= 40 pieces.
Non verifie dans Studio. Sign_*: depth 1 (DecorModels.luau).
