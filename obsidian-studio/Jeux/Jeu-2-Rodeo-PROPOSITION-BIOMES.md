# Rodéo : proposition de biomes manquants de la course (à valider)

Statut : PROPOSITION. Rien n'est câblé. Aucun code modifié. Les valeurs sont à valider ou corriger par l'utilisateur avant toute modification de `jeu-2-rodeo/src/ReplicatedStorage/WildRush/` (Catalog.lua, AnimalConfig.lua, Dex.lua, GameConfig.lua, Levels.lua, Hub.lua, BossDefs.lua, ZooData.lua).

Biomes concernés (vus dans la vidéo de référence, selon la demande) : Désert (canyon rouge), Canyon violet, Montagnes enneigées.

Identifiants des modèles : aucun modèle approuvé pour ces espèces. Elles restent en forme procédurale (repli Tigre) tant qu'aucun modèle n'est approuvé.

## Constats du dépôt (à lire avant de trancher)

1. **Le désert existe déjà dans le zoo-bateau.** `Hub.lua` contient la zone `Desert` « Canyon désertique » (coût 1200 pièces, 5 améliorations, aucune espèce). `Theme.lua` définit `Brick` « canyon rouge brique ». Le Désert proposé ici peut donc reprendre cet identifiant plutôt que créer une zone parallèle.
2. **Un chameau est déjà pris.** `BossDefs.lua` (île Outback) contient « Chameau ancestral » (niveau 5) avec les attaques « Tempête de sable », « Mirage », « Colère du désert ». Dans `Dex.lua`, le Chameau est rattaché à l'Outback. Règle du Dex : une espèce = une île, donc il ne peut pas être déplacé sans trancher.
3. **Les montagnes enneigées existent déjà, sous un autre nom.** L'île « Montagnes glacées » (Dex `Glacier` ; ZooData `Mountain`) compte 9 espèces et le Yéti (créature spéciale). `PROGRESSION.md` parle d'une île « 3 Montagne » et d'une île « 4 Neige ». Il faut décider s'il s'agit de la même île ou de deux.
4. **Canyon violet : aucun équivalent** dans le dépôt, hors une couleur de bulle du guide (`GuidePurple`). Le violet est déjà la couleur des bulles du guide : à éviter pour un décor de course, ou à réserver.
5. **La vidéo de référence n'est pas dans le dépôt.** `Jeu-2-Rodeo-REFERENCE-VIDEOS.md` ne décrit que « falaises rouges, sable » (vidéo 1) : rien sur un canyon violet ni sur des montagnes enneigées. Ces deux biomes sont à confirmer par l'utilisateur.
6. **Les identifiants d'île divergent.** Dex (11 îles, dont Olympe, Jardin, Grande Muraille), ZooData (8 îles, `Mountain`), PROGRESSION (5 îles), Hub (5 zones), `GameConfig.Zones` (Savanna, Jungle seulement). Les biomes proposés doivent s'inscrire dans une seule de ces listes.
7. **Identifiants Dex / ZooData divergents** (non liés à ce document, à réconcilier avant tout câblage) : `SnowOwl`/`SnowyOwl`, `WhiteShark`/`GreatWhite`, `CelestialWolf`/`SkyWolf`.

## Format (identique aux espèces existantes)

