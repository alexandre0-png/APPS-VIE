# AUDIT V2 : jouabilité du cœur de course (Rodéo / WILD RUSH)

Date : 2026-12-11. Audit en lecture seule (aucun fichier source modifié). Périmètre : cahier V2 sections 2, 3 (étapes 5 à 9), 4, 12, 15 P1 et direction artistique V2.
Méthode : lecture du code réel (`WildRushServer.server.lua`, `Track`, `Segments`, `Spawner`, `Rules`, `Flight`, `AssetLoader`, `ModelFactory`, `BoatFactory`, `WildRushClient.client.lua`, `FlightFX`, `GameConfig`, `Assets`, `AnimalConfig`, `Guide`) et comparaison avec ce que fait `tests/runtime.luau`. Lune n'est pas installé dans cet environnement : les tests n'ont pas été relancés. Une sonde Python (port de `Segments.Generator:Next`, 20 000 graines) a servi pour les distances de réaction ; elle est dans `/tmp/claude-0/s/308825940193/scratchpad/probe2.py`.

Légende de fiabilité : **[certain]** lu dans le code ; **[probable]** découle du comportement documenté de Roblox mais non vérifiable hors Studio ; **[à vérifier]** hypothèse à confirmer en 1 minute dans Studio.

---

## 0. Pourquoi les tests Lune passent alors que le jeu réel casse

Le faux runtime (`tests/runtime.luau`) a ces angles morts, qui recouvrent presque tous les symptômes remontés :

1. `InsertService:LoadAsset` y lève toujours une erreur (ligne ~377) : **toute la branche « modèle approuvé »** n'est jamais exécutée (`Track.addAnimal` avec `GetExtentsSize`/`ScaleTo`, bateau, enclos, canon, visiteurs). Les tests ne voient que les formes procédurales.
2. Pas de physique : `Anchored` n'a aucun effet (un modèle importé non ancré tombe en vrai ; dans le faux runtime il ne bouge pas).
3. Pas de réplication : le saccadement à ~20 Hz des pièces ancrées déplacées par script n'existe pas.
4. Pas de Humanoid animé ni de `Sit` : la pose du cavalier n'est jamais vue.
5. Pas de caméra ni de gestion `processed` des entrées : les contrôles par gestes ne sont jamais confrontés aux contrôles tactiles par défaut de Roblox.
6. Le test « cavalier ancré au départ » vérifie un booléen (`root.Anchored == true`), pas que la monture est visible, à la bonne hauteur et à la bonne taille.

---

## 1. Conforme (vérifié)

- **Départ sur la monture choisie** : `startRun` (WildRushServer ~1603) appelle `chooseStartMount` (1193) avant `placeAtStart` puis `launchFromCannon` (1205). Le choix est revalidé côté serveur (`StartMount` remote : variante possédée, chaîne bornée à 48). Repli sur le buffle si non possédée. Jamais de course sans monture côté logique.
- **Aucun obstacle impossible au démarrage** (sonde sur 20 000 graines, savane) : la première rangée est à 90 studs ; l'écart latéral maximal à franchir depuis x = 0 est de 11 studs (0,42 s) pour 2,3 s disponibles à 38 studs/s. Aucun cas sans trajectoire libre. Les rangées suivantes (36 à 56 studs d'écart, jusqu'à 45 segments, vitesse plafonnée à 80) : 0 transition infranchissable sans saut (marge minimale ~0,09 s à vitesse 80 avec rangée serrée, donc tendue mais jamais impossible). `Segments.validateChain` couvre déjà la garantie de chemin libre et la marge animaux/rangées (14 studs).
- **Saut en selle** : durée 0,7 s, hauteur 7 (×1,3 girafe). La fenêtre où la hauteur dépasse une clôture/bûche de 2,5 est de 0,56 s, soit ~21 studs à 38 studs/s : le saut est généreux, lisible et sûr.
- **Limites du terrain** : couloirs ±25, joueur borné à ±27,5, sol de 70 de large (±35) : la monture ne sort jamais du sol.
- **Fenêtre de lasso** (Flight) : cercle de 22 studs centré sur le cavalier, animaux immobiles en Z (le comportement ne bouge que X) ; un animal est capturable s'il est entre 0 et ~65 studs devant avec |dx| < 22. Fenêtre large et pardonnante ; maintien requis 0,12 à 0,5 s ; jauge qui redescend ; grâce de 0,2 s ; traction qui suit l'animal en direct (les fuyards sont rattrapés). Atterrissage = position et hauteur de selle de la cible (`TargetY`).
- **Entrées validées côté serveur** : directions réduites à -1/0/1, `held` booléen, cadence limitée (60/s), `JumpRemote` filtré par état, aucune valeur numérique client acceptée.
- **Contrôles de base** : PC (A/D ou flèches, Espace, E ou clic maintenu) ; manette (stick gauche, A/R2 saut, X lasso) ; tactile par gestes (glisser latéral, glisser vers le haut, doigt immobile). Les touches physiques A/D correspondent à Q/D sur AZERTY (Roblox mappe par position physique).
- **Anti-vide** : sol de secours à (0, 400, 900) + `SpawnLocation` neutre + contrôle toutes les 0,5 s (`recoverFromVoid`, seuil -40, repli au sol de secours après 2 chutes en 12 s). Le mécanisme de secours est sain ; il masque la cause racine (voir B1).
- **Fin de course** : `endRun` enregistre captures, distance et progression avant l'écran de résultats ; sauvegarde déclenchée à chaque capture (`task.spawn(DataService.save)`) et à la fin ; respawn/déconnexion terminent proprement.

