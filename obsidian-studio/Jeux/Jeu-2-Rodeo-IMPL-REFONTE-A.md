# Jeu 2 : Rodéo Stampede — refonte A (règles de course)

Branche `claude/jeu2-refonte-a-regles` (base `claude/jolly-cannon-w2wx5h`), un commit par règle, tests Lune verts à chaque commit. Source : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (prime), `audit-final/I-*.md`, `audit-final/J-*.md`.

## Valeurs choisies

| Sujet | Valeur | Où |
|---|---|---|
| Causes de mort | (a) `Missed` rater un animal, (b) `Animal` (et `Boss`) percuter un animal sauvage, (c) `Obstacle` | `Rules.DEATHS`, `Rules.isDeath` |
| Non mortels | animal capturé, vol, charge de la monture (animal écarté), animal de la leçon, monture de renfort du boss, instant de l'atterrissage (0,35 s), protection, tutoriel, colère | `Rules.animalContact` |
| Hitbox | corps 2,6 × 4 studs (buffle), échelle RideHeight/5,4 bornée 0,8–1,4, tolérance 0,15 | `GameConfig.Hitbox` |
| Saut | vitesse en l'air × 0,75 par seconde (0,55 à l'origine : après la fusion avec le lot B, les animaux courent devant et n'étaient plus rattrapés), vitesse latérale d'avant-saut conservée puis pilotée (70 studs/s²), monture quittée freinée à 120 studs/s² jusqu'à l'arrêt | `GameConfig.Flight` |
| Revive | 40 m derrière l'obstacle/animal mortel (ou le point de chute), 60 m dégagés, 3 s de protection (compte 3 2 1, halo clignotant), vitesse 35 % → 100 % | `Revive.BACK/CLEAR_RADIUS/PROTECT_SECONDS/SPEED_START` |
| Départ | monture à 50 % de la vitesse de départ au tir du canon, 3 s sans collision mortelle, caméra reculée de 12 % | `GameConfig.Protect`, `CameraRig.RaceZoomOut` |
| Marqueurs « ! » | supprimés (DangerFX, DangerMarker) | — |

## Courbe de difficulté (`GameConfig.Difficulty`)

Facteur × vitesse de base de l'espèce (buffle 38), interpolé par points :

| Distance (m) | 0 | 150 | 300 | 450 | 700 | 1000 | 1300 | 1650 | 2000+ |
|---|---|---|---|---|---|---|---|---|---|
| Facteur | 0,60 | 0,66 | 0,76 | 0,88 | 1,12 | 1,40 | 1,66 | 1,95 | 2,20 |
| Buffle (studs/s) | 23 | 25 | 29 | 33 | 43 | 53 | 63 | 74 | 84 |

Rampe douce : ~15 s avant la vitesse de base. MaxSpeed 130 (plafond de la référence J). Vitesse latérale × √facteur, au plus × 1,2. Lasso : 9 → 4,5 studs à 2 000 m, plancher 4, plongeon dans la même proportion (16 → 8). Densité : rangées de 56 → 46 studs (plancher des rangées épaisses du lot B) et chance de blocage 0,25 → 0,8 sur 14 segments (~2 100 m).

