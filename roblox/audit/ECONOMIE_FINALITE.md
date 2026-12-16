# Économie et finalité (Jeu 3 : Chipe-Œufs), 2026-12-16

Rien de ce document n'a été vu dans Studio : chiffres du joueur-robot (`tests/Economy.lua`), bestiaire réel (88 espèces hors événement), joueur de référence `Economy.refOpts` (épargne, œufs offerts, pas de Robux).
Reproduire : `python3 roblox/tools/sim_economy.py jeu` (début) et `python3 roblox/tools/sim_economy.py fin 25 5` (fin de partie). Test permanent : `roblox/tests/economie_fin.luau`.

## Finalité retenue (justification, 10 lignes)

1. Le joueur Roblox doit être accroché vite : Rare offert juste après le tutoriel, Épique offert vers 5-7 min (une seule fois, serveur).
2. Ensuite, chaque rareté coûte de 1,5 à 2,5 fois plus de temps que la précédente, sans mur supérieur à x4.
3. But long terme : le **Grand Index** (88 espèces hors événement ; 86 depuis le 2026-12-16), un succès à 4 paliers (34 / 54 / 70 / 88) branché sur les succès existants (titres, récompenses ACH_REWARD).
4. Les paliers visent environ 15 min-1 h, 4-16 h, 2-7 jours et 10-25 jours, donc toujours un palier proche.
5. Le Divin (11 jours environ) et la maison 8 (7 jours environ) restent les sommets de rareté et de base.
6. Le **Blason du Nid** est un puits de prestige plafonné (10 niveaux, 1e12 x 2,2^n). Il n'a aucun effet de jeu : affiché sur le panneau de la base et gardé à la renaissance.
7. Il absorbe les milliards dormants de fin de partie sans créer d'inflation de puissance.
8. Les objectifs de session existants (calendrier, ligues PvP, succès) restent l'objectif « atteignable aujourd'hui ».
9. Pas d'élevage ni de croisement (refusé par le propriétaire). Aucun nom ou asset d'un autre jeu n'est repris.
10. Règle de décision appliquée à chaque réglage : (a) une raison de revenir, (b) pas d'ennui, (c) le jeu ne devient pas trivial.

## Courbe cible et mesures (joueur de référence, 10 graines pour le début, 5 pour la fin)

| Jalon | Cible du propriétaire | Médiane mesurée (min - max) | Bande du test permanent |
|---|---|---|---|
| Pièces à 5 min (profil neuf) | < 1 500 | 458 | 300 - 1 500 |
| Premier Peu commun ou Rare | 2-3 min | Rare 0m32 (œuf de bienvenue, après le tutoriel) ; Peu commun 2m07 | <= 3 min, Rare avant l'Épique |
| 1er Épique | 5e-7e minute | 6m06 (cadeau à 270 s de jeu, après le tutoriel) | médiane 5-7 min (4-8) |
| 2e Épique | ~20 min | 22m39 (12m40 - 50m25) | médiane 15-30 min, max 1 h |
| 3e Épique | plus long que le 2e | 27m47 | >= 2e Épique |
| 1er Légendaire | ~1 h | 1,1 h (37m50 - 1,5 h) | médiane 45-80 min (30 min - 2 h 30) |
| 1er Mythique | quelques heures | 7,0 h (5,6 - 7,3 h) | médiane 4-9 h |
| Ultra Rare | ~3 jours | 2,6 j (2,4 - 3,9) | 2 - 4 j |
| Secret | ~3 jours | 3,1 j (2,7 - 4,4) | 2,5 - 4,5 j, >= Ultra Rare |
| Divin | plus long | 11,3 j (10,6 - 12,8) | 10 - 19 j |
| Plus long creux avant le Légendaire | <= 30 min | conforme (médiane <= 30, max <= 40) | idem |
| Mur entre deux paliers (10 min -> Mythique) | jamais > x4 | x2,8 à x3,5 selon la graine | <= x4 |

Règles mesurables du retour 2 : (1) un palier marquant toutes les 5-10 min la première heure (Rare, Épique, maisons 2-4, 2e et 3e Épique, nouvelles espèces) ; (2) temps croissant doux, mur max x3,5 ; (3) aucun creux > 30 min (médiane) avant le Légendaire ; (4) en phase tardive : palier du Grand Index, calendrier, ligue PvP.

