# Jeu 2 : Rodéo / WILD RUSH — état du projet (2026-12-04)

## Boss Lion ancestral (2026-12-06) — code fait, non testé dans Studio
3 phases, épreuves de monture, récompenses (pièces, trophée, animal exclusif dans le profil), jungle débloquée pour toujours. Tests Lune : `tests/lionboss.luau` ; scénario serveur : `tests/runtime.luau` (6b). Reste : modèle et monture jouable de l'animal exclusif, interface du trophée, réglage en Studio, et les 5 espèces de savane manquantes (le niveau 5 exige 10 espèces, 5 sont modélisées). Détails : `obsidian-studio/Jeux/Jeu-2-Rodeo-BOSS-LION.md`.

## Comportement intégré (2026-12-05) — code fait, non testé dans Studio
Module Behaviour (errance, fuite, charge, stable) branché sur les animaux sauvages ; schémas dans AnimalConfig. Spawn (Spawner) : à intégrer.

## Catalogue intégré (2026-12-05) — code fait, non testé dans Studio
`Catalog.lua` est la source unique ; `AnimalConfig` le lit. Lion en attente de son modèle. Zoo (ZooPerMin) et capture selon la difficulté : à brancher au moment de la réintégration du zoo et de la capture.

## Étapes 2 à 4 du cahier (2026-12-05) — code fait, non testé dans Studio
Étape 2 : saut entre animaux existant, inchangé. Étape 3 : comportements Flee (zèbre), Charge (rhinocéros), capacités appliquées. Étape 4 : catalogue dans AnimalConfig (8 espèces), valeurs de la proposition. Lion et revenu zoo par espèce en attente.