---

## 2. Écarts avec le cahier des charges

| # | Cahier | État réel | Gravité |
|---|---|---|---|
| E1 | §3 étapes 5 à 9 : tutoriel interactif, une mécanique à la fois (commandes, saut, lasso, changement de monture, première course guidée) | `Guide.lua` = 4 bulles de texte (Lasso, Ride, Tame, Photo) : **aucune étape pour la direction ni le saut**, aucun obstacle de démonstration, pas de changement de monture expliqué ; la bulle de 80 % de large recouvre le haut du parcours. Texte « garde ton pouce en bas de l'écran » **contredit** les nouvelles commandes (un pouce posé 0,28 s déclenche un saut-lasso : voir B2). | Élevée |
| E2 | §3 étape 7 : « le jeu indique qu'un animal est capturable » | L'indication (surlignage, anneau, cercle jaune) n'existe **qu'en vol** (`FlightFX:Begin` à l'événement `Leap`). Avant de sauter, aucun repère ne dit quel animal est atteignable : on saute à l'aveugle, et un saut sans cible = mort. | Élevée |
| E3 | §3 étape 7 / §4.B : « un animal sauvage apparaît » au premier lancement | `Track:PlaceStarter`, `Flight.StarterFactor`, `CannonAutoHold`, `CannonSpeed` sont du code mort depuis le départ « en selle ». Seul `Spawner` (MinCount = 1 en segment 0, position 12 à 138 studs au hasard) garantit un animal, sans lien avec la première rangée. Premier lasso non mis en scène. | Moyenne |
| E4 | §3 étape 5 : commandes configurables | Aucune table de remappage ; touches codées en dur (client ~1296-1346). Pas de D-pad manette. | Moyenne |
| E5 | §3 étape 6 : « les collisions mettent en danger joueur et monture » | Toute collision = fin de course immédiate (`crashed` → `endRun("Obstacle")`), sans animation de choc ni dégât sur la monture. Compatible avec §4.F (« collision ou autre défaite »), mais pas avec l'idée de danger partagé. | Faible |
| E6 | §4.F : écran de résultats avec « animaux rencontrés » | `RunEnded` envoie distance, record, pièces, captures ; pas le nombre d'animaux rencontrés. | Faible |
| E7 | §4 / §12 : « jamais injuste », « rien ne cache le parcours » | Un saut est mortel s'il croise une rangée de rochers (H = 12 > pic de saut 7,8 à 38 studs/s) et s'il n'y a aucune cible ; rien ne prévient. Bulle guide (0,8 × 0,09 d'écran à y = 0,22), barre de lasso (y = 0,22), sélecteur (y = 0,345) occupent le haut du parcours. | Élevée |
| E8 | DA V2 §1 et §6 : un seul style, animaux « cartoon 3D HD », variantes rares visuellement distinctes | Montures = sphères/cylindres procéduraux ; 30 espèces sur 38 retombent sur la forme du Tigre (voir B5) ; obstacles = `SpecialMesh` provisoires ; modèles approuvés des animaux sauvages ignorent la couleur et l'étiquette de variante (la rareté n'est visible qu'en message). Pas de décor le long de la piste (sol uni de 70 studs, `Assets.Decor` non posé). | Élevée (cohérence) |
| E9 | §12 : HUD adapté PC et mobile | `IgnoreGuiInset = true` sans `ScreenInsets` (encoche/caméra des téléphones) ; tailles en pourcentage d'écran avec `TextScaled` (bandeaux très larges sur grand écran) ; contrôles tactiles par défaut de Roblox non désactivés (B8). | Moyenne |
| E10 | Documentation | `PROJECT_STATUS.md` décrit encore un canon « sans monture » et un premier lasso automatique ; `Guide.lua` parle d'un bouton SAUT-LASSO. Les notes divergent du code. | Faible |

---

## 3. Bugs probables en jeu réel

Format : id, gravité, fiabilité, fichier:ligne, scénario, correctif proposé.

