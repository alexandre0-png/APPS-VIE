# Audit final E : assets importés, échelle, pose et rendu

Audit en lecture seule de `jeu-2-rodeo`, branche `claude/jolly-cannon-w2wx5h`, daté du 2026-12-12. Aucun fichier du jeu n'a été modifié.
Point de départ admis : les FBX de `blender/make_structures.py` (canon, bateau, enclos) arrivaient environ 100 fois trop grands. Ils sont maintenant corrigés au chargement par `Track.new`, `HubScene.fitLongest` et `BoatFactory`.

## 0. Constat transversal : tous les FBX ont la même unité

Tous les scripts Blender exportent par la même fonction, `scripts/blender_lib.py:32-35` (`apply_unit_scale=True`). Animaux, décor, visiteurs, carte et structures arrivent donc tous dans Roblox avec le même facteur d'environ 100.

| Famille | Comment la taille est fixée | Résistant au facteur 100 ? | Garde-fou après mise à l'échelle |
|---|---|---|---|
| Animaux sauvages (`Track.lua:273-277`) | `ScaleTo(AnimalHeight / ext.Y)` | oui : le calcul se normalise lui-même, quelle que soit l'unité | **aucun** (ni bornes, ni emprise, ni pcall) |
| Montures (`WildRushServer.server.lua:451-458`) | idem, sous pcall | oui | aucun |
| Boss (`WildRushServer.server.lua:704-707`) | `ScaleTo(Height / ext.Y)` | oui | aucun |
| Repli procédural du boss (`:724-726`) | `ScaleTo(2.2 * H / 9)` | sans objet | aucun |
| Décor de piste (`SceneryClient.lua:187-197`) | `ScaleTo(kind.H * scale / ext.Y * GetScale())` | oui | **oui** : `Scenery.assetSizeOk`, avec repli procédural définitif |
| Canon (`Track.lua:166-173`) | plus grande dimension horizontale ramenée à 12 | oui (corrigé) | bornes x0,5..x1,3 |
| Bateau, enclos (`BoatFactory.lua:112-141`) | `ellipseCover` / `fitLongest` | oui (corrigé) | `BoatGauge` 60-170 et `PenGauge` 8-16 |
| Visiteurs (`BoatFactory.lua:198-215`) | hauteur ramenée à 5 | oui | gabarit sans effet réel (voir E11) |
| Carte `IslandMap` (`WildRushServer.server.lua:76-84`) | **rien** | **non** : reste environ 100x | aucun (et aucun code ne la lit, voir E12) |
| Aperçus boutique (`ShopPreviewService.lua:31-52`) | rien, mais la caméra du ViewportFrame se cadre sur la boîte englobante (`ShopUI.lua:205-215`) | oui | sans objet |
| Effets (FX, cubes, anneau, cordes) | pièces procédurales en studs | sans objet | sans objet |
| Icônes | aucune icône importée (seul `rbxassetid` du jeu : les sons, `WildRushClient.client.lua:165`) | sans objet | sans objet |

Les familles dont la taille dépend de la hauteur (animaux, décor) sont donc protégées contre l'unité. En revanche, rien n'empêche aujourd'hui un modèle d'animal ou de boss de produire un gabarit absurde : une pièce parasite large, comme la « Plateforme » du canon, une emprise plate, ou un pivot mal placé.

## 1. Défauts classés par sévérité

### E1 : HAUT. AnimalAnimator mesure la distance depuis la caméra, alors que la caméra de course est à environ 140-152 studs

- **Où** : `StarterPlayer/StarterPlayerScripts/AnimalAnimator.lua:14` (`NEAR, FAR = 70, 140`) et `:54-58` (`dist = (pivotPos - camPos).Magnitude`).
- **Calcul** : en portrait (390x844), `CameraRig.distanceFor` donne d = 152 studs, avec un pitch de 60 degrés. La caméra est donc 131,6 studs au-dessus du point visé et 76 studs derrière lui. Le point visé est à 29,7 studs devant le cavalier (`aheadFor`).
  - Caméra vers cavalier : environ 139,5 studs.
  - Caméra vers un animal 30 studs devant le cavalier : environ 152 studs.
