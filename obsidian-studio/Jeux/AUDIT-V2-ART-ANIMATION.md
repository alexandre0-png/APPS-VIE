# Audit V2 : animaux, animations, environnement, direction artistique (Rodéo / WildRush)

Date : 2026-12-11. Audit en lecture seule (code, FBX, scripts Blender). Aucune édition de source, aucun appel API Roblox.
Références : DA V2 (Stylized Low Poly + Cartoon 3D HD), cahier des charges V2 (§2, §6, §12).
Mesures : sondes Blender 5.3 (`/tmp/bpyenv/bin/python`, script de sonde dans le scratchpad) sur les FBX du dépôt ; formes procédurales recalculées depuis les tables de `ModelFactory.lua` (boîtes englobantes d'ellipsoïdes). Cavalier R15 = environ 5 studs de haut, 2 de large (HRP centre à ~3 du sol, pieds à HRP-3).

## 1. Constat chiffré

### 1.1 Ce qui est réellement affiché (qui utilise quoi)

| Contexte | Source du modèle | Code |
|---|---|---|
| Animal sauvage en course, 23 espèces (Lion, Ostrich, Vulture, Leopard, Hyena, Cheetah + 17 jungle/désert/canyon/neige) | FBX approuvé (`Assets.Animals`), mis à l'échelle par `AnimalHeight` (défaut 6) | `Track.lua:193-206` |
| Animal sauvage, 8 espèces R1 (Buffalo, Zebra, Elephant, Giraffe, Gorilla, Crocodile, Tiger, Rhino) | forme procédurale (blocs/sphères) : leurs FBX R1 sont approuvés (`Assets-crees.md:170`, buffle = 125227936987017) mais PAS branchés dans `Assets.Animals` | `Assets.lua:51-76` |
| MONTURE du joueur (toutes espèces) | toujours `ModelFactory.buildAnimal` (jamais le FBX) ; 23 espèces sur 31 retombent sur la forme du TIGRE recolorée | `WildRushServer.server.lua:372-392`, `ModelFactory.lua:185` |
| Zoo (enclos du bateau) | idem procédural, échelle 1:1, immobile, pas d'étiquette d'espèce visuelle propre ; Lion = forme Tigre | `BoatFactory.lua:227-233` |
| Décor de course | AUCUN : `Assets.Decor` (7 modèles) n'est référencé nulle part hors `Assets.lua` ; pas même préchargé (`WildRushServer.server.lua:30` ne précharge que `Assets.Animals`) | grep `Assets.Decor` : 0 usage |
| Sol | 1 Part « Grass » 70x1x150 par segment, couleur plate par zone (`GameConfig.ZoneColors`), matériau toujours Grass (même neige, désert, canyon) | `Track.lua:109-117, 229` |
| Obstacles | 1 Part + SpecialMesh : Brick / Sphere / Cylinder ; rocher = ellipsoïde 7x12x5 posé sur le sol, clôture = brique 8x2.5x2 | `Track.lua:81-93,155-168`, `GameConfig.lua:83-187` |
| Éclairage | RIEN : ni Lighting, Atmosphere, ColorCorrection, Bloom, Sky dans `src/` (grep exhaustif). Valeurs par défaut du lieu. À vérifier dans `build/WildRush.rbxl` publié | grep : 0 résultat |
| Animations | cf. §2 | |

Obstacle de couloir : 6 couloirs de 10 studs, sol de 70 (+-35) pour un champ de jeu de +-27.5 (`GameConfig.lua:5-8`) : au-delà de x=+-35 il n'y a rien (ciel et vide). C'est la cause principale de « environnement qui ne ressemble pas à une savane » et de « chemins vides ».

### 1.2 Dimensions réelles des animaux (studs)

Procéduraux (boîtes englobantes recalculées ; largeur x hauteur x longueur ; pièces) :

| Espèce | L x H x Long | Pièces | RideHeight | Remarque |
|---|---|---|---|---|
| Buffalo | 5.0 x 6.1 x 9.1 | 10 (+4 pattes) | 5.4 | bosse 6.1, pas d'yeux, pattes de 2 de haut sous un ellipsoïde |
| Zebra | 3.1 x 7.5 x 8.6 | 15 | 5.2 | |
| Elephant | 6.0 x 7.8 x 11.3 | 12 | 7.6 | 11.3 > enclos 10.4 |
| Giraffe | 3.1 x 14.1 x 8.5 | 13 | 8 | 14 de haut |
| Gorilla | 7.7 x 8.4 x 4.2 | 10 | 7 | |
| Crocodile | 4.9 x 3.3 x 16.2 | 11 | 3.6 | 16.2 > enclos 10.4 |
| Tiger | 3.0 x 6.3 x 10.7 | 14 | 5.2 | sert de forme de repli à 23 espèces |
| Rhino | 4.8 x 6.4 x 10.6 | 12 | 6.2 | |

Rapport au cavalier (5 de haut) : la bosse du buffle fait 1.2x le cavalier en hauteur, mais 2.5x en volume apparent (5 de large, 9 de long, silhouette d'ellipsoïde noir/brun). Il occupe la moitié d'un couloir (10) et masque le chemin devant lui depuis la caméra (24 derrière, 13 au-dessus, `WildRushClient.client.lua:1370`). Le ressenti « trop gros » vient de la masse et de la lisibilité, pas d'un facteur d'échelle aberrant.

Si le FBX `buffle` (125227936987017) était branché sans entrée `AnimalHeight`, le défaut `or 6` (`Track.lua:197`) le ferait à 5.5 x 6.0 x 10.1 : PLUS gros que le procédural. À corriger en même temps (hauteur cible 4.6, cf. §4).

FBX branchés, taille de jeu (hauteur `AnimalHeight` x étendue du FBX normalisé à 1) :

| Espèce | Haut. | Larg. | Long. | Pièces | Tris | | Espèce | Haut. | Larg. | Long. | Pièces | Tris |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Lion | 6.4 | 3.5 | 8.6 | 39 | 5.3k | | Fennec | 3.4 | 1.8 | 6.4 | 27 | 1.5k |
| Hippo | 5.7 | 4.8 | 12.2 | 28 | 1.3k | | Jackal | 3.6 | 1.3 | 6.5 | 26 | 1.4k |
| Jaguar | 5.7 | 2.9 | 13.8 | 36 | 1.9k | | Oryx | 5.5 | 1.5 | 5.8 | 39 | 2.6k |
| Puma | 5.2 | 2.5 | 12.7 | 29 | 1.6k | | Falcon | 4.1 | 2.3 | 4.1 | 25 | 1.1k |
| SnowPanther | 5.5 | 2.9 | 14.2 | 35 | 1.9k | | Mouflon | 4.1 | 3.3 | 5.9 | 39 | 2.6k |
| Boar | 3.6 | 2.6 | 7.4 | 27 | 1.3k | | Marmot | 2.7 | 2.0 | 5.7 | 24 | 1.1k |
| Parrot | 4.3 | 2.0 | 3.0 | 22 | 1.0k | | Bat | 3.9 | 6.4 | 1.6 | 26 | 1.4k |
| Toucan | 4.1 | 2.2 | 4.6 | 21 | 0.9k | | Ptarmigan | 3.4 | 2.1 | 3.4 | 21 | 0.9k |
| Anaconda | 2.3 | 2.5 | 7.0 | 30 | 2.9k | | Monitor | 2.4 | 2.7 | 9.1 | 30 | 1.7k |

Les 5 espèces savane v4 (Ostrich, Vulture, Leopard, Hyena, Cheetah) et LionAncestral n'ont pas d'entrée `AnimalHeight` donc 6 studs fixes, au lieu de RideHeight x 1.14 (soit 5.9 / 5.0 / 5.7 / 5.5 / 5.7). Leurs FBX ne sont pas dans le dépôt (non mesurables).
Les félins ont des longueurs de 12.7 à 14.2 (queue comprise dans l'étendue), disproportionnées pour une hauteur de 5.2-5.7 : la normalisation « hauteur = 1 » inclut les oreilles/cornes.

Position de selle : aucune notion de selle. `root.CFrame = (x, y + RideHeight + SeatHeight(1.5), z)` (`WildRushServer.server.lua:466-468`). Le cavalier reste DEBOUT, jambes tendues, pieds ~3.9 (buffle) : jambes et bassin dans le volume de la monture, aucun point d'ancrage, aucune pose assise, aucune orientation (le tangage de la monture n'est pas appliqué au cavalier). Seule pose : bras droit levé pendant le lasso (`setLassoPose`, `:493-510`).

### 1.3 Couleurs et matériaux
- Les pièces des FBX sont nommées `Nom__RRGGBB` pour que « le chargeur lise le suffixe et applique Color3.fromHex car Roblox ignore les couleurs du FBX sans texture » (`Assets-crees.md:18`, `rodeo_kit.py:2-3`). AUCUN code du dépôt ne fait cela (`grep fromHex` = 0 hors note). `AssetLoader.lua` fait seulement LoadAsset + Clone. Conséquence probable : tous les FBX (animaux, décor, visiteurs, bateau, enclos, canon) s'affichent en gris/blanc par défaut. À confirmer en Studio, mais le code l'établit.
- Les variantes (skins/raretés) ne s'appliquent qu'aux formes procédurales (`ModelFactory.lua:196-201`). Un animal sauvage FBX n'a ni teinte de variante ni étiquette (`VariantLabel` n'est ajoutée que dans `buildAnimal`) : la rareté n'est pas visible.
- Matériau procédural `SmoothPlastic` (`ModelFactory.lua:148`) : brillant, contraire à la DA (« matériaux mats »). `DARK = (35,32,30)` quasi noir sur bosse/tête/pattes du buffle : rendu « blocs noirs ».
- Export FBX : `mesh_smooth_type="FACE"` (`scripts/blender_lib.py:35`) = ombrage facetté ; la DA demande des volumes arrondis.

### 1.4 Coût de performance actuel (par joueur, anneau de 5 segments)
- Anneau : SegmentsAhead 3 + Behind 1 + courant = 5 segments de 150 (`Segments.ringSize`).
- Sol : 5 Parts. Obstacles : <= ~12 par segment, soit <= ~60 Parts. Pièces : <= ~15 par segment, <= ~75 Parts. Animaux : <= 3 par segment (`Spawner.MaxPerSegment`), <= ~12-15 vivants x 21-57 pièces = 300-550 pièces. Monture : 10-39 pièces. Total ordre de grandeur : 500-750 Parts par joueur, 85 % pour les animaux ; ~25-60k triangles d'animaux.
- Piste serveur, répliquée à tous (une piste par joueur, décalage X de 400) : N joueurs x 600 Parts. Pas de StreamingEnabled dans le projet.
- `Track:Animate` fait `PivotTo` de CHAQUE animal vivant à chaque Heartbeat, même immobile ou à 400 studs (`Track.lua:392`) : ~15 modèles x ~30 pièces x 60 Hz = ~27k déplacements de pièces/s/joueur, à répliquer.
- `slot.AnimalCache` n'est jamais purgé (`Track.lua:150-152, 218`) : un modèle par (variante, rang) accumulé sur toute la partie, parentés à nil mais vivants (fuite mémoire lente : ~60 modèles x 30 pièces par slot après ~20 segments).

## 2. Animation : état actuel et besoin

### 2.1 Ce qui bouge aujourd'hui
- Monture du joueur (`applyVisuals`, `WildRushServer.server.lua:435-470`) : rebond vertical `|sin(distance*0.22)|*0.35`, tangage -0.12 en saut, roulis de colère `sin(45t)*0.12`, lift sinusoïdal pendant le changement de monture. Le modèle entier bouge comme un bloc rigide : aucune patte, tête, queue.
- Animaux sauvages (`Track:Animate`) : déplacement latéral X selon `Behaviour` (wander / flee / charge / stay), orientation FIXE vers -Z (aucune rotation) : ils glissent latéralement, y compris à 26 studs/s en « dash ». Aucun mouvement de membres, aucune posture d'attente.
- Cavalier : vol (lasso levé), tumble de chute (`:1362`). Monture fantôme : clone qui avance avec rebond (`stepRunaway`).
- Zoo : immobile. Le cahier §6 exige « animations d'attente et comportements simples » : non fait.
- Client : FlightFX (cercle de ciblage, corde, éclats). Rien sur les animaux.
- Aucun Animator, AnimationController, Motor6D, Bone ou KeyframeSequence pour les animaux (grep).

### 2.2 Faisabilité sur des FBX sans rig (pièces `Nom__RRGGBB`)
Possible, avec un prérequis : les pièces doivent être regroupées par membre via le nom et chaque groupe doit avoir un point de pivot. Les noms actuels permettent déjà un regroupement partiel (`PatteAvG`, `PatteAvD`, `PatteArG`, `PatteArD`, `Queue`, `Tete`, `OreilleG/D` dans le buffle ; hippo : `PatteAvGPied`, `Machoire`) mais :
1. les pièces d'un même membre n'ont pas de préfixe commun fiable (ex. `PatteAvDSabot`/`PatteAvDPied` : le préfixe fonctionne, mais `Corne*`, `Oeil*`, `Sourcil*`, `Pupille*` ne disent pas qu'elles suivent la tête) ;
2. aucun pivot (l'origine d'une pièce Blender est applied/transformée : `transform_apply` dans `rodeo_kit.py`) ;
3. les noms varient selon le script (R1 : `PatteAv/Ar`; kit : idem ; croco : `LegFL`...).

Méthode retenue (côté client, sans coût réseau) : un module de construction (serveur, une fois au chargement) crée un `Root` ancré, soude (WeldConstraint) chaque pièce à la pièce principale de son groupe et relie les groupes par des `Motor6D` ; un module client pilote `Motor6D.Transform` en procédural. Motor6D.Transform ne se réplique pas : coût réseau nul. À vérifier en Studio : les Motor6D fonctionnent avec un Part0 ancré (c'est le cas des PNJ à HRP ancré).

### 2.3 Convention de nommage Blender proposée (V2)
Format : `<Groupe>_<Detail>__RRGGBB`. Le premier segment (avant le premier `_`) identifie le groupe d'animation. Noms ASCII uniquement (pas d'accent : « Crinière » → `Head_Mane`).

| Groupe | Contenu | Joint parent |
|---|---|---|
| `Body` | corps, ventre, bosse, croupe, taches/rayures peintes | Root |
| `Neck1..Neck3` | segments de cou (girafe) | Body ou Neck(n-1) |
| `Head` | tête, museau, yeux, pupilles, sourcils, cornes, ossicônes, narines, crinière | Neck / Body |
| `Jaw` | mâchoire (croco, hippo, lion) | Head |
| `EarL`, `EarR` | oreilles | Head |
| `LidL`, `LidR` | paupières (clignement) | Head |
| `Tail1..Tail4` | chaîne de queue | Body |
| `Trunk1..Trunk4` | trompe | Head |
| `LegFL`, `LegFR`, `LegBL`, `LegBR` avec détail `_Upper`, `_Lower`, `_Foot` | membres quadrupèdes (ou `Leg1`/`Leg2` bipèdes) | Body |
| `ArmL`, `ArmR` | bras (gorille) | Body |
| `WingL`, `WingR` + `_Tip` | ailes (vautour, perroquet, chauve-souris, faucon, toucan, ptarmigan) | Body |
| `Seg01..Seg14` | segments de serpent/varan/croco | chaîne |
| `Saddle_Pad__RRGGBB` | tapis de selle visible (petit, ~3 x 0.4 x 3), groupe Body | Body |
| `Pivot_<Groupe>__000000` | cube de 0.02, position = articulation du groupe (marqueur, retiré au chargement) | n/a |
| `SeatPoint__000000` | marqueur de la selle (position exacte du bassin du cavalier) | n/a |

Règles : une pièce appartient à un seul groupe ; <= 16 groupes, <= 40 pièces (budget actuel conservé, à descendre à 24 pièces / 3 000 tris cible mobile pour les ennemis nombreux) ; un script Blender `blender/gen_rigs_lua.py` lit les marqueurs et écrit `src/ReplicatedStorage/WildRush/AnimalRigs.lua` (`AnimalRigs.Buffalo = { Height, Seat = {x,y,z}, Groups = { LegFL = { Parent = "Body", Pivot = {x,y,z} }, ... }, Archetype = "Quad" }`, en studs, après mise à l'échelle). Aucun parsing de chaîne en jeu autre que le préfixe de groupe.

### 2.4 Modules proposés (animation)
Modules :
- `ReplicatedStorage/WildRush/AnimProfiles.lua` (PUR, testable Lune) : archétypes de démarche + profil par espèce (rôle propre : DA §2 « animations spécifiques à son comportement »).
  - `AnimProfiles.Archetypes` : `Quad` (galop 4 temps : phases FL 0, FR 0.1, BL 0.5, BR 0.6), `Heavy` (éléphant, rhino, hippo : pas lent, balancement du corps, trompe/oreilles), `Feline` (flexion de colonne, queue en S), `Bird` (autruche : 2 jambes alternées, tête en piston), `Flyer` (battement d'ailes, vol plané), `Reptile` (onde latérale, pattes diagonales), `Snake` (onde sinusoïdale le long des `Seg`), `Primate` (gorille sur les jointures).
  - `AnimProfiles.Species[Id] = { Arch, Speed = {Stride, Amp}, Idle = {...}, Signature = {...} }` (ex. Buffalo : tête basse qui balance, queue qui chasse les mouches ; Elephant : trompe qui balance + oreilles qui battent ; Giraffe : cou en retard de phase ; Zebra : encolure qui se redresse + queue ; Lion : crinière qui flotte, gueule qui s'ouvre en charge).
  - `AnimProfiles.pose(profile, state, t, speed01, seed) -> { [groupe] = {px,py,pz, rx,ry,rz} }` : nombres seulement (pas de CFrame, donc testable sous Lune et déterministe par graine).
- `ReplicatedStorage/WildRush/AnimalRig.lua` : `AnimalRig.build(model, speciesId)` (serveur, une fois par modèle caché) : crée Root, soudures, Motor6D selon `AnimalRigs`, pose les attributs `AnimState`, `AnimSpeed`, `AnimSeed`, tague CollectionService `WRAnimal`. Renvoie le modèle ; sans entrée `AnimalRigs` pour l'espèce : modèle inchangé (repli rigide).
- `StarterPlayer/StarterPlayerScripts/AnimalAnimator.lua` (client) : boucle `RunService.RenderStepped` qui parcourt les modèles `WRAnimal` visibles et écrit `Motor6D.Transform` à partir de `AnimProfiles.pose`.
- Serveur : `AnimalRig.setState(model, state, speed)` n'écrit l'attribut que s'il change (<= 5 Hz par animal).

États : `idle`, `walk`, `run`, `jump`, `windup` (grattage de patte avant la charge), `dash`, `recover` (secoue la tête), `angry` (monture), `buck` (se cabre à l'éjection), `tame` (pendant le maintien du lasso : se débat).
Branchement : `Behaviour` expose déjà `mode` (idle/windup/dash/recover) et `vx` pour le pattern charge ; wander/flee/stay se déduisent de `pattern` et de `|vx|` (`Track.lua:387-391`). Monture : `run.JumpT` -> `jump` ; `Rules.angerRatio > 0.7` -> `angry` ; `run.Fall`/éjection -> `buck` sur la monture, tumble déjà fait sur le cavalier (`:1362`) ; `run.Flight` -> la monture fantôme garde `run` (le clone copie les attributs).

Budget animation (client) : <= 0.6 ms/frame PC, <= 1.0 ms mobile pour l'ensemble. Concrètement : <= 16 rigs animés à pleine cadence (8 sur mobile : `UserInputService.TouchEnabled and not KeyboardEnabled`), <= 14 Motor6D par rig. LOD : < 70 studs de la caméra, 60 Hz ; 70-140, 20 Hz ; > 140 ou hors champ (produit scalaire avec `camera.CFrame.LookVector`), pose figée. Rigs mis en pool (réutilisés par le cache d'espèce). Zoo : 10 Hz et uniquement l'enclos le plus proche + `idle`.

Orientation des animaux sauvages : dans `Track:Animate` appliquer `CFrame.lookAt` selon la vitesse latérale lissée (rotation max ~35 deg) au lieu d'un `CFrame.new` fixe ; cela supprime l'effet de glissement.

Cavalier : pose assise via C0 des hanches/genoux R15 (comme `setLassoPose` : `RightHip`, `LeftHip`, `RightKnee`, `LeftKnee`, épaules vers les rênes) + `HRP.Y = saddleY + ~1.2` (à régler) + inclinaison suivant la monture. Alternative simple à tester : `humanoid.Sit = true` (pose assise native de l'Animate script).

## 3. Environnement et scénographie vs DA V2

### 3.1 Écarts avec la DA V2 (§1, §3, §4, §5, §6, §7)
| Exigence DA | État |
|---|---|
| Biomes à identité immédiate (palette, végétation, éclairage, architecture) | seule la couleur du sol change ; obstacles par île = blocs colorés (`Zones` « Point d'eau », « Falaises rouges » sont des annonces texte, sans rendu) |
| Végétation variée, buissons, rochers, formations, rivières, points d'eau, décors d'arrière-plan | 0 objet de décor ; 7 FBX décor existent, jamais chargés ; touffe = 12 pièces/1.9k tris, trop lourde pour de l'instanciation massive |
| Chemins irréguliers, jamais vides, plusieurs niveaux de profondeur | un tapis plat 70 de large, bords nets, rien au-delà |
| Lumière naturelle, ombres douces, profondeur atmosphérique, particules discrètes | aucun Lighting/Atmosphere/ColorCorrection/Bloom/Sky ; aucune particule d'ambiance |
| Animaux Cartoon 3D HD (textures propres, expressions, animations) | voxel/low-poly en couleurs plates, facetté, non coloré en jeu (cf. 1.3), pas d'expression pour le procédural, aucune animation |
| Couleurs franches mais non agressives | variantes rares très saturées (Zebra Prisme/Électrique, Buffle Soleil/Braise) sans garde-fou DA « pas excessivement lumineuses » |
| Cohérence animaux/décor/personnages | monture = formes primitives, sauvages FBX, décor absent, cavalier R15 standard : trois styles |
| Optimisation / LOD | pas de LOD, pas de StreamingEnabled, animations serveur répliquées |

### 3.2 Module de scénographie par biome (proposé)
Principe : décor purement cosmétique, calculé et construit CÔTÉ CLIENT (zéro réplication, zéro charge serveur), déterministe depuis la graine de course (la piste reste la seule source de vérité du gameplay).

Fichiers :
- `ReplicatedStorage/WildRush/Scenery.lua` (PUR, testable Lune) : `Scenery.plan(zoneId, seed, segIndex, cfg) -> { {Kind, X, Z, Rot, Scale, Plane}, ... }` via `Segments.newRng` (même PRNG). Contient la table de biomes `Scenery.Biomes[zone] = { Ground = {material, color, accent}, Planes = {...}, Palette = {...} }`.
- `StarterPlayer/StarterPlayerScripts/SceneryClient.lua` : détecte l'origine de la piste (`round(root.X / 400) * 400`, TrackSpacingX), l'index de segment courant (`Segments.indexAt(-root.Z)` ; la piste court vers -Z), maintient les segments `cur-1 .. cur+3` (comme `Track:Update`), construit/défait avec un pool d'instances. Zone du segment = `Segments.zoneAtIndex`. Graine : attribut `RunSeed` posé par le serveur sur le joueur à chaque départ.
- Modèles : dossier `ReplicatedStorage/WildRushDecor` (clones des FBX décor après `AssetLoader` + colorisation), préchargés au chargement du joueur (comme `Assets.Animals` : `WildRushServer.server.lua:30`).

Plans de profondeur (valeurs de départ, à régler en playtest) ; X = distance au centre de la piste, ground = +-35 :
| Plan | Zone X | Contenu (savane) | Densité / segment (150 studs) par côté | Rôle |
|---|---|---|---|---|
| 0 - détails de piste | +-8..35 | traces de roues, cailloux, brins d'herbe plats, os, empreintes (Parts plates sans collision) ; JAMAIS d'objet haut dans les couloirs | 6-10 | piste vivante, non vide |
| 1 - bord | 36..50 | touffes, buissons secs, petits rochers, souches | 6-8 | rythme visuel rapide |
| 2 - milieu | 50..90 | acacias (2 variantes), baobab, termitières, grands rochers, mare + animaux d'ambiance (inertes) | 2-4 | identité du biome |
| 3 - lointain | 90..200 | collines, mesas, falaises, silhouettes d'arbres groupés | 1-2 | profondeur, horizon |
| 4 - toile de fond | +-300 | anneau de 6-8 montagnes/buttes suivant le joueur (déplacé à chaque frame) | fixe 8 | horizon sans coupure |
Relief de bord : deux « berges » en MeshPart par côté et par segment qui montent de y=0 (x=35) à y=4-8 (x=55), pour raccorder le sol à plan 2-3 (évite le bord plat à angle droit).

Variété par biome (`Scenery.Biomes`) : Savane (acacias, rochers ocre, termitières, mare, hautes herbes jaunes) ; Jungle (arbres à lianes, fougères, troncs couchés, rivière/cascade en bordure, brume) ; Désert/canyon rouge (mesas, arches, cactus, ossements, dunes) ; Canyon violet (cristaux, piliers, champignons géants) ; Neige (sapins, rochers givrés, congères, glace). Chaque biome : 3-4 `Kind` pour plan 1, 3-4 pour plan 2, 2-3 pour plan 3.

Génération/suppression progressive : au changement de segment courant, empile les `Scenery.plan` des nouveaux segments dans une file ; construction étalée <= 25 instances/frame PC (<= 12 mobile) ; suppression immédiate vers le pool (jamais `Destroy` en course). Transition de zone : mélange sur 30 studs (mêmes objets des deux biomes, densité décroissante/croissante) et sol en `Material` de la zone (corriger `Track.lua:113,229` : `GROUND_MATERIAL = { Savanna = Ground, Jungle = LeafyGrass, Desert = Sand, PurpleCanyon = Slate, Snow = Snow }`).

Budgets (par client, vivant en même temps) :
| | PC | Mobile |
|---|---|---|
| Pièces de décor | <= 400 | <= 180 |
| Triangles de décor | <= 60 000 | <= 25 000 |
| Instances créées par frame | <= 25 | <= 12 |
| Types de modèles distincts préchargés par biome | <= 12 | <= 8 |
Par objet : touffe <= 2 pièces/120 tris ; buisson <= 3/250 ; rocher <= 2/200 ; arbre <= 4/600 ; colline <= 2/400. Les modèles décor actuels dépassent : acacia 6-7 pièces/1.3-1.4k tris, touffe 12 pièces/1.9k, mare 18 pièces/2.8k (OK en unique, pas en masse). Variantes allégées à produire (§5). Toutes les pièces : `Anchored`, `CanCollide/CanQuery/CanTouch = false`, `CastShadow = false` pour les petits objets, `RenderFidelity = Automatic`.

Rendu : mettre `StreamingEnabled` (ModelStreamingMode) au niveau du lieu ou, à défaut, décaler les pistes en Y pour limiter la visibilité inter-pistes (Studio : à décider).

### 3.3 Module d'éclairage par biome (proposé)
`StarterPlayer/StarterPlayerScripts/BiomeLighting.lua` (client) + `ReplicatedStorage/WildRush/LightingProfiles.lua` (PUR : table de valeurs). Au départ : crée si absents `Atmosphere`, `ColorCorrectionEffect`, `BloomEffect`, `Sky` (ou réutilise ceux du lieu) ; à chaque changement de zone du segment sous le joueur, tween 4 s (`TweenService`) des propriétés. Les zones se déduisent de `Segments.zoneAt(-root.Z)`.

Valeurs de départ (à ajuster en Studio ; ClockTime, Brightness, Ambient/OutdoorAmbient, Atmosphere, ColorCorrection, Bloom) :
| Biome | ClockTime | Brightness | Ambient / OutdoorAmbient | Atmosphere (Density, Offset, Color, Decay, Haze, Glare) | ColorCorrection (Tint, Saturation, Contrast) | Bloom (Intensity, Size, Threshold) |
|---|---|---|---|---|---|---|
| Savane | 16.2 (heure dorée) | 2.6 | (110,95,75) / (150,130,100) | 0.30, 0.25, (232,205,165), (255,170,110), 1.5, 0.3 | (255,240,215), +0.18, +0.06 | 0.30, 24, 1.1 |
| Jungle | 11.0 | 2.2 | (60,95,70) / (95,125,95) | 0.42, 0.10, (180,215,170), (90,140,90), 2.2, 0 | (225,255,225), +0.22, +0.05 | 0.25, 20, 1.2 |
| Désert (canyon rouge) | 14.5 | 3.0 | (130,95,75) / (175,130,100) | 0.28, 0.30, (240,190,150), (230,120,80), 1.8, 0.4 | (255,225,200), +0.15, +0.10 | 0.30, 22, 1.1 |
| Canyon violet | 18.8 (crépuscule) | 2.2 | (100,80,140) / (130,110,170) | 0.38, 0.20, (190,160,230), (150,90,200), 2.0, 0.2 | (240,225,255), +0.20, +0.08 | 0.40, 28, 1.0 |
| Neige | 10.0 | 2.8 | (120,135,160) / (160,175,200) | 0.45, 0.00, (220,235,250), (180,200,230), 2.8, 0 | (225,240,255), +0.05, +0.04 | 0.35, 24, 1.0 |

Commun : `ShadowSoftness 0.4`, `EnvironmentSpecularScale <= 0.3` (réflets subtils), `EnvironmentDiffuseScale 0.7`, `GeographicLatitude` fixe. Ciel : `Sky` avec étoiles et lune désactivés (`StarCount 0`, `MoonTextureId ""`), soleil réglé par ClockTime ; skybox personnalisée = 6 images à produire (non indispensable : Atmosphere + dégradé suffisent d'abord). Particules d'ambiance discrètes via un seul `ParticleEmitter` attaché à une pièce suivant la caméra (pollen/poussière savane, feuilles jungle, braises désert, lueurs canyon, flocons neige), <= 25 particules actives (<= 10 mobile).
Qualité : mobile / `QualityLevel` bas -> pas de `Bloom`, pas de `SunRays`, Atmosphere + ColorCorrection seulement. `Lighting.Technology` ne se change pas par script : à fixer dans les propriétés du lieu (Future/ShadowMap) : non testable ici.
Interaction avec l'UI : `ColorCorrection` n'affecte pas les ScreenGui.

## 4. Bugs probables d'affichage (fichier:ligne, correctif)

| # | Gravité | Où | Problème | Correctif |
|---|---|---|---|---|
| B1 | Haute | `AssetLoader.lua:9-44` (absence) | aucun `Color3.fromHex(suffixe)` : FBX en gris par défaut (cf. 1.3) | `AssetLoader.colorize(model)` : pour chaque BasePart, `local hex = name:match("__(%x%x%x%x%x%x)$")` puis `Color3.fromHex(hex)`; matériau Plastic mat ; l'appeler dans `AssetLoader.clone`. Test Lune du parsing hex |
| B2 | Haute | `ModelFactory.lua:185` (`Species[name] or Species.Tiger`) + `WildRushServer.server.lua:381` | monture et zoo : 23 espèces de 31 = tigre recoloré (le lion capturé redevient un tigre au moment de l'atterrissage) | factoriser `AnimalModels.get(species, variant)` : FBX si `Assets.Animals[species]`, sinon procédural ; l'utiliser dans `getMount`, `BoatFactory.lua:227`, `Track.lua:193` |
| B3 | Haute | `Assets.lua:51-76` | Buffalo/Zebra/Elephant/Giraffe/Gorilla/Crocodile/Tiger/Rhino : FBX R1 approuvés (ids dans `Assets-crees.md:170`) non branchés | ajouter les 8 ids + `AnimalHeight` (cibles : Buffalo 4.6, Zebra 5.0, Elephant 8.0, Giraffe 11, Gorilla 6.0, Crocodile 2.6, Tiger 4.6, Rhino 4.8), vérifier le modèle avant (même style voxel que le reste, donc meilleur que les ellipsoïdes) |
| B4 | Haute | `Track.lua:197` (`or 6`) | Ostrich, Vulture, Leopard, Hyena, Cheetah, LionAncestral, et tout futur ajout : 6 studs fixes ; buffle à 6 serait 5.5 x 10.1 | `Assets.AnimalHeight[name] or (AnimalConfig.Animals[name].RideHeight * 1.14)` + test Lune « toute espèce FBX a une hauteur » |
| B5 | Moyenne | `Track.lua:192-206` | FBX sauvage sans teinte de variante ni étiquette de rareté | appliquer couleurs `Main/Dark/Light` de la variante aux groupes (convention §2.3 : `Body*` = Main, `Head_Horn*` = Light) + exposer `addLabel` de ModelFactory |
| B6 | Moyenne | `Track.lua:392` | `PivotTo` de tous les animaux à chaque frame, même sans mouvement | n'appeler que si `nst.x ~= a.X`, plafonner à 30 Hz au-delà de 150 studs, souder les pièces à `Root` pour ne déplacer qu'une pièce |
| B7 | Moyenne | `Track.lua:150-152, 218` | `AnimalCache` jamais purgé (fuite lente) | limiter à N=6 modèles par slot (LRU) ou `Destroy` à `hideSlot` |
| B8 | Moyenne | `Track.lua:392`, `Track.lua:220` | animaux sauvages sans orientation : glissent latéralement | `CFrame.lookAt` d'après `st.vx` |
| B9 | Moyenne | `Track.lua:113,229` | sol : matériau Grass pour la neige, le désert, le canyon | table matériau par zone |
| B10 | Moyenne | `BoatFactory.lua:227-233` | animaux d'enclos à l'échelle 1:1 : éléphant 11.3 et crocodile 16.2 de long dans un enclos de 10.4 ; girafe 14 de haut ; immobiles | échelle d'enclos `min(1, 8 / max(L,l))` (ou `ScaleTo`), `idle` animé |
| B11 | Moyenne | `WildRushServer.server.lua:466-468`, `:521`, `:1163`, `:1201` | cavalier debout dans la monture, aucune selle/pose assise | cf. §2.4 (pose assise + `Saddle`) ; centraliser la formule de siège dans une fonction `seatY(animal)` (4 copies) |
| B12 | Basse | `ModelFactory.lua:148` | SmoothPlastic brillant, pattes de 2 de haut sous un corps (buffle), pas d'yeux sur 7 espèces sur 8 | si un repli procédural reste : Plastic, ajouter yeux, allonger les pattes |
| B13 | Basse | `scripts/blender_lib.py:35` | `mesh_smooth_type="FACE"` : ombrage facetté | `"SMOOTH"`/`"EDGE"` pour les organiques, conserver facetté pour le décor low poly |
| B14 | À vérifier | `Track.lua:220`, `blender_lib.py:35` | orientation : avant Blender -Y + export par défaut (forward -Z, up Y) donne avant = +Z dans le fichier ; avant Roblox = -Z. Les animaux FBX peuvent regarder vers la caméra (note `Assets-crees.md:11` : « orientation non vérifiée ») | vérifier en Studio ; si faux : `PivotTo(CFrame.new(pos) * CFrame.Angles(0, math.pi, 0))` dans `AssetLoader.clone` ou `axis_forward='Z'` à l'export |
| B15 | À vérifier | `Track.lua:200-220` | pivot des modèles importés : si le pivot du Model = centre de la boîte, l'animal est enfoncé de la moitié de sa hauteur ; origine FBX non centrée (Puma y -1.03..1.43) | normaliser au chargement : `model.WorldPivot = CFrame.new(bboxCenter.X, bboxMinY, bboxCenter.Z)` |
| B16 | Basse | `Zones.lua:8-11` vs `Segments.zoneAtIndex` | « Falaises rouges » à 2000 m en Savane alors que la zone de segment ne change qu'avec les îles débloquées ; l'annonce n'a aucun rendu | lier `Zones.Savanna` à un sous-biome visuel (`Scenery` : plaine, point d'eau, falaises, savane sèche) |

## 5. Chaîne de production Blender -> FBX -> Assets API : ce qui doit changer pour du « Cartoon 3D HD » riggable

État : `rodeo_kit.py` (blocs biseautés `blk`, sphères 6-8 segments, prismes) -> `blender_lib.export` (FBX, un objet par pièce, sans matériau ni texture, `bake_anim=False`, ombrage FACE) -> `upload_models.py` (curl vers `apis.roblox.com/assets/v1/assets`, `assetType Model`, `displayName=nom`, description « voxel », polling des opérations, `art/out/assets_ids.json`) -> copie manuelle des ids dans `Assets.lua`.

Changements, par ordre d'impact :
1. Colorisation (B1) : implémenter le chargeur. Sans cela, aucun autre gain d'art n'est visible.
2. Deux chaînes d'export en parallèle : `make_animals.py` (R1, `buffle.fbx`) écrit dans `assets/animals/` ; les kits jungle/désert/canyon/neige écrivent dans `art/out/models/animal_*.fbx` ; `upload_models.py` ne traite que `animal_*` de `art/out/models`. Unifier : un seul dossier, un seul nommage `animal_<Id>.fbx` (Id = clé `Assets.Animals`) et générer le lua des ids (`gen_assets_lua.py` qui lit `assets_ids.json`).
3. Nouveau kit `blender/cartoon_kit.py` (remplace les blocs voxel pour animaux/personnages) : volumes arrondis (UV sphere 12x8 + `shade_smooth` + modificateur Subdivision niveau 1 puis Decimate cible), proportions exagérées (tête +20 %, yeux +30 %), yeux/paupières/sourcils intégrés (expressions par espèce), mêmes noms de groupe que §2.3, marqueurs `Pivot_*` et `SeatPoint`.
4. Textures « propres » : Roblox ignore les couleurs de matériaux FBX sans texture ; pour du satiné/mat avec dégradé et AO : (a) palette atlas 128x128 partagée (UV par pièce vers une case, 3 tons base/ombre/lumière) et `MeshPart.TextureID` par script, ou (b) bake colour+AO 512x512 par animal, image téléversée via l'Assets API (`assetType Image`) puis `SurfaceAppearance` posée au chargement. L'option (a) coûte moins cher en pièces/drawcalls et permet de recolorer les variantes par swap d'atlas. À valider : l'importeur Open Cloud ne garde pas toujours les textures embarquées ; prévoir l'upload d'image séparé.
5. Échelle : exporter en studs réels par espèce (au lieu de hauteur 1 + `AnimalHeight`), origine au centre des pieds, bornes de pivot cohérentes, `apply_unit_scale`. Supprime la table de hauteurs et B4/B15. Garder la hauteur en attribut de modèle.
6. Rig : tier A (maintenant) = groupes + marqueurs de pivot + `AnimalRigs.lua` généré (§2.3). Tier B (à prototyper sur UN animal, le buffle) = un seul MeshPart skinné par animal avec armature Blender (`add_leaf_bones=False`, poids de peau) importé par l'Assets API ; animation procédurale par `Bone.Transform` côté client. Avantage : silhouette organique sans coutures, 1 drawcall, 1 pièce répliquée. Risque : l'import d'un FBX skinné par l'Assets API n'est pas confirmé (à tester en Studio). Ne PAS compter sur des KeyframeSequence : le téléversement d'animations n'est pas couvert par `upload_models.py` et non automatisable ici.
7. Budgets de modèle : animal Cartoon HD 2.5-4k tris, <= 40 pièces (tier A) ou 1 MeshPart (tier B) ; sauvage nombreux (cavalier voit ~12) : variante LOD 800-1.2k tris par `RenderFidelity` ; décor en masse : variantes « lite » (§3.2).
8. Contrôle qualité : script `blender/check_models.py` (pièces, tris, noms ASCII, groupes valides, marqueurs présents, dimensions en studs vs table de cibles) exécuté avant `upload_models.py` ; `upload_models.py` : description actualisée (« voxel » -> style), échec explicite si la modération renvoie un état refusé, mise à jour automatique de `Assets.lua`.
9. Rendu de contrôle : `rodeo_kit._render_views` en Workbench avec couleurs `Nom__RRGGBB` reste valable ; ajouter une vue « selle + cavalier R15 de référence (5 studs) » pour valider l'échelle et le point de selle avant l'upload.
10. Décor : mêmes règles ; sortir `grass_tuft`, `bush`, `rock_small`, `tree_lite`, `hill_a/b` en pièces <= 3.

## 6. Conception : ordre d'intégration recommandé (court)
1. Colorisation + branchement des 8 FBX R1 + hauteurs par défaut + échelle du buffle (§4 B1-B4) : gain immédiat, risque faible.
2. Lighting par biome (client) : quelques heures, énorme effet sur « ça ressemble à un jeu fini ».
3. Scénographie client v1 (plans 0-2 + bords, savane) avec les FBX existants (acacias/rochers/termitière/mare) puis variantes lite.
4. Pose assise + point de selle.
5. Animation procédurale (Tier A) : buffle d'abord (monture de départ), puis lion, zèbre, éléphant ; reste par archétype.
6. Nouveau kit cartoon + atlas/textures + Tier B si le test d'import passe.

Échelle recommandée du buffle (visuelle seulement, sans toucher au gameplay : `PlayerRadius`, couloirs et collisions sont indépendants du modèle) : hauteur de bosse 4.6 (0.92x le cavalier), largeur 4.2, longueur 7.8 (soit le FBX `buffle` à hauteur 4.6, ou le procédural x 0.75). Prévoir `AnimalConfig.<Espèce>.VisualScale` et recalculer `RideHeight` d'après la selle (HRP.Y = hauteur de selle + ~1.2).

## 7. Backlog priorisé

| # | Tâche | Taille | Fichiers | Modèle conseillé |
|---|---|---|---|---|
| 1 | Colorisation par suffixe `__RRGGBB` dans le chargeur + test Lune du parsing | S | `Services/AssetLoader.lua`, `tests/assets.luau` | Haiku |
| 2 | Brancher les 8 FBX R1 + `AnimalHeight` par défaut dérivé de RideHeight + test « toute espèce visible a une hauteur » | S | `Assets.lua`, `Track.lua:197`, `tests/assets.luau` | Haiku |
| 3 | `AnimalModels.get` unique (FBX si dispo, repli procédural) pour sauvage, monture, zoo ; mise à l'échelle d'enclos | M | nouveau `Services/AnimalModels.lua`, `Track.lua`, `WildRushServer.server.lua:372`, `BoatFactory.lua:227` | Sonnet |
| 4 | Échelle du buffle (VisualScale 0.75-0.8 ou hauteur 4.6) et formule de selle centralisée `seatY` | S | `AnimalConfig.lua`, `ModelFactory.lua`, `WildRushServer.server.lua` (4 sites) | Haiku |
| 5 | Vérifier orientation et pivot FBX en Studio, puis normalisation au chargement (B14, B15) | S | `AssetLoader.lua` | Sonnet (+ test Studio utilisateur) |
| 6 | Module d'éclairage par biome (profils purs + client + tween) | M | `LightingProfiles.lua`, `StarterPlayerScripts/BiomeLighting.lua`, tests Lune des profils | Sonnet |
| 7 | Matériaux de sol par zone + bandes de transition | S | `Track.lua:113,229`, `GameConfig.lua` | Haiku |
| 8 | Performance piste : `PivotTo` conditionnel, purge de `AnimalCache`, orientation `lookAt` | S | `Track.lua` | Sonnet |
| 9 | Module `Scenery` pur (plans, densités, déterminisme) + tests Lune | M | `ReplicatedStorage/WildRush/Scenery.lua`, `tests/scenery.luau` | Opus (conception) puis Sonnet |
| 10 | Client de scénographie (pool, file d'instanciation, plans 0-3, transitions de zone) | L | `StarterPlayerScripts/SceneryClient.lua`, `WildRushServer.server.lua` (attribut `RunSeed`, préchargement décor) | Sonnet |
| 11 | Pose assise du cavalier R15 + inclinaison selon la monture + essai `humanoid.Sit` | M | `WildRushServer.server.lua` (`applyVisuals`, `setLassoPose`) | Sonnet |
| 12 | `AnimProfiles` pur (archétypes, états, `pose()`) + tests de couverture (chaque espèce a un profil) | M | `ReplicatedStorage/WildRush/AnimProfiles.lua`, `tests/animprofiles.luau` | Opus (conception des démarches) |
| 13 | `AnimalRig.build` + `AnimalAnimator` client + branchement des états (Behaviour, JumpT, colère, éjection) | L | `AnimalRig.lua`, `StarterPlayerScripts/AnimalAnimator.lua`, `Track.lua`, `WildRushServer.server.lua` | Sonnet |
| 14 | Kit Blender `cartoon_kit.py` + convention de groupes + marqueurs + `gen_rigs_lua.py` ; refaire Buffle, Lion, Zèbre, Éléphant en prototype | L | `blender/cartoon_kit.py`, `blender/gen_rigs_lua.py`, `blender/make_savanna_v2.py` | Opus |
| 15 | Atlas de palette/AO + upload d'images + application côté jeu | M | `blender/`, `upload_models.py`, `AssetLoader.lua` | Sonnet |
| 16 | Unifier l'export/upload (un dossier, un nommage, génération de `Assets.lua`, `check_models.py`) | M | `blender/upload_models.py`, `blender/check_models.py`, `blender/make_animals.py` | Sonnet |
| 17 | Décor « lite » par biome (savane d'abord : touffe, buisson, rochers, acacia, colline, mesa, berge) | L | `blender/make_scenery_v2.py` | Sonnet (Opus pour la direction de forme) |
| 18 | Animation d'attente du zoo (idle 10 Hz, enclos le plus proche) | S | `BoatFactory.lua`, `AnimalAnimator.lua` | Haiku |
| 19 | Particules d'ambiance par biome (1 émetteur suivant la caméra) | S | `BiomeLighting.lua` | Haiku |
| 20 | Garde-fou DA sur les variantes rares (limiter saturation/luminosité) | S | `Variants.lua`, test Lune | Haiku |
| 21 | Prototype skinned mesh + `Bone.Transform` sur le buffle (décision Tier B) | M | `blender/`, Studio | Opus + test utilisateur |

## 8. Non testable hors Studio
- Aspect réel des FBX en jeu : gris par défaut (B1), orientation (B14), pivot (B15), échelle visuelle du cavalier sur la selle.
- Valeurs de Lighting/Atmosphere/Bloom/Sky : toutes à régler à l'oeil ; `Lighting.Technology` et propriétés du lieu non modifiables par script ; contenu actuel du lieu publié (le `.rbxl` du dépôt est compressé).
- Motor6D avec Part0 ancré, `Motor6D.Transform` client-seul, soudures + `PivotTo` du Root (réplication réellement allégée ?), `Bone.Transform` sur MeshPart skinné.
- Import d'un FBX skinné ou texturé par l'Assets API (textures embarquées, os).
- `humanoid.Sit` avec HRP ancré et `PlatformStand` ; poses de hanches/genoux R15.
- Coûts réels (ms/frame, mémoire, réplication) sur mobile bas de gamme ; seuils de LOD et budgets de pièces ci-dessus sont des estimations de départ.
- Rendu de la transition de biome (tween 4 s) et des plans de profondeur sur plusieurs joueurs simultanés (pistes à 400 studs d'écart : visibilité mutuelle, StreamingEnabled).
- Modération des images et modèles téléversés (délai, refus).