### B1. Modèles approuvés jamais ancrés ni neutralisés : bateau qui tombe, animaux sauvages physiques (CRITIQUE, probable)
- **Où** : `Services/AssetLoader.lua:9-40` (`template`, `clone`) ; consommateurs `Services/BoatFactory.lua:112-115` (bateau à Y = 160), `150-153` (visiteurs), `164-168` (enclos), `Services/Track.lua:128-131` (canon), `194-232` (animaux sauvages).
- **Scénario** : les FBX sont importés via l'API Assets (`blender/upload_models.py`) et deviennent des `MeshPart`. L'import crée par défaut des parties **non ancrées**, `CanCollide = true`, sans soudures entre elles. Le code ne force `Anchored = true` nulle part sur ces clones (seul `ModelFactory` l'écrit pour le procédural, commentaire « Toutes les parties sont ancrées »). Résultat probable : le bateau (pont, enclos, visiteurs) tombe de 160 studs dès son parentage, le joueur téléporté à `hub.Origin + 7` (WildRushServer:831) chute avec lui ou dans le vide, `recoverFromVoid` le replace sur un bateau déjà tombé (`#run.VoidHits < 2`, ligne 1782) puis au sol de secours : c'est exactement le symptôme « chute en boucle dans le vide » que le sol de secours masque sans le guérir. Les animaux sauvages approuvés (Lion, Autruche, Vautour, Léopard, Hyène, Guépard + 17 espèces jungle/désert/canyon/neige) sont soumis à la gravité pendant que `Track:Animate` les `PivotTo` à chaque frame : ils s'effondrent en morceaux, se heurtent aux autres pièces, sont poussés par le cavalier si celui-ci est libéré (éjection). Ceci explique aussi « animaux non chevauchables » et « obstacles mal placés » si des morceaux de modèle traînent.
- **Correctif** : dans `AssetLoader.clone`, après `Clone()` : pour chaque `BasePart` descendant, `Anchored = true`, `Massless = true` ; pour animaux, canon, visiteurs, décors : `CanCollide = false`, `CanTouch = false`, `CanQuery = false` ; pour le pont du bateau et les socles d'enclos : garder `CanCollide = true` et fixer `CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition` (ou ajouter une `Part` plancher invisible). Supprimer tout `Script`/`Humanoid` éventuel. Test Lune : ajouter un faux `LoadAsset` qui renvoie un modèle non ancré et vérifier que `AssetLoader.clone` le normalise.
- **Vérif Studio (1 minute)** : lancer le serveur, regarder l'Explorer sur `Workspace > WildRushWorld > Tracks > <id> > Segment > Lion` : propriété `Anchored` des MeshPart.

### B2. Un doigt posé ou un clic perdu déclenche un saut-lasso mortel (ÉLEVÉE, certain)
- **Où** : client `WildRushClient.client.lua:1244-1261` (doigt immobile 0,28 s → `setHold(true)`), `1322-1325` (clic gauche = `setHold(true)`), serveur `1295-1316` (`TameRemote` → `startLeap` sans condition de cible), `Guide.lua:7` (« Garde ton pouce en bas de l'écran »).
- **Scénario** : en course sur mobile, le joueur laisse son pouce posé sans glisser : au bout de 0,28 s le serveur lance `startLeap` ; sans animal à portée, `Flight` finit « missed » et le joueur tombe (`endRun("Missed")`). Sur PC, tout clic gauche dans la scène a le même effet. Le texte du guide encourage justement ce geste.
- **Correctif** : (1) serveur : dans `TameRemote`, ne lancer `startLeap` que si au moins un animal vivant est dans la zone atteignable (`Flight.distance(speed) + radius` devant, |dx| ≤ radius + 18/s × durée), sinon ignorer et envoyer `Message` « Aucun animal à portée » ; (2) client : exiger un geste explicite (appui long > 0,45 s) ou un bouton d'action ; (3) corriger `Guide.lua`.

### B3. Collision en vol mesurée par rapport à la selle, pas au sol (ÉLEVÉE, certain)
- **Où** : `WildRushServer.server.lua:1475` (`local y = run.Flight and run.Flight.Height or jumpY(run)`) ; `Flight.lua` (`state.Height = Peak*4u(1-u)`, hauteur **au-dessus de la hauteur de selle** `BaseY`).
- **Scénario** : le cavalier part de `BaseY = RideHeight + 1,5` (6,9 pour le buffle) : ses pieds sont à ~5,4 au-dessus du sol, donc très au-dessus d'une clôture de 2,5. Le serveur compare pourtant `Height` (0 au décollage et à l'atterrissage) à `o.H` : toute clôture/bûche croisée dans les premiers/derniers instants du vol tue le joueur alors que le modèle passe visiblement au-dessus. Inversement, un rocher de 12 exige `Height ≥ 12` (jamais atteint sous 70 studs/s) alors que physiquement `Height ≥ 6,6` suffirait.
- **Correctif** : pendant le vol utiliser la hauteur absolue des pieds : `y = flight.Y - GameConfig.RootToFeet` (3 ; ajouter la constante) ; décider ensuite si un saut-lasso franchit les obstacles bas (recommandé : oui) et recalibrer `Flight.Peak*`.

### B4. Cavalier enfoncé dans la monture, pose de chute pendant toute la course (ÉLEVÉE, probable)
- **Où** : `WildRushServer.server.lua:466-467` (`RideHeight + SeatHeight`), `521-522`, `1168`, `1206` ; `GameConfig.lua:17` (`SeatHeight = 1.5`) ; aucune écriture de `Humanoid.Sit` ni d'animation.
- **Scénario** : la racine R15 (HumanoidRootPart) est à ~3 studs au-dessus des pieds. En la posant à `RideHeight + 1,5`, les pieds sont à `RideHeight − 1,5` : debout, les jambes entrent de 1,5 stud dans le dos de l'animal (sur le buffle, la bosse monte à 6,1 pour une racine à 6,9 : le torse est dans la bosse). La racine étant ancrée, le script Animate côté client voit l'état « chute » : le personnage garde les bras en l'air pendant la course. C'est cohérent avec « personnage sans monture / chevauchée non fonctionnelle ».
- **Correctif** : `humanoid.Sit = true` (ou `ChangeState(Seated)`) pendant la selle, `Sit = false` en vol ; garder `SeatHeight ≈ 1,5` pour la pose assise ; exposer `SeatHeight` par espèce si le modèle l'exige ; remettre `Sit = false` dans `enterHub`, `endRun` (éjection) et `onCharacter`. À vérifier en Studio avec un R15 et un R6.

### B5. Montures procédurales différentes de l'animal capturé (ÉLEVÉE, certain)
- **Où** : `WildRushServer.server.lua:376-396` (`getMount` → toujours `ModelFactory.buildAnimal`), `Services/ModelFactory.lua:185` (`Species[name] or Species.Tiger`), `Track.lua:194-232` (animaux sauvages = modèle approuvé).
- **Scénario** : on lasse un Lion approuvé (6,4 de haut) et on atterrit sur… un tigre procédural en sphères. Les 6 espèces de savane approuvées (Lion, Autruche, Vautour, Léopard, Hyène, Guépard) et toute la jungle sauf Tigre/Gorille/Crocodile/Rhinocéros, désert, canyon, neige utilisent la forme du Tigre une fois montées. La monture de départ (buffle) est un amas de sphères de 9 studs de long (largeur 4,4, bosse à 6,1 ; mesure : plus haut que le cavalier) : « buffle trop gros » est une forme provisoire, pas un modèle mis à l'échelle.
- **Correctif** : faire de `getMount` le même chemin que `Track.addAnimal` (factoriser `buildAnimalModel(name, variant)` dans `ModelFactory`/`AssetLoader` : approuvé + `ScaleTo(AnimalHeight/ext.Y)` + normalisation B1, repli procédural) ; pour le buffle, produire un modèle approuvé ou réduire ses dimensions (largeur ≤ 3, longueur ≤ 6,5) ; ajouter `Assets.AnimalHeight` pour Ostrich, Vulture, Leopard, Hyena, Cheetah (valeur par défaut 6 actuellement, soit +15 à +40 % par rapport à `RideHeight × 1,14`).

### B6. Pivot, orientation et échelle des modèles approuvés non vérifiés (ÉLEVÉE, à vérifier)
- **Où** : `Track.lua:195-221`.
- **Scénario** : `PivotTo(CFrame.new(origin + (X, 0, Z)))` suppose que le pivot du modèle est à l'origine au sol, face à −Z. Les notes disent « devant −Y, origine au sol » côté Blender ; l'import FBX Roblox peut faire pivoter l'axe avant ou placer le pivot au centre de la boîte englobante (animal à moitié enterré, ou regardant le cavalier de côté). `ScaleTo` hors `pcall` : une erreur (modèle `MeshPart` seul, `GetExtentsSize` absent) se propage à `stepRun`, capturée par le `pcall` du Heartbeat (ligne ~1566) → `endRun("Error")`, course interrompue au premier segment.
- **Correctif** : envelopper la préparation dans `pcall`, après le clone appeler `model:PivotTo` avec correction mesurée par `GetBoundingBox()` (poser `bottom` à 0, centrer en X/Z), appliquer une rotation d'orientation par espèce (`Assets.AnimalYaw`), `warn` si repli.

### B7. Caméra : saut brutal entre le bateau (Y = 160) et la piste, suit le saut vertical (MOYENNE, certain)
- **Où** : client `WildRushClient.client.lua:1359-1396`.
- **Scénario** : `camera.CFrame:Lerp(desired, dt*10)` sans jamais recaler : au départ de course la caméra descend de 160 studs en ~0,5 s en traversant le décor ; même chose en revenant au bateau et à chaque réapparition. En course la caméra est rivée à `root.Position`, y compris le saut (+7), la girafe (+4,4 vs buffle) et l'arc du vol (jusqu'à +11) : l'horizon bouge à chaque saut. Aucune garde contre le sol (à l'éjection elle suit le corps en roulade).
- **Correctif** : événement `RunStarted`/`Hub`/`Loaded` → `camera.CFrame = desired` (cut) ; suivre une hauteur de base filtrée (`baseY = RideHeight + SeatHeight`, lissée à 3-4/s) plus un quart seulement de la hauteur de saut ; pitch fixe ; clamp `desired.Y ≥ 8` ; en éjection geler la caméra sur la dernière position de selle.