- **Scénario** : sur téléphone en portrait, tout animal situé à plus de 5 studs environ devant le cavalier dépasse FAR (140). Sa pose reste **figée**, c'est-à-dire que les animaux glissent sans bouger les pattes. Aucun animal n'est jamais sous NEAR (70) : la monture elle-même tourne à 20 Hz. Le budget « 16 rigs à 60 Hz » ne sert jamais. En paysage PC (d = 50), le comportement est correct.
- **Correctif minimal** : mesurer la distance au **point de focus** (le cavalier) plutôt qu'à la caméra, par exemple `local focus = cam.Focus.Position`, ou la racine du personnage local. Variante : `NEAR, FAR = rig.Distance + 10, rig.Distance + 90`. Le tri « les plus proches d'abord » serait un bonus (aujourd'hui, `pairs()` choisit au hasard les 16 rigs à pleine cadence).

### E2 : HAUT. La selle et le cavalier sont posés au sommet de la boîte englobante, pas sur le dos

- **Où** :
  - `WildRushServer.server.lua:465` : `SeatY = height + SeatHeight`, où `height` vaut `AnimalHeight`, c'est-à-dire la hauteur **totale** du modèle (le `ScaleTo(height / ext.Y)` des lignes 451-456).
  - `:495` : `addSaddle(model, SeatY - SeatHeight)`, ce qui place la selle à `AnimalHeight`.
  - `RideFX.lua:219` : `visualSeat = SeatY`.
- **Scénario** :
  - Girafe : AnimalHeight 9,1. Le haut de la boîte est la tête, alors que le dos réel est vers 5. La selle et le cavalier flottent donc environ 4 studs au-dessus du dos, au centre du modèle.
  - Même défaut, en moins prononcé, pour Gorille (debout, 8), Autruche, Élan (bois), Lama, Kirin, Minotaure, Cheval, Vautour (ailes) et Éléphant (oreilles et tête plus hautes que le dos).
  - Le commentaire « selle sur le vrai dos du modèle » est faux.
  - Par ailleurs, `AnimalHeight` n'est pas proportionnel à `RideHeight`, contrairement au commentaire d'`Assets.lua:109` (« RideHeight x 1.14 ») : Éléphant 6,8 contre 7,6 ; Buffle 4,6 contre 5,4 ; Crocodile 2,0 contre 3,6 ; Vautour 3,0 contre 4,4. La racine côté serveur (`RideHeight + SeatHeight`, ligne 683) et la selle visuelle divergent donc.
- **Correctif minimal** : mesurer le dos au chargement. Après `AnimalRig.build`, prendre le maximum Y des pièces du groupe `Body`, ou des pièces dont |z local| est inférieur à 15 % de la longueur, en excluant `Head`, `Neck`, `Ear`, `Wing`, `Horn` et `Trunk`. Écrire `SeatY = dos + SeatHeight`. Repli possible : une table `Assets.SeatFrac[espece]` (girafe environ 0,55, quadrupèdes environ 0,8).

### E3 : HAUT (à confirmer en Studio). Pivot et orientation des modèles importés jamais normalisés (B14 et B15 de l'audit V2, toujours ouverts)

- **Où** :
  - `Track.lua:298` et `:505` : `PivotTo(CFrame.new(pos))`.
  - `WildRushServer.server.lua:821` et `:826` : boss.
  - Montures : idem.
  - `grep WorldPivot` ne trouve **aucune** occurrence dans `src/`.
- **Scénario** :
  - Si le `WorldPivot` du modèle importé est le centre de la boîte englobante (cas courant pour un Model sans PrimaryPart) et non l'origine au sol, alors `ScaleTo` garde ce pivot et `PivotTo(y = 0)` enfonce l'animal de la moitié de sa hauteur.
  - L'avant Blender (-Y) combiné à l'export par défaut peut donner un avant +Z dans Roblox : les animaux regarderaient la caméra, et AnimPivots/AnimGroups (qui supposent avant = -Z) classeraient la tête du côté de la queue.
  - Les éléments posés par boîte englobante (bateau, enclos, visiteurs, décor) ne sont pas concernés : seuls ceux posés par pivot le sont.
- **Correctif minimal** : dans `AssetLoader.template`, une seule fois par gabarit, faire `model.WorldPivot = CFrame.new(cx, minY, cz)` à partir de `HubScene.boundsOf`. Ajouter un contrôle d'orientation dans RenderDiag : la pièce « Tete* » doit avoir un z local négatif. Si l'orientation est fausse, appliquer `CFrame.Angles(0, math.pi, 0)` au pivot du gabarit.

### E4 : MOYEN. Boss : un seul modèle approuvé utilisé, gabarits incohérents, et le boss charge à reculons

- **Où** : `WildRushServer.server.lua:698-699` (clé d'asset : `config.Id`, sinon « Lion »), `:704-707`, `:719-726` et `:821-826`.
- **Scénario** :
  - Seul le Lion ancestral prend un FBX. Buffle alpha, Éléphant ancestral, Minotaure, Kirin, Hydre, Gorille, etc. ont pourtant un modèle approuvé de leur espèce (`Assets.Animals[Species]`), mais passent en forme procédurale. Parmi elles, seules 8 espèces ont une forme dans ModelFactory : sinon le repli est « Buffalo », donc le Minotaure alpha apparaît comme un buffle géant.
  - Le facteur de repli `2.2 * H / 9` s'applique à des formes procédurales natives de 6 à 8 studs :
    - Buffle alpha (H 8) : environ 12 studs de haut et 8,6 de large, plus large qu'un couloir (8).
    - Éléphant ancestral (H 11) : environ 21 de haut et 14,5 de large, soit 2 couloirs, alors que la charge annonce des couloirs individuels.
    - À comparer : le lion approuvé fait exactement 9.
  - Le boss garde l'orientation -Z (de dos au cavalier) pendant l'introduction et la charge, alors que `bz` va de -70 vers 0, vers le cavalier : il **recule** vers le joueur.
  - Pas d'`AnimalRig` sur le boss : il reste rigide.
- **Correctif minimal** :
  - Clé d'asset : `Assets.Animals[config.Id] or Assets.Animals[config.Species]`.
  - Pose : `PivotTo(... * CFrame.Angles(0, math.pi, 0))`.
  - Pour le repli, mesurer `GetExtentsSize` et viser `config.Height` comme pour l'asset (supprimer le 2.2), avec une largeur bornée à `LaneWidth * #attack.Lanes`.
  - Appeler `pcall(AnimalRig.build, model, config.Species)`.

### E5 : MOYEN. Animaux sauvages : aucun garde-fou de gabarit, longueurs supérieures au plafond annoncé, chevauchements

- **Où** : `Track.lua:271-283` (ni pcall autour de `GetExtentsSize`/`ScaleTo`, ni contrôle après coup) et `Spawner.lua:27` (`MinSpacing = 7`).
- **Mesures** (manifestes `art/out/models*/manifest_*.json` multipliés par `AnimalHeight`) : Panthère des neiges 14,2 studs de long, Jaguar 13,8, Puma 12,8, Hippopotame 12,2, Ours polaire 11,6. Le commentaire d'`Assets.lua:110-112` annonce une longueur d'au plus 11,5 à 12 studs.
- **Scénario 1** : deux jaguars d'un même troupeau placés à 7 studs (`MinSpacing`) dans le même couloir se chevauchent sur environ 7 studs.
- **Scénario 2** : un FBX avec une pièce parasite large (sol, gabarit) donnerait un « aplat » géant sur la piste. C'est le même scénario que le canon, sans aucun repli. Une erreur levée dans `ScaleTo` casse aussi `populate` pour tout le segment.
- **Correctif minimal** :
  - Envelopper la mise à l'échelle dans un pcall.
  - Après mise à l'échelle, exiger `max(X, Z) <= min(2.6 * H, 15)`, aucune pièce de plus de 1,5 fois cette taille, et une hauteur dans [1,5 ; 10]. Sinon, détruire le modèle et passer au repli procédural, avec un avertissement (voir §4).
  - Faire dépendre `MinSpacing` de la longueur (par exemple 0,6 x longueur, au moins 7).

### E6 : MOYEN. Budgets : 48 animaux de 20 à 39 pièces, hors du budget décor, et réplication de toutes les pistes

- **Où** :
  - `Track.lua:443` : `ring = ringSize + 1` = **6** emplacements. Avec `Spawner.MaxPerSegment = 8`, on obtient **48** modèles, plus le partant, les animaux scriptés et les renforts. Le commentaire de `Spawner.lua:21` (« 5 segments = 40 ») est faux.
  - `SceneryClient`/`Scenery.Budgets` (400 / 180 pièces, 60k / 25k triangles) ne comptent **que** le décor.
- **Ordres de grandeur** (manifestes) : 20 à 39 pièces et 550 à 1 550 triangles par animal. Pour 48 animaux, cela fait environ 1 000 à 1 900 pièces et 30k à 60k triangles. Sur mobile, les animaux pèsent 2 à 3 fois tout le budget décor (180 pièces, 25k triangles).
- **StreamingEnabled** : absent de `default.project.json`, donc la valeur dépend du fichier de place (inconnue).
  - Si le streaming est **désactivé**, chaque client reçoit les pistes de tous les joueurs (`TrackSpacingX = 400`) : 12 joueurs font environ 576 rigs dans le DataModel, tous parcourus par AnimalAnimator.
  - Si le streaming est **activé**, le mode de streaming par défaut des Model (non Atomic) peut livrer des rigs incomplets. Or `AnimalAnimator.register` (`:18-29`) ne recense les `J_*` **qu'une fois**, à l'ajout du tag : des articulations manquantes ne seront jamais animées.
- **LOD** : aucun (pas de `RenderFidelity`, ni d'ombre réduite pour les animaux sauvages).
- **Coût Motor6D** : pour 48 rigs d'environ 10 articulations, à 16 x 60 Hz plus 32 x 20 Hz, on compte environ 1 600 poses par seconde et environ 16k écritures de `Transform` par seconde. C'est acceptable sur PC et limite sur mobile, d'autant qu'E1 fige déjà la plupart de ces poses sans le vouloir.
- **Correctif minimal** :
  - `model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic` pour les animaux, montures et boss (dans `AnimalRig.build`).
  - Dans AnimalAnimator, recenser à nouveau les articulations si la table est vide, ou sur `DescendantAdded`.
  - Fixer `Workspace.StreamingEnabled` explicitement (Rojo : `"Workspace": {"$properties": {...}}`).
  - En qualité Low : `MeshPart.RenderFidelity = Performance` et `CastShadow = false` pour les animaux sauvages.
  - Ramener `MaxPerSegment` à 6 sur mobile, ou compter les animaux dans le budget.

### E7 : MOYEN. `AnimalCache` n'est jamais purgé (point 8 de l'audit V2, toujours ouvert)

- **Où** : `Track.lua:264-297`. La clé `variant.Id .. ":" .. i` n'est jamais évincée ; `hideSlot` met seulement `Parent = nil`.
- **Scénario** : sur une longue course (5 îles, environ 10 espèces par île, plusieurs variantes, 8 rangs, 6 emplacements), le serveur accumule des centaines de modèles riggés par joueur.
- **Correctif** : une LRU par emplacement (par exemple 12 entrées). Dans `hideSlot`/`populate`, détruire les modèles non réutilisés au-delà de ce plafond.

### E8 : MOYEN. Limite de 31 Highlight : la surbrillance du lasso peut sauter

- **Où** :
  - `WildRushServer.server.lua:466-474` (VariantTint) et `:498-505` (SkinTint), sur **chaque** monture, répliquées à tous les clients.
  - `:709` et `:727` (BossSkin).
  - `FlightFX.lua:339` (cible du lasso).
- **Scénario** : avec 3 surbrillances par joueur plus 1, au-delà d'environ 10 joueurs en combat de boss, on dépasse 31. Roblox ignore alors certaines surbrillances sans erreur, éventuellement celle de la **cible du lasso**, qui est un retour de jeu essentiel. Chaque Highlight coûte aussi une passe de rendu sur mobile.
- **Correctif** : côté client, mettre `Enabled = false` sur les Highlight des montures des autres joueurs (dans RideFX, à la détection d'une monture qui n'est pas la sienne). Mieux encore : teindre la variante ou le skin par la couleur des pièces plutôt que par un Highlight.

### E9 : MOYEN. Zoo du hub : 55 espèces affichées en tigre, et animaux qui traversent les clôtures

- **Où** : `BoatFactory.lua:295-299`, qui utilise `ModelFactory.buildAnimal` (8 formes seulement, repli « Tiger », `ModelFactory.lua:184`), et `HubScene.WanderHalf = 3.2` pour un enclos de 11.
- **Scénario** :
  - Un fennec, un manchot ou un yak capturé apparaît comme un tigre teinté, alors que les 63 FBX approuvés sont en cache serveur.
  - Éléphant procédural : corps de 7 studs plus trompe, soit une demi-longueur d'environ 4,5. Avec la promenade de 3,2, il atteint 7,7, au-delà de la demi-clôture (5,5) : il traverse les clôtures.
- **Correctif** : cloner `Assets.Animals[espece]` à l'échelle `AnimalHeight`, avec une longueur bornée à `PenTarget - 1`. Calculer la promenade par animal : `half = max(0, 5.5 - demiLongueur - 0.3)`.

### E10 : FAIBLE. Acacias rarement posés dans la plaine de savane (assets `acacia_a/b` presque inutilisés)

- **Où** : `Scenery.lua:1025-1029`. La place disponible vaut `avail = inner + FootOverlap - 0.5 - Field`, soit `inner - 20.5`, entre 8,5 et 11,5 studs (un peu plus avec le jitter).
- **Calcul** : le rayon de recette vaut R = 7,6 pour AcaciaA (houppier 11x9) et R = 8,8 pour AcaciaB. Le diamètre minimal 2r (échelle 0,8) vaut donc 12,2 et 14,1, supérieur à la place disponible. Les 6 essais échouent sauf là où la falaise recule. Pourtant AcaciaA et AcaciaB pèsent 3 + 3 dans `Plane2` (`:174-175`) : beaucoup de tirages sont perdus et la savane manque de son arbre emblématique.
- **Correctif** : réduire l'échelle comme pour les sommets (`:1078`), avec `scale = min(scale, (avail / 2) / kind.R)` et un plancher à 0,55. Vérifier dans `tests/environment.luau` une fréquence minimale, et pas seulement une occurrence.

### E11 : FAIBLE. Gabarit des visiteurs sans effet réel

- **Où** : `BoatFactory.lua:206-208`. Le modèle est ramené à `sy = 5`, puis on teste `3 < sy < 8` : toujours vrai. Aucune emprise n'est contrôlée (`visitor_family1` est un groupe de 6 studs de large).
- **Correctif** : borner `max(sx, sz) <= 7` et le nombre de pièces (au plus 40).

### E12 : FAIBLE. `IslandMap` chargée à environ 100x mais jamais lue

- **Où** : `WildRushServer.server.lua:76-84`. Aucun `FindFirstChild("IslandMap")` côté client : la carte coûte un LoadAsset et de la mémoire chez chaque client, pour rien.
- **Correctif** : supprimer le chargement, ou l'échelonner (environ 60 studs) au moment où MapUI la consommera.

### E13 : FAIBLE. `LionAncestral` n'a ni `AnimalHeight` ni entrée `AnimalConfig`

- **Où** : `WildRushServer.server.lua:451`. L'expression `Animals[name].RideHeight` est **hors** du pcall. Si l'animal exclusif devient montable, `getMount` lève une erreur.
- **Correctif** : ajouter `AnimalHeight.LionAncestral` et une garde `Animals[name] and ...`.

### E14 : FAIBLE. Pièces encore « requêtables »

- **Où** :
  - `WildRushClient.client.lua:2619` : la pièce d'ancrage `CaptureAnnounce` garde `CanQuery`/`CanTouch` à `true`.
  - Animal approuvé dont `AnimalRig.build` échoue (pcall) : il garde les propriétés FBX par défaut (`CanCollide`/`CanQuery` à `true`).
- **Scénario** : le rayon de sol de FlightFX (`:362`, `:478`) peut toucher ces pièces. Le filtre par attribut couvre les animaux, mais pas l'ancrage d'annonce.
- **Correctif** : mettre `CanQuery`/`CanTouch` à `false` sur l'ancrage. Dans `Track.addAnimal`, forcer `CanCollide`/`CanQuery`/`CanTouch` à `false` sur toutes les pièces, avant le rig.

### E15 : FAIBLE. Anneau de cible de taille fixe

- **Où** : `FlightFX.lua:73`. `TargetRing` mesure 7x7, alors que les animaux vont de 1,3 à 14 studs de long. Sur un jaguar, l'anneau désigne mal la cible.
- **Correctif** : faire suivre à l'anneau l'emprise de la cible : `max(ext.X, ext.Z) + 1`, borné entre 5 et 15.

## 2. Cohérence caméra / échelle

Valeurs en portrait 390x844 : d = 152, caméra à 131,6 studs de haut, largeur visible au cavalier de 66 studs.
Valeurs en paysage 16:9 : d = 50, largeur visible environ 83 studs.

| Élément | Taille | Lecture à l'écran (portrait) | Verdict |
|---|---|---|---|
| Plaine | 6 couloirs x 8 = 48 studs | 73 % de la largeur | correct |
| Falaises | bord intérieur à 29-32 studs, hauteur 14-30 | seulement 1 à 4 studs de paroi visibles de chaque côté (bords d'écran) | correct (cadre), aucune occlusion : la caméra est bien plus haute |
| Cavalier | environ 5 studs (R15) | environ 7,5 % de la largeur, environ 25-30 px | visible mais petit ; ne pas le réduire davantage |
| Animaux | 2,0 à 9,1 de haut, 1,3 à 6,4 de large, jusqu'à 14 de long | les petits (Crocodile 2,0, Anaconda 2,3, Varan 2,4, Marmotte, Phoque, Pangolin 2,7) font environ 10-15 px de haut | **35 espèces sont plus basses que le cavalier**. Lisible grâce à la longueur et au Highlight, mais « animal plus grand que le cavalier » n'est vrai que pour environ 25 espèces. Recommandation : hauteur ou emprise minimale de 3 studs |
| Obstacles hauts | 6 x 5 x 12 (Rock, Serac, Statue...) | 2,4 fois le cavalier, 75 % d'un couloir | bien lisibles |
| Obstacles sautables | 6 x 3 x 2,5 | même hauteur que les petits animaux (Crocodile 2,0) | risque de confusion entre petit animal et souche ; la couleur et la forme doivent les distinguer |
| Bateau | `ellipseCover` (31 x 18 x 1,06) : environ 88 studs pour une coque de 62x40 (gabarit 60-170) | caméra du hub séparée | correct |
| Enclos | 11 studs, clôture de 2 | voir E9 (promenade de 3,2) | à ajuster |
| Boss | approuvé : 9 ; repli : environ 12 à 21 | voir E4 | incohérent |

## 3. Tailles magiques incohérentes entre modules

| Valeur | Où | Incohérence |
|---|---|---|
| `SegmentLength 150`, `LaneCount 6`, `LaneWidth 8` | `Spawner.lua:20-31` (copies) | dupliquées depuis GameConfig ; elles divergeront au premier réglage |
| « 8 x 5 = 40 modèles » | `Spawner.lua:21` | en réalité 6 emplacements, soit 48 (`Track.lua:443`) |
| « enclos 10.4, couloir 10 » | `Assets.lua:110-111` | `HubScene.PenTarget = 11`, `LaneWidth = 8` ; plafonds calculés sur de mauvaises bases, et longueurs réelles au-delà (E5) |
| « AnimalHeight = RideHeight x 1.14 » | `Assets.lua:109` | faux pour Éléphant, Buffle, Crocodile et Vautour (E2) |
| Hauteur par défaut d'un animal | `Track.lua:273` (`or 6`), `WildRushServer:451` (`or RideHeight`), boss (`BOSS_HEIGHT 9`, `:691`) | trois replis différents |
| `CANNON_TARGET = 12` | `Track.lua:141` | `art/MANIFEST.json` : « ~9 studs » ; le commentaire de `Track.lua:166` parle de 9,2 |
| Facteur 2,2 du boss de repli | `WildRushServer:725` | sans lien avec `config.Height` (E4) |
| `WallMin = 29` (« FieldHalf 23 + 6 ») | `Canyon.lua:22` | codé en dur, non dérivé de `GameConfig.FieldHalf` |
| `DeckHalfX = 31`, `DeckHalfZ = 18` | `HubScene.lua:16-17` | recopiés à la main depuis `Hub.PenColumns` / `PenRows` |
| `BoatFactory.DeckTop = 4`, pont de repli à 3,5 | `BoatFactory.lua:107`, `:75` | cohérents entre eux, mais sans constante partagée avec HubScene |
| `NEAR / FAR = 70 / 140` | `AnimalAnimator.lua:14` | incompatibles avec `CameraRig.MaxDistance 160` (E1) |
| `AssetMaxFootprint = 40` | `Scenery.lua:59` | un décor de plan 2 dispose d'au plus environ 11,5 studs de bande : 40 permettrait de couvrir presque toute la plaine (48). Borner à `2 * avail` |
| `TargetRing` 7, `LassoRange` 10 | `FlightFX.lua:73`, `GameConfig.lua:41` | anneau sans rapport avec la taille de la cible (E15) |

## 4. Proposition : un garde-fou d'échelle unique (`AssetGauge`)

**Module pur** `ReplicatedStorage/WildRush/AssetGauge.lua`, testable sous Lune comme `HubScene.fitLongest`. Il contient la table des familles et la décision.

```lua
AssetGauge.Families = {
  -- Measure : "Y" (hauteur) ou "XZ" (plus grande dimension horizontale) ; Target fourni par l'appelant si nil
  Animal  = { Measure = "Y",  MinY = 1.5, MaxY = 10,  MaxFoot = function(h) return math.min(2.6 * h, 15) end, MaxParts = 40, Physics = "ghost" },
  Boss    = { Measure = "Y",  MinY = 6,   MaxY = 14,  MaxFoot = function() return 16 end, MaxParts = 60, Physics = "ghost" },
  Decor   = { Measure = "Y",  MinY = 0.5, MaxY = 16,  MaxFoot = function(_, ctx) return ctx and ctx.Avail or 12 end, MaxParts = 8, Physics = "ghost" },
  Visitor = { Measure = "Y",  Target = 5, MinY = 3, MaxY = 8, MaxFoot = function() return 7 end, MaxParts = 40, Physics = "ghost" },
  Cannon  = { Measure = "XZ", Target = 12, Min = 8,  Max = 16,  Physics = "ghost" },
  Pen     = { Measure = "XZ", Target = 11, Min = 8,  Max = 16,  Physics = "ghost" },
  Boat    = { Measure = "XZ", Min = 60, Max = 170, Physics = "ghost" },
  Map     = { Measure = "XZ", Target = 60, Min = 40, Max = 80, Physics = "ghost" },
}
-- decide(family, sizeAfter {x,y,z}, largestPart, partCount, target) -> ok, reason
```

**Côté serveur et client** : `AssetLoader.guard(model, family, target, ctx)`. Il est appelé partout où l'on fait aujourd'hui `ScaleTo` (`Track.addAnimal`, `buildApprovedMount`, `buildBossModel`, `Track.new` (canon), `BoatFactory.placeStage/placePen/visiteurs`, `SceneryClient.buildAsset`). Il enchaîne les étapes suivantes :

1. **Pivot** : une seule fois par gabarit (dans `AssetLoader.template`), faire `WorldPivot = CFrame.new(cx, minY, cz)` (E3). Le contrôle d'orientation est optionnel : attribut `FrontAxis` posé par le script Blender, ou heuristique « pièce Tete* en z négatif ».
2. **Échelle relative** : `model:ScaleTo(model:GetScale() * target / mesure)`. Le calcul est relatif, donc sûr même pour un clone déjà mis à l'échelle ou repris d'un pool.
3. **Nouvelle mesure** : boîte englobante (`HubScene.boundsOf`), plus grande pièce et nombre de pièces. On rejette si une seule pièce dépasse 1,5 fois l'emprise maximale (cas de la « Plateforme » du canon, `GIANT_PART`).
4. **Physique par famille** (« ghost ») : `Anchored`, et `CanCollide`, `CanQuery` et `CanTouch` à `false` (E14). Ombre portée selon la qualité. `ModelStreamingMode = Atomic` pour Animal et Boss (E6).
5. **Refus** : `warn(("[AssetGauge] %s id=%s famille=%s taille=%.1fx%.1fx%.1f hors [%s] -> repli procedural"):format(...))`, **une fois par id** (table `warned[id]`). On met `cache[id] = false` pour les familles en masse (Animal, Decor), comme le fait déjà `SceneryClient`, puis on retourne `nil`. L'appelant garde son repli procédural actuel.
6. **Diagnostic** : attribut `AssetGauge = "ok|scaled x0.0123|fallback:<raison>"` sur le modèle, que RenderDiag peut lister. Cela rend visibles en jeu les cas « écran beige » ou « bateau invisible ».

Ce module remplace cinq logiques ad hoc (bornes x0,5-x1,3 du canon, `PenGauge`, `BoatGauge`, `Scenery.assetSizeOk`, gabarit des visiteurs). Il ferme aussi E3, E5, E11, E12 et E14 avec le même code.

## 5. Ce qui va bien

- Le décor client a un vrai garde-fou (`Scenery.assetSizeOk`), un repli procédural définitif, un plafond de 8 pièces par asset, et il est désactivé en qualité Low. La pose par boîte englobante y est indépendante du pivot.
- Les pièces procédurales sont réglées correctement sur tous les plans : `Track` (obstacles, caisses, canon), `SceneryClient`, `BoatFactory`, FX et selle ont tous `CanCollide`/`CanQuery`/`CanTouch` à `false`, ce qui évite qu'ils bloquent la caméra ou le lasso.
- Le pont du hub n'a pas besoin de collision : le joueur y est ancré (`WildRushServer:1039`).
- Les falaises restent hors de la zone de jeu (au moins 29 contre 26) et ne masquent jamais rien, puisque la caméra est 132 studs au-dessus.
- L'aperçu boutique se cadre sur la boîte englobante : il est insensible à l'unité.

## 6. À vérifier en Studio (non vérifiable hors moteur)

- Pivot et orientation réels des FBX (E3). Le `print` à faire : `model:GetPivot().Position.Y - select(2, model:GetBoundingBox()).Position.Y`.
- Comportement de `Motor6D.Transform` avec un `Part0` ancré, et streaming partiel des rigs (E6).
- Vraie hauteur du dos de la girafe et des autres espèces (E2).
- Nombre de surbrillances effectivement rendues à 12 joueurs (E8).
