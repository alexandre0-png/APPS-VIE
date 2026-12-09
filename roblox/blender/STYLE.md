# Bibliothèque d'assets commune : règles (Chipe-Œufs)

Même règles pour arbres, rochers, clôtures, plantes, chemins, bâtiments, objets. Un modèle qui ne les respecte pas est **reconstruit dans Blender**, pas filtré ni recoloré.

## Modélisation
- 1 unité = 1 stud. Pivot au sol au centre de l'emprise (arbres : pied du tronc). Face avant vers -Y Blender (= -Z Roblox). Rotation et échelle appliquées.
- Formes arrondies (sphères aplaties, cylindres 10 à 16 côtés, biseau 0,1 à 0,2) ; aucun cube brut pour le vivant (arbres, plantes, animaux, rochers) ; boîtes seulement pour panneaux et bâtiments.
- Aucun détail < 0,3 stud. Budget : pet ≤ 40 pièces, arbre ≤ 60, rocher ≤ 15, plante ≤ 12, clôture (un module) ≤ 10, objet ≤ 30, maison ≤ 100, kiosque ≤ 150.
- Une pièce = un objet nommé `Nom__RRGGBB` ; la couleur lue par le code vient du suffixe.

## Couleurs (palette unique)
- Feuillage : 3E8E44, 5CB256 (2 nuances minimum). Bois : 6E4C2E, 96622C, clair C4B494. Pierre : B0A082, 8A8A92, 6E6E78. Neige/blanc : FAFAFA. Or : FFCD46. Eau : 4FA3D8. Toits : C46E50, 8A3A2A, 5A6A8A.
- Ombre/contour : pas de textures cuites ; matériau lisse partout. Métal seulement pour anneaux, tiges, serrures ; Neon seulement pour flammes, auréoles, fissures.

## Qualité
- Silhouette lisible à 30 studs. Deux nuances au moins par grand volume. Hauteur selon l'espèce ou la classe, jamais un « gros » par défaut.
- Contrôle avant livraison : rendu face et profil, mesure X/Y/Z et nombre de pièces, pivot z=0.

## DA « Stylized Semi-Realistic » : textures
- Textures tuilables 512² dans `textures/*.png` (script `textures/make_textures.py`) : tuile, pierre, crepi, bois, herbe, terre, metal, tissu, coquille, rocher, ecorce.
- Nom de pièce : `Nom__RRGGBB__cle` ; `cle` = nom du PNG, `RRGGBB` = teinte multipliée. UV en studs : une tuile = TILE[cle] studs (crepi 8, pierre 6, tuile 5, bois 4, tissu 3, herbe/terre/rocher 8).
- Pièces sans cle (Vitre, Foyer…) : couleur seule. `Vitre` : transparence par code.
- Maisons entrables : murs avec ouvertures réelles, `Porte` = vantail séparé, charnière à l'arête x min de la pièce (rotation par code), intérieur meublé.

## Repères pour le code (noms de pièces)
- `SlotPet` : emplacement d'un pet (disque, à rendre invisible). `SlotMob` : emplacement de garde. `Teleport` : point d'entrée/sortie de téléportation.
- Sécurité = modules optionnels `security_kit/*` (laser, caméra, alarme, poste de garde, clôture électrique) débloqués par l'économie du jeu ; jamais intégrés aux maisons.
- Château (`base_level8_v2`) = façade de l'arène ; `castle_interior` = lieu téléporté (hall de présentation, 9 vitrines `SlotPet`, porte vers l'arène).
