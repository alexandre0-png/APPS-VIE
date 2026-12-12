# Jeu 2 : Rodéo / WILD RUSH — état du projet (mis à jour le 2026-12-12)

Mise à jour d'après la branche `claude/jolly-cannon-w2wx5h` (HEAD 7df01f6). Les décisions D1 à D13 du doc `obsidian-studio/Jeux/Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md` priment sur tout ancien texte. Tout est vérifié par les tests Lune et le faux runtime (`tests/runtime.luau`), jamais dans Studio : les rendus, la mise en page et le ressenti restent à voir en jeu.

## État actuel (résumé)
- **Structure** : 5 îles de progression (Savane, Jungle, Montagne = Glacier, Neige = Polar, Antique = Olympe + Grande Muraille), 5 niveaux par île, 25 niveaux (`ProgressionTables`, lot 4). Désert, Canyon violet et Montagnes enneigées sont en sommeil. Le Dex compte 115 espèces ; 62 sont jouables en course (`AnimalConfig`).
- **Une seule monnaie : les pièces** (lot 8, D5). Les gemmes n'existent plus : tout ancien solde est converti à chaque lecture (1 gemme = 100 pièces) ; une récompense de mission écrite en gemmes (`Missions.lua`) est convertie à l'encaissement. L'ancien champ `XP` est lu comme **points de saison** (cosmétiques, jamais dépensés).
- **Argent de course = caisses d'argent uniquement** (lot 5B, D11). Plus de bonus de distance (`Economy.runReward` supprimé), plus de pièces au sol, captures à 0 pièce. Valeur d'une caisse = 30 × multiplicateur d'île (1 / 1,4 / 1,9 / 2,5 / 3,2) × facteur de distance ; 6 caisses par 1 000 m ; garde-fou 2 000 × île par course. Les missions en partie versent 50 pièces + 20 points de saison.
- **Récompense de niveau** (lot 4) : 150 / 250 / 400 / 600 / 1 500 × multiplicateur d'île, versée automatiquement une fois (`LevelClaimed`, drapeau écrit avant le crédit) ; niveau 1 sans caisse, Améliorée au niveau 2, Rare aux niveaux 3 et 4, Légendaire au niveau 5 (+ trophée et monture exclusive du boss final).
- **Caisses de niveau (lot 6)** : compteur `LevelCrates["Palier@Ile"]`, ouverture par le remote `OpenCrate` (validé, 5 appels/s au plus), contenu **fixe en pièces** (Améliorée 50, Rare 150, Légendaire 1 000, × multiplicateur de l'île), aucun tirage, rien de vendu. Détail : `obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-LOT6-CAISSES.md`.
- **Missions** (lot 7) : 3 quotidiennes, 5 hebdomadaires sur 6, bonus 3/5, 4/5, 5/5 en pièces fixes ; clés UTC (jour, semaine lundi) ; succès permanents (`Missions.lua`) ; calendrier de 30 jours avec récompense en pièces par jour (`ZooData.CalendarRewards`).
- **Zoo évolutif** (`ZooService` + modules `Zoo*`, `Habitats`, `Visitors`) : revenu issu des visites, hors ligne à 50 % plafonné à 4 h (5 h / 6 h avec le coffre), versé dans la caisse du zoo. Zoo en service (`GameConfig.Pause.Zoo = false`). 7 styles, plan de zoo, nom du zoo par crédit acheté. 44 décorations, dont 2 décors exclusifs cosmétiques (voir ci-dessous).
- **Décors exclusifs (lot 6, D6)** : « Totem du premier rodéo » (Pack Premier Rodéo) et « Arche du grand rodéo » (jour 30 du calendrier). Cosmétiques purs (attractivité 0), jamais vendus, livrés une seule fois par drapeau serveur `bonusGrants` du zoo.
- **Monétisation** (lot 8) : Revive Robux 45 R$ (3 par course au plus) + seconde chance en pièces, une par course : 1 000 / 3 000 / 6 000 / 12 000 / 20 000 pièces selon l'île. Pack Premier Rodéo : 10 000 pièces + 7 jours de Mule + décor exclusif, achat unique, 7 premiers jours du compte. Quatre passes sans effet livré (`MountSlot`, `DailyBonus`, `CustomPack`, `SeasonPremium`) sont `Sale = false`. `ShopCatalog.ForSale` vaut `true` dans le code (mise en vente décidée par l'utilisateur, hors de ces lots) ; aucun produit, prix ni état de vente n'a été créé ou modifié depuis le code.
- **Boss** : 3 par île (niveaux 3, 4, 5), Lion ancestral en 3 phases avec épreuves de monture ; première victoire du boss final = récompense du niveau 5 ; 3 rejeux payés par jour ; récompense : trophée, animal exclusif (profil seulement, pas de modèle), île suivante débloquée.
- **Sauvegarde** : `WildRush_PlayerData_V2` + zoo séparé, `SaveMerge` (monotone ; delta pour `Coins`, `Revives`, `ZooNameCredits` et, depuis le lot 6, `LevelCrates`), jeton d'écriture, verrou de session, aucune écriture si le chargement a échoué.
- **Zones du bateau (2026-12-12)** : Jungle, Glacier, Polar, Antique ne s'ouvrent qu'une fois les 5 niveaux de l'île correspondante validés (`LevelClaimed`), en plus des pièces et améliorations de zoo ; raison de refus « objectifs de l'île non terminés : <île> ». Savane d'office. Arctic et Aquatic (aucune espèce ni île) : « bientôt », non achetables ; les zones déjà ouvertes et le rang de bateau restent. Doc économie, décision 11.
- **Interface de sortie (nettoyage client)** : `Launch.lua` regroupe 13 drapeaux d'interface à `false` (PHOTO, ANGER_BAR, SEASON_COUNTER, TARGET_BANNER, DISCOVERY_ZOOM, ZOO_TABS_ADVANCED, MISSIONS_WEEKLY, ACHIEVEMENTS, END_BUTTONS_EXTRA, BOSS_LINE_PERMANENT, SOON_ITEMS, PURCHASE_BANNERS_IN_MISSIONS, PAUSE_BUTTON) et `DIAGNOSTICS = true` (lignes `[RenderDiag]`, `[HubDiag]`, `[AssetGauge]` dans Output ; **à passer à false pour la version finale**). Masquage côté client seulement. `tests/launchflags.luau` vérifie que chaque nom lu existe et que chaque drapeau est lu. Audit G : Double Saison, Pack zoo premium et renommage du zoo retirés de la vente dans le code (`Sale = false`, effet masqué ; rien changé sur la plateforme) ; navigation manette (`PadNav.lua`, testée par mocks seulement).
- **Tutoriel minimal** : 3 étapes (esquiver, sauter puis lasso en l'air, course de 200 m), départ direct en course sur le buffle, bulle unique, PASSER, anciens états migrés comme terminés (`Guide.lua`, `TutorialCourse.lua`).
- **Hub = zoo visible** : au retour de course, bateau et enclos à l'échelle, piste, canon et cavalier masqués (`HubZoo`, `HubDiag` signale TRACK_VISIBLE / CANNON_VISIBLE / RIDER_VISIBLE). **Modèles importés** : garde-fou unique `AssetGauge` (taille, facteur d'échelle, pivot, face avant ; refus = forme procédurale, une ligne `[AssetGauge]` par id) ; animaux animés par `AnimLod` (30 rigs max, seuils 90/120/160), cavalier lissé (`RideSmooth`).
- **Règle de jeu** : rater un animal = perdre (hors tutoriel), avec l'offre « Continuer ? » de 10 s ; une capture ne fait jamais perdre.
- **Tests** : `tools/run_tests.sh` (93 fichiers Lune (dont `launchflags.luau`), dont `runtime.luau`, le faux serveur et faux client) ; `stylua --check src` ; `tools/economy_sim.py` recalcule les tableaux du doc économie.

