# Interfaces entre systèmes (à compléter par les sessions responsables)

Chaque session remplit sa section dès qu'un système est exposé : nom, objectif, fonctions/événements, paramètres, retours, dépendances, permissions, état des tests, problèmes connus.

## PlayerData (Technique)        — à définir
## Economy (Économie)            — à définir
## Physique/Contrôles (Gameplay)  — à définir
## Tracks (Montagne) — proposé, session `claude/ski-montagne` (code écrit, tests Lune écrits, non testé dans Studio)

Objectif : décrire chaque piste en données (une source de vérité), la valider, générer son terrain. Aucune valeur économique ici.

**Fichiers** : `Config/Tracks/init.luau` (registre : `Tracks.get(id)`, `Tracks.list(includeDev)`), `Config/Tracks/<id>.luau` (une piste), `Shared/TrackKit.luau` (géométrie + validation, module pur), `ServerScriptService/Tracks/TrackBuilder.luau` (`TrackBuilder.build(id)`) et `TrackBootstrap.server.luau`. À la session Technique de décider si le dossier `Tracks/` serveur reste tel quel dans `default.project.json`.

**Schéma d'une piste** (unités : studs ; `s` = distance le long de l'axe, 0 à la ligne de départ ; latéral > 0 = droite dans le sens de la descente) :
| Champ | Type | Sens |
|---|---|---|
| `id`, `name`, `nameKey` | string | identifiant interne stable, nom fr de repli, clé `Config/Locale` |
| `difficulty` | `green`/`blue`/`red`/`black`/`freeride` | couleur et classement |
| `length`, `drop`, `avgTimeSec` | number | longueur départ→arrivée, dénivelé, temps moyen visé ; `length`/`drop` validés contre la géométrie (2 %) |
| `trace` | `{x,y,z}[]` | points de contrôle de l'axe (spline Catmull-Rom) ; apron avant le départ, run-out après l'arrivée |
| `start`, `finish` | `{pointIndex, halfWidth}` | point de `trace` qui sert de ligne, largeur de la porte |
| `checkpoints` | `{id, s, halfWidth}[]` | ordre obligatoire, `s` croissant, espacement >= `minCheckpointGap` |
| `bounds` | `{pisteHalfWidth, playableHalfWidth, sideBank, ridgeHeight, ridgeRamp, outOfBounds}` | piste, limite jouable, crête infranchissable |
| `features` | `{id, kind="bump"/"tabletop", s, ...}[]` | reliefs ; ligne de contournement imposée |
| `zones` | `{id, kind="deepSnow", s0, s1, lat0, lat1, depth, intensity, roughness}[]` | zones à comportement spécial lues par la Glisse |
| `objectives`, `medals` | listes | objectifs (ids pour Missions/Compétitions) ; seuils de médailles en secondes |
| `reward` | `{key}` | clé dans `Config/Rewards` (Économie) ; versement par `Economy.grant` |
| `devOnly`, `loadAtStart`, `seed` | | exclue des builds joueur ; chargée au démarrage ; graine du décor/bruit |

**API `TrackKit`** (pure, utilisable client et serveur) : `prepare(track, step?)` → `Prepared` ; `project(prep, x, z)` → `{s, y, dist, lateral, ...}` ; `pointAt(prep, s)` ; `worldPoint(prep, s, lateral)` ; `isInside(prep, x, z)` (limites, à appeler côté serveur pour hors-limites) ; `zoneAt(track, s, lateral)` ; `heightAt(prep, x, z)` → `(hauteur, matériau)` ; `validate(track)` → liste d'erreurs vide si OK.
**Portes** : parts taguées `TrackGate` dans `Workspace.Tracks.<id>.Markers`, attributs `TrackId`, `Kind` (`start`/`checkpoint`/`finish`), `Index`, `CheckpointId`. Elles servent au signalement ; **le serveur décide** (position joueur vs `TrackKit.project`, jamais un Touched seul). Point d'apparition : part taguée `TrackSpawn`.
**Hors-limites** : le serveur de Compétitions renvoie le joueur au dernier point de contrôle validé si `isInside` est faux plus de 2 s.
**Demandes aux autres sessions** : Économie : clé `Rewards.DESCENTE_PETITE` (indicatif CDC 40-70). Technique : `StreamingEnabled = true` dans `default.project.json`, chargement de `Config/Tracks`, fournir le format officiel si différent de ce schéma. Glisse : lit `zones` (intensité de la neige profonde) et la hauteur réelle par raycast, pas par `heightAt`.
**Problèmes connus** : voir `PLAN-STATION.md` §9.

