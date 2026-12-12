# A1 : audit STRUCTURE ET ENVIRONNEMENT (hub et monde) : lecture seule

Branche claude/lucid-wozniak-o23lf0, tête 8249046. Aucun fichier source modifié. Rien n'a été vu dans Studio : tout ce qui est marqué
**[CODE]** est établi par la lecture du code et d'un calcul Python sur les nombres de `Config.Map2` ; **[STUDIO]** reste à confirmer au rendu.
Priorités : P1 bloquant, P2 fonctionnement, P3 visuel, P4 finition. Le blocage « le jeu ne se lance pas » est clos (non audité).

## 0. Comment chaque famille calcule sa hauteur Y (réponse à la question (a))

Le sol est UNE Part plate `Ground` (Scenery.relief / Builder.build : `Builder.lua` ~2353, haut à Y = 0), plus quelques collines en calotte
sphérique (`MapGeo.hillHeight`), plus le plateau du château (Y = `Map2.castle.h` = 10). Aucun `Terrain` n'est utilisé (grep : 0 occurrence de
Terrain, FillBlock, Material.Water). Source de vérité du relief : `MapGeo.groundY(x, z)` = 10 sur le plateau (et le palier du pont), sinon hauteur de colline, sinon 0.

| Famille | Calcul de Y | Verdict |
|---|---|---|
| Place (Scenery.plaza) | constantes : dalle 0,42, rebord 0,36, halle/étals/fontaine à Y fixes (0,7 / 1,5 ...) | cohérent avec Ground = 0 |
| Chemins (Scenery.paths) | `base (p.y ou 0) + 0,28/0,34` (pavé) ou `0,04/0,10` (terre), dalles de 0,2 | cohérent ; « Court » en `y = 10` |
| Eau (Scenery.rivers / lakes) | plaques de 0,3 d'épaisseur centrées à 0,49 à 0,79 (rivières), 0,79 (lacs), 0,85 (douve), 1,15 (fontaine) | PLAQUES FLOTTANTES au-dessus du sol (voir G) |
| Territoires (Builder.build ~2395-2480) | tout est construit à Y = 0 puis `liftFolder(folder, G.groundY(t.x, t.z))` (décale chaque Part du dossier) ; nids/gardiens recalés à la main (`pos = 3,2 + y0`) | correct pour la cour de Zed (+10) ; décor thématique Scenery.gus/mara/zed reçoit `y0 = 0` puis est décalé par liftFolder |
| Pièges (Builder ~2640) | `gy = G.groundY(L.cx, L.cz)` puis `gy + dy` | correct |
| Bases (Builder ~2512) | plateforme à Y centre 0,5 (dessus 1,0), pads 1,2, spawn 1,2 ; BasePlate d'amélioration centre 0,52 (dessus 1,02) | marche de 1 stud entre sol et plateforme, sans rampe (voir D) |
| Maisons procédurales (proceduralHouse) | socle 1,3 ; murs à partir de 1,6 | cohérent avec la plateforme |
| Maisons / bases Blender (Builder.baseUpgrade ~1296) | niveaux 2-7 : `cy = 1 + size2.Y/2` (pose sur 1,0) ; niveaux 1 et 8 : `cy = size2.Y/2` (pose sur 0, soit 1 stud SOUS le dessus de la plateforme) | incohérence d'un stud (F2) |
| Modèles Blender (Assets.place, Placement, Decor) | `(groundY ou 0) + bbox.Y/2` ; `it.y = P.groundY(x, z)` partout dans Placement | correct si la boîte englobante du modèle est propre ; c'est la seule source possible d'un objet « sous le sol » côté Blender (E1) |
| Forêt procédurale | `y = G.groundY` ; tronc `y + trunk*sc/2` | correct |
| Hub (HubWorld) | Ground = cylindre Ø420 centre -1 ; place 0,1 ; portails 0,45-0,55 ; piliers à mi-hauteur | cohérent |

## A. Objets qui flottent ou sont sous le sol

