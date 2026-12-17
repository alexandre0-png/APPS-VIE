# Jeu 2 Rodéo : enclos grands (T8) et NOUVEAU retiré des enclos (T4)

Retours de test v112, troisième série (RETOURS-TEST-V95.md). Branche `enclos-grands` (base 336016b).
Rien n'a été vu dans Studio : tout est vérifié par les tests Lune (faux Instances, boîtes calculées).

## T4 : plus de « NOUVEAU » dans les enclos

- `PenSelect` ne crée plus l'étiquette rouge `WRPenNew` au-dessus des animaux des enclos du bateau (code des étiquettes supprimé : `RefreshLabels`, `_makeLabel`, table `labels`).
- La logique « variante vue » (`VariantSeen`) est **gardée** : elle sert encore au petit badge NOUVEAU de l'écran d'habitat (ZooUI, `info.Fresh`) et de l'album. Ouvrir un enclos rend toujours ses variantes vues.
- L'étiquette discrète du nom de variante (`HerdLabel`, serveur) reste.
- En course, `NewBadge` (« NOUVEAU » / « NOUVELLE VARIANTE » sur les animaux sauvages) n'est pas touché.

## T8 : choix retenu

**Plan du pont à l'échelle uniforme `ZooDeck.DeckScale` = 1,4, et enclos à la taille de la classe de l'espèce dans sa parcelle.**

Pourquoi pas une grille de parcelles de largeurs variables :
- la coque V6 est un modèle Blender d'une seule pièce par étape. Elle ne peut grandir qu'uniformément (`ScaleTo`). Une rangée de géants imposerait donc l'échelle de tout le bateau ;
- l'animal de départ est le buffle, une espèce géante : presque tout joueur aurait de toute façon le bateau à l'échelle de la plus grande classe ;
- la caméra cadre tout le bateau. Agrandir un enclos revient à l'écran à rapetisser ses animaux ; seul compte le rapport entre l'animal et son enclos.

Le résultat visible est donc le même qu'avec une grille variable, pour bien moins de couplage (décors, caméra, coque, places réservées).

Ce qui grandit (×1,4) :
- parcelles 15 → **21** studs, pas de rangée 17 → 23,8, colonnes ±17 → ±23,8 ;
- pont, coque Blender V6 (cible AssetGauge × 1,4 : `Assets.StudsPerM × DeckScale`) et coque procédurale de repli (`ZooDeck.scaleSpecs`) ;
- proue, maison de poupe, décor de poupe (`deckProps` : places et tailles) ;
- places des décors gagnés (`deckDecorSlots`) ;
- îlots de fond (places seulement) ;
- ciel (x et z des nuages et dirigeables ; hauteurs et tailles inchangées).

