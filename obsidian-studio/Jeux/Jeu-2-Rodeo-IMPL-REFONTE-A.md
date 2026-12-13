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
