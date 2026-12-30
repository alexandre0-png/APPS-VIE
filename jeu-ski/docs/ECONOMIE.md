# Économie, progression et missions — Ski & Snow Battle (session Économie, Phase A)

Source de vérité des valeurs : `src/config/{Rewards,Economy,Progression,Prices,Missions}.luau`. Ce document explique, il ne définit pas. Régénérer les chiffres : `lune run tools/simulate_economy` (graine fixe, sortie jointe : `docs/SIMULATION-ECONOMIE.txt`). Tests : `lune run tests/economy.test`.
Monnaies : pièces + jetons de compétition. La réputation est un compteur à part (jamais dépensée, jamais achetée). Aucun Robux ici.

## 1. Revenus par activité (avant anti-farm)
| Activité | Base | Max (avec bonus) | Bonus de performance | Cycle | €/min moy. | €/min max | 1re participation | Jetons (fin/podium/vic.) |
|---|---|---|---|---|---|---|---|---|
| Course | 100-180 | 250 | place : 70/50/30/15 | 3,5 min | 40,0 | 71,4 | +200 | 1/3/5 |
| Slalom | 70-130 | 160 | parcours propre +30 | 3 min | 33,3 | 53,3 | +120 | 1/2/3 |
| Freestyle | 80-180 | 250 | combo +70 | 4 min | 32,5 | 62,5 | +120 | 1/2/3 |
| Bataille | 80-160 | 250 | victoire +90 | 5 min | 24,0 | 50,0 | +120 | 1/2/3 |
| Exploration | 100-300 | 300 | aucun, une seule fois par point | 8 min | 25,0 | 37,5 | 0 | 0 |
| Descente | 40-70 | 80 | record perso +10 | 3,5 min | 15,7 | 22,9 | +80 | 0 |
Première fois sur un contenu (piste) : +25 % du minimum de l'activité, une fois. Fin de tutoriel : +150 pièces, +60 XP (proposition).
Règle testée : aucune activité n'a une moyenne ni un maximum par minute supérieurs à la course ; en simulation « une seule activité », la course seule rapporte le plus.