## Reste à valider dans Studio (jamais vu en vrai)
Sensation du saut et du plongeon-lasso, lisibilité des caisses d'argent (placement, rayon de contact, animation de pièces), carte et écrans (mise en page mobile), écran « Récompenses » et animation d'ouverture des caisses, rendu des animaux FBX (rig, pivots, orientation), sons (`GameConfig.Sounds` vide), bateau et zoo 3D, ProcessReceipt et DataStore réels.

## Limites et dettes connues
- Piste d'événements temporaires (§14.2 du doc) : non faite. `SeasonPass.FREE_COINS/PREMIUM_COINS` donnent encore des pièces (D5 : cosmétique seulement), non câblé.
- Produits Roblox des 4 passes sans effet : toujours créés côté plateforme (à retirer ou à rendre utiles par l'utilisateur) ; le 5e skin de boss (mythique) et 4 skins de boss n'ont pas de rendu livré.
- Ancien champ `MissionsRefreshAt` : retiré du profil (ignoré à la lecture des anciennes sauvegardes) ; `Challenges` : inutilisé, conservé. `TestUnlock` donne 10 revives en mode test.
- Boss des îles autres que la Savane : données testées par simulation, comportement en jeu à vérifier.
- Verrou de session : les pièces de course (caisses d'argent, missions de course, pièces d'habitat) ne sont **pas** gelées (« pièces de course = jeu local ») ; FirstBonus et rejeux payés d'un boss, caisses de niveau, zoo et achats le sont. Les pièces de boss en attente sont désormais PERSISTÉES (`BossPending`, delta dans `SaveMerge`) et versées à la reprise du verrou ou à la prochaine connexion, une seule fois. Zoo : l'écriture du zoo (store séparé, fusion monotone) reste permise pendant un gel pour ne pas perdre les achats, mais la caisse ne peut plus être recréée (`ZooSave.merge` en mode `frozen` : caisse = minimum, `lastTick` = maximum). Risque résiduel : une caisse du zoo accumulée pendant un gel peut être réduite à la valeur stockée (perte d'un peu de revenu, jamais de gain en double) ; le zoo n'est pas sous `canCredit` pour les écritures de structure (achats, placements), volontairement.
- Limite Roblox de 31 `Highlight` : les montures portent un `Highlight` de teinte (`VariantTint`, `SkinTint`) ; le fantôme « Runaway » du saut n'en garde aucun. Les sauvages cerclés, les montures d'une même piste et les autres joueurs comptent encore : à surveiller en Studio.
- Liste « Niveaux validés » : les niveaux marqués par la migration sans versement sont distingués (`LevelMigrated`, affichés « validé (ancienne sauvegarde) », aucune caisse promise). Limite : une sauvegarde déjà migrée AVANT ce champ ne peut pas être distinguée et ses niveaux restent affichés comme versés.

## Historique détaillé (plus ancien, conservé pour mémoire)
Les sections suivantes décrivent des étapes passées. Quand elles contredisent la section « État actuel », c'est cette dernière qui fait foi (gemmes, bonus de distance et « 2 gemmes » de l'ancienne mission boss n'existent plus : récompense de boss en pièces et trophée).

## Boss Lion ancestral (2026-12-06) — code fait, non testé dans Studio
3 phases, épreuves de monture, récompenses (pièces, trophée, animal exclusif dans le profil), jungle débloquée pour toujours. Tests Lune : `tests/lionboss.luau` ; scénario serveur : `tests/runtime.luau` (6b). Reste : modèle et monture jouable de l'animal exclusif, interface du trophée, réglage en Studio, et les 5 espèces de savane manquantes (le niveau 5 exige 10 espèces, 5 sont modélisées). Détails : `obsidian-studio/Jeux/Jeu-2-Rodeo-BOSS-LION.md`.

## Comportement intégré (2026-12-05) — code fait, non testé dans Studio
Module Behaviour (errance, fuite, charge, stable) branché sur les animaux sauvages ; schémas dans AnimalConfig. Spawn (Spawner) : à intégrer.

## Catalogue intégré (2026-12-05) — code fait, non testé dans Studio
`Catalog.lua` est la source unique ; `AnimalConfig` le lit. Lion en attente de son modèle. Zoo (ZooPerMin) et capture selon la difficulté : à brancher au moment de la réintégration du zoo et de la capture.

## Étapes 2 à 4 du cahier (2026-12-05) — code fait, non testé dans Studio
Étape 2 : saut entre animaux existant, inchangé. Étape 3 : comportements Flee (zèbre), Charge (rhinocéros), capacités appliquées. Étape 4 : catalogue dans AnimalConfig (8 espèces), valeurs de la proposition. Lion et revenu zoo par espèce en attente.

## Étape 1 du cahier de progression : course et lasso — fermeture
Vérifié par les tests (Lune et banc d'essai) : saut libre et plongeon-lasso en vol (`Flight.lua`), collisions, obstacles, boss, coffres et capacités, sauvegarde et fusion, reprise après déconnexion.
À valider dans Studio avant de fermer : sensation du saut et du tir, lisibilité du cercle et de la corde, distance de saut, durée du maintien, chute après un lasso raté.
Zoo-bateau : mis en pause à l'époque ; aujourd'hui `GameConfig.Pause.Zoo = false` (zoo en service).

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
Bateau volant par joueur (`Services/BoatFactory.lua`), zones ouvertes par pièces + améliorations (`Hub.lua`, tests `hub.luau`), enclos par espèce, zoo visible au hub, départ de course par JOUER, retour au zoo depuis les fins de course. Détails dans `CHANGELOG.md`.

## Réglages de sensation (v11) — code fait, non testé dans Studio
Délai de grace et jauge de maintien dégressive (`Flight.Grace`, `HoldDecay`), chute visible après un lasso raté (`FallTime`), bandeau des couloirs du boss, bras levé pendant le vol. Détails dans `CHANGELOG.md`.

## Départ au canon — code fait, non testé dans Studio
- Départ au canon : abandonné. Les réglages `CannonSpeed`, `CannonAutoHold`, `StarterFactor` et `Track:PlaceStarter` (animal garanti devant le canon) ont été supprimés (jamais lus par le jeu) ; le départ actuel et le saut libre sont décrits dans la section gameplay saut.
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
Remplace l'ancien lasso « depuis la selle avec laisse » (Rules.lassoCheck, tameStep et le reste de l'ancien apprivoisement ont été supprimés).
- Commande unique « maintien » (E / ButtonX / R2 / bouton SAUT-LASSO, souris et tactile). **En selle : appuyer** projette le cavalier vers l'avant ; la vitesse de la monture fixe durée, hauteur et distance du saut (`Flight.airTime/peak`, 38 studs/s ⇒ ~1,05 s, ~40 studs). L'ancienne monture continue sa course (copie) puis disparaît. **En l'air : maintenir** avec une cible dans le cercle lance la corde ; le maintien requis dépend de l'espèce (`TameTime` × 0,1, 0,12 à 0,5 s).
- Cercle jaune de ciblage (rayon `Flight.CatchRadius`, rétrécit avec la distance jusqu'à 14), animaux du cercle surlignés (le plus proche en vert), indicateur « CIBLE VERROUILLÉE ». Pilotage latéral en l'air (18 studs/s).
- Corde animée (14 segments qui se déploient, ondulent puis se tendent), boucle de corde qui tourne avant le lancer, cavalier tiré le long d'un arc jusqu'à l'animal (0,22 à 0,55 s), rebond d'atterrissage sur la nouvelle monture, éclat de cubes, FOV de caméra qui s'élargit pendant le saut. Course sans interruption (aucun écran de chargement).
- Raté : retombée sans animal = défaite (`Missed`, offre de revive habituelle), sauf dans le tutoriel où le cavalier est remis en selle. Le saut reste libre (sans cible), c'est donc une prise de risque.
- Tout est décidé par le serveur (`Flight.lua` pur, `stepFlight`) ; le client n'envoie que true/false et dessine cercle, corde et effets (`FlightFX.lua`).
- Tests : `tests/flight.luau` (39 : trajectoire, ciblage, maintien, fenêtre, bornes, fuzz de 400 vols), banc `runtime.luau` (bot qui saute et capture, continuité de trajectoire, effets client).
- Reste : animations de pose du cavalier (bras levés, lancer), animation de capture de l'animal, sons réels (`GameConfig.Sounds` : Leap, Lasso, Target, Capture, Crash vides), équilibrage (distance de saut / rayon du cercle) à régler en jeu, saut sur manette sans bouton dédié testé seulement en logique.


## Étape 4 (interface) — faite côté code, sons en attente
- Client : boutons ZOO et MISSIONS (hors course), panneau défilant (encaisser, améliorer un habitat, réclamer une mission), messages du boss (l'affichage des gemmes a été retiré au lot 8). Mobile et PC (boutons tactiles + clavier A/D/Espace/E déjà là). Le client rejoue sans erreur tous les messages serveur dans le banc de test.
- Sons : `GameConfig.Sounds` (Start, Capture, Crash, Mission, BossCharge, BossDefeated) vides ; le client ne joue rien tant qu'un id n'est pas renseigné. Les sons restent à synthétiser, téléverser et faire modérer (aucun téléversement fait ici).
- Non vérifié : mise en page réelle (tailles, lisibilité mobile), à voir dans Studio.

## Étape 3 (boss Buffle Alpha) — faite (historique)
- L'ancienne machine à états `Boss.lua` (8 charges) a été supprimée en décembre 2026 : les boss passent par `LionBoss.lua` / `BossRoster.lua` (voir plus haut).
- Serveur : couloirs rouges au sol, modèle du boss agrandi, récompense en pièces + mission `p_boss` (ancienne version : 300 pièces et 2 gemmes ; aujourd'hui pièces seulement, gemmes converties), course terminée avec la raison `Boss` si écrasé. Colère suspendue pendant le combat (sinon la monture de départ, 12 s, ne tient pas les ~23 s du combat).
- Limites : visuels provisoires (réutilise le modèle du buffle) ; pas d'animation ni de son ; équilibrage non testé en vrai.

## Étape 2 (branchement serveur) — faite
- `Services/Progress.lua` branche `Zoo`, `Missions`, `Economy` sur le profil : habitat à chaque capture/découverte, événements de mission (distance, pièces, capture, obstacle, découverte, fin de course, habitat), (ancienne version : bonus de distance `Economy.runReward` et gemmes, supprimés aux lots 5B et 8 : argent de course par caisses d'argent, monnaie unique).
- Remotes (arguments validés, cadence limitée, rien d'autre que l'identifiant ne vient du client) : `ZooUpgrade(espèce)`, `ZooCollect`, `MissionClaim(id)`, `ProgressRequest` ; le serveur répond par `Update("Progress", vue)`.
- `Profile` : champs `Gems`, `Zoo`, `Missions` (blobs bornés) ; `SaveMerge` conserve les habitats déjà stockés ; `DataService.setBeforeSave` sérialise les états avant chaque écriture.
- `tests/runtime.luau` : banc « faux runtime Roblox » qui exécute le vrai serveur (bot qui esquive et lasse, rejouer, DataStore en panne, déconnexion en course, arguments hostiles, zoo/missions). Ne remplace pas Studio (pas de physique, rendu ni réplication).


## Terminé (V1 gameplay, code écrit et vérifié par tests purs)
- Projet Rojo (`default.project.json`), tests Lune (`tools/run_tests.sh`), `rojo build` OK.
- Prototype corrigé et réécrit : plus de `continue` dans Heartbeat (boucle protégée par `pcall`, nettoyage via `endRun`), `TameTime` utilisé, `Power`/`Zone` exploités (Breaks, AngerRateMult, JumpMult), montures animées (galop, secousses de colère, transition), vérification d'état sur chaque Remote, `Coins` jamais modifiable par le client.
- Logique pure : `Rules.lua` (vitesse, colère, saut, lasso, collisions, fin de course), `Segments.lua` (segments de 150 studs, difficulté croissante, chemin libre garanti, recyclage), `SaveMerge.lua`.
- Gameplay : déplacement latéral (6 couloirs), saut (animal à animal possible, la capture est autorisée en l'air), changement de monture fluide (0,35 s), colère = jauge visuelle (pleine : la monture se secoue ~1,2 s, la jauge repart de zéro, la course continue ; jamais une défaite), lasso (portée 22, laisse 30, durée = `TameTime`, rupture si le joueur s'écarte), destruction d'obstacles (éléphant, rhinocéros, gorille), pièces, zones Savane puis Jungle (alternance tous les 1500 studs).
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
- `Economy.CONFIG.Prices` a été supprimé (lot 8) ; les coûts d'habitat viennent de `Habitats`/`Zoo`. La boutique Robux existe (`ShopCatalog`).

## Reste à faire
Lobby minimal, interface zoo/missions, boss Buffle Alpha, modèles Blender importés, sons/effets, animations de pattes, boutiques optionnelles, tests Studio mobile.
