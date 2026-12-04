# Jeu 2 : Rodéo / WILD RUSH — état du projet (2026-12-04)

## Étape 4 (interface) — faite côté code, sons en attente
- Client : boutons ZOO et MISSIONS (hors course), panneau défilant (encaisser, améliorer un habitat, réclamer une mission), affichage des gemmes, messages du boss. Mobile et PC (boutons tactiles + clavier A/D/Espace/E déjà là). Le client rejoue sans erreur tous les messages serveur dans le banc de test.
- Sons : `GameConfig.Sounds` (Start, Capture, Crash, Mission, BossCharge, BossDefeated) vides ; le client ne joue rien tant qu'un id n'est pas renseigné. Les sons restent à synthétiser, téléverser et faire modérer (aucun téléversement fait ici).
- Non vérifié : mise en page réelle (tailles, lisibilité mobile), à voir dans Studio.

## Étape 3 (boss Buffle Alpha) — faite
- `Boss.lua` (pur) : machine à états idle → intro → 8 × (annonce 1,4 s → charge 0,45 s → pause 0,8 s) → vaincu ; boss à 1000 m puis tous les 2000 m. Charges sur 2 à 4 couloirs (jamais 3 consécutifs, ≥ 2 libres) ; un saut n'esquive pas ; esquive prouvée par simulation (22 080 cas avec la vraie physique latérale et 0,35 s de réaction).
- Serveur : couloirs rouges au sol, modèle du boss agrandi, récompense 400 pièces + mission `p_boss` (300 pièces, 2 gemmes), course terminée avec la raison `Boss` si écrasé. Colère suspendue pendant le combat (sinon la monture de départ, 12 s, ne tient pas les ~23 s du combat).
- Limites : visuels provisoires (réutilise le modèle du buffle) ; pas d'animation ni de son ; équilibrage non testé en vrai.

## Étape 2 (branchement serveur) — faite
- `Services/Progress.lua` branche `Zoo`, `Missions`, `Economy` sur le profil : habitat à chaque capture/découverte, événements de mission (distance, pièces, capture, obstacle, découverte, fin de course, habitat), bonus de distance de fin de course (`Economy.runReward`), gemmes uniquement par mission.
- Remotes (arguments validés, cadence limitée, rien d'autre que l'identifiant ne vient du client) : `ZooUpgrade(espèce)`, `ZooCollect`, `MissionClaim(id)`, `ProgressRequest` ; le serveur répond par `Update("Progress", vue)`.
- `Profile` : champs `Gems`, `Zoo`, `Missions` (blobs bornés) ; `SaveMerge` conserve les habitats déjà stockés ; `DataService.setBeforeSave` sérialise les états avant chaque écriture.
- `tests/runtime.luau` : banc « faux runtime Roblox » qui exécute le vrai serveur (bot qui esquive et lasse, rejouer, DataStore en panne, déconnexion en course, arguments hostiles, zoo/missions). Ne remplace pas Studio (pas de physique, rendu ni réplication).


## Terminé (V1 gameplay, code écrit et vérifié par tests purs)
- Projet Rojo (`default.project.json`), tests Lune (`tools/run_tests.sh`), `rojo build` OK.
- Prototype corrigé et réécrit : plus de `continue` dans Heartbeat (boucle protégée par `pcall`, nettoyage via `endRun`), `TameTime` utilisé, `Power`/`Zone` exploités (Breaks, AngerRateMult, JumpMult), montures animées (galop, secousses de colère, transition), vérification d'état sur chaque Remote, `Coins` jamais modifiable par le client.
- Logique pure : `Rules.lua` (vitesse, colère, saut, lasso, collisions, fin de course), `Segments.lua` (segments de 150 studs, difficulté croissante, chemin libre garanti, recyclage), `SaveMerge.lua`.
- Gameplay : déplacement latéral (6 couloirs), saut (animal à animal possible, la capture est autorisée en l'air), changement de monture fluide (0,35 s), colère qui éjecte, lasso (portée 22, laisse 30, durée = `TameTime`, rupture si le joueur s'écarte), destruction d'obstacles (éléphant, rhinocéros, gorille), pièces, zones Savane puis Jungle (alternance tous les 1500 studs).
- Génération infinie : anneau de 5 segments recyclés (instances réutilisées, jamais recréées), une piste privée par joueur (décalage X de 400).
- Sauvegarde : `WildRush_PlayerData_V2`, champ `Version`, reprise de la V1 en lecture seule, réessais (`SaveRetry`), `UpdateAsync` avec fusion monotone, verrou d'écriture, sauvegarde fin de course / capture / départ / `BindToClose` / toutes les 60 s, aucune écriture si le chargement a échoué ou si la version est supérieure.
- Modèles provisoires non cubiques pour les 8 espèces (`Services/ModelFactory.lua`), en attendant les modèles Blender.

## Tests (Lune, purs)
`tools/run_tests.sh` : run 159, savemerge 19, syntax 23 fichiers compilés, plus les tests des autres agents (economy 26, missions 20, profile 39, saveretry 14, zoo 44). Inclut : aucune configuration impossible (150 graines x 60 segments + bot de simulation à vitesse maximale), capture refusée hors portée / en cooldown / NaN, durée d'apprivoisement selon `TameTime`, recyclage borné.

## Bugs / limites connus
- Non testé dans Studio (aucun Studio ici). Voir « À tester dans Studio » dans le rapport de mission.
- Le personnage et les montures sont déplacés côté serveur (pièces ancrées) : un léger saccadé est possible sous latence. Prédiction client à envisager.
- Pouvoir « Water » du crocodile et « Sprint » (zèbre, tigre) : seulement via la vitesse de base, pas de mécanique dédiée.
- `selene` local sans std Roblox (réseau restreint) : lint impossible, remplacé par `tests/syntax.luau` (compilation) + relecture.
- `Economy.CONFIG.Prices` (habitat_*, animal_*, skins, boosts) n'est pas utilisé : les coûts d'habitat viennent de `Zoo.CONFIG.UpgradeCost`. Pas de boutique pour l'instant.

## Reste à faire
Lobby minimal, interface zoo/missions, boss Buffle Alpha, modèles Blender importés, sons/effets, animations de pattes, boutiques optionnelles, tests Studio mobile.