**Anti-farm** (`Economy.AntiFarm`) : même contenu dans l'heure → ×1 / 0,8 / 0,6 / 0,4 / 0,25 ; plafond souple 10 000 pièces/jour d'activités (puis ×0,3), plafond dur 16 000 ; jetons 40/jour ; réputation 150/jour ; participation < 20 s = 0. Missions, premières fois et tutoriel hors plafonds. XP = pièces versées × 0,6 (donc décroît avec l'anti-farm).

## 2. Progression
- **Niveaux** 1-60 : XP du niveau L au suivant = round(14 × L^1,5). Niveau 2 = 14 XP (une descente), niveau 10 = 1 556 XP cumulés, niveau 30 = 26 463, niveau 60 = 152 918.
- **Rangs** : Débutant 1, Amateur 8, Confirmé 18, Expert 30, Champion 44, Élite 56. Chaque rang correspond à une mission carrière (500 à 9 000 pièces).
- **Licences** (niveau seul, aucun achat) : verte 1, parc 3, bleue 5, nocturne 9, rouge 12, noire 22, freeride 28, pro 35.
- **Maîtrise** (ski, snowboard) : 20 niveaux, round(90 × m^1,3) XP de maîtrise, ratio 0,5 de l'XP gagnée dans la discipline. Jalons 5/10/15/20 : 300/800/1 500/3 000 pièces + titre ou emote (cosmétique).
- **Réputation** : Inconnu 0, Local 300, Reconnu 1 500, Célèbre 5 000, Légende 15 000. Gagnée en compétition et sponsors, ouvre les sponsors, donne des titres. Sans lien avec les pièces.

## 3. Prix des paliers (fourchette du CDC, poids par emplacement)
prix = palier.min + (palier.max − palier.min) × poids (casque 0, lunettes 0,1, gants 0,15, chaussures 0,5, veste 0,6, ski/board 1), arrondi à 50. Aucune statistique de glisse n'est liée au prix ni au palier (arbitrage central : zéro pay-to-win) ; prestige visuel uniquement.
| Palier | Casque | Ski/board | Kit complet | Débutant : 1er objet / kit | Moyen : 1er / kit | Expert : 1er / kit |
|---|---|---|---|---|---|---|
| Standard | 500 | 1 500 | 5 350 | 11 min (médiane 15 graines ; 16 min sur la graine du rapport) / 2,7 h | 8 min / 2,0 h | 7 min / 2,0 h |
| Intermédiaire | 2 000 | 4 000 | 16 700 | 4,7 h / 16 h | 2,0 h / 9,6 h | 2,0 h / 6,4 h |
| Avancé | 5 000 | 9 000 | 39 400 | 19 h / 46 h | 12 h / 28 h | 8 h / 19 h |
| Expert | 10 000 | 18 000 | 78 800 | 54 h / 109 h | 32 h / 66 h | 22 h / 44 h |
| Prestige | 20 000 | 35 000 | 155 250 | 124 h / hors horizon | 76 h / 142 h | 49 h / 90 h |
Heures de jeu cumulées, 2 h par jour, missions comprises.
(Valeurs exactes : `docs/SIMULATION-ECONOMIE.txt`, 90 jours × 2 h/jour, graine 20261212.)

## 4. Simulateur
`tools/simulate_economy.luau` + `tools/lib/simcore.luau`. Entrées : profils novice / moyen / expert (habileté, part de temps actif, mix d'activités, taux de missions). Il lit uniquement `Config/` (aucune valeur dupliquée). Sorties : pièces/h, temps d'achat par palier, niveaux par heure de jeu, écart novice/expert, solde non dépensé (inflation). Pas de dépendance à l'horloge : même graine = même sortie (vérifié par `cmp`).

## 5. Schéma des missions (`Config/Missions.luau`, validé par `tools/lib/validate_missions.luau`)
`id` unique `<kind>.<nom>` ; `kind` daily/weekly/career/sponsor ; `slot` easy/medium/hard (daily) ; `sponsor` ; `requires {level, license, reputationTier, missionDone}` ; `steps` ordonnées `{id, event, target, conditions, mode count|sum}` avec événements et conditions en liste blanche ; `reward {coins, tokens, xp, reputation, unlock}` ; `estimatedMinutes`.
Règles : budget de pièces par type (`Economy.MissionBudget`, quotidienne 200-400, hebdo 800-1 500), pièces par minute estimée ≤ course moyenne (hors carrière), identifiants uniques, événements connus. Sécurité : le client n'envoie que « réclamer <id> » ; progression incrémentée par événements serveur ; récompense lue dans la config puis `Economy.grant(player, "mission:<id>", reward)`. Sélection quotidienne et hebdomadaire déterministe par jour UTC (`pickDaily`, `pickWeekly`).
Clés Locale à fournir : `mission.<id>.title`, `rank.*`, `sponsor.*`.

## 6. Décisions de l'agent central (valeurs de test, à réviser sur données réelles)
1. Tutoriel : +150 pièces, +60 XP (`Economy.Onboarding`). Adopté. Médiane du 1er achat débutant : 11 min.
2. Missions : CDC conservé (200-400, 3 quotidiennes). Part du revenu à 2 h/jour : débutant 29,5 %, moyen 26,9 %, expert 21,0 % (seuil de révision : 40 %).
3. Inflation : collections saisonnières en pièces (`Prices.Cosmetics`). Le droit d'inscription pro (5 % du gain moyen) a été retiré : aucun frais payant dans le jeu, aucun appelant. Pièces uniquement, jamais de Robux, aucun avantage de performance.
   Mesure : les droits pro ne retirent que 4 800 à 10 200 pièces en 90 jours (2 % du revenu) ; l'expert garde encore ~73 h de revenu non dépensé. Les droits seuls ne suffisent pas ; le puits dominant sera la collection saisonnière (24 articles). Décision centrale : 24 articles par saison de 30 jours (800-6000 pièces, cosmétique pur, aucun avantage de performance, droits pro inchangés). Effet mesuré : revenu non dépensé de l'expert 73 h -> 51,5 h, moyen 31 h -> 19 h. À réviser sur données réelles.
4. Écart expert/débutant ×2,9 par heure d'activité ; borne testée ×3,2.
5. Arbitrage central : palier « starter », aucun champ de performance dans `Prices.Tiers` (test dédié).

## 7. Phase B : services branchés sur le socle Technique
Le socle (`claude/ski-integration`) applique les plafonds journaliers (souple par tranche, dur, jetons, réputation) dans `Economy.grant` ; les services n'y touchent pas. Le simulateur reproduit ces formules (`tools/lib/simcore.luau`) et appelle `Payout` pour l'anti-répétition, donc sans logique dupliquée.
- Corrections QA d'intégration (aaf5b10c) : état anti-farm enregistré seulement si le versement réussit ; premières fois versées à part (raison `first_time`, hors plafonds journaliers, plafond par versement dérivé de `Rewards`) ; bonus de place plafonné par la qualité du plan en solo ; maîtrise alimentée par l'XP de base (jamais l'XP multipliée) et jalons conservés en attente jusqu'au versement ; sauvegarde altérée assainie (`normalize`) ; réputation `pb` des descentes versée ; exploration déjà visitée : aucun versement.
- Revue sécurité tour 2 : `reportActivity` sous verrou par joueur, passes résolus avant la lecture de l'état anti-farm, état enregistré seulement après le versement principal ; primes de première fois en échec mises en attente (`pendingFirst`) et reprises au chargement et à chaque rapport ; ids de match jamais mémorisés ; `txId` de la prime tronqué à 61 caractères ; `duplicate` jugé sur le seul versement principal.
- Complément QA tour 2 : le versement principal passe d'abord ; s'il échoue ou si le `txId` est rejoué, la prime de première fois n'est pas tentée et aucun état n'est enregistré ; si la prime échoue après un principal réussi, elle est mise en attente et reprise. Résultat `pb` limité à la descente (ailleurs = `finish`).
- `Payout` (pur) : anti-répétition par contenu, premières fois, exploration unique, durée minimale, jetons et réputation selon le résultat.
- `Progression` : `reportActivity`, `completeTutorial`, `summary`, `hasLicense` (niveau dérivé de `wallet.xp`, réputation = `wallet.reputation`).
- `Missions` : `report`, `view`, `claim`, remotes `ClaimMission` et `RequestMissions` ; versement par `Economy.grant("mission:<id>")` idempotent.
Interfaces détaillées : `docs/INTERFACES.md`. Missions prêtes non réclamées : versées automatiquement au changement de jour ou de semaine, une seule fois (`docs/INTERFACES.md`, « Récompenses jamais perdues »). Limites : aucune UI ; glue Roblox non testée en Studio.

## 8. Reprise 2e vague : accès aux pistes, sponsors, saisons, événements
- Accès : `Progression/Access` (pur) + `Config/Progression.TrackLicense` et `Sectors`. Une piste exige la licence de sa couleur, la licence `night` si `night = true` et le niveau de son secteur ; niveau seul, aucun achat. Secteurs : débutant 1, parc 3, Mélèzes 5, Aiguille 22, Face Est 28 (le champ `sector` des pistes doit utiliser ces identifiants : `debutant`, `melezes`, `park`, `aiguille`, `face_est`).
- Sponsors : chaque sponsor a une mission d'entrée à son palier et une suite (Cime, Glacier, Aurore) ; déblocages cosmétiques uniques ; tests de cohérence.
- Saisons et événements : tests de cohérence avec les récompenses (clés connues, points, plafonds, multiplicateur d'événement <= MaxMultiplier, saison terminable en 10 à 30 jours). Aucune valeur en Robux.
- Tests : `tests/economy_data.test.luau` (135).

## 9. Blocants de la 1re version testable (part Économie)
- Descente libre : mesurée par la Glisse (`DescentApi`), versée par `Descent` via `Progression.reportActivity` ; exploration : service `Descent` ; 21 tests (`tests/descent.test.luau`). Jetons et réputation sont désormais réduits par la répétition comme les pièces.
- Prime de tutoriel : branchée sur `SetTutorialState` via `Progression.onTutorialState` ; une fois, idempotente, durée minimale de 30 s mesurée serveur (anti-validation immédiate) ; 4 tests dans `tests/qa_integration.luau`.
- Points de saison : `Progression.seasonPoints` après chaque versement d'activité et chaque mission quotidienne/hebdomadaire ; plafond quotidien et paliers restent ceux de `Season` (Boutique), sans effet des passes.
- Revue sécurité de b10fb506 : exploration validée par entrée plausible + 2 échantillons (anti-téléportation de point en point) ; record de descente enregistré seulement après versement, référence plafonnée à `parTime.slow`, amélioration minimale 0,5 s ; nouvel essai d'un point après 30 s ; prime de tutoriel « en cours » posée avant le versement et reprise au chargement ; points de saison de mission jamais sur doublon.
- Exploration réelle : 9 points de Montagne (valeurs 0,15 à 0,75, soit 130 à 250 pièces, 1 640 au total, une seule fois). `career.explorer_9` (9 lieux) remplace `explorer_20` (inatteignable) ; `weekly.lifts_25` remplace `weekly.explore_5` (impossible une fois les points visités).
- QA Technique c5084bb2 (`tests/qa_descent.luau`) : adaptée à l'architecture finale (DescentApi factice, exploration par entrée plausible) ; le défaut du chrono de `DescentCore` n'existe plus (détecteur supprimé, la durée est mesurée par la Glisse). Plausibilité de l'exploration en 3D (téléportation verticale refusée). Arbitrage : `tutorialStartedAt` reste celui du premier « active » (un client hostile obtiendrait de toute façon 150 pièces une fois en attendant 30 s ; risque borné).
- Revue Interface : prime de tutoriel liée à une action réelle observée côté serveur (plus de délai de 30 s : `Onboarding.minSeconds` supprimé) ; état du tutoriel monotone (`SettingsCore.advanceTutorial`) ; `SetSetting` sans journalisation de la clé du client, rejets comptés.
- Tour 3 sécurité : durée minimale rémunérée par piste (`Economy.minRunSecondsFor`) pour que les pistes vertes courtes (temps d'or 11 à 19 s) paient à un rythme normal ; `TrackDifficulty.snowpark` ajouté ; tutoriel : monotonie seule (un « done » ou une étape perdue ne bloque pas) et `tutorialDone` déduit du statut persistant « done » au chargement.
- Audit friction (Pilotage) : événement `DescentResult` (gains réels, record, délai, raison, découvertes) pour que la descente libre et les points d'intérêt ne soient plus silencieux ; valeurs serveur seulement, 1 envoi/s/joueur/type.
- Lot « progression qui se ressent » : récap de descente enrichi, MissionReady, ClaimMission avec montants, série de connexion (50 à 250 pièces, cycle de 7 jours), carnet de découvertes, simulation avec série, revue du premier quart d'heure : `docs/PROGRESSION-RESSENTIE.md`.

## Budget des événements en direct et de la saison (ajout)
Revenu de référence : novice ≈ 242 000 pièces sur 90 jours (≈ 80 700 par mois, `docs/SIMULATION-ECONOMIE.txt`). Au maximum d'assiduité : défi quotidien 80 x 30 = 2 400, course hebdomadaire 200 x 4,3 = 860, piste gratuite de saison 4 432 / 56 jours x 30 ≈ 2 370 : **≈ 5 630 pièces par mois, soit 7 % du revenu**. Avec les missions (21 à 28 %) et la série de connexion (≈ 4 %), les sources hors activité principale restent à **32 à 39 % (< 40 %)**. Les récompenses de week-end double XP et de saison premium ne versent aucune pièce.

## Récompense de rang de la course hebdomadaire (ajout)
`Economy.LiveRewards.weeklyRank` : top 1 = 150 pièces, top 2-3 = 100, top 4-10 = 60, participation (au-delà ou hors des 20 places) = 20 ; aucun XP ; badge « Weekly Podium » (top 3) et titre « Champion de la semaine » (top 1), cosmétiques sans effet de jeu ; versement une fois par semaine et par joueur (txId `semaine-<iso>-<userId>`), réclamé par le joueur, sans expiration. Elle s'ajoute à la participation à la course (200 pièces, 150 XP) réclamée pendant la semaine.
**Budget** (`tools/simulate_economy.luau`, section 7, `tools/lib/livebudget.luau`, 90 jours x 2 h, graine 20261212, le joueur réclame tout : défi chaque jour, course chaque semaine, piste gratuite de saison) : part hors activité principale (missions + série + direct + saison gratuite + rang) du revenu total.
| Profil | Rang = participation chaque semaine | Rang = top 1 chaque semaine (pire cas) |
|---|---|---|
| novice | 36,9 % | 37,3 % |
| moyen | 31,3 % | 31,5 % |
| expert | 24,7 % | 24,9 % |
Seuil 40 % respecté (le script échoue au-delà ; `tests/live.luau` le vérifie aussi). Le rang coûte au plus 1 800 pièces sur 90 jours (top 1 chaque semaine, 12 semaines) soit 0,7 % du revenu du novice ; participation seule : 240 pièces (0,1 %). Le chiffre de 32 à 39 % cité plus haut était une estimation manuelle ; la mesure du simulateur (36,9 % pour le novice) la remplace. Un top 1 chaque semaine est irréaliste pour un débutant : le pire cas est une borne, pas une prévision. Hors pièces : rien n'est vendu ni accéléré, mêmes règles pour tous.
