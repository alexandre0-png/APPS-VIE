# Tutoriel unifié et Agenda (2026-12-11)

## Tutoriel (un seul parcours)
- Source unique : `ReplicatedStorage/Onboarding.lua` (pur), état par joueur dans `profil.onb = { v = 2, step, at, prog, skip, done }`, mémorisé par le DataStore existant (aucun changement de version du profil).
- Étapes : 1 harvest (≥ 1 œuf chipé), 2 egg (dans sa base), 3 hatch (≥ 1 éclosion), 4 dex (Collection ouverte + éclosion vue par le serveur), 5 house (maison niveau 2), 6 economy (10 pièces versées), 7 arena (combat de tour accepté). Délai d'affichage minimal 3 s par étape, aide après 45 s, jamais de validation automatique.
- Serveur (`Main.server.lua`) : `L15.onb` / `L15.onbTick` (faits lus côté serveur, dont `stolen`), actions `onbSkip`, `onbSeen`, `onbReplay` (rejeu seulement si terminé ou passé, 5 s entre deux demandes).
- Client (`Client.client.lua`) : une seule carte d'objectif (`state.onb`), bouton « Passer › », menu Plus > « Rejouer le tutoriel », accusé `onbSeen` à l'ouverture de la Collection.
- Cinématiques « première visite » : `ZoneIntro` (hall, enclos sauvage, Gus, Mara, Zed, arène), caméras en code (positions relatives au centre de la zone), mémorisées dans `profil.cine`. Inchangé par cette mission.

## Agenda
- `ReplicatedStorage/Agenda.lua` (pur) : `build(Config, Rewards, SeasonData, now, { cal, Calendar })`, `groups`, `status`, `countdown`. Aucune horloge dans le module ; le client passe `workspace:GetServerTimeNow()`.
- Contenu : heure dorée, week-end chanceux, semaine du type (+ suivante), événements limités annuels (`Config.EVENTS_CAL`), passe de combat (saison en cours et suivante), nouvelle journée, récompenses des 3 prochains jours du calendrier (`Calendar.rewardText`).
- UI : Bonus > « 📆 Agenda », rafraîchi toutes les 20 s, « Réclamer » réutilise l'action serveur `calClaim`.

## À tester dans Studio
Voir `A_FAIRE_UTILISATEUR.md` §0sexies. En plus : (1) 2 joueurs en parallèle, l'un passe, l'autre continue ; (2) reconnexion en pleine étape 3 (l'étape repart de maintenant, pas de texte d'aide immédiat) ; (3) téléphone en portrait : la carte d'objectif ne recouvre ni la barre du bas ni le bouton de saut ; (4) un compte déjà joué (profil existant) ne voit aucun tutoriel avant d'appuyer sur « Rejouer ».

## Limites
Tests exécutés avec Lua 5.x (lupa) dans un runtime factice, pas dans Roblox ; aucun rendu vu.
