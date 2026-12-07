---
type: jeu
jeu: Rodeo
maj: 2026-12-06
---
# Rodéo : boss Lion ancestral (savane)

Code : `jeu-2-rodeo/src/ReplicatedStorage/WildRush/LionBoss.lua` (logique pure), `Access.lua` (accès jungle). Tests : `tests/lionboss.luau` (Lune). Modèle : `animal_lion` (105771904895118) avec contour par phase.

## Règles
- Apparition : niveau 5 de la savane rempli HORS « boss vaincu » (ce dernier objectif fait partie du niveau 5 ; l'exiger pour déclencher le boss le rendait inatteignable, défaut corrigé dans `Progress.bossUnlocked` via `Objectives.doneExcept`). Bouton « MISSION BOSS ».
- Le joueur a 3 cœurs. Une charge qui le touche ou une épreuve ratée coûte 1 cœur. À 0 : fin de course (raison `Boss`).
- Le boss perd 1 point de vie par épreuve de monture réussie : 3 + 3 + 4 = 10 points. Les charges ne le blessent jamais.
- Épreuve = attaque spéciale annoncée : il faut être sur une monture de la bonne catégorie quand le délai se termine. Catégories d'après `Capacity.Kind` : Heavy (Éléphant, Gorille, Rhinocéros), High (Girafe), Swift (Zèbre, Tigre, Lion), Steady (Buffle, Crocodile, jamais demandée). Le serveur place une monture de renfort (Éléphant, Girafe, Zèbre) devant le cavalier.

| Phase | Comportement des charges | Attaque spéciale |
|---|---|---|
| 1 La chasse (3 PV) | couloirs au hasard, 2 puis 3 | Éboulement : monture Heavy (4 s) |
| 2 La traque (3 PV) | couloirs visés sur le couloir du joueur | Onde de choc : monture High (3,5 s) |
| 3 La furie (4 PV) | feinte : les couloirs changent à mi-annonce | Hurlement : Heavy, High, Swift enchaînés (2,6 s chacun) ; puis Coup final : Swift |

Pause de 3 s entre phases (aucune attaque). Couloirs « équitables » : tout couloir visé a un voisin libre.

## Récompenses (première victoire)
- Pièces : `GameConfig.Boss.Reward` (400) à chaque victoire, plus 1 500 la première fois.
- Trophée `LionAncestral` (`Profile.Trophies`), animal exclusif `LionAncestral` (`Profile.ExclusiveAnimals`).
- Jungle débloquée pour toujours (`Profile.JungleUnlocked`, fusion de sauvegarde par OU). Avant la victoire, la piste ne génère que des segments de savane.

## Décisions prises sans l'utilisateur (modifiables dans `LionBoss.CONFIG` / `LionBoss.REWARD`)
- Cœurs, points de vie, durées, 1 500 pièces de bonus, catégories de montures : valeurs par défaut non spécifiées.
- Animal exclusif : enregistré dans le profil seulement. Pas de monture jouable ni de modèle propre ; l'animal n'est pas dans `Catalog.lua` (zoo et catalogue d'autres sessions).
- Joueurs existants sans victoire : la jungle se referme pour eux (avant, elle alternait avec la savane sans condition).

## Repli sur les espèces modélisées (demandé par l'utilisateur)
Les niveaux 4 et 5 de la savane exigent 10 espèces (décision D2), or le catalogue n'en modélise que 5. Drapeau `ProgressionTables.CapSavannaToModeled = true` (par défaut) : toute cible d'espèces (découvertes ou capturées) est plafonnée au nombre d'espèces de savane du catalogue (`Tables.modeledSavannaSpecies()`). Le plafond suit le catalogue : à 10 espèces modélisées il n'a plus d'effet ; mettre le drapeau à `false` rétablit la table de la spec. Les autres cibles ne changent pas. Tests : `tests/objectives.luau`, `tests/lionboss.luau`.

## À tester dans Studio
Lisibilité des couloirs et de la ligne d'état du combat (`BossInfo`), apparition de la monture de renfort à portée de saut-lasso, durée totale du combat (environ 80 s) avec les obstacles de piste actifs, couleur du contour par phase, équilibrage cœurs / délais.
