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
