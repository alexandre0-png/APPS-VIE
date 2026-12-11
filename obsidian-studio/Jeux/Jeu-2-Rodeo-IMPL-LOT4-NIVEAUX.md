# Rodéo : lot 4, 25 niveaux et récompenses de niveau

Branche `claude/jeu2-lot4` (base `claude/jolly-cannon-w2wx5h`). Règles M1 n° 4 et 17 du doc économie V2.

## Fait
- `ProgressionTables` : 25 niveaux V2 (5 par île, ordre Savane, Jungle, Glacier, Polar, Antique). Données générées depuis `LEVELS` de `tools/economy_sim.py` (`--section luasync` vérifie l'identité, code 1 sinon). Anciennes tables gardées en `Tables.Legacy`, uniquement pour la migration.
- Nouveaux objectifs : `HabitatsAtLevel` (N habitats de l'île au niveau L, lus dans le zoo vivant) ; `RunDistance` et `RunSwaps` avec cible N explorations (compteurs `DistRuns` / `SwapRuns` par île dans `IslandStats`, seuils fixes `Profile.RUN_DISTANCES` / `RUN_SWAPS`). Plus de plafond « cible 1 ».
- `LevelRewards` (module pur) : 150 / 250 / 400 / 600 / 1 500 × mult. d'île, caisse Améliorée / Rare / Rare / Légendaire. Drapeau `LevelClaimed[île]["n"]` posé avant le crédit, jamais retiré. `Progress.checkLevels` (serveur) appelé après exploration, capture, rencontre, amélioration d'habitat, boss et à la connexion. Aucun remote nouveau.
- Boss : 3 rejeux payés par jour ; rejeu 200 × mult. (final) ou 100 × mult. (défi) ; première victoire d'un défi 300 / 500 × mult. ; boss final 0 (c'est le niveau 5). `BossRoster.next` propose le boss final sans exiger les défis.
- Sauvegarde : `Profile.LevelClaimed`, `LevelCrates` ; `SaveMerge` fait l'union des niveaux, le maximum des caisses et des compteurs. `validateTransition` refuse la perte d'un niveau.
- Migration (`LevelRewards.migrate`, une fois, champ absent) : un niveau validé sous l'ancienne règle, ou toute île au boss final vaincu, est marqué sans récompense.
- Client : libellés des seuils (« Distance ≥ 1500 m »), ligne de récompense de niveau.

## Calibrage
`economy_sim.py --section levels` : 253 explorations, 12,65 h de jeu actif (Savane 1,4 h, Jungle 2,7 h, Montagne 2,4 h, Neige 2,8 h, Antique 3,4 h). Aucun quota changé par rapport au doc.

## Tests
`tests/levelsv2.luau` (86 contrôles) : tables valides, monotones, atteignables ; récompenses ; anti-double ; ordre ; compteurs par exploration ; migration ; fusion et assainissement. Tests existants recalés (anciennes tables en `Legacy`, boss final prioritaire, 3 rejeux par jour, profils de scénario).

## Vérifié seulement par les mocks (rien en Studio)
Le serveur réel (`Progress.checkLevels`, hooks, notifications) tourne dans `tests/runtime.luau` avec faux Roblox. Non vérifié : affichage de la carte et des nouveaux libellés, message de niveau validé, sauvegarde DataStore réelle, un seul boss proposé à la fois côté interface.

## Risques
- Les caisses de niveau ne sont qu'un compteur (`LevelCrates`) tant que le lot 6 ne les ouvre pas ; ce lot devra passer par un delta (pas le maximum) au moment de les consommer.
- Un joueur dont le niveau 5 n'était rempli qu'aux anciens quotas doit refaire les nouveaux avant le boss final.
- Les défis facultatifs ne sont plus proposés qu'après le boss final (un seul emplacement de boss côté serveur).
- Les objectifs d'habitat obligent à améliorer un habitat de l'île (coût du doc §4.1, 80 à 8 320 pièces).
- Conflits probables sur `Profile` et `SaveMerge` avec les lots 7 et 8.