## Avant / après (5 graines, joueur de référence ; AVANT = tag `backup/jeu3-eco-2026-12-14`)

| Mesure | Avant | Après |
|---|---|---|
| Pièces à 5 min | 142 | 458 |
| Peu commun / Rare | 10m39 / 19m58 | 2m07 / 0m32 |
| 1er / 2e / 3e Épique | 1,2 h / 1,4 h / 1,8 h | 6m06 / 22m39 / 27m47 |
| Légendaire / Mythique | 3,1 h / 10,5 h | 1,1 h / 7,0 h |
| Ultra Rare / Secret / Divin | 2,9 j / 3,4 j / 11,9 j | 2,6 j / 3,1 j / 11,3 j |
| Maisons 2 / 3 / 4 / 5 / 6 / 7 / 8 | 2m52 / 25m34 / 1,0 h / 1,5 h / 4,4 h / 34,6 h / 6,7 j | 1m54 / 14m25 / 31m03 / 46m15 / 2,4 h / 27,8 h / 7,2 j |
| Revenu à 25 j | 6,7e8 /s | 5,8e8 /s |

Leviers : prix des œufs Peu commun / Rare / Épique / Légendaire 3 500 / 20 000 / 100 000 / 5,5 M -> 1 000 / 4 000 / 25 000 / 2,5 M (Mythique 460 M) ; œuf de bienvenue Rare (`Config.WELCOME.eggTier = 3`) ; Épique offert (`Config.FIRST_EPIC`) ; maison 6 à 4 200 points (5 100), maison 8 à 60 000 (54 000) pour ne pas avancer le sommet.

## Puits et emballements

- **Emballement constaté** : après environ 20 j, revenu de 0,4 à 2e9 /s et 30 à 130 h de revenu en poche ; plus rien à acheter une fois le Divin et les améliorations au maximum. Réponse : le Grand Index (tirages d'espèces manquantes Secret / Divin, puits naturel) et le Blason (puits plafonné, sans effet). Le Blason n'est acheté qu'après le premier Divin (vérifié par le test) et n'atteint jamais le niveau 10 en 25 jours.
- **Achats inutiles** : les œufs Commun deviennent triviaux dès 30 min. C'est voulu (base du Grand Index), sans effet sur l'économie.
- **Dépenses** : environ 99,5 % en œufs. Les améliorations restent un poste mineur (moins de 15 % du prix de l'œuf suivant dans le modèle).

## Mise à jour du 2026-12-16 (mission rétention)

- Séraphin-lion (#75) et Dragon céleste (#76) sont exclusifs à leur événement (printemps, été) : **le Grand Index passe de 88 à 86 espèces**, paliers 33 / 53 / 68 / 86 (mêmes parts). Mesure `sim_economy.py fin 25 5` : médianes 24m02 / 8,1 h / 4,0 j / 14,0 j, dans les bandes. Jalons de rareté et de maison de `sim_economy.py jeu 300 10` strictement identiques (Divin 11,3 j médiane, œuf Divin au même prix).
- Défi des espèces du jour (`DailyDex`) : objectif « atteignable aujourd'hui » de la règle 8, récompense = une mission du jour + un œuf d'une rareté inférieure à la meilleure du joueur (n'avance jamais la courbe).

## Écarts restants

- Divin 11,3 j contre 11,9 j avant (-5 %) : léger avancement accepté, la maison 8 n'est pas avancée (7,2 j contre 6,7 j).
- En jeu, le Rare et l'Épique offerts dépendent de la fin du tutoriel (`K8.introBusy`). Un tutoriel long décale les deux, mais ils ne tombent jamais pendant le tutoriel.
- Les anciennes cibles de `sim_economy.py` (Rare 40-60 min en projection) dataient d'avant le ralentissement ; elles sont remplacées par `CIBLES` et le mode `jeu`. Le mode `rythme` reste le flux historique (projection, indicatif).
- Le robot est un modèle de joueur assidu qui épargne. Un vrai joueur dépense moins bien : seul un playtest et les données réelles valideront la courbe.
- Règle (3) Robux : rapport pièces / Robux du débutant entre x4,2 (Mythique) et x11,2 (Divin) sur 20 graines, dans la bande 4-12. Un Mythique plus rapide demanderait de revoir les prix Robux (décision du propriétaire).