## Lifts / Village / Signalétique (Montagne) — Phase B, code écrit et testé sous Lune (logique pure), NON testé dans Studio

**Remontées** : `Config/Lifts.luau` (`Lifts.get(id)`, `Lifts.list(includeDev)`), logique pure `Shared/LiftLogic.luau`, serveur `ServerScriptService/Lifts/LiftService.server.luau`, client `StarterPlayerScripts/Lifts/LiftClient` et `LiftVisuals`.
- Définition : `id, name, nameKey, type (gondola|chair|drag|carpet), sector, bottom/top {x,y,z}, speed (studs/s), interval (s entre porteurs), seats (1..8), arch (bombement, studs), seatHeight, enabled, devOnly, boardLead, maxWait, exitDistance`. Toutes fermées (`enabled=false`) sauf `teleski_test` (dev) tant que le secteur desservi n'est pas validé : aucune zone inachevée accessible.
- Mouvement : déterministe en fonction de `Workspace:GetServerTimeNow()` (attribut `T0` du dossier `Workspace.Lifts.<id>`), aucune physique par siège, aucune réplication par siège.
- Embarquement : `ProximityPrompt` sur `StationBottom` (tag `LiftBoard`) → serveur : `LiftLogic.board` réserve un siège dans le prochain porteur ; remonte `LiftRide` au client `{liftId, boardT, arrivalT, seat, carrier}`. Refus : `LiftEnd(liftId, "complet"|…)`.
- Trajet : le client propriétaire place son personnage sur la position attendue ; le serveur contrôle l'écart toutes les 0,5 s (tolérance 22 studs, 4 contrôles) puis éjecte (`desync`) vers la gare basse. Attente annulée si le joueur s'éloigne (`left`). Arrivée : serveur place le joueur à la sortie de la gare haute, `LiftEnd(liftId, "arrived")`.
- Déconnexion / mort / respawn : `release` immédiat (siège libéré, aucun état sauvegardé).
- **Remotes demandés à Technique** (créés en repli par LiftService si absents, dossier `ReplicatedStorage.Remotes`) : `LiftRide` (S→C), `LiftEnd` (S→C). Aucun remote client→serveur (le `ProximityPrompt` suffit ; anti-spam 1 s par joueur côté serveur).
- Interface (session UI) : attributs du joueur local `LiftStatus` (`idle|waiting|riding`), `LiftId`, `LiftLastEnd` ; panneaux de gare : texte `lift.board` à traduire.
- Débit/trajet : `LiftLogic.throughput(lift)`, `LiftLogic.prepare(lift).rideTime`.

**Village** : `Config/Village.luau` (plateau 500×400 à y=120, cuvette infranchissable, place, 13 bâtiments de remplacement + gare de la télécabine), `Shared/VillageKit.luau` (hauteur + validation), `ServerScriptService/Village/VillageBuilder` + `VillageBootstrap.server.luau`. Points d'accroche UI : modèles taggés `VillageHub` avec attribut `Hub` (`office|rental|vip`). Point d'apparition : `SpawnLocation` taguée `VillageSpawn` (repli ; Technique décide). Les bâtiments portent `ModelName` (Blender) et `PlaceholderBuilding`.

**Signalétique** : `ServerScriptService/Tracks/SignPlan.luau` (pur) + `SignBuilder.luau` : panneau de piste (nom, difficulté, glyphe), arrivée, dangers (bosse, saut, neige profonde) 45 studs avant, flèches de virage côté extérieur, limites de zone tous les 150 studs. Textes : `Label` fr + attribut `LabelKey` à brancher sur `Config/Locale` (Interface).

## Records (Compétitions) — à définir