Simulation (`tests/difficulte.luau`, 12 graines, obstacles seulement) : bot parfait ≥ 5 000 m ; bot humain (ne voit que l'écran portrait, réaction 0,35 s, position libre la plus proche) mort avant 5 000 m sur 5/12 graines (moyenne 4 160 m), survie extrapolée à 300 000 m ≈ 1e-14. Critère affaibli à la fusion avec le lot B (avant : mort sur toutes les graines).

## Vérifié seulement par mocks ou lecture

- Banc `runtime.luau` (faux DataModel, vrai serveur) : mort par animal, revive (40 m, dégagement, protection, enchaînement, limite 3), protection du départ. Les bots du banc ont les collisions animales neutralisées (largeur d'animal négative) sauf dans le test dédié.
- Jamais vu dans Studio : rendu du compte à rebours et du halo (Highlight temporaire en plus de celui de la cible), monture quittée qui s'arrête (animation idle), recul de caméra, ressenti du départ lent et de la vitesse à 2 000 m.
- La simulation ignore les animaux (déplacement latéral par Behaviour, lot B) : la difficulté réelle sera plus forte.

## Risques

- Résolu à la fusion : le lot B ne vise plus le joueur (Track ne renseigne plus targetX). Une projection par la colère (Éléphant, Girafe) qui retombe sans animal remet en selle : la colère ne tue jamais.
- Tutoriel plus lent (0,65 × 0,6 de la base) : à juger en jeu.
- Le Highlight du halo de protection compte dans la limite Roblox de 31.

## Atterrissage en selle et pause solo (branche `atelier-atterrissage`, base b92c3c5)

### Atterrissage (client seul, aucun coût réseau)
- `LandingPose` (pur) : sinusoïde amortie (2,2 Hz, amortissement 6/s), nulle au déclenchement, pic de compression à ~0,11 s, petit rebond (~15 %), fondu exact à 0. Trois intensités : `cannon` 1,0 / 0,7 s (arrivée du tir), `mount` 0,8 / 0,6 s (atterrissage sur un animal, pendant le rebond SwitchTime du serveur), `remount` 0,6 / 0,55 s (retour en selle, réapparition).
- `RideFX` : la monture descend (≤ 0,55 stud) et pique du nez (−0,07 rad) ; le cavalier s'enfonce un peu plus avec 50 ms de retard (genoux pliés, buste en avant) puis rebondit ; la cabre `RideAnim.swap` est remplacée par la compression quand le changement de monture est un atterrissage. Déclenché par les remotes déjà existants (`Cannon`, `Mounted`, `Remount`, `Revived`) et par la fin du vol détectée localement (doublons ignorés).
- Rig présent : attribut LOCAL `WRLand` (écrit par le client, jamais répliqué, jamais écrit par le serveur) lu par `AnimalAnimator` : pattes écartées/fléchies, tête basse, la cabre « buck » du rebond serveur jouée comme un galop pendant la compression. Repli sans rig : pivot seul ; sans monture visible : rien (la demande expire après 1 s) ; sans `RideFX` : poussière seule.
- FX : `FlightFX:LandDust` (≤ 8 cubes beiges, 0,45 s, budget commun). L'explosion dorée de `Mounted` et la secousse + explosion de l'événement `Cannon` sont retirées (le tir secoue déjà la caméra dans `LaunchSeq`).
- Caméra : `RideFX.Focus` est calculé avant tout décalage d'atterrissage : la caméra ne voit jamais la compression (test : < 0,02 stud de saut vertical par image).
- Règles inchangées : mort, capture, hitbox, rebond SwitchTime et fenêtre `Landing` (0,35 s) du serveur ne sont pas touchés.

### Pause solo (remote `Pause`, `PauseRules`, `PauseUI`)
- Bouton « II » rallumé (`Launch.PAUSE_BUTTON = true`). Le client demande, le serveur décide : la course du joueur est gelée (stepRun n'est plus appelé pour lui : ni distance, ni pièces, ni capture, ni colère, ni protection, ni boss) ; les autres joueurs continuent.
- Reprise : REPRENDRE → compte à rebours 3-2-1 annoncé par le serveur (toujours gelé), puis reprise SANS protection. Reprise automatique après 120 s.
- Refus : en vol, chute, petit saut, rebond ou < 1 s après un atterrissage, protection (départ, revive), colère (secousse, avertissement, effet, projection), boss, entraînement, offre « Continuer ? », obstacle à moins de max(26 studs, 0,8 s de course) devant dans le couloir, déjà en pause.
- Limites : 3 pauses par course, 20 s de course réellement jouée entre deux (et après le départ), cadence remote 5/s (`remoteAllowed`). Gestes : saut et lasso ignorés pendant la pause (l'état des touches suit pour éviter un geste fantôme à la reprise).
- Temps : le temps gelé est retiré de la durée de course (`FreezeStart` / `FrozenTotal`, comme l'offre de revive : missions « survivre N s » non exploitables) et de l'horloge des sauvages (`PauseTotal`, aucun saut de position à la reprise). Côté client : cercle de capture figé (`TameRing:Hold` puis `Sync`), rigs figés (`AnimalAnimator.setFrozen`), voile qui avale les touches.

### Tests
- `tests/atterrissage.luau` (36) : courbe, états, intensités, flexion du rig, câblage (Focus avant décalage, aucun WRLand côté serveur, bloc Cannon sans secousse).
- `tests/pausesolo.luau` (82) : règles pures ; VRAI serveur sur faux runtime à deux joueurs : refus au départ, gel solo, gestes ignorés, compte à rebours, reprise sans protection, limite de 3, reprise automatique, durée de course hors pause, fin de course pendant une pause.
- `tests/runtime.luau` : rendu client sur mocks (monture qui s'écrase et revient, rebond du cavalier, WRLand posé puis retiré, 1-8 cubes de poussière, caméra stable) et écran de pause (refus, voile, 3-2-1, reprise). Test modifié : le bouton « II » était attendu MASQUÉ en course, il est désormais attendu VISIBLE (pause serveur réelle).

### Non vérifié (Studio requis)
Rendu réel de la compression et de la poussière, axes des Motor6D des rigs pour la flexion, ressenti du 3-2-1, lisibilité du voile sur téléphone. Le contrôle « obstacle proche » ne regarde pas les animaux sauvages (ils bougent) : une pause juste devant un animal reste possible, mais le temps de jeu disponible pour l'éviter est identique.