### B8. Contrôles tactiles par défaut de Roblox jamais désactivés (ÉLEVÉE, probable)
- **Où** : client (aucun `ControlModule:Disable()`, aucun `SetCoreGuiEnabled`).
- **Scénario** : sur téléphone, le joystick dynamique et le bouton de saut de Roblox restent à l'écran (« commandes énormes »). Le joystick ne sert à rien (WalkSpeed = 0, racine ancrée) mais couvre la moitié gauche et peut marquer les touches comme `processed`, annulant les gestes (le code `TouchStarted` ignore `processed`). Le bouton de saut standard presse `Humanoid.Jump` sans effet. Sur PC, la barre d'espace déclenche aussi le saut de Roblox (sans effet : `JumpHeight = 0`).
- **Correctif** : `require(player.PlayerScripts:WaitForChild("PlayerModule")):GetControls():Disable()` pendant la course (le réactiver au bateau) ; `ContextActionService:BindAction` avec `createTouchButton = false` si on veut un bouton ; vérifier `processed` sur appareil.

### B9. Mouvement serveur d'une pièce ancrée : saccade à la cadence réseau (ÉLEVÉE, probable)
- **Où** : `WildRushServer.server.lua:441, 462-467` (CFrame de la racine et `PivotTo` de la monture à chaque Heartbeat), `Track.lua:Animate` (PivotTo de chaque animal à chaque frame).
- **Scénario** : les pièces ancrées déplacées par script ne sont pas interpolées côté client : elles se répliquent à ~20 Hz (sauts de 2 à 4 studs à 38-80 studs/s). La caméra suit directement `root.Position` : saccade visible sur le cavalier, la monture et la caméra. Coût réseau : chaque partie de chaque animal (15 à 40 pièces) est un CFrame répliqué ; tous les clients reçoivent toutes les pistes.
- **Correctif** : déplacer le rendu côté client : le serveur envoie l'état (`X, Y, Z, Vel, JumpT, Speed`, horodaté) à 10-20 Hz et le client extrapole et pose monture/cavalier localement ; garder le serveur autoritaire pour les collisions. Moins coûteux à court terme : lisser la caméra sur une position extrapolée (`pos + speed * Δt`) et souder chaque modèle à une racine unique (une seule pièce déplacée).

