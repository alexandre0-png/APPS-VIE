# Préparation Blender (scripts batch)

Lancer un builder en mode batch : `blender --background --python blender/build_boat.py -- --out art/out/models/bateau_base_v1.fbx`
Les builders ne sont pas encore écrits : chaque entrée de art/MANIFEST.json indique son fichier cible. Blender n'est pas installé dans l'environnement actuel.
Le script existant `blender/make_animals.py` couvre les 8 animaux provisoires.
