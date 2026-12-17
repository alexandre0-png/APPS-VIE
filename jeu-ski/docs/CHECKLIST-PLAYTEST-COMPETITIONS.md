# Checklist de playtest Studio — Compétitions (courses, batailles, événements)
Statut : PRÉPARÉE, NON EXÉCUTÉE (aucun test Studio avant la version finale). Tout ce qui suit reste « code écrit / tests Lune verts / non testé Studio ».
Prérequis : build Rojo `jeu-ski/default.project.json`, mode Studio (les pistes `devOnly` sont visibles), 2 clients (Test > Clients and Servers) puis 6 clients pour la charge.

## A. Démarrage serveur
1. Sortie : `[Main] Competitions prêt`, `SnowBattle prêt`, `Events prêt` ; aucun `ÉCHEC require`. Avertissement attendu tant que `Progression.reportActivity` n'est pas branché : « Progression.reportActivity indisponible ».
2. Remotes présentes sous `ReplicatedStorage.Remotes` : RaceJoin, RaceLeave, BattleJoin, BattleLeave, ThrowSnowball, RaceState, RaceResult, BattleState, BattleEvent, EventAnnounce.

## B. Courses (piste_test)
1. `RaceJoin("piste_test","time_trial")` depuis un client : RaceState `lobby` puis `countdown` (goAt ≈ +5 s). Courir : événements `checkpoint` ×4 puis `finish` ; RaceResult avec temps, `personalBest = true`.
2. Même demande en rafale (> 1 par 1,5 s) : refus `race.error.cooldown` ; rejoin pendant la course : `already_in_race`.
3. `RaceJoin(...,"slalom")` : `mode_unavailable` (aucune porte déclarée). Piste inconnue : `unknown_track`.
4. Raccourci (quitter l'axe, sauter un point de contrôle, rejoindre l'arrivée) : pas d'arrivée ; la course se clôt en DNF au délai.
5. Téléportation (commande d'admin, ou tomber hors piste et se faire recaler) : segment ignoré ; 3 anomalies = disqualification. Vérifier qu'une chute légitime suivie de `RaceService.reposition` ne disqualifie pas.
6. Vitesse : relever en glisse la vitesse maximale réelle et la comparer à `GlisseConfig.world.maxSpeed` × `Limits.Movement.Tolerance` (faux DQ si la physique dépasse). Fréquence d'échantillonnage 5 Hz : temps stable à ± 0,05 s sur 5 passages identiques.
7. Course à 2+ clients (`classic`) : même lobby, départ commun, classement, égalité. Un client quitte en cours de course : DNF, l'autre termine.
8. Records : relancer plusieurs fois ; `personalBest/dayBest/weekBest` ; quitter et revenir : le record persiste (section `stats.records`).
9. Récompenses : tant que Progression n'expose pas `reportActivity`, aucune pièce ; après branchement : un seul versement par arrivée (txId), pas de versement < 20 s de course, solo : un versement par fenêtre sauf record personnel.

## C. Batailles (nécessite une arène, absente de ce lot)
1. Renseigner `Config/Competitions.Battle.Arenas` (spawns, zones) ; sans arène, `BattleJoin` répond `no_arena`.
2. 3+ clients `BattleJoin("ffa")` : match après `LobbySeconds`, placement sur les spawns, compte à rebours, protection 3 s.
3. `ThrowSnowball` : projectile visible chez tous (rejouer `Ballistics` côté client depuis l'événement `throw`), touches, dégâts 20 → 5 touches pour éliminer, réapparition 2,5 s + protection, tir ami sans effet en équipes.
4. Latence 100–200 ms (Network Simulator) : ressenti des touches (aucune compensation de latence).
5. `fort_capture` / `koth` : rayons de zones, jauge de capture, zone contestée, points par seconde.
6. Fin de match, récompenses (AFK et < 3 tirs exclus), départ de joueurs, pool vidé (`SnowBattle.stats()`).

## D. Événements automatiques
1. `Events.init` : avec `Config/Events.Rotation`, annonce 10/5/1 min avant, compte à rebours 10..1, `start`, `end` diffusés via EventAnnounce.
2. Deux serveurs lancés à des instants différents : mêmes occurrences (horloge UTC). Serveur lancé en cours d'événement : `start` avec `late = true` si ≥ 120 s restantes.

## E. Charge et robustesse
1. 40 joueurs : coût du tick de courses (échantillonnage 5 Hz × coureurs) et de batailles (30 Hz) ; `Analytics.snapshot()`.
2. Aucune fuite : après 10 courses et 3 matchs, `controller.races`/`matches` vides, pool à 0.
3. Client malveillant : appels `RaceJoin`/`ThrowSnowball` hors schéma, rafales, Vector3 NaN : refus par RemoteRouter, infractions comptées.

## F. 2e vague (à jouer, non exécuté)
1. Placement au départ : les 3+ coureurs apparaissent côte à côte sur la ligne face au premier point, sans correction de position AntiExploit ni faux départ.
2. Manches (`teams`) : manche gagnée au score ou au temps, entracte de 8 s, remise en place de tous, scores remis à zéro, annonce de la manche suivante ; victoire à 2 manches ; 1-1 puis égalité = nul ; départ d'un camp entier = interruption sans récompense.
3. Classements globaux : `RequestRaceBoard` / `RequestBattleBoard` renvoient le top 20 ; un meilleur temps remplace l'ancien, un moins bon est ignoré ; deux serveurs voient le même classement après ≤ 30 s ; budget DataStore (Analytics) raisonnable sous 40 joueurs.
4. Freestyle : en attente du contrat de score de tricks de Glisse.

## G. 3e vague (à jouer, non exécuté)
1. Slalom sur `verte_prairie` (8 portes en chicane) : portes franchies sans pénalité, porte manquée +5 s, > 4 manquées = disqualifié ; aucun décalage entre `offset` de Montagne et le franchissement mesuré.
2. Arène de neige (`Workspace.BattleArenas.arene_neige` posée par ArenaBuilder) : 4 modes jouables ; spawns d'équipe symétriques ; `NoGlideBox` couvre le sol et un saut ; `InMatch` posé/retiré ; forts et colline capturés avec les rayons réels.
3. Concours de freestyle : nécessite `Freestyle.Zones` (parc) ; 3+ joueurs, 2 manches, résumés de Glisse reçus à `endSession`, classement, récompenses (win/podium), disqualification d'un joueur aux figures suspectes, départ en cours de concours.
4. `RequestEvents` : calendrier à 7 jours cohérent avec `Config/Events` ; deux serveurs voient les mêmes occurrences.

## H. Client de bataille et départ verrouillé (à jouer, non exécuté)
1. Bataille : viseur au centre, maintenir/relâcher lance (clic, `F`, gâchette, bouton tactile), jauge de charge, boule visible chez tous et au même endroit que la touche serveur (parité de trajectoire), neige à l'impact, marqueur de touche, flash de dégâts, barre de vie qui passe en alerte < 30 %, killfeed, score/manche/chrono, écran d'élimination avec compte à rebours puis réapparition protégée.
2. Zone qui rétrécit (mêlée) : avertissement « hors de la zone » et dégâts continus dehors ; cercle visible/lisible (affichage du cercle dans le monde à ajouter si besoin) ; pas de dégâts pendant la protection.
3. Départ de course : placement sans retour en arrière ni recalage (Glisse applique `PositionCorrected "server"`), coureur immobile pendant le 3-2-1 (attribut `RaceLocked`), libéré pile au signal ; départ individuel du slalom ; quitter pendant le compte à rebours libère.
4. Latence 100–200 ms sur le lancer ; mobile : bouton « Lancer » accessible au pouce ; manette : gâchette droite.

## I. Lot « compétition lisible » (2026-12-17) — préparé, NON exécuté
- [ ] Course, 2 passages : au 1er, temps intermédiaires sans écart ; au 2e, écart vert/rouge cohérent avec le 1er passage ; record personnel annoncé avec l'écart à l'ancien.
- [ ] Slalom : porte manquée = toast orange « +5 s », la course continue, pénalité ajoutée au temps final.
- [ ] Arrivée à plusieurs : place, écart, « PHOTO-FINISH » si < 0,15 s, confettis ; podium affiché ; lisible sur téléphone (texte ≥ 15 px, pas de chevauchement avec la carte de résultat de l'interface).
- [ ] Freestyle (≥ 3 joueurs) : carte de manche à l'entracte (compteur, 4 barres de notes, rang), carte finale (médaille, total, record, podium), bouton Fermer, disparition à la manche suivante ; joueur qui quitte en cours : aucun écran orphelin ni erreur.
- [ ] Freestyle à 2 joueurs : aucune médaille ni podium.
- [ ] Bataille : chiffre de dégâts au point de touche, flèche rouge dans la bonne direction après un coup, « Manches x – y » à la fin de manche (6 s), « Remis sur le terrain » après chute hors de l'arène (sortir volontairement de l'arène 3 s).
- [ ] Désynchronisation : joueur qui rejoint tard / quitte en pleine manche, déconnexion pendant l'entracte.

## J. Décor de compétition (2026-12-17) — préparé, NON exécuté
- [ ] Arène : piquets sur la limite (cohérents avec « Remis sur le terrain » quand on la franchit 3 s), tribunes à l'extérieur, drapeaux bleu/rouge aux forts, lampes allumées la nuit ; aucune collision parasite (glisse, projectiles).
- [ ] Départ : barrière fermée au lobby, compteur 3-2-1 puis chrono, barrière qui monte pile à `goAt` ; annulation = barrière ouverte ; pas de gêne pour le placement des coureurs.
- [ ] Arrivée : bannière lisible, compteur figé sur le temps final.
- [ ] Tableau des records : visible hors piste, lisible de loin sur mobile, noms résolus ; aucune erreur réseau sans classement.
- [ ] Podium 3D après course et freestyle : posé devant le joueur sans le coincer, noms lisibles, disparaît après 15 s.
- [ ] Perf mobile : nombre de Parts du décor (arène + 3 pistes) et coût du compteur par image.
- [ ] Budget Parts mobile par scène : arène ≤ 70 Parts (piquets 24 + chapeaux 24 + 6 tribunes + 4 poteaux/drapeaux + 8 lampes), ≤ 3 pistes à la fois (≈ 20 Parts chacune), podium 3 marches : compter avec l'Explorer en Studio (appareil mobile bas de gamme) et relever la fréquence d'images.
- [ ] Qualité graphique : au réglage « bas » (< 2), tribunes, drapeaux et chapeaux de piquets absents (piquets, lampes et tableaux restent) ; changer le réglage en jeu reconstruit l'arène sans erreur.
- [ ] Portillon : en amont de la ligne (6 studs derrière), aucun coureur placé dessus ni à travers, sur toutes les pistes (testé : ≥ 3 studs pour 12 emplacements).