### B10. Chargement d'assets silencieux et bloquant (MOYENNE, certain)
- **Où** : `AssetLoader.lua:20-31` (`pcall` sans `warn`, aucun délai maximal), `WildRushServer.server.lua:1651` (`Track:Reset` appelé en pleine `startRun`), `Track.lua:119-131` (canon chargé dans `Track.new`).
- **Scénario** : si `LoadAsset` est refusé (propriétaire de l'asset ≠ propriétaire de l'expérience : `upload_models.py` utilise l'utilisateur `11905484366`) ou lent, le jeu retombe sur le procédural sans le moindre message : impossible à diagnostiquer. Pendant un chargement non préchauffé (bateau, enclos, visiteurs, canon ne sont pas dans la boucle de préchauffage de la ligne 30), `startRun` yielde avec `run.Active == false` : un deuxième clic après `RunStartCooldown` (1 s) relance `startRun` en parallèle (double `Reset`, `Runs` incrémenté deux fois).
- **Correctif** : `warn("[AssetLoader] échec", id, err)` ; préchauffer tous les ids (`Assets.Boat`, `Pen`, `Visitors`, `Cannon`) ; fixer `run.Starting = true` en tête de `startRun` ; délai maximal par asset (`task.delay(8, …)`).

### B11. Hitbox de profondeur : la tête de la monture traverse l'obstacle avant le choc (MOYENNE, certain)
- **Où** : `Rules.lua:153-157` (`PlayerRadius = 2` constant, boîte centrée sur le pivot) ; modèles procéduraux : tête à Z −5,1 (buffle), −6,6 (éléphant), −6,5 (rhinocéros).
- **Scénario** : le choc n'est déclenché qu'à `D/2 + 2` studs du centre de l'obstacle (3 pour une clôture de 2) : le museau a déjà traversé l'obstacle de 2 à 3,5 studs. Latéralement la boîte est correcte (monture 4,4 de large pour un rayon de 2). Les obstacles sphériques (Rocher, Pilier, Congère) ont une boîte de collision carrée dans une forme elliptique : angles fantômes.
- **Correctif** : `AnimalConfig` : `HitFront` (distance pivot→museau) et `HitHalfWidth` par espèce ; `obstacleHit(px, pz, py, o, cfg, animal)` utilise `HitFront` côté −Z et ~0,5 côté arrière ; pour les formes `Sphere`, tester l'ellipse.

### B12. Le cavalier précède sa nouvelle monture après chaque capture (MOYENNE, certain)
- **Où** : `WildRushServer.server.lua:449-466` (`applyVisuals`).
- **Scénario** : après la capture, la monture est interpolée de `Switch.FromZ` (point de capture) vers `run.Z` en 0,35 s alors que la racine du cavalier est posée à `run.Z` immédiatement : le cavalier avance de `vitesse × t` pendant que la monture rattrape. Retard maximal ≈ 0,09 × vitesse (3,5 studs à 38, 7 à 80) : le cavalier flotte à hauteur de la tête de l'animal. Le `lift` de la monture (+2) n'est pas appliqué au cavalier : il s'enfonce de 2 studs au milieu du rebond.
- **Correctif** : pendant `Switch`, poser la monture à `run.Z` et animer seulement un rebond vertical (`lift`) appliqué aussi à la racine ; ou ne pas décaler `FromZ`.

### B13. Le premier saut est une action sans retour : cible, distance et pic non visibles (MOYENNE, certain)
- **Où** : `FlightFX.lua:181` (`d <= self.Radius and d > 4` : exclut les animaux à moins de 4 studs), `RefreshTargets` (ignore `RadiusMults` serveur : le cercle visuel peut être plus petit que la portée réelle), `Flight.lua` (mort si aucun animal), HUD (pas d'indicateur « saut possible »).
- **Correctif** : voir E2 ; aligner le client sur le serveur (même rayon, pas d'exclusion à 4).

### B14. Fin de course : éjection par vitesse posée côté serveur (FAIBLE, probable)
- **Où** : `WildRushServer.server.lua:1060-1062`.
- **Scénario** : `AssemblyLinearVelocity` posée après `Anchored = false` sur un personnage dont la propriété réseau passe au client : l'impulsion peut être ignorée ou arriver en retard ; la racine reste en `PlatformStand = true` jusqu'au prochain départ ; la caméra suit le corps (B7).
- **Correctif** : `root:SetNetworkOwner(nil)` le temps de l'éjection, puis rendre au joueur ; réinitialiser `PlatformStand` à `RunEnded` + délai.

### B15. Distance gonflée de 25 m par réapparition (FAIBLE, certain)
- **Où** : `reviveRun` (`run.Z += 25`) sans corriger `run.Distance`, puis `run.Distance += run.Speed*dt` en parallèle de `Z`.
- **Correctif** : `run.Distance = math.max(0, run.Distance - REVIVE_BACK)` ou suivre `-run.Z` comme source unique.

### B16. Pas de pré-chargement du bateau et enclos (FAIBLE)
- **Où** : `WildRushServer.server.lua:30-32` (préchauffage limité à `Assets.Animals`).
- **Effet** : premier passage au bateau long ; risque de B10.

**Total : 16 bugs probables** (dont 1 critique B1, 7 élevés/moyens-élevés : B2, B3, B4, B5, B6, B8, B9).

---

## 4. Backlog priorisé

Tailles : S ≤ 1 h, M ≈ demi-journée, L ≥ 1 journée. Modèle : Haiku (mécanique, localisé), Sonnet (logique multi-fichiers), Opus (conception/réseau).

| P | Tâche | Taille | Fichiers | Modèle |
|---|---|---|---|---|
| P0 | **B1** normaliser les clones d'assets (Anchored, CanCollide, CanQuery, Massless, plancher du bateau) + test Lune qui simule un modèle non ancré | M | `Services/AssetLoader.lua`, `BoatFactory.lua`, `Track.lua`, `tests/assets.luau`, `tests/runtime.luau` | Sonnet |
| P0 | **B2** serveur : refuser le saut sans cible atteignable + message ; client : seuil de maintien et clic ; corriger le texte du guide | M | `WildRushServer.server.lua` (1295-1316), `WildRushClient.client.lua` (1244-1261, 1322), `Guide.lua`, `Flight.lua` (fonction `reachable`) | Sonnet |
| P0 | **B8** désactiver les contrôles tactiles par défaut pendant la course et vérifier `processed` | S | `WildRushClient.client.lua` | Haiku |
| P0 | **B3** collision en vol en hauteur absolue (`RootToFeet`) + recalibrage `Flight.Peak*` + tests | S | `WildRushServer.server.lua:1475`, `GameConfig.lua`, `tests/flight.luau` | Sonnet |
| P0 | **B4** pose assise (`Humanoid.Sit`), bras levé en vol, remise à zéro aux transitions ; décision R6/R15 | S-M | `WildRushServer.server.lua` (`placeAtStart`, `applyVisuals`, `startLeap`, `endRun`, `enterHub`) | Sonnet |
| P1 | **B5/B6** un seul constructeur de modèle (approuvé + `ScaleTo` + pivot/orientation + repli) pour sauvages ET montures ; hauteurs manquantes dans `Assets.AnimalHeight` ; buffle à la bonne taille | L | `Services/ModelFactory.lua`, `Track.lua`, `WildRushServer.server.lua` (`getMount`), `Assets.lua` | Opus |
| P1 | **B7** caméra : coupe nette aux transitions, hauteur de base filtrée, clamp sol, gel à l'éjection | S | `WildRushClient.client.lua:1359-1396` | Haiku |
| P1 | **B9** rendu client de la monture et du cavalier (état horodaté à 15 Hz, extrapolation) ; à défaut caméra extrapolée + modèles soudés à une racine | L | `WildRushServer.server.lua` (`applyVisuals`, `sendHud`), `WildRushClient.client.lua`, `Track.lua` | Opus |
| P1 | **E2/B13** indicateur « animal atteignable » avant le saut (anneau + flèche sur le plus proche dans la fenêtre) et alignement client/serveur du rayon | M | `FlightFX.lua`, `WildRushClient.client.lua`, `Flight.lua` | Sonnet |
| P1 | **E1** tutoriel V2 étapes 5 à 9 (direction, saut sur obstacle, saut-lasso sur animal, changement de monture, première course) + suppression de la bulle plein écran | L | `Guide.lua`, `WildRushClient.client.lua`, `WildRushServer.server.lua` (course d'initiation : première rangée, animal dédié), tests | Opus |
| P1 | **B10** `warn` dans `AssetLoader`, préchauffage complet, verrou `run.Starting`, délai maximal | S | `AssetLoader.lua`, `WildRushServer.server.lua` | Haiku |
| P2 | **B11** hitbox par espèce (`HitFront`, `HitHalfWidth`) et ellipse pour les formes sphériques | M | `Rules.lua`, `AnimalConfig.lua`, `WildRushServer.server.lua`, `tests/run.luau` | Sonnet |
| P2 | **B12** correction du décalage cavalier/monture au changement | S | `WildRushServer.server.lua:449-466` | Haiku |
| P2 | **E4** commandes configurables (table de remappage, D-pad, sauvegarde client) | M | `WildRushClient.client.lua` | Sonnet |
| P2 | **E9** HUD : `ScreenInsets`, tailles bornées en pixels (`UISizeConstraint`), `UIScale` mobile | M | `WildRushClient.client.lua`, `MissionsUI.lua`, `MapUI.lua`, `ZooUI.lua` | Sonnet |
| P2 | **E8** décor de piste (acacias, rochers, herbe, point d'eau) posé de part et d'autre du sol (hors couloirs, `CanCollide = false`, regroupé) ; remplacement des obstacles `SpecialMesh` | L | `Track.lua`, `Assets.lua`, modèles Blender | Sonnet |
| P2 | **E6** « animaux rencontrés » dans `RunEnded` et l'écran de fin | S | `WildRushServer.server.lua`, `WildRushClient.client.lua` | Haiku |
| P3 | **B14/B15/B16** éjection (propriété réseau), distance après réapparition, préchauffage bateau | S | `WildRushServer.server.lua` | Haiku |
| P3 | **E10/E3** nettoyer le code mort (`PlaceStarter`, `CannonAutoHold`, `CannonSpeed`, `StarterFactor`) ou rebrancher un animal d'initiation ; mettre à jour `PROJECT_STATUS.md` | S | `GameConfig.lua`, `Track.lua`, `PROJECT_STATUS.md` | Haiku |
| P3 | **Test** : enrichir le faux runtime (`Anchored` -> `_dynamic`, `LoadAsset` qui renvoie un modèle non ancré, `GetExtentsSize`, `ScaleTo`, `Humanoid.Sit`) pour que la branche « approuvé » soit exécutée | M | `tests/runtime.luau` | Sonnet |

---

## 5. Non testable hors Studio : checklist de test manuel

À jouer en Studio (serveur + client) puis sur un téléphone réel.

**Chargement et assets**
1. Au lancement, aucun `warn` « échec LoadAsset » (ajouter B10 d'abord). Explorer : `WildRushWorld.Tracks.<id>.Segment.<animal>` -> toutes les `MeshPart` `Anchored = true`.
2. Le bateau reste en place à Y = 160 ; le joueur marche sur le pont sans tomber ; les enclos sont bien posés. Aucune chute répétée, aucun message « est tombé dans le vide ».
3. Orientation, pivot au sol et échelle de chaque animal approuvé (au moins Lion, Autruche, Hippo, Anaconda, Chauve-souris, Varan) : face à −Z, pieds à Y = 0, hauteur ≈ `Assets.AnimalHeight`.

**Départ et selle**
4. Au `JOUER`, le cavalier est visible sur la monture choisie (buffle, zèbre, lion) ; jambes ni dans le dos de l'animal ni dans le vide ; pose assise ; pas de bras levés pendant la course.
5. Taille du buffle de départ par rapport au personnage ; largeur de la monture dans un couloir de 10.
6. Pas de caméra qui plonge depuis le bateau au départ ; retour au bateau sans effet de zoom.

**Déplacement, saut, collisions**
7. Gauche/droite : réactivité (une pression = 1 couloir en ~0,4 s) ; la monture se penche ou non ; aucune saccade visible du cavalier ni de la caméra (tester avec 150 ms de latence simulée, `Studio > Test > Network`).
8. Saut en selle : franchit clôture/bûche sans toucher ; rocher de 12 non franchissable (message clair).
9. Collisions : le museau ne traverse pas l'obstacle ; pas de mort « dans le vide » à côté d'un obstacle ; chocs en vol : survoler une clôture au décollage et à l'atterrissage sans mourir.
10. Premières 10 secondes d'une partie : toutes les graines (relancer 20 fois) doivent offrir une trajectoire évidente avant la première rangée.

**Lasso et capture**
11. Un animal à 20-60 studs devant : indication de cible avant le saut (si E2 corrigé), cercle jaune, surlignage, anneau au sol. Saut puis maintien : capture, traction, atterrissage **sur le dos** (pas à côté, pas dans le sol), puis nouvelle monture correctement dimensionnée et de la bonne espèce.
12. Capture d'un animal fuyant (zèbre, autruche) : la traction le suit-elle ? Capture de l'éléphant/girafe (grande selle) : aucune pénétration.
13. Saut sans animal : message d'avertissement ou refus (B2), pas de mort silencieuse.
14. Capture d'une variante rare : la rareté est-elle lisible dans le monde (couleur, étiquette) ?

**Fin de course**
15. Obstacle : éjection, caméra stable, écran de résultats, bouton REJOUER, aucun tombé dans le vide ; ZOO ramène sur le bateau.
16. Réapparition payante (Revive) : position et distance cohérentes.

**Commandes**
17. PC : A/D, flèches, Espace, E, clic gauche maintenu, ESC/menu ; test AZERTY (Q/D).
18. Manette : stick, A/R2, X ; D-pad non géré.
19. Téléphone : plus de joystick ni de bouton de saut Roblox à l'écran ; glisser gauche/droite, glisser vers le haut, doigt immobile ; pouce posé sans mouvement ne doit pas tuer ; boutons PHOTO / ZOO / JOUER à une taille raisonnable ; HUD hors encoche ; portrait vs paysage.
20. Une tablette 16:10 et un téléphone 20:9 : bulles, messages et barres sans recouvrir le parcours.

**Performance**
21. FPS et trafic réseau (`Studio > View > Stats` / Network) avec 1 puis 8 joueurs en course : pièces répliquées, taux d'envoi.
22. Mémoire après 10 courses d'affilée (recyclage des segments et modèles).

---

## 6. Conclusion

Le cœur logique de la course est correct et testé (génération de pistes sans cas impossible, saut, fenêtre de lasso, validation serveur). Les défauts observés viennent de la couche Roblox réelle que les tests ne couvrent pas : modèles importés non ancrés (B1, cause la plus probable des chutes dans le vide et des animaux « fantômes »), pose du cavalier et montures non assorties aux animaux capturés (B4, B5), commandes tactiles par défaut non désactivées et saut-lasso mortel déclenché par un doigt posé (B2, B8), caméra qui ne se recale jamais (B7), collisions en vol référencées à la selle (B3) et déplacement serveur sans interpolation client (B9). Corriger B1, B2, B3, B4, B8 d'abord ; ces cinq tâches (S-M) devraient déjà rendre le jeu jouable avant le chantier plus lourd des montures approuvées (B5/B6) et du tutoriel V2 (E1).