## Étape 1 du cahier de progression : course et lasso — fermeture
Vérifié par les tests (Lune et banc d'essai) : saut-lasso (trajectoire, ciblage, maintien, grâce, chute), canon de départ, collisions, obstacles, boss, coffres et capacités, sauvegarde et fusion, reprise après déconnexion.
À valider dans Studio avant de fermer : sensation du saut et du tir, lisibilité du cercle et de la corde, distance de saut, durée du maintien, chute après un lasso raté.
Zoo-bateau mis en pause (`GameConfig.Pause.Zoo = true`) : le joueur reste sur la piste, pas de bouton ZOO, pas de zones payantes, code conservé.

## Modèles approuvés (v1) — branchés, à vérifier dans Studio
Bateau (3 étapes), enclos (3 niveaux), canon, visiteurs : branchés avec repli. Étape du bateau par niveau : à définir par l'utilisateur. Enclos provisoires non alignés sur les emplacements du modèle.
Visiteurs sur le pont (`Assets.lua`, `AssetLoader.lua`, repli si l'asset ne charge pas). Décors et tuile non posés. Animaux normalisés : mise à l'échelle à faire. Cohérence côte à côte à vérifier dans Studio.

## Progression V2 île 1 — code fait
Quotas V2 (`Levels.lua`), compteurs persistés (explorations, captures, meilleur nombre de chevauchées par exploration, boss), niveau courant envoyé au client. Durée réelle d'une exploration à mesurer dans Studio.

## Niveaux d'île (objectifs) — code fait, non testé dans Studio
Niveau 1 de l'île Savane : 3 visites du zoo + 3 espèces. Enclos du bateau selon le niveau (3, 5, 7…). Familles et revenu : module prêt, branchement au revenu du zoo à faire. Quotas des niveaux 2 à 5 provisoires.

## Capacités, stats, errance (2026-12-05) — code fait, non testé dans Studio
Capacité par espèce (`Capacity.lua`), errance sinusoïdale des animaux sauvages, stats propres à chaque espèce. Fuite et charge réactives et îles/niveaux : pas encore faits. Modèles Blender : non produits (Blender absent).

## Zoo-bateau (hub) — code fait, testé en runtime factice, non testé dans Studio
Bateau volant par joueur (`Services/BoatFactory.lua`), zones ouvertes par pièces + améliorations (`Hub.lua`, tests `hub.luau`), enclos par espèce, vue 3D ou du haut, départ de course depuis le bateau, retour au zoo depuis les fins de course. Détails dans `CHANGELOG.md`.

## Réglages de sensation (v11) — code fait, non testé dans Studio
Délai de grace et jauge de maintien dégressive (`Flight.Grace`, `HoldDecay`), chute visible après un lasso raté (`FallTime`), bandeau des couloirs du boss, bras levé pendant le vol. Détails dans `CHANGELOG.md`.

## Départ au canon — code fait, non testé dans Studio
- Chaque course commence au canon : modèle de canon derrière la ligne de départ, cavalier tiré à 46 studs/s (`Flight.CannonSpeed`), sans monture. Un animal est **garanti** à 70 % de la portée du tir (`Track:PlaceStarter`), dans l'axe (±12 studs).
- Premier vol assisté : le lasso part tout seul (`CannonAutoHold = true`) pour qu'un nouveau joueur ne perde pas sa partie en une seconde ; passer à `false` pour exiger le maintien dès le tir. Le joueur atterrit sur la variante tirée de cet animal, puis enchaîne avec saut en selle + maintien.
- Client : secousse de caméra, éclat de cubes au canon, message d'accueil. Son `Cannon` (vide) à ajouter dans `GameConfig.Sounds`.
- Correction liée : deux animaux de même variante dans un segment n'utilisent plus le même modèle.
- À régler en jeu : puissance du tir, position/orientation du canon (modèle provisoire), difficulté du premier lasso.

## Variantes (skins) et mission boss — code fait, non testé dans Studio
- 8 espèces de base, **9 variantes chacune** (72 skins nommés : Buffle Doré, Buffle Braise, Buffle Soleil…), raretés Commun / Peu commun / Rare / Épique / Légendaire (répartition 1/2/3/2/1). Données dans `Variants.lua` (pur), réglages dans `GameConfig.Variants`.
- Apparition : poids = base de rareté × (1 + gain × progression) ; progression = (distance de la course + 25 % du record) / 6000, bornée à 1 : plus on avance et on joue, plus les rares arrivent. **Une variante déjà débloquée est proposée 2 fois plus souvent.** Tirage déterministe par piste.
- Les animaux sauvages ont la couleur de leur variante et une étiquette nom + rareté ; la monture adopte la variante capturée. Récompense = récompense de l'espèce × multiplicateur de rareté (réduite de 75 % si la variante est déjà possédée).
- Profil : champ `Variants` (liste d'ids, fusion sans perte, migration : base débloquée pour chaque espèce déjà découverte). Mission « variante rare ou mieux » (`p_rare`).
- **Mission boss** : le Buffle Alpha n'apparaît plus tout seul. Il faut 6 variantes de buffle sur 9 ; alors le bouton « MISSION BOSS » du lobby lance une course où le boss arrive à 500 m (boss unique par course). Sinon le bouton affiche la progression (ex. 2/6).
- Interface : panneau COLLECTION (variantes possédées, ??? pour les autres, rareté), bouton boss, nom de variante dans les messages de capture.
- À valider/décider : le calcul « plus tu avances, plus les rares arrivent » et le bonus ×2 des variantes possédées sont des interprétations de la demande ; nombre de variantes par espèce (9) et seuil du boss (6/9) réglables dans `GameConfig.Variants`. Le lancement dans un canon n'est pas fait.

## Publication privée
Version 9 (avec variantes, commit 53e5554) publiée le 2026-12-04 ; la version 8 (build du commit beb7b84, sans variantes) la précède. Lieu 92973490999349 (univers 10776615016, PRIVÉ), build conservé conservé dans `jeu-2-rodeo/build/WildRush.rbxl` (retour arrière : republier un build précédent). Ancien contenu du lieu écrasé sur confirmation de l'utilisateur. Rien de public.

## Priorité absolue : saut-lasso en pleine course — code fait, non testé dans Studio
Remplace l'ancien lasso « depuis la selle avec laisse » (Rules.lassoCheck / tameStep restent dans Rules mais ne sont plus utilisés).
- Commande unique « maintien » (E / ButtonX / R2 / bouton SAUT-LASSO, souris et tactile). **En selle : appuyer** projette le cavalier vers l'avant ; la vitesse de la monture fixe durée, hauteur et distance du saut (`Flight.airTime/peak`, 38 studs/s ⇒ ~1,05 s, ~40 studs). L'ancienne monture continue sa course (copie) puis disparaît. **En l'air : maintenir** avec une cible dans le cercle lance la corde ; le maintien requis dépend de l'espèce (`TameTime` × 0,1, 0,12 à 0,5 s).
- Cercle jaune de ciblage (rayon `LassoRange` 22, rétrécit avec la distance jusqu'à 14), animaux du cercle surlignés (le plus proche en vert), indicateur « CIBLE VERROUILLÉE ». Pilotage latéral en l'air (18 studs/s).
- Corde animée (14 segments qui se déploient, ondulent puis se tendent), boucle de corde qui tourne avant le lancer, cavalier tiré le long d'un arc jusqu'à l'animal (0,22 à 0,55 s), rebond d'atterrissage sur la nouvelle monture, éclat de cubes, FOV de caméra qui s'élargit pendant le saut. Course sans interruption (aucun écran de chargement).
- Raté : le cavalier retombe sans monture, course terminée (`Missed`, éjecté). Sans cible, le saut est donc une prise de risque.
- Tout est décidé par le serveur (`Flight.lua` pur, `stepFlight`) ; le client n'envoie que true/false et dessine cercle, corde et effets (`FlightFX.lua`).
- Tests : `tests/flight.luau` (39 : trajectoire, ciblage, maintien, fenêtre, bornes, fuzz de 400 vols), banc `runtime.luau` (bot qui saute et capture, continuité de trajectoire, effets client).
- Reste : animations de pose du cavalier (bras levés, lancer), animation de capture de l'animal, sons réels (`GameConfig.Sounds` : Leap, Lasso, Target, Capture, Crash vides), équilibrage (distance de saut / rayon du cercle) à régler en jeu, saut sur manette sans bouton dédié testé seulement en logique.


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
