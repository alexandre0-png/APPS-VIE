# Jeu 2 Rodéo : retours 2, zoo à variantes (un enclos par espèce, toutes les variantes possédées)

Demande : « Tous les animaux et variétés dans le même enclos, avec exemple : [enclos 1] Buffle, Buffle doré ; [enclos 2] Zèbre savane, Zèbre rétro. »
Avant (retours v95, `Variants.bestOwned`) : un seul animal par enclos, la variante la plus rare possédée.

## Ce qui change

- **Un enclos par espèce, un animal par variante possédée.** Ordre : la base d'abord (si possédée), puis par rareté croissante, puis ordre du catalogue (`Variants.herdOrder`, pur). Chaque animal est recoloré comme en course (`AssetLoader.applyVariant` ou forme procédurale aux couleurs de la variante).
- **Variantes non possédées : jamais affichées.** Une espèce capturée sans aucune variante enregistrée (anciennes sauvegardes) montre la base, compteur `0/m`. Une espèce non capturée garde l'enclos « ??? » verrouillé, sans animal.
- **Étiquette discrète par animal** : `BillboardGui` « HerdLabel » (nom de la variante, texte clair semi-transparent, 5 × 0,8 studs, visible à moins de 90 studs, jamais par-dessus le décor). Aucune pièce en plus.
- **Panneau de l'enclos** : `BUFFLE  Nv.3` puis `variantes 3/9`, et `+k` quand des variantes possédées ne sont pas montrées (`ZooHerd.signText`).
- **Champs de données pour l'UI du zoo** (attributs du modèle `Pen`, aucun module d'UI touché) : `HerdShown`, `HerdHidden`, `VariantsOwned`, `VariantsTotal`, `HerdIds` (ids montrés, séparés par des virgules). Le client a déjà la liste des variantes possédées (`Progress` envoie `Variants`) : ZooUI peut aussi appeler `Variants.herdOrder(variants, espece)` sans aucun réseau.
- **Promenade sans chevauchement** : la zone du corps (dans la clôture : diorama `Fence × échelle − 0,5`, enclos procédural `ZooDeck.wanderRect(niveau, 0)`, abri exclu dès le niveau 4) est découpée en cellules (grille la plus carrée, rangée 1 côté caméra). Chaque animal se promène dans SA cellule (`HubScene.wanderStep`, cap lisse inchangé), rayon au sol compris (distance du pivot au coin le plus loin de la boîte, l'animal tournant sur lui-même) et demi-marge 0,25 : deux animaux restent toujours à ≥ 0,5 stud. Cellule trop petite : l'animal reste immobile (règle `HubScene.StillHalf` existante).
- **Un seul animal** : placement et promenade exactement comme avant (rectangle `penArtWander` / `wanderRect`).

## Bornes et dégradation

| Borne | Valeur | Effet |
|---|---|---|
| `ZooHerd.MaxPerPen` | 6 | au plus 6 animaux par enclos ; les autres variantes possédées : « +k » sur le panneau |
| `ZooHerd.MinScale` | 0,5 | pour tenir à plusieurs, les animaux sont réduits (Model:ScaleTo, pivot fixe) jusqu'à 50 % ; en dessous, moins d'animaux |
| `ZooHerd.AnimalPartBudget` | 1 920 | pièces d'animaux de toute la scène = 24 × 80 (AssetGauge Animal.MaxParts), le pire cas d'AVANT ; chaque enclos garde son premier animal, puis un animal de plus par enclos et par tour tant que le budget tient ; coût réel vérifié à chaque pose |
| `ZooDeck.partBudget(24)` | 1 200 (inchangé) | la scène (coque, ciel, canon, décor, arrière-plan, parcelles) ; les animaux et étiquettes n'y entrent pas (comme avant), ils ont leur propre budget |
| `ZooHerd.RigMax` | 12 (≤ `AnimLod.MaxActive` 30) | seuls les 12 animaux APPROUVÉS les plus proches de la caméra du zoo sont articulés (`AnimalRig.build`) ; les autres gardent une pose figée (ils se promènent quand même, en bloc, comme avant) |

Exemples (rayon au sol → animaux montrés, échelle) : petit animal (r = 2) : 6 partout ; moyen (r = 3) : 6 à 63-69 % ; buffle procédural (r ≈ 5,7, 9 studs de long) : 4 à 52-57 % (2 dans un enclos procédural niveau 4+ avec abri).

Si `Model:ScaleTo` échoue (ou ne réduit pas la taille), l'enclos repasse à l'échelle 1 avec moins d'animaux (jamais de chevauchement). Toute erreur dans l'ajout des variantes est attrapée : le bateau garde les premiers animaux (comportement d'avant), avertissement « enclos à variantes en erreur ».

Les animaux articulés passent en « walk » / « idle » par attribut LOCAL (HubZoo, seulement quand ils avancent vraiment) ; AnimalAnimator applique AnimLod comme en course (rigs du zoo très loin du cavalier pendant une course : figés, ils ne prennent jamais la place des animaux de la piste).

## Réseau

Aucun remote, aucun champ de profil, aucun DataStore en plus : le serveur lit `data.Variants` (profil serveur) dans `refreshHub` (`entry.VariantIds = Variants.herdOrder(...)`) ; le bateau est reconstruit à chaque capture (`markHubDirty`, existant). Seul coût : les instances des animaux en plus, répliquées comme le reste du bateau, bornées ci-dessus.

## Fichiers

- `ZooHerd.lua` (nouveau, pur) : grille, échelle, cellules, `fit`, `allocate`, `rigPick`, `cameraPoint`, `signText`.
- `Variants.lua` : `Variants.herdOrder` (ajout, aucune table redéclarée).
- `BoatFactory.lua` : `zooAnimal` rend aussi le rayon au sol et marque `ZooSource` ; `buildPen` pose le premier animal et rend les infos d'enclos ; `herdIds`, `scaleAnimal`, `rigAnimal` (remplaçables par les tests), `growHerds` ; attributs du bateau `ZooAnimals`, `AnimalParts`, `AnimalBudget`, `ZooRigs`.
- `WildRushServer.server.lua` : la boucle `bestOwned` donne aussi `VariantIds` (aucune nouvelle locale racine).
- `HubZoo.lua` : marche / repos local des animaux articulés.
- Non touchés : ZooUI, UiKit, HubMenu, AlbumUI, MissionsUI, Track, AngerProfiles, SpawnProgression, WildMotion, CameraRig, Assets.lua (lecture seule), scripts Blender.

## Tests

- `tests/zoovariantes.luau` (nouveau, 164 vérifications) : ordre des variantes ; toutes les combinaisons (3 zones × 7 rayons × 1-6 animaux) suivies 400 pas de promenade : aucun écart < 0,5 entre deux animaux, corps toujours dans la clôture ; plafond 6 ; immobile en cellule trop petite ; budget réparti (24 × 6 × 80 pièces) ; rigs des plus proches ; faux serveur : enclos à 3 variantes = 3 animaux, 3 couleurs distinctes, graines distinctes, zones atteignables disjointes, étiquettes, panneau « variantes 3/9 », champs de données ; sans ScaleTo (repli à l'échelle 1) ; 9 variantes → ≤ 6 + « +k » ; 24 parcelles pleines avec modèles de 80 pièces : scène ≤ 1 200, animaux ≤ 1 920, rigs ≤ 12, 1 à 6 animaux et séparés dans chaque enclos ; modèle manquant (forme procédurale, jamais articulé), ids invalides / d'une autre espèce / en double ignorés, aucune variante possédée → base seule.
- Tests adaptés (aucun affaibli) :
  - `assetgauge` : la chaîne cherchée `zooAnimal(entry.Species, Variants.get(entry.VariantId))` devient `Variants.get(ids[1])` (premier animal = première variante de l'enclos) ET l'appel des animaux suivants est exigé en plus.
  - `artwiring` : `buildWith` accepte des variantes ; nouveau bloc « diorama à 3 variantes » (3 animaux sur le sol du modèle, corps dans la clôture pendant toute la promenade). Les vérifications existantes (un animal) sont inchangées.
  - `art_pose` : ajout « étiquette de variante sans pièce » et « pièces d'animaux comptées à part, dans leur budget ».
  - `hubzoo` : ajout des branchements `growHerds` (allocate, rigPick) et de la marche locale des animaux articulés.
  - `zoodeck` : ajout « le serveur donne les variantes via `Variants.herdOrder` ».
  - `zoolayout` : inchangé (il teste la grille 2D de construction `ZooLayout`, sans lien avec les enclos 3D du bateau).

## À tester dans Studio

- Rendu réel : lisibilité des étiquettes, animaux réduits (50-100 %) dans les dioramas Blender, éventuel recouvrement avec le décor du diorama (arbres, abri) quand plusieurs animaux utilisent tout l'intérieur de la clôture (le premier animal seul reste au centre libre comme avant).
- Articulation des animaux du zoo déplacés en local (PivotTo client d'un modèle articulé à racine ancrée) : non vérifié hors Studio.
- Performances avec 24 enclos pleins sur mobile (jusqu'à ~1 900 pièces d'animaux, 144 étiquettes à distance limitée).