Ce qui ne grandit pas :
- les animaux (longueur max du zoo `ZooDeck.AnimalMaxLen` = 9, la valeur d'avant) ;
- les visiteurs (leurs places suivent l'échelle) ;
- le canon de départ, qui est un objet de jeu (`LaunchCannon` et `CannonMuzzle` inchangés ; sa place suit la proue) ;
- les décors gagnés.

Le nombre de pièces ne change pas : `partBudget(24)` = 1 200, `PenBudget` 38.

### Classes de taille (`ZooDeck.SizeClasses`)

Le rayon au sol de chaque espèce est tiré des manifestes des modèles approuvés et rangé dans `ZooDeck.ZooRadius` (65 espèces, arrondi au 0,05 supérieur). Il se calcule ainsi :
- hauteur de jeu `Assets.AnimalHeight` ;
- plus grande dimension horizontale ramenée à 9 ;
- distance du pivot au coin le plus loin.

| Classe | Rayon | Côté de l'enclos | Espèces | Variantes montrées à ≥ 70 % |
|---|---|---|---|---|
| petit (S) | ≤ 3,1 | 17 | 24 | 6 |
| moyen (M) | ≤ 3,55 | 19 | 10 | 6 |
| grand (L) | ≤ 4,0 | 21 (parcelle) | 4 | 6 |
| géant (G) | > 4,0 | 21 (parcelle) | 27 | 4, le reste en « +k » |

- Une parcelle « ??? » ou libre fait toute la parcelle (21). Elle ne révèle pas la taille de l'espèce.
- Un enclos plus petit que sa parcelle est centré en x. Sa clôture avant (côté caméra, panneau) est alignée sur la rangée (`ZooDeck.penOffset`).
- Les éléments intérieurs de l'enclos procédural (abri, mare, arbres, stades, panneau) s'écartent du centre en proportion (positions × côté / 15).
- Les dioramas Blender sont mis au côté de la classe par AssetGauge (`penArtScale(longest, side)`). Aucun modèle n'est régénéré.

### Animaux dans l'enclos

- `ZooHerd.MinScale` passe de 0,5 à **0,7** : un animal n'est jamais réduit sous 70 %. Au-delà de la place disponible, le troupeau garde moins d'animaux et le panneau affiche « +k ». Ce compteur sert de « vitrine » : les variantes non montrées restent visibles à l'écran d'habitat.
- Le plafond reste à 6 animaux. Les cellules ne se chevauchent jamais (`ZooHerd` inchangé).

| Espèce (rayon) | Avant : parcelle 15, plancher 50 % | Après |
|---|---|---|
| Flamant (1,5) | 6 à 100 % | 6 à 100 % (enclos 17) |
| Girafe (3,0) | 6 à 63 % | 6 à 73 % (17) |
| Zèbre (3,4) | 6 à 56 % | 6 à 74 % (19) |
| Jaguar (3,75) | 6 à 51 % | 6 à 75 % (21) |
| Guépard (3,95) | 4 à 75 % | 6 à 71 % (21) |
| Tigre (4,7) | 4 à 63 % | 4 à 93 % (21) |
| Buffle (5,1) | 4 à 58 % | 4 à 85 % (21) |
| Vautour (5,65) | 4 à 53 % | 4 à 77 % (21) |

### Caméra du zoo (`HubCamera`)

- `ZooMaxRadius` 60 → 110 et `ZooMaxDistance` 220 → 320. `distanceFor` accepte une borne en option.
- En portrait (largeur < hauteur), le remplissage passe à `ZooFillPortrait` = 0,62 ; en paysage il reste 0,42. Sans ce réglage, la rangée la plus proche débordait sur les côtés.
- Recul calculé :

| Enclos | 1920 × 1080 | 390 × 844 |
|---|---|---|
| 1 à 6 | 61 | 197 |
| 15 | 136 | 320 |
| 24 | 219 | 320 |

- Ce qui est vérifié à l'écran sur 4 écrans (1920 × 1080, 1280 × 720, 390 × 844, 932 × 430) : tous les coins des parcelles, les coins du pont à l'avant et au droit de la dernière rangée, et la proue.
- La maison de poupe, côté caméra, peut sortir par le bas de l'écran, comme avant.
- `CameraRig` (course) n'est pas touché.

### Diagnostics (HubDiag / RenderDiag)

Aucun seuil n'est changé :

| Verdict | Seuil | Valeur après T8 |
|---|---|---|
| `BOAT_GIANT` | > 400 | coque à 8 rangées 130 × 244 studs |
| `PEN_GIANT` | > 40 | enclos ≤ 21 + panneau |
| `CAM_FAR` | > 400 | ≤ 320 + décalage |

- `GiantSize` (200, une pièce visible proche de la caméra) : la plus longue pièce possible (pont procédural de 213 studs à 8 rangées, ou un bordage de la coque) reste à plus de 120 studs de la caméra. Elle n'est pas comptée.
- Le test `art_bateau` (longueur ≤ `Structure.MaxY`) est passé à `MaxY × DeckScale`, et vérifie en plus < 400 et la hauteur ≤ `MaxY`.

### Autres points

- **PenSelect** : la zone de clic est la boîte du modèle `Pen`, donc proportionnelle d'elle-même. Testé : de côté à côté + 2 studs, jamais chevauchante.
- **Attributs** :
  - sur le modèle `Pen` : `PenSide`, `SizeClass` ; `Center` est le centre de l'enclos ;
  - sur le bateau : `DeckScale`.
- **Stades d'enclos** : `penStagePlan(level, art, scale, size)`. `buildStage` lit `PenSide` (mise à jour incrémentale `syncPenLevels` comprise).
- **Hub.penOffset** : même grille (`Hub.DeckScale`), vérifiée par `tests/hub.luau`.
- **Serveur** : `hubFrameInfo` utilise `ZooDeck.frame`, déjà à l'échelle. Aucune ligne serveur ni aucune locale racine ajoutée.

## Tests

- `tests/enclosgrands.luau` (nouveau, 142 vérifications) :
  - classes et table des rayons recalculée depuis les manifestes ;
  - capacité de chaque espèce (6, ou 4 pour un géant, à ≥ 70 %), enclos procédural de repli ;
  - grille : enclos dans leur parcelle, panneaux alignés, aucun chevauchement, allée de bord ; décors gagnés hors parcelles ;
  - faux serveur avec modèles d'animaux à l'emprise réelle :
    - 24 dioramas pleins de la plus grande espèce à 6 variantes (Lion) ;
    - 24 espèces de toutes tailles, modèles de 13 pièces puis de 80 pièces ;
    - contrôles : aucun chevauchement, aucun débordement de clôture, ≥ 70 %, « +k », budgets, rigs, `PenSide` / `SizeClass`, aucun « NOUVEAU » sur le bateau ;
  - zones de clic ;
  - caméra sur 4 écrans et verdicts HubDiag ;
  - branchements.
- Tests adaptés. Aucun n'est affaibli : chaque cote fixe est remplacée par la même cote × `DeckScale`.
  - `zoodeck` :
    - centre du cadrage `8,5 × K`, span `(8 × 17 − 2) × K × DepthFill` ;
    - mur de l'abri `−5,2 k + 1,8`, même marge de 0,2 ;
    - recul ≤ `ZooMaxDistance` au lieu de 220 : **borne élargie**, conséquence directe du pont plus grand.
  - `zoovariantes` : rayons de test × K (même rapport animal / enclos).
  - `decorspont` : cotes de la coque V6 × K (rambarde, proue, maison, caisses, boulets, corde, lanternes, axe central). Les visiteurs gardent leur emprise.
  - `art_bateau` :
    - manifeste × K pour la longueur du pont et le nombre d'hélices ;
    - pose de la coque à `spm × K`, tolérances −2 / +2 × K ;
    - longueur ≤ `MaxY × K`, plus les vérifications nouvelles (< 400, hauteur ≤ `MaxY`).
  - `artwiring` :
    - `penArtScale` au côté par défaut (21), plus les côtés 17 et 15 en second argument ;
    - boucle de longueur jusqu'à `AnimalMaxLen` ;
    - tuile-socle à `6 × K`.
  - `hub` : commentaire seulement (la grille est vérifiée identique).
  - `enclosclic` (T4) : on vérifie qu'aucune étiquette n'est posée, au lieu de sa présence ; le badge de l'écran d'habitat est vérifié en plus.

## Risques (à voir dans Studio)

- **Orientation des FBX** : inchangée (`Assets.ModelFront`, `PenArtYaw`). Les dioramas sont seulement mis à une autre taille (17 / 19 / 21 au lieu de 15).
- **Coque V6 à 1,4×** : `ScaleTo` d'un modèle de 129 pièces n'a jamais été vu dans Studio. À vérifier :
  - le pont de collision invisible (`Deck`) est sous les planches ;
  - le mât et la voile de poupe ne masquent pas la dernière rangée.
- **Lisibilité** : à l'écran, les animaux sont plus petits qu'avant (caméra plus loin, jusqu'à 320 studs en portrait). C'est le revers d'« agrandir les enclos ». Pour rapprocher la vue sans toucher au reste : `ZooDeck.DeckScale` (1,25 par exemple), `ZooFillPortrait`, `ZooMaxRadius`.
- **Enclos plus petits que leur parcelle** (petits et moyens) : une bande de pont de 1 à 2 studs reste de chaque côté. C'est voulu (allées plus larges), mais à juger à l'œil.
- **Repli procédural** (si les dioramas ne chargent pas) : l'abri occupe le fond de l'enclos. Un géant n'y montre que 2 variantes (le diorama en montre 4).
- **Ciel et îlots** : écartés en x et z seulement. Les nuages bas restent sous le pont.
- **Étiquettes** (`HerdLabel`, 90 studs) : la caméra est plus loin qu'avant, donc elles s'affichent moins souvent.