### A1. [E1] « Arène : drapeau et inscription sous le sol » : cause NON trouvée dans le code procédural : P2 (à confirmer en Studio)
- **Symptôme** : rapporté par l'utilisateur ; je ne peux pas le reproduire sans Studio.
- **Preuve [CODE]** : tout ce que l'arène pose à la main est au-dessus du sol : `Scenery.arena` (`Scenery.lua:647-676`) : sable 0,12, gradins et mur centrés à mi-hauteur,
  poteau `ArenaSign` centré à Y = 4 (haut 8, donc de 0 à 8) + étiquette à +6 ; panneau Decor « Arena » (`sign_base`, `DecorData.lua:90`) et pad « 🌀 Arène »
  (`Builder.lua` ~2675) à Y = 0,55 sur sol plat (l'arène (-265, 165) est loin de toute colline). Aucun « drapeau » n'existe dans Scenery.arena : le seul drapeau
  d'arène est celui d'un modèle Blender (`props.flag`, `Config.lua:777/795`, posé par Builder.dressArena/dressCastle avec `put("props", "flag", ..., 18.5, ...)` pour le château) ou
  la bannière `flag_banner` (place du marché). Les « drapeau + inscription » de l'arène sont donc probablement des modèles Blender
  (colisée `arena_colosseum`, `DecorData.lua:77`, y0 = 0, mis à l'échelle sur `length = 84`) dont la boîte englobante contient une pièce parasite (support, plan invisible)
  ou un pivot excentré : `Assets.place` centre la BOÎTE, pas le visible.
- **Autre piste** : l'étiquette Decor (`Decor.lua:722` `E.label`) s'accroche à la pièce la plus HAUTE du modèle ; si celle-ci est sous le sol (modèle posé trop bas), le texte l'est aussi.
- **Correction minimale proposée** : (1) un diagnostic serveur après `Decor.build` / `dressArena` : pour chaque modèle posé, journaliser `bbox.Min.Y - groundY` et la plus basse pièce « Flag/Sign » ; (2) si
  la mesure confirme, forcer `y0` positif dans `DecorData.arena_colosseum.y0` ou poser les panneaux d'arène en procédural (`Scenery.arena` : ajouter un mât + oriflamme, ~3 Parts, à Y = sol + hauteur).
- **Risque** : faible (données de décor). **Test automatisé** : dans `tests/decor.luau`, runtime factice : pour chaque slot de famille ancrée/panneau, asserter `y >= groundY` et, avec un modèle factice à boîte décalée, que le pied de la boîte posée est >= groundY - 0,05.
- **Fichiers** : `ServerScriptService/Decor.lua`, `ReplicatedStorage/DecorData.lua`, éventuellement `ServerScriptService/Scenery.lua` (fonction arena).

### A2. Nids qui flottent de 0,65 stud : P3 [CODE établi, rendu à confirmer]
- `Builder.lua:2453` : `Nest` = cylindre vertical de hauteur 0,7 centré à Y = 1 (dessus 1,35, dessous 0,65) ; `NestStraw` (1,32) le recoupe ; l'anneau doré est à 0,5 + ni x 0,06.
  Le tertre flotte donc 0,65 au-dessus de l'herbe (un joueur ne voit qu'un disque sans pied).
- **Correction** : Y du tertre = 0,35 (posé), paille 0,72, marqueur inchangé ; ne PAS toucher `pos = 3,2 + y0` (position de l'œuf lue par Main). **Risque** : nul (visuel ; `mound` est lu par Main pour l'animation d'œuf : vérifier `Main` avant). **Test** : test Builder runtime factice : `mound.Position.Y - mound.Size.X/2 >= 0`.
- **Fichiers** : `Builder.lua` (bloc nids).

### A3. Bancs du hub sans pieds : P3 (repli procédural seulement)
- `HubWorld.lua:333` : assise centrée à Y = 1,6 (bas 1,3), dossier sans pied : le banc flotte à 1,3 stud. Remplacé par le modèle Blender si chargé (`Hub.server.lua:50`) ; visible seulement en repli.
- **Correction** : ajouter 2 pieds (2 Parts) ou baisser l'assise à 0,9 et supprimer la dépendance au centre. **Fichier** : `Hub/ServerScriptService/HubWorld.lua`.

### A4. Modèles de niveau 1 et 8 enfoncés d'un stud : P4 à confirmer
- `Builder.lua` ~1296 : `cy = size2.Y/2` sans le `+ 1` des maisons : le bas du modèle est à 0, le dessus de la plateforme à 1,02. Si le modèle inclut son propre soubassement, c'est voulu ; sinon son premier stud est invisible. **[STUDIO]**.

## B. Murs invisibles, collisions, zones d'eau

Inventaire des volumes bloquants [CODE] : `BoundWall` x4 (Scenery.lua:684, Transparency 1, hauteur 100) ; `RiverWall` x N (Scenery.lua:274, mur 1,5 x 40 le long de la LIGNE MÉDIANE de la rivière du Nord, coupé seulement aux ponts : `MapGeo.riverWalls`) ;
`ReliefWall` (Builder.lua ~1759, 14 de haut, devant la crête Blender) ; `InvisibleWall` x4 + `InvisibleCeiling` (hub, HubWorld.lua:164) ; `ZoneGate` (Builder.lua:2433, cylindre néon solide 12 de haut couvrant tout le territoire verrouillé, rendu traversable par le client) ;
`CastleCliff` / `CourtWall` / donjon (solides voulus). **L'eau elle-même n'a AUCUNE collision** (`CanCollide = false` partout : rivières, lacs, douve, fontaine).

### B1. [Z] Joueur tombé du pont du château : poche fermée sous la falaise : P1 (soft-lock) [CODE établi ; chute réelle à confirmer en Studio]
- **Symptôme** : « au niveau de Z (Zed / château), quand le joueur tombe du pont dans l'eau, il se retrouve derrière un mur invisible ».
- **Preuve** : `MapGeo.reachable` (MapGeo.lua:315) déclare lui-même une « bande close » entre la falaise du château (z1 = -135) et la rivière du Nord, à l'est du pont (x > 221, z de -135 à la ligne de la rivière) :
  « on n'y accède ni par le pont ni par le plateau ». Mais la rivière n'a pas de rive solide : le mur invisible est sur la LIGNE MÉDIANE (Scenery.lua:274), l'eau est une plaque non solide
  (Scenery.lua:262), donc on y accède en SAUTANT par-dessus les rails du pont de pierre (`CastleBridgeRail` 1,6 de haut, Scenery.lua:291 ; saut de personnage ~7 studs) ou en tombant du pont en bois. Le joueur atterrit
  au sol (Y = 0) dans la rivière, côté nord du mur médian : la falaise (11,5 de haut, solide) ferme le nord, `BoundWall` l'est, le mur médian le sud. `SpawnGuard` (Spawn.PRESETS : floorY -25, half 590) ne le replace
  que s'il est sous le sol, en chute libre ou hors zone : ici il est « dans la zone ». Pour le joueur le mur médian est invisible et la poche n'a pas de sortie.
- **Cause** : (1) mur placé au milieu de l'eau et non sur les rives ; (2) garde-fous des ponts non étanches (rails bas, rails du pont en bois sans collision, voir B2) ; (3) aucune sortie de secours.
- **Correction minimale (3 volets)** : (a) rails des ponts : `CanCollide = true` et hauteur 3,2 (`Scenery.lua:291` et `:308`), sans rail bas sur les 2 m d'entrée ; (b) filet de sécurité serveur : dans la boucle serveur existante (SpawnGuard.attach, ajouter une raison `water` dans `Spawn.rescueReason`) si
  `G.waterEdgeDist(x, z, false) < -1` pendant > 3 s sans être sur un pont/ponton (`G.bridges`, `G.onDock`) ou si `G.reachable` renvoie « bande close », replacer au dernier point sûr / à l'extrémité sud du pont ; (c) option propre : remplacer le mur médian par DEUX murs de rive (offset ± width/2 - 0,5) et rendre l'eau
  solide-nage impossible = plus lourd : à ne faire qu'avec la refonte de l'eau (G).
- **Risque** : (a) faible (le saut du pont devient impossible) ; (b) faible si le seuil est généreux et si les ponts sont exclus (faux positifs = téléportations parasites) ; (c) moyen.
- **Test automatisé** : `tests/` MapGeo pur : pour un échantillon de points de la bande close, asserter que `Spawn.rescueReason` renvoie « water » / « enclosed » ; test Scenery runtime factice : tous les `*BridgeRail` ont CanCollide true.
- **Fichiers** : `ReplicatedStorage/Spawn.lua`, `ReplicatedStorage/SpawnGuard.lua`, `ServerScriptService/Scenery.lua` (fonction rivers), `ReplicatedStorage/MapGeo.lua` (fonction reachable, éventuellement `enclosed`).

### B2. Ponts en bois : on tombe sur les côtés, atterrissage de l'autre côté du mur médian : P2 [CODE]
- `Scenery.lua:308` : `BridgeRail` a `CanCollide = false` (rails décoratifs). Le pont Nord (-20, -203) et celui du Moulin (-286, -170) ne retiennent personne ; le mur médian (6 de passage = largeur du tablier, `bridgeHalfGap`) empêche ensuite de revenir au pont depuis l'eau (tablier à 0,33-0,78 du sol : on ne passe pas dessous).
  Un joueur côté nord est cependant ramené par la rive nord (forêt) ; seul le château est un piège total (B1).
- **Correction** : voir B1 (a). **Fichier** : `Scenery.lua`.

### B3. Rivières secondaires sans mur : on traverse l'eau à pied : P3 (fonctionnel mais incohérent)
- Seule la rivière 1 a un mur (`G.riverWalls(1)`). `BrookMill` et `BrookWillow` (gué) sont des plaques sans collision : traversables partout, lacs aussi. Le gué (`FordStone`) est décoratif.
- **Correction** : aucune requise tant que l'eau reste une décoration ; à décider avec la refonte de l'eau (G).

### B4. Cylindre `ZoneGate` : P3
- `Builder.lua:2433` : cylindre plein Ø 2r+2 (jusqu'à 86 studs) de 12 de haut, néon rouge translucide 0,6, solide tant que le chapitre n'est pas réussi, étiquette « 🔒 » à son centre ; il englobe nids, gardiens, panneaux. Le client le traverse (CanCollide false) après déblocage (`Animations.client.lua:463`). Pour le joueur verrouillé : un grand disque rouge, pas une barrière (pas d'anneau).
- **Correction proposée** (P3) : anneau (cylindre creux = 24 segments de 1 Part, ou conserver 1 cylindre + `Transparency 0.85`), laisser la porte. **Risque** : moyen (le client lit `gate:GetAttribute`, tag ZoneGate, CanCollide). **Fichier** : `Builder.lua`, `Animations.client.lua`.

### B5. Hub : coins hors du disque : P4
- `HubWorld.lua:158-165` : sol disque Ø420 (rayon 210), murs sur un CARRÉ de ±212 : aux diagonales le sol finit avant les murs (rayon 210 contre 297 au coin) ; les collines (centre 250) ne touchent le sol qu'au rayon ~211. `SpawnGuard` hub (floorY -25, half 205) replace le joueur tombé : pas de soft-lock, seulement une chute de 25 studs. **Correction** : mur circulaire (24 segments) ou sol carré. **Fichier** : `HubWorld.lua`.

## C. Arbres

### C1. Arbres Blender traversables ; arbres procéduraux solides : incohérence : P2 [CODE]
- `Assets.place` (`Assets.lua:788`) force `CanCollide = false` sur TOUTES les pièces posées : arbres, sapins, rochers, buissons, cabanes, barrières, pont à rampes, moulin, maisons, bosquets Decor. Seuls les repères procéduraux gardent leur collision : tronc procédural (`Scenery.relief`, part() défaut CanCollide true, tronc 1,8 de large), tronc du hub.
  Résultat : le joueur traverse la quasi-totalité des arbres, cabanes et clôtures.
- **Correction minimale** : option `solid = { r, h }` de `Assets.place` (ou post-pose dans `Builder.dressWorld` / `Decor`) qui ajoute UNE Part invisible (Transparency 1, CanQuery false, CanTouch false) en cylindre/bloc de tronc (0,8 x 0,8 x 6 pour un arbre) ; budget : ~28 arbres plan + 5 à 16 arbres Decor = ~50 Parts, négligeable (budget `propsBudgetParts` à vérifier, le décompte ne doit pas être dans `total` pour ne pas bloquer les poses).
  Pour les cabanes : un bloc d'emprise (3 Parts). Pas pour les clôtures (hauteur de saut) sauf demande.
- **Risque** : moyen : l'IA des gardiens (`Guard`, clampToDisc, `stuckStep`) et les pathfinding simples peuvent se bloquer sur de nouveaux troncs : ne pas poser dans les territoires (`allowDomain` : les troncs de `Placement.plan` y sont exclus sauf cabanes/barrières). **Test** : test Builder/dressWorld runtime factice : chaque arbre posé a un collider, aucun collider dans un disque de territoire.
- **Fichiers** : `ReplicatedStorage/Assets.lua`, `ServerScriptService/Builder.lua` (dressWorld), `ServerScriptService/Decor.lua` (familles tree_*), `ReplicatedStorage/Placement.lua` si les rayons changent.

### C2. Placement dans les chemins : correct pour le plan, pas pour le hub : P3
- `Placement` : `G.blocked` rejette eau, place, chemin (`pathEdgeDist < r + 1,5`), ponts, bases (+4), territoires, secrets, plumes ; la forêt procédurale et les arbres Blender du plan passent tous par là : établi par le code. Le décor Decor passe par `mapFree` (même garde).
- Hub : `HubWorld.lua:366` : 46 arbres à rayon aléatoire 70-190 avec une `Random` fixe SANS test contre les arcs de portails (R = 62 et 108, demi-largeur 10,5), la mare (-125, 30, 36 x 18) ni les panneaux ; seul le village Blender retire les arbres sous son empreinte (`Hub.server.lua:92`). **[STUDIO]** pour savoir s'il en tombe dans un portail.
- **Correction** : rejeter un arbre si `dist` à un centre de portail < 18 ou dans le rectangle de la mare. **Fichier** : `HubWorld.lua`.

### C3. « Modèles déformés » : pas de preuve de déformation : P4
- `Assets.fitHeight` refuse un modèle hors ±10 % ; `ScaleTo` est uniforme ; les arbres reçoivent une échelle de classe (0,75 à 1,4) : aucune déformation non uniforme dans le code. Pour les ponts Blender : échelle d'après la LONGUEUR (`length`), la largeur suit : un pont plus long que large peut sembler large. **[STUDIO]**.

## D. Chemins qui ne se raccordent pas aux bâtiments : P3

### D1. Polylignes jusqu'au CENTRE des bases : P3 [CODE]
- `Map2.paths` B1 à B5 se terminent au centre de la base (`{0,-140}`, `{-205,-45}`...) : les 26 derniers studs sont SOUS la plateforme (dessus à 1,0 contre dalle à 0,34) : dalles perdues et, avec `dressPaths` (Builder ~1569), jusqu'à une dizaine de tuiles Blender sous la plateforme (Parts gaspillées). La plateforme (52 à 72) n'a ni rampe ni marches : ressaut de 0,66 à 1 stud (franchissable).
- Désalignement : B1, B2, B4 sont dans l'axe de la façade (la façade regarde la place) ; B3 (dernier tronçon (150,5) -> (200,-45)) arrive en diagonale à ~45 degrés et B5 à ~20 degrés de l'axe : le chemin entre par un coin/le côté de la plateforme, pas par le spawn.
- Les chemins de terre B1B2, B1B3, B3B5, B5B4 relient aussi les centres.
- **Correction minimale** : arrêter chaque chemin à `centre + 26 * direction de la façade` (point de spawn - 6) et ajouter une dernière dalle perpendiculaire ; dans les données : remplacer le dernier point par le bord de façade, et pour B3/B5 ajouter un point d'alignement 20 studs devant la façade. Ajouter un seuil de 3 marches (Parts) devant chaque plateforme (3 x 12 = ~15 Parts). **Risque** : moyen (`Placement.blocked` utilise ces polylignes ; `Traps`/`Guard`/`pathEdgeDist` aussi ; refaire les tests décor/placement). **Test** : test pur MapGeo : pour chaque base i, le chemin de la place se termine à moins de 3 de `G.bases[i].spawn` ou du bord de façade.
- **Fichiers** : `ReplicatedStorage/Config.lua` (Map2.paths), `ServerScriptService/Builder.lua` (seuils), `ServerScriptService/Scenery.lua` (paths).

### D2. Suppression des dalles d'un chemin voisin (`dressPaths`) : P3 [CODE]
- `Builder.lua` ~1590-1605 : quand un chemin est entièrement habillé, TOUTE Part nommée `PathStone` / `PathJoint` / `DirtPath` à moins de `pathWind + 6` d'un de ses segments est détruite, y compris celles d'un AUTRE chemin non habillé qui le croise ou le longe (B1/B1B2/B1B3 se rejoignent à (0,-140)). Trous visibles dans les croisements.
- **Correction** : marquer chaque dalle avec un attribut `Path = nom` à la création (Scenery.paths) et ne détruire que celles de ce nom. **Fichiers** : `Scenery.lua`, `Builder.lua`. **Test** : runtime factice : après dressPaths partiel, le nombre de dalles d'un chemin non habillé est inchangé.

## E. Objets qui tournent ou se déplacent sans raison

Inventaire [CODE] des animations de décor : pales du moulin (`Builder.animProps`, 10 Hz, `Main.server.lua:2088`, voulu) ; piste d'entraînement (`AssemblyLinearVelocity`, Z -14, voulu) ; rayures du tapis (tag BeltStripe, client) ; anneaux « Interactive » qui pulsent ; `EggHalo` (orbites des œufs : `Spin` en attribut) ; pulsation de transparence des `ZoneGate` verrouillées ; **tag `Bob`** (`Client.client.lua:2780-2800`) : tous les pets/modèles marqués respirent, et au-dessus de `PET_STATES.abilityMinTier` font un saut en vrille périodique (`Easing.abilityProgress`) ; fontaine / lueurs en particules ; Mère Poule qui picore (tag Hen).

### E1. Pales du moulin : rotation autour de l'axe LOCAL de la pièce, 10 fois par seconde : P3 [CODE + STUDIO]
- `Builder.lua:956` : `m.p1.CFrame = m.b1 * CFrame.Angles(0, 0, t * 0.5)` : tourne autour du centre de la pièce `Pales` ; si le centre de la pièce n'est pas sur l'axe du moyeu (cas probable d'un modèle Blender où la pièce regroupe les 4 pales), elles décrivent un cercle au lieu de tourner. À 10 Hz, 0,5 rad/s : saccadé. **Correction** : 20 Hz ou côté client en `RenderStepped` + pivot sur le moyeu. **Fichier** : `Builder.lua` (+ `Main.server.lua` si la cadence change). **Test** : aucun automatisable sans le modèle ; garder un test de bornes d'angle.
### E2. « Saut en vrille » des pets (`Bob`) : P3 si les pets du MONDE (non du joueur) font des vrilles sans raison visible ; à confirmer sur ce que l'utilisateur désigne. Réglage : `Config.PET_STATES.abilityMinTier` / `abilityInterval`. **Fichier** : `Config.lua`, `Easing.lua`.
- Aucun objet de décor statique (arbre, banc, rocher, lampadaire) n'a de script de rotation dans le code ; si l'utilisateur voit un tel objet bouger, c'est un modèle Blender animé ou un effet client : **[STUDIO]**.

## F. Bâtiments et maisons

### F1. Maisons Blender et de repli NON solides : on les traverse : P2 [CODE]
- Blender : `CanCollide = false` sur toutes les pièces (`Builder.lua` ~1306). Repli procédural : `box` crée `CanCollide = false` (`Builder.lua:1275`) : murs, toit, porte, perron, garage traversables. Seule la plateforme est solide ; l'intérieur (`HouseDecor`) ne l'est que pour `size[2] >= 3`. **Correction** : poser 1 à 3 colliders invisibles (murs arrière et latéraux : 3 Parts) par maison, ou rendre `HouseWall` solide (Parts déjà là, 0 Part ajoutée) pour le repli ; pour Blender : un bloc invisible emprise x hauteur, avec une porte ouverte si les joueurs doivent entrer (`HouseDecor` est un intérieur) : **décision de conception requise** (si on entre, laisser la porte libre). **Risque** : moyen (animations de montée de niveau, `Main` calcule des positions dans la base). **Fichier** : `Builder.lua`.
### F2. Proportions : P3 [CODE + STUDIO]
- Blender : emprise `size - 4` (52 à 68 studs de large) avec profondeur plafonnée à 26 : maison 2,4 fois plus large que profonde pour un modèle de proportions normales, d'où le risque de rapport étiré (ScaleTo uniforme, donc le plafond de 26 réduit aussi la largeur : la maison reste proportionnée mais plus petite que `size - 4`). Repli procédural : largeur `22 + 3,5 * niveau` (max 50), profondeur `11 + niveau`, murs `4,2 + 0,9 * niveau`, toit en dalle plate : volumes simples (14 à 30 Parts) : niveaux 2 à 5 quasi identiques (une boîte + un toit + 2 fenêtres).
### F3. « Maisons trop simples » : P3
- `Config.BASE_LEVELS2` (Config.lua:2420) : 8 niveaux nommés (Enclos, Chalet, Maison-Tour...) mais le repli ne distingue pas un chalet d'une maison-tour (niveau 3 : lampes seulement ; la tour de `alarm = true` n'est pas dessinée). Plafond de budget `houseBudgetPerBase = 160`. **Pistes** : par niveau, variante de toit (pignon via 2 dalles inclinées au lieu d'une dalle plate), fenêtres à volets, porche, tour d'angle niveau 3, étage niveau >= 4 : +6 à 12 Parts par maison, bien dans le budget. **Fichier** : `Builder.lua` (proceduralHouse), `Config.lua` (données de niveau) ; test : budget <= 160 par niveau et `DecorY/DecorZ` inchangés (HouseDecor).

## G. Eau : état actuel et plan d'amélioration

### G1. Représentation actuelle : P3 [CODE]
- Rivières : blocs plats Glass (0,3 d'épaisseur) bout à bout + un cylindre à chaque coude, Transparency 0,25, Y centre 0,49-0,79. Lacs : disque de verre 0,3 à Y 0,79 au-dessus d'un disque de sable (0,01). Fontaine : disque verre (1,15). Douve : bloc (0,85). Cascade : bloc vertical + `ParticleEmitter`. Aucune vague, aucun courant, pas de Terrain.
- Effets visibles : le joueur marche DANS la plaque, les pieds au sol à 0 sous une vitre qui flotte à 0,5-0,9 ; la berge du lac est une falaise de verre de 0,5 stud ; les plaques de rivière ont 3 hauteurs différentes pour éviter le z-fighting.
- **Textures d'eau [CODE, STUDIO]** : `Config.Assets.textures.water` cible `LakeMill`, `LakeWillow`, `CastleMoat`... en face `Top` ; or les lacs sont des CYLINDRES dont la face plate est `Right` (le commentaire du sable le dit : « face plate = Right », `Config.lua:812`) ; sur un cylindre la face « Top » est la surface courbe : la texture des lacs (et de la fontaine, des coudes) est probablement invisible ou mal projetée. Correction triviale : `faces = { "Right" }` pour les cylindres (nom de pièce différent : lacs/fontaine/coudes). **Fichier** : `Config.lua`. **Test** : `Builder.dressTextures` avec faux Parts : les cibles d'un cylindre utilisent `Right`.
### G2. Pistes d'amélioration, du moins au plus coûteux
1. **Gratuit en Parts** : texture d'eau animée : un tween de `Texture.OffsetStudsU/V` côté client (une Texture déjà posée par `dressTextures`, <= 8 pièces d'eau : 0 Part, ~8 Textures de plus que les 220 existantes ; plafond `textureMaxCount` à relever de 10), courant orienté selon le segment.
2. **Ondulation** : une seconde plaque identique 0,05 au-dessus à Transparency 0,6 avec Texture décalée en sens inverse (+20 Parts pour les rivières et lacs) : effet de profondeur sans Terrain. Bords de lac : anneau d'écume (1 cylindre blanc de 0,05 par lac, +2 Parts) et berge en pente (2 anneaux de sable).
3. **Beam/ParticleEmitter** : traînées d'écume le long des rives (4 à 6 émetteurs, Rate 2) ; reflets via `Material.Glass` + `Reflectance` 0,1 (gratuit).
4. **Vraie eau Terrain** : `workspace.Terrain:FillBlock(cf, size, Enum.Material.Water)` / `FillCylinder` pour lacs et rivières, MAIS le sol est une Part de 2 de haut : il faut soit creuser (remplacer `Ground` par un `FillBlock` herbe de 700 x 500 et creuser les lits), soit poser l'eau sur la Part (voxel de 4 studs impossible). Conséquences : baignade (le joueur nage : les murs de rivière et le comportement des tapis/gardiens changent), pas de budget en Parts (le Terrain ne compte pas dans les 1200/7000), mais rendu à valider, `Smooth Terrain` et la caméra sous l'eau. **Risque élevé** : à réserver à une mission dédiée ; ne jamais le faire avant que B1 soit réglé (sinon noyade/soft-lock).
- **Budget de Parts** : option 1 = 0, option 2 = +20 à +30, option 3 = +6 ; la carte procédurale est mesurée par `Builder.build` (budget 1200 d'après `Config.Map.budgetParts`).
- **Fichiers** : `Scenery.lua` (rivers/lakes), `Config.lua` (textures), `StarterPlayerScripts/Ambience.client.lua` (animation).

## H. Bancs, buissons, rochers, panneaux, clôtures

Liste [CODE] et décision proposée :

| Objet | Source | Utilité | Décision |
|---|---|---|---|
| Bancs de la place (4) | `Builder.dressArena` (props.bench) + `bench_park` Decor (6 le long des chemins) | décoratifs, aucun siège (pas de `Seat`) | garder, sans collision ; ajouter `Seat` seulement si le jeu veut s'asseoir |
| Lampadaires (4 + 6 Decor + 4/base) | dressArena, `lantern_post`, bases | éclairage (<= 4 PointLight allumées, Graphics.perf) | garder |
| Buissons / rochers (14 + 14 plan, `boulder_cluster` 5, `stump_roots` 6, `log_hollow` 4) | Placement.plan, Decor | habillage ; non solides (C1) | garder les rochers, rendre solides les rochers > 2 studs ; supprimer `log_hollow` et `stump_roots` si le budget doit baisser (pas d'utilité de jeu) |
| Clôtures (12) et barrières d'enclos | Placement + `PenRail` procédural | délimitent les territoires (alignement nord) | non solides : décision de design ; pour l'enclos sauvage `PenRail` est solide (cohérent avec un enclos) |
| Panneaux (`sign_base` x 8, `DifficultySign`, `Sign`, ArenaSign, BoardPole, TravelArch) | Decor, Builder | seul vecteur de lecture de la carte : utile | garder ; unifier la police et l'altitude d'étiquette (offsets 4,5 à 11 selon la famille) |
| Étals décoratifs `stall_a/b`, `crate_stack`, `barrel_pair`, `hay_bale`, `well_small` | Decor (zone plazaRim / stallSide) | ambiance de la place, 0 fonction | garder si le budget `decorBudgetParts 1000` le permet ; sinon couper en premier `crate_stack`/`barrel_pair` |
| Fleurs / touffes (`decoBudgetParts 420`, Graphics.groundPlan 700) | Builder.dressDeco, dressGraphics | habillage du sol, plafonné | garder |
| Cabanes `hut` (3) | Placement | habillage ; non solides | à rendre solides ou supprimer (F1) |

## I. Transitions entre zones, couleurs et matériaux

- Lumière [CODE] : une palette chaude unique (`Config.LIGHTING`), 5 zones (hub, plots, arena, castle, lobby), glissement de 2,5 s (`Ambience.client.lua`), écarts bornés par `limits` et vérifiés par `Graphics.checkLighting` (test pur existant). `Config.lightingZoneAt` choisit par rayons discrets (arena 70, plots 52, plateau du château) : un joueur qui traverse l'anneau d'une zone change de réglage à la ligne ; l'écart maximal admis est faible (teinte 8 degrés, valeur 0,12) : pas de saut visible attendu, **[STUDIO]** pour la ligne du plateau (écart d'heure 1,4 h).
- `Config.Map.ambience` (arena/gus/mara/zed, violets de Mara `Config.lua:1606`) : aucune lecture côté client (grep) ; table héritée de l'ancienne carte, peut contredire la palette unifiée si elle est rebranchée : à supprimer ou à documenter.
- Territoires : couleur propre (`riv.color`) pour disque et drapeau, matières thématiques (Mara : Slate violet/Neon, Zed : lave Neon) : volontaire mais saturé face à l'herbe `Grass` (92,160,82) ; transition : le disque `Disc` (Transparency 0,35, Ground) arrête net au rayon r (bord dur) sans dégradé. **Correction P4** : second disque plus large à 0,7 de transparence. Les chemins pavés (top 0,28/0,34) passent AU-DESSUS du disque (0,22) mais les chemins de terre (0,04-0,10) passent SOUS lui : ils sont voilés dans les territoires traversés (aucun n'en traverse actuellement d'après le calcul : B1B2, B1B3, B3B5, B5B4 restent hors disques ; à revérifier si Map2 change).
- Matières : sol `Grass`, places `Cobblestone`, plateformes `Concrete` (vert-gris 62,112,88 : seule zone « moderne ») ; maisons de repli `WoodPlanks` -> `Concrete` niveau >= 6, toit `Metal`. Les plateformes de base en béton vert sombre tranchent sur l'herbe : choix visuel P4.
- Hub (lieu séparé) : même palette (zone lobby) ; sol, place, portails sans transition vers le monde (lieux différents).

## J. Divers établis par le code

- **Tapis d'entraînement** : `AssemblyLinearVelocity` sur une Part ancrée : fonctionne comme tapis roulant pour les personnages ; 2 rails néon solides de 1,6 de haut (`Rail`, `Builder.lua` ~2487) autour : l'entrée se fait par les extrémités ; non audité plus avant.
- **Aucun nombre de Parts mesuré** (pas de Studio) ; budgets déclarés : carte 1200, dressGraphics 700, décor Blender 1000 + repli 240, relief 700, arène 500, dallage 600, chemins `pathBudgetParts`, total mobile 7000 (`Config.Map.totalBudgetParts`).
- Collines : la colline Nord-Ouest (-300, -232, h 18, r 40) est traversée par la rivière du Nord : hauteur de la colline sur la ligne médiane = 12,0 studs (calcul Python) : la plaque d'eau (0,5) est ENFOUIE sous 12 studs de colline sur ~48 studs de rivière (x -325 à -275) et le mur médian (40 de haut) la coupe. **Visuel P3 + route** : `G.blocked` n'exclut pas les collines. **Correction** : déplacer la colline (z -250, r 28) ou la couper. La colline Sud-Est (330, 240) chevauche la rive du lac des Saules (distance 64 contre r 30 + 38 : empiétement ~4 studs). **Fichier** : `Config.lua` (Map2.hills), `Scenery.lua`.

## Tableau de synthèse (trié par priorité)

| # | Priorité | Problème | Statut | Fichiers à toucher |
|---|---|---|---|---|
| B1 | P1 | Poche fermée sous la falaise du château : on y tombe en sautant du pont, aucune sortie | CODE (chute à confirmer) | Spawn.lua, SpawnGuard.lua, Scenery.lua, MapGeo.lua |
| A1 | P2 | Drapeau et inscription de l'arène sous le sol : cause non trouvée dans le code procédural (modèles Blender / boîte englobante) | à confirmer en Studio | Decor.lua, DecorData.lua, Scenery.lua (arena) |
| B2 | P2 | Rails des ponts en bois sans collision, chute côté mur médian | CODE | Scenery.lua |
| C1 | P2 | Arbres, cabanes, rochers Blender traversables (`Assets.place` force CanCollide false) | CODE | Assets.lua, Builder.lua, Decor.lua |
| F1 | P2 | Maisons (Blender et repli) non solides | CODE | Builder.lua |
| A2 | P3 | Nids flottants à 0,65 stud | CODE | Builder.lua |
| A3 | P3 | Bancs du hub (repli) sans pieds, 1,3 stud en l'air | CODE | HubWorld.lua |
| B4 | P3 | `ZoneGate` = disque plein translucide, pas une barrière | CODE | Builder.lua, Animations.client.lua |
| B3 | P3 | Rivières secondaires et lacs traversables sans mur (incohérent avec la rivière du Nord) | CODE | décision de conception |
| C2 | P3 | Arbres du hub sans test contre portails et mare | CODE | HubWorld.lua |
| D1 | P3 | Chemins jusqu'au centre des bases, B3/B5 en diagonale, plateforme sans rampe | CODE | Config.lua, Builder.lua, Scenery.lua |
| D2 | P3 | `dressPaths` détruit les dalles des chemins voisins | CODE | Scenery.lua, Builder.lua |
| E1 | P3 | Pales du moulin : axe local, 10 Hz | CODE + STUDIO | Builder.lua, Main.server.lua |
| E2 | P3 | Vrilles périodiques des pets (`Bob`) | à confirmer | Config.lua, Easing.lua |
| F2 | P3 | Proportions des maisons (largeur size-4, profondeur <= 26) | CODE + STUDIO | Builder.lua |
| F3 | P3 | Maisons de repli trop simples (niveaux 2 à 5 quasi identiques) | CODE | Builder.lua, Config.lua |
| G1 | P3 | Eau = plaques flottantes ; textures d'eau sur la mauvaise face des cylindres | CODE + STUDIO | Config.lua, Scenery.lua |
| G2 | P3 | Hill NO enfouit la rivière du Nord sur ~48 studs ; Hill SE empiète sur le lac | CODE (calcul) | Config.lua, Scenery.lua |
| A4 | P4 | Modèles niveau 1 et 8 enfoncés d'un stud | à confirmer | Builder.lua |
| B5 | P4 | Hub : sol rond, murs carrés (chute de 25 studs rattrapée par SpawnGuard) | CODE | HubWorld.lua |
| C3 | P4 | « Modèles déformés » : pas de preuve dans le code | STUDIO | (rien) |
| I | P4 | `Config.Map.ambience` héritée inutilisée ; bord dur des disques de territoire | CODE | Config.lua, Builder.lua |

Comptage : P1 : 1 ; P2 : 4 ; P3 : 13 (A2, A3, B3, B4, C2, D1, D2, E1, E2, F2, F3, G1, G2) ; P4 : 4 (A4, B5, C3, I).

### Regroupement par fichier (pour éviter les conflits entre agents)

- `ServerScriptService/Scenery.lua` : B1 (rails), B2, D1, D2, G1/G2 (eau, collines), A1 (arena).
- `ServerScriptService/Builder.lua` : A2, A4, B4, D1 (seuils), D2, E1, F1, F2, F3, C1 (dressWorld).
- `ReplicatedStorage/Config.lua` : D1 (Map2.paths), G1 (textures), G2 (hills), E2, F3, I.
- `ReplicatedStorage/Spawn.lua`, `SpawnGuard.lua`, `MapGeo.lua` : B1 (secours « eau/poche »).
- `ReplicatedStorage/Assets.lua`, `ServerScriptService/Decor.lua`, `ReplicatedStorage/DecorData.lua` : C1, A1.
- `Hub/ServerScriptService/HubWorld.lua` : A3, B5, C2.
- `StarterPlayerScripts/Animations.client.lua`, `Ambience.client.lua` : B4, G2 (animation de l'eau).

Ordre de correction suggéré (peu de conflits) : B1 + B2 (Scenery/Spawn), puis C1 + F1 (collisions), puis A1 après diagnostic Studio, puis D1/D2/G.
Tests à ajouter dans l'existant (`tests/decor.luau`, tests Builder/MapGeo purs) : voir les lignes « Test » ci-dessus ; non exécutés.
