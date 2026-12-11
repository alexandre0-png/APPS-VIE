# Rodéo : lot 7, missions quotidiennes, hebdomadaires et calendrier

Branche `claude/jeu2-lot7`. Règles : doc économie V2 §13, §14.1, §19, décisions D5, D6, D11.

## Fait
- `MissionCycle.lua` (nouveau, pur) : 3 quotidiennes (6 familles en rotation déterministe), 5 hebdomadaires sur 6, bonus « 3 quotidiennes », « 4 sur 5 », « 5 sur 5 ». Cibles par rang d'île, récompense = base × mult. d'île (100, 400, bonus 150 / 400 / 1 000), figées à l'ouverture du jour ou de la semaine.
- Clé de jour et de semaine serveur UTC (semaine = lundi 00:00). Une clé ne recule jamais : horloge en arrière = ni reset ni doublon. Chaque id ne se réclame qu'une fois par clé. Rechargement immédiat = même état.
- `Missions.lua` : ne garde que les succès (réclamés une fois, plus de renouvellement horaire, B6). `MissionBoard.lua` : fusion succès + cycle, défis supprimés (fusionnés), Mule = pièces ×2 sur quotidiennes et hebdomadaires seulement (plus de renouvellement immédiat).
- Sauvegarde : `Profile.Missions.cycle`, forme plate (le blob est borné à 4 niveaux). `SaveMerge` : clé la plus récente gagne, réclamations en union.
- Calendrier : récompense gratuite en pièces chaque jour ouvert (`calendarReward`, `calendarClaim` la verse avec la décoration), drapeau `rewarded` écrit avant le crédit (`ZooService`). Multiplicateur d'île fourni par le serveur (`ctx.rewardMult`).
- Événements serveur : `crate` (hors entraînement), `capture.island`. UI : 3 onglets (Quotidiennes, Hebdomadaires, Succès), comptes à rebours minuit et lundi UTC, bouton de récompense du calendrier.
- Tests Lune : `missioncycle.luau` (changement de jour et de semaine, anti-doublon, reconnexion immédiate, horloge qui recule, cohérence D11, fusion), `missionboard`, `missions`, `zoocalendar`, runtime.

## Choix
- Aucun tirage, payant ou gratuit : les « caisses » Rare, Épique, Légendaire et les boosts de zoo du doc n'existent pas, remplacés par des montants fixes de pièces.
- « Encaisser N pièces au zoo » écartée (pas de signal fiable de revenu horaire côté missions) ; remplacée par « Récolter N pièces en course », cible ≈ 3 × la course moyenne du doc §5.2 (test dédié).

## Reste à faire
- Mule D6 (+1 quotidienne, relance) : lot 8. Anciens champs `MissionsRefreshAt` et `Challenges` restent dans le profil, inutilisés.
- Piste d'événements temporaires (§14.2) non faite.

## Vérifié seulement par les mocks
Tout (aucun test Studio) : logique pure, faux serveur Lune, faux client. Non vérifié : rendu réel de l'écran à 3 onglets, bouton de récompense du calendrier, sauvegarde DataStore réelle (ordre zoo puis profil), comportement sur un vrai changement de jour.

## Risques
Saut d'horloge serveur vers l'avant : un jour de missions en trop, puis blocage jusqu'au vrai jour (clé jamais reculée). Les anciens ids `d_*` sauvegardés sont ignorés (progression du jour perdue une fois à la migration).
