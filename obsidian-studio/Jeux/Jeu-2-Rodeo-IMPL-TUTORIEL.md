# Rodéo : tutoriel minimal

Branche `claude/jeu2-tuto-min`. Retour de test (Studio v76) : le tuto en 13 étapes était illisible, il ne doit donner que le départ.

## Ce que voit le joueur
- Première connexion : placé directement au départ de la plaine d'entraînement, sur le buffle. La course démarre seule (aucun écran de hub, rien sur le zoo, la boutique ou les missions).
- 3 messages, un seul à l'écran, 8 mots au plus, en haut pendant la course :
  1. « Glisse à gauche / droite pour esquiver » (clavier : touches A / D).
  2. « Animal sauvage : maintiens pour le lasso » (une seule fois, un seul animal immobile).
  3. Arrivée à 200 m : « Bravo ! » puis retour au hub normal.
- Bouton PASSER petit et translucide, toujours là tant que le tutoriel dure. PASSER termine tout de suite, sans bonus.
- Plus de barrières, de saut, d'aide « ? », de récapitulatif, de halo sur les boutons.

## Code
- `Guide.lua` : 3 étapes (Steer, Lasso, Course), validées par événements serveur (`Steered`, `RopeThrown`, `CourseFinished`). `Guide.bubbleBox` (taille de bulle pure, testée en portrait).
- `TutorialCourse.lua` : piste de 200 m, 3 caisses, plafonds d'allure 60 m (esquive) puis 170 m (jusqu'à la capture).
- `Services/Tutorial.lua` : état, PASSER, bonus de départ. `WildRushServer.server.lua` : départ automatique (`tutorialLaunch`), plus de mode « Practice ».
- `TutorialUI.lua` : une bulle, PASSER, « Bravo ! ». Seul branchement client : `OnBravoDone` (retour au hub).

## Sauvegarde et migration
- Champs conservés : `Tutorial{Step, Flags, Replays, Species}`. `Step` 1 à 3 = en cours, 14 = terminé.
- Drapeau `Mini` = profil du tutoriel minimal. Sans lui, toute étape 1 à 13 = ancien tutoriel : considéré **terminé** (jamais bloqué, état migré écrit au chargement). Étape 4 à 13 avec `Mini` = terminé aussi.
- Aucune récompense reprise ni reversée. Le seul bonus de départ existant (dotation `CoinGrant` de la première amélioration) est versé une seule fois, à la fin normale du tutoriel (jamais avec PASSER, jamais pour un ancien profil).
- Fusion de sauvegardes : l'étape ne recule jamais, drapeaux en union.

## Découverte du reste
Zoo, missions, boutique : via les boutons du hub. Pas de point d'exclamation ajouté (le hub est traité à part).

## Tests
`guide` (structure, absence des anciennes étapes, textes, migration, fusion), `tutorialcourse`, `runtime` (scénario 10 serveur et client : départ direct, forgeries, PASSER, reprise, 6 états d'ancien tuto), `canyon`.
Vérifié par mocks seulement : affichage réel de la bulle (taille, portrait), départ automatique au premier chargement, enchaînement Bravo puis hub.