Catalogue : `Speed` (30 à 55 dans l'existant), `Capture` (entier 1 à 5), `ZooPerMin` (2 à 14), `AngerTime` (9 à 16), capacité (`CapacityId` / `CapacityValue` / `CapacityDuration` / `CapacityLabel`).
Local : `Color` (RGB), `RideHeight`, `Reward` (25 à 110), `Power`, `Behaviour` (wander | flee | charge | stay).
Raretés : Common, Uncommon, Rare, Epic, Legendary (ensemble de `Catalog.lua`).
Capacités existantes utilisables, sans code nouveau : CoinBonus, LateralSpeed, HighJump, BreakWood, StartBoost, BreakObstacle, LeapSprint, ChargeBreak, WaterCrossing.

Le `Id` est indiqué entre parenthèses, pour le futur câblage. Il ne change pas le format.

---

## 1. Désert (canyon rouge)

**Identité visuelle.** Canyon rouge brique, sable ocre, rochers en arche, ciel clair, cactus et touffes sèches. Couleur d'accent : `Brick` (176, 71, 44), déjà dans la direction artistique.

**Espèces du Dex à rattacher.** Aucune sans déplacement. Le Chameau (Outback) est l'animal le plus fidèle, mais il reste en Outback (voir points à trancher).

**Espèces proposées : 4 (aucune n'existe au Dex).**

| Espèce | Rareté | Speed | Capture | ZooPerMin | AngerTime | Capacité | Color | RideHeight | Reward | Power | Behaviour |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Fennec (`Fennec`) | Common | 46 | 2 | 2 | 10 | LateralSpeed 0.10 | 225,190,130 | 3.0 | 25 | Sprint | flee |
| Chacal (`Jackal`) | Common | 40 | 2 | 2 | 10 | CoinBonus 0.03 | 170,130,90 | 3.2 | 25 | Strength | wander |
| Faucon (`Falcon`) | Uncommon | 44 | 3 | 4 | 13 | HighJump 1.3 | 120,95,70 | 3.6 | 40 | Jump | wander |
| Oryx (`Oryx`) | Rare | 50 | 4 | 8 | 14 | ChargeBreak 0.5 | 235,225,205 | 4.8 | 60 | Strength | charge |

**Niveaux et objectifs** (types de la savane : Explorations, Captures, Espèces découvertes, Chevauchées dans une exploration, Boss ; quotas provisoires) :

| Passage | Objectifs |
|---|---|
| 1 → 2 | 3 explorations ; 2 espèces découvertes ; 2 espèces capturées |
| 2 → 3 | 6 explorations ; 3 espèces découvertes ; 3 espèces capturées ; chevaucher 2 animaux différents dans une même exploration |
| 3 → 4 | 9 explorations ; 4 espèces découvertes ; 4 espèces capturées ; chevaucher 3 animaux différents dans une même exploration |
| 4 → 5 | 14 explorations ; chevaucher 4 animaux différents dans une même exploration ; 2 explorations de 1 500 m minimum |
| 5 → fin | 20 explorations ; boss vaincu : **Oryx ancestral** (proposé) |

**Justification par valeur.**
- **Fennec, Speed 46 et LateralSpeed 0.10** : petit renard rapide, se faufile entre les rochers. Common, capture 2 : prise facile pour ouvrir la zone.
- **Chacal, CoinBonus 0.03** : charognard, bonus de pièces comme le Buffle. Common, rapporte peu.
- **Faucon, HighJump 1.3, Uncommon** : oiseau de proie qui franchit les arches ; même capacité que le Toucan et la Girafe, pour rester dans l'existant.
- **Oryx, Rare, ChargeBreak 0.5, Speed 50** : antilope qui charge avec ses cornes ; Rare comme le Rhinocéros (Capture 4, ZooPerMin 8). Speed 50 reste sous le Guépard (58) et le Lion (52).
- **Couleurs** : sable et ocre pour le Fennec, le Chacal et l'Oryx ; brun pour le Faucon. À vérifier à l'écran sur le canyon rouge.

**Ce qui demanderait du code nouveau.** Rien pour les capacités. Il faut : ajouter `Desert` à `GameConfig.Zones`, `ZoneColors`, `ZoneNames`, `Obstacles` et `IslandOverrides` ; ajouter l'île au Dex (`Dex.Islands`, id `Desert`, déjà nommée « Canyon désertique » dans Hub) et les 4 espèces ; ajouter les 4 entrées à `Catalog.lua` (et `Catalog.Islands`) ; ajouter une île et un ordre de déblocage à `Levels.lua` ; ajouter le boss à `BossDefs.lua`. Les tests de `Catalog` (aujourd'hui 2 îles) et de la progression sont à mettre à jour.

---

## 2. Canyon violet

**Identité visuelle.** Roche lavande et améthyste, parois fissurées, lueur violette au sol. C'est la seule zone du jeu qui serait entièrement violette : la couleur du guide (`GuidePurple`) doit rester réservée aux bulles du guide.

**Espèces du Dex à rattacher.** Aucune (aucune espèce existante n'est liée à ce décor).

**Espèces proposées : 3 (aucune n'existe au Dex).**

| Espèce | Rareté | Speed | Capture | ZooPerMin | AngerTime | Capacité | Color | RideHeight | Reward | Power | Behaviour |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Puma (`Puma`) | Rare | 52 | 4 | 8 | 9 | StartBoost 0.20 / 3 s | 170,120,90 | 4.6 | 60 | Sprint | flee |
| Chauve-souris (`Bat`) | Uncommon | 38 | 3 | 4 | 12 | HighJump 1.3 | 110,70,150 | 3.4 | 40 | Jump | wander |
| Varan (`Monitor`) | Rare | 34 | 4 | 8 | 15 | BreakObstacle 0.5 | 120,140,90 | 2.2 | 55 | Strength | wander |

**Niveaux et objectifs** (gabarit du Désert, quotas provisoires, 3 espèces) :

| Passage | Objectifs |
|---|---|
| 1 → 2 | 3 explorations ; 2 espèces découvertes |
| 2 → 3 | 6 explorations ; 3 espèces découvertes ; 2 espèces capturées ; chevaucher 2 animaux différents dans une même exploration |
| 3 → 4 | 9 explorations ; 3 espèces capturées ; chevaucher 3 animaux différents dans une même exploration ; 1 exploration de 1 500 m minimum |
| 4 → 5 | 14 explorations ; 1 exploration de 2 000 m minimum ; 3 explorations sans chute |
| 5 → fin | 20 explorations ; boss vaincu : **Puma ancestral** (proposé) |

**Justification par valeur.**
- **Puma, Rare, StartBoost 0.20 / 3 s** : félin rapide au départ, plus court que le Lion (0.25 / 4 s). Speed 52, égal au Léopard. Behaviour flee : il se cache dans les fissures.
- **Chauve-souris, Uncommon, HighJump 1.3** : vole au-dessus des parois. Même capacité que le Toucan, pour ne rien inventer.
- **Varan, Rare, BreakObstacle 0.5** : lézard massif qui casse les rochers. Speed 34, comme l'Anaconda proposé en Jungle. RideHeight 2.2 : ventre près du sol.
- **Couleurs** : violet pour la chauve-souris, roche chaude pour le puma et le varan. À vérifier à l'écran.
- **Pas de capacité WaterCrossing** : ce canyon n'a pas de rivière. C'est volontaire.

**Ce qui demanderait du code nouveau.** Rien pour les capacités. Il faut : une nouvelle zone de course (id proposé `PurpleCanyon`) dans `GameConfig.Zones`, avec couleur, nom et obstacles (les rochers reprennent `Brick` ou un mesh teinté) ; une nouvelle île au Dex (`Dex.Islands`, « Canyon violet ») et les 3 espèces ; une nouvelle zone dans `Hub.lua` (aujourd'hui absente) ; les entrées `Catalog.lua` ; une île et un déblocage dans `Levels.lua` ; le boss dans `BossDefs.lua`.

---

## 3. Montagnes enneigées

Deux options. L'option A est recommandée tant que l'utilisateur n'a pas confirmé qu'il s'agit d'une île distincte de celle des montagnes glacées.

### Option A (recommandée) : même île que les « Montagnes glacées »

**Identité visuelle.** Pics blancs, neige sur les versants, sapins, pont de bois (déjà prévu dans `art/briefs/icone_zone_montagne.md`).

**Espèces du Dex à rattacher : 9, déjà au Dex** : Chèvre, Lama, Ours, Loup, Yak, Aigle, Élan, Renard, Lynx. Plus le Yéti (créature spéciale, pas une espèce, sans variantes).

**Espèces proposées : 0 nouvelle.** La zone de course reprend le catalogue existant de l'île.

**Niveaux et objectifs.** Gabarit de la savane (V2), ajusté au nombre d'espèces (9) : même structure que le Désert, avec des quotas de découverte sur 9 espèces. Les valeurs chiffrées sont à définir si l'utilisateur confirme l'option A.

**Boss proposé.** Yak ancestral (à définir).

**Ce qui demanderait du code nouveau.** Ajouter l'île à la course (`GameConfig.Zones`, couleurs, obstacles) ; réconcilier l'identifiant `Glacier` (Dex) et `Mountain` (ZooData) ; porter les 9 espèces dans `Catalog.lua` (qui n'en contient que 14 aujourd'hui).

### Option B : île « Neige » distincte de la montagne glacée

**Identité visuelle.** Plaine enneigée et toundra blanche, sans pics rocheux : à distinguer clairement de la montagne glacée.

**Espèces du Dex à rattacher.** Harfang des neiges et Renard arctique sont déjà au Dex, mais en Terrains polaires : ils restent en Polar.

**Espèces proposées : 4 (aucune n'existe au Dex).**

| Espèce | Rareté | Speed | Capture | ZooPerMin | AngerTime | Capacité | Color | RideHeight | Reward | Power | Behaviour |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Panthère des neiges (`SnowPanther`) | Epic | 52 | 5 | 12 | 10 | LeapSprint 0.30 / 3 s | 200,205,215 | 4.8 | 90 | Sprint | flee |
| Mouflon (`Mouflon`) | Uncommon | 40 | 3 | 4 | 13 | HighJump 1.3 | 150,110,80 | 3.6 | 40 | Jump | wander |
| Marmotte (`Marmot`) | Common | 36 | 2 | 2 | 9 | CoinBonus 0.03 | 150,115,80 | 2.4 | 25 | Jump | flee |
| Lagopède alpin (`Ptarmigan`) | Common | 42 | 2 | 2 | 11 | LateralSpeed 0.10 | 235,235,240 | 3.0 | 25 | Jump | flee |

**Niveaux et objectifs.** Même tableau que le Désert (4 espèces) :

| Passage | Objectifs |
|---|---|
| 1 → 2 | 3 explorations ; 2 espèces découvertes ; 2 espèces capturées |
| 2 → 3 | 6 explorations ; 3 espèces découvertes ; 3 espèces capturées ; chevaucher 2 animaux différents dans une même exploration |
| 3 → 4 | 9 explorations ; 4 espèces découvertes ; 4 espèces capturées ; chevaucher 3 animaux différents dans une même exploration |
| 4 → 5 | 14 explorations ; chevaucher 4 animaux différents dans une même exploration ; 2 explorations de 1 500 m minimum |
| 5 → fin | 20 explorations ; boss vaincu : **Panthère des neiges ancestrale** (proposé) |

**Justification par valeur.**
- **Panthère des neiges, Epic, LeapSprint 0.30 / 3 s, Capture 5** : espèce emblématique de la neige, rapide et discrète. Même niveau que le Guépard (Epic, Capture 5) ; ZooPerMin 12 (sous le plafond 14) et Reward 90 (sous le Lion, 110).
- **Mouflon, HighJump 1.3** : mouton de montagne qui saute les rochers. Même capacité que la Girafe et le Toucan.
- **Marmotte, CoinBonus 0.03** : petit mammifère, bonus de pièces. Common.
- **Lagopède alpin, LateralSpeed 0.10** : oiseau de neige qui zigzague. Common, capture 2.
- **Couleurs** : blanc et gris pour la panthère et le lagopède ; brun pour le mouflon et la marmotte.

**Ce qui demanderait du code nouveau.** Même liste qu'au Désert, plus la réconciliation des îles : la zone « Neige » doit être distincte de `Glacier`/`Mountain` dans Dex, ZooData et PROGRESSION. Le Harfang des neiges et le Renard arctique restent en Polar.

---

## Points à trancher

1. **Montagnes enneigées : option A (même île que les montagnes glacées, 0 espèce nouvelle) ou option B (île Neige distincte, 4 espèces) ?**
2. **Désert : la zone du zoo-bateau `Desert` « Canyon désertique » est-elle la même que ce biome de course ?** Si oui, l'identifiant `Desert` est repris.
3. **Chameau : reste en Outback (proposé, une espèce = une île) ou passe au Désert ?** Si le Chameau passe au Désert, le « Chameau ancestral » de l'Outback et ses attaques de désert sont à revoir.
4. **Canyon violet : le violet est-il voulu pour le décor, alors que c'est aussi la couleur du guide ?** Sinon, proposer une autre teinte (ex. ambre foncé).
5. **Ordre des biomes dans la progression** : après la Jungle, puis Désert, Canyon violet, Neige ? PROGRESSION.md dit « 3 Montagne ; 4 Neige ; 5 Antique », ZooData a 8 îles, Hub a 5 zones : une seule liste à retenir.
6. **Confirmation de la vidéo** : la vidéo de référence montre-t-elle bien un canyon violet et des montagnes enneigées ? Le document d'analyse ne le mentionne pas.
7. **Quotas** : tous provisoires. À caler sur les mesures réelles de durée d'exploration (le savane V2 suppose ~3 min par course).
8. **Boss** : aucun boss de désert, de canyon violet ni de neige n'existe dans `BossDefs.lua` hors le Chameau de l'Outback. Les 3 boss proposés (Oryx, Puma, Panthère des neiges) sont à valider.
9. **Identifiants divergents** (Dex / ZooData) : `SnowOwl`/`SnowyOwl`, `WhiteShark`/`GreatWhite`, `CelestialWolf`/`SkyWolf`, et `Glacier`/`Mountain`. À réconcilier avant tout câblage.
10. **Modèles** : aucun modèle approuvé pour les 11 espèces proposées (4 + 3 + 4 selon l'option B). Repli Tigre en forme procédurale.

## Récapitulatif

- Désert : 4 espèces proposées, 0 Dex rattaché (Chameau reste en Outback).
- Canyon violet : 3 espèces proposées, 0 Dex rattaché.
- Montagnes enneigées : option A, 0 espèce nouvelle, 9 espèces Dex existantes ; option B, 4 espèces nouvelles.
- Total : 7 espèces nouvelles si l'option A est retenue, 11 si l'option B l'est.
