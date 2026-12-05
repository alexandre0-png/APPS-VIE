# Rodéo / Wild Rush : cahier des MODÈLES (gestion, 2026-12-05)

Périmètre : tout ce qui est visuel et modèle 3D. Le mécanisme du jeu (passage de niveau, règles, équilibrage) n'est PAS ici : l'utilisateur le donnera plus tard, étape par étape.

Outils : Blender pour tous les modèles 3D ; l'outil « Design » (Claude Design) pour les visuels 2D (icônes, cartes d'animaux, fiches, fonds). Procédure d'upload : Assets API (Model ou Decal), approbation, noms `Nom__RRGGBB`, devant −Y, origine au sol, 1 unité = 1 stud, ≤ 40 pièces par modèle sauf indication.

## 1. Bateau (zoo flottant)
Le bateau GRANDIT avec la progression. Au début : 2 ou 3 enclos. Il s'agrandit ensuite par étapes.
- `boat.stage1` : petit bateau, coque, pont, mât, 2 emplacements d'enclos.
- `boat.stage2` : agrandi, pont supplémentaire, 4 emplacements.
- `boat.stage3` : grand bateau, 6 emplacements, deuxième mât.
- `boat.stage4` : (plus tard, réservé) 8 emplacements.
Chaque étape est un modèle distinct (pas une mise à l'échelle), pour que la progression se voie.

## 2. Enclos (habitats)
Un enclos par famille d'animaux. Trois niveaux d'amélioration visuelle (V1) :
- `enclos.lvl1` : clôture simple, sol de terre, abri minimal, point d'eau.
- `enclos.lvl2` : clôture renforcée, arbre ou rocher, abri couvert.
- `enclos.lvl3` : enclos complet, végétation, décor propre à l'île.
Variantes par île : savane (acacias, herbe jaune), jungle (fougères, lianes), montagne (roche, neige légère). Une seule forme de base par île, les niveaux ajoutent des éléments.

## 3. Canon
- `cannon.base` : canon sur affût, pour l'île 1 (sert plus tard à capturer ou faire sortir des animaux du bateau ; le mécanisme n'est pas défini).

## 4. Visiteurs (personnages qui viennent au zoo)
Simples, reconnaissables, pour donner de la vie au bateau.
- `visitor.family1` : famille (adulte + enfant).
- `visitor.guide` : guide avec chapeau de safari.
- `visitor.kid` : enfant avec ballon.
- `visitor.scout` : éclaireur avec jumelles.
Pas plus de 40 pièces chacun, poses de marche simples (le mouvement sera codé).

## 5. Animaux (aspect ; capacités et stats = le mécanisme, à définir plus tard)
Les 8 espèces de départ ont déjà des modèles provisoires (voir obsidian-studio/Assets/Assets-crees.md, Rodéo R1). Ils seront RAFFINÉS en modèles finaux : silhouette plus nette, une expression propre à chaque espèce. Ordre : buffle, zèbre, éléphant, girafe (savane) ; gorille, crocodile, tigre, rhinocéros (jungle). Les espèces de montagne et des îles suivantes viendront après la liste de l'utilisateur.

## 6. Décor de l'île 1 (savane)
- `decor.acacia` (×2 variantes), `decor.rock` (×2), `decor.termite_mound`, `decor.grass_tuft`, `decor.water_hole`.
Chaque élément ≤ 25 pièces. Pas de cube.

## 7. Cartes
- `map.island1_savanna` : une tuile modulaire de 150 studs (répétable), sans mécanisme.

## Ordre de production
1. Bateau stages 1 à 3 + enclos lvl1 à lvl3 (savane).
2. Visiteurs (4).
3. Canon.
4. Décor savane + tuile de carte.
5. Raffinage des 4 animaux de savane, puis jungle.
6. Visuels 2D (Design) : icônes d'espèces, cartes d'animaux, fond de menu.

Quand un modèle est approuvé : id noté dans obsidian-studio/Assets/Assets-crees.md, section « Rodéo modèles v1 ».
