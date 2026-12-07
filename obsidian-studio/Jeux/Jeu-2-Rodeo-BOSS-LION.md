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

## Plusieurs boss par île (demande de l'utilisateur : 2 à 3 par île)
Savane : 3 boss dans l'ordre (`BossRoster.lua`, configurations dans `LionBoss.BOSSES`). Chaque boss apparaît quand les objectifs de son niveau sont remplis hors « boss vaincu » ET que le précédent est vaincu. Les boss déjà vaincus restent rejouables (pièces seulement). Le bouton propose toujours le premier boss non vaincu, sinon le dernier débloqué.

| Boss | Niveau | Cœurs | Phases | Épreuves | Récompense (1re victoire) |
|---|---|---|---|---|---|
| Buffle alpha | 3 | 4 | 2 (2 + 3 PV) | Swift, Heavy | 200 + 600 pièces, trophée et animal `BuffleAlpha` |
| Éléphant ancestral | 4 | 3 | 3 (2 + 3 + 3 PV) | High ; Heavy puis Swift ; High, Heavy, Swift | 300 + 1 000 pièces, `ElephantAncestral` |
| Lion ancestral | 5 | 3 | 3 (3 + 3 + 4 PV) | voir plus haut | 400 + 1 500 pièces, `LionAncestral`, jungle |

Seul le Lion ouvre la jungle. « Boss vaincu » du niveau 5 = trophée du Lion (`Progress.levelStats`). Les deux nouveaux boss n'ont pas de modèle approuvé : forme procédurale de l'espèce agrandie avec contour coloré par phase (le Lion garde son modèle approuvé). Valeurs (cœurs, PV, durées, pièces) = défauts à régler au playtest.

### Boss de toutes les îles (24 boss, 3 par île, niveaux 3 / 4 / 5)
Données : `BossDefs.lua` (liste, épreuves, générateur) ; savane écrite à la main dans `LionBoss.lua`. Le dernier boss de chaque île (niveau 5) ouvre l'île suivante (`Profile.UnlockedIslands`, plus `JungleUnlocked` pour la jungle). Difficulté croissante : préavis des charges plus court, pièces plus élevées à chaque île. Rang 1 = 2 phases, rangs 2 et 3 = 3 phases ; le rang 3 ajoute une charge supplémentaire avant l'épreuve.

| Île | Niveau 3 | Niveau 4 | Niveau 5 (ouvre l'île suivante) |
|---|---|---|---|
| Savane | Buffle alpha | Éléphant ancestral | Lion ancestral → Jungle |
| Jungle | Gorille alpha | Jaguar ancestral | Anaconda ancestrale → Glacier |
| Glacier | Loup alpha | Ours ancestral | Aigle ancestral → Outback |
| Outback | Dingo alpha | Kangourou ancestral | Chameau ancestral → Polar |
| Polar | Morse alpha | Bœuf musqué ancestral | Ours polaire ancestral → Jurassic |
| Jurassic | Vélociraptor alpha | Tricératops ancestral | Tyrannosaure ancestral → Fantasy |
| Fantasy | Griffon alpha | Phénix ancestral | Dragon ancestral → Ocean |
| Ocean | Requin-marteau alpha | Orque ancestrale | Calmar géant ancestral (fin) |

Chaque boss a son trophée et son animal exclusif (identifiant = identifiant du boss), 2 ou 3 types d'épreuves parmi Heavy, High, Swift et son propre contour de couleur. Valeurs = défauts à régler au playtest.
**Seule la savane est branchée au jeu** : les autres boss sont des données testées (`tests/lionboss.luau`, combats simulés de chacun), mais leurs îles n'existent pas encore en jeu (pas de niveaux ni d'espèces jouables hors savane et jungle ; `Progress` ne gère que la savane ; `BossRoster.next` fonctionne pour toutes les îles). Les montures de renfort sont celles de la savane (Éléphant, Girafe, Zèbre) : à remplacer par des espèces de chaque île quand elles seront jouables.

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
