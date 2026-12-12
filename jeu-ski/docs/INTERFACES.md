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

## Records (Compétitions) — à définir
