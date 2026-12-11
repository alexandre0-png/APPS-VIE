# AUDIT V2 : zoo, économie, collection, progression, sauvegarde (Rodéo / WILD RUSH)

Date : 2026-12-11. Audit en lecture seule du code de `jeu-2-rodeo/src` (aucun fichier source modifié). Référence : `Jeu-2-Rodeo-CAHIER-DES-CHARGES-V2.md`.
Base de tests : les 60 fichiers `tests/*.luau` passent tous sous Lune (vérifié). Sondes Lune écrites dans le scratchpad (économie du zoo, couverture du bateau, nombre de variantes). Rien n'a été exécuté dans Roblox Studio.

## Synthèse en 6 lignes

1. Le zoo existe et `GameConfig.Pause.Zoo = false` (le texte « zoo en pause » de `PROJECT_STATUS.md` est périmé). Le « zoo » 3D est un BATEAU en vol (`BoatFactory`) : décor figé, enclos à plat, 4 visiteurs statiques. Le vrai zoo évolutif (plan, allées, décors, boutiques, visiteurs) n'existe qu'en interface 2D (`ZooUI`). Il n'y a rien d'explorable côté plan.
2. Une course de rodéo ne ramène pas toute seule au zoo : il faut cliquer ZOO sur l'écran de fin. Le bateau peut rester vide au premier chargement (course critique, B1).
3. L'économie du zoo est cassée : un zoo de départ rapporte ~1 400 pièces/h, une amélioration coûte 150, et monter au-delà du niveau ~5 FAIT BAISSER le revenu (B3).
4. La progression par îles tient dans les tables (`ProgressionTables`), mais `Explorations` et `CoinsEarned` sont des compteurs GLOBAUX : les îles 3, 4 et 5 sont déjà satisfaites sur ces points (B8).
5. La sauvegarde est solide (fusion monotone, verrou de session, deux stores), avec quelques trous listés plus bas.
6. 14 bugs probables, 7 systèmes redondants, 21 tâches de backlog.

---

## 1. Conforme (vérifié dans le code)

- **Retour hub après course** : `endRun` (`WildRushServer.server.lua:966`) → envoie `RunEnded` (L1061) → client `onRunEnded` (`WildRushClient.client.lua:1427`) affiche l'écran de fin avec boutons ZOO (`endZoo`) et RETRY. ZOO envoie `HubEnter` (L1114) → serveur `enterHub` (L812) téléporte sur le bateau, envoie `Hub{Enabled=true}`. Le retour est aussi automatique après un respawn (`onCharacter` L1887). Gardes : cooldown de 1 s, `Pause.Zoo`, `remoteAllowed`.
- **Captures enregistrées avant tout retour** : `finishCapture` (L1095) écrit `Discovered`, `Variants`, `Coins`, appelle `Progress.onCapture` (L1123) puis `Progress.addCapture` et lance `task.spawn(DataService.save)` immédiatement ; `endRun` sauvegarde de nouveau. `DataService.save` est protégé contre les écritures concurrentes (`Saving`) et l'autosave de 60 s rattrape un refus. `PlayerRemoving` et `BindToClose` font un flush du profil ET du zoo.
- **Placement d'une espèce capturée** : AUTOMATIQUE. `Progress.onCapture` → `ZooService.onCapture` (`ZooService.lua:~300`) → `Habitats.unlock` + `Layout.autoPlacePen` (enclos + allées jusqu'à l'entrée). Au chargement, `ZooService.attach` ré-ouvre l'habitat de toute espèce de `data.Discovered` et fait `autoPlaceAll`, donc même un échec de sauvegarde du zoo ne perd pas l'habitat. Un placement manuel existe aussi (`place`, `move`, `rotate`, `remove`, `autoPlace`). Cohérent avec « accueillir les animaux capturés ». Les 31 espèces du `Catalog` existent toutes dans `ZooData` (sonde : 0 manquante).
- **Revenus hors ligne plafonnés** : `Visitors.MAX_OFFLINE_MINUTES = 240` (`Visitors.lua:25`). Sonde : 3 jours d'absence → 240 minutes traitées, 5 416 pièces ; le surplus est abandonné. La caisse se récupère à la main (`collect`, bouton ENCAISSER). Encaissement sûr : la caisse à 0 est écrite AVANT de créditer le profil ; échec d'écriture = annulation (`ZooService.lua:~370-400`), donc pas de double encaissement.
- **Coût / niveau / effet visibles** : `Model.habitats` (`ZooUIModel.lua:~246`) montre « niv. N, +X/min, bonus rareté, capacité » et l'aperçu avant/après (« revenu A → B, bonus, capacité »). L'écran « Habitat des X » liste les 9 niveaux avec leur avantage (`HabitatPerks`). Les effets d'avantage sont réellement branchés en course via `PerkRuntime` (Spawn, colère, pouvoirs, pièces, caisses, tickets). Le serveur revalide tout (le client n'envoie que des identifiants).
- **Étapes distinctes des missions** : le chemin d'étapes de l'île (`Progress.levelPath` + `MapUI`) est séparé des missions de tableau (`MissionBoard`, `MissionsUI`) et des missions en partie (`RunMissions`, qui « ne débloquent jamais un niveau »). Objectifs affichés avec étoiles, coche « Terminé » et récompense par étape.
- **Accès aux îles = progression réelle** : `Access.isOpen` + `LionBoss.applyVictory` (dernier boss de l'île précédente → `UnlockedIslands`). Chaque île a 3 boss (niveaux 3, 4, 5). La Jungle garde le drapeau historique `JungleUnlocked`.
- **Récompenses de boss** : première victoire (bonus) + rejeux plafonnés à 5 payés par jour (`LionBoss.MAX_REPLAYS_PER_DAY`, compteur `BossReplay` fusionné par max). Trophées et animaux exclusifs en union.
- **Sauvegarde, champs du §13** : animaux (`Discovered`, `CapturedSpecies`), collection (`Variants`, `Album`), habitats et améliorations (store `WildRush_Zoo_V1`), monnaies (`Coins`, `Gems`), îles (`UnlockedIslands`, `JungleUnlocked`, `HubZones`, `ZonesReached`), étapes (dérivées de `Explorations`, `Captures`, `RunMax`, `CoinsEarned`, `Trophies`), missions (`Missions`, `Challenges`, `RunMissions`), statistiques (`BestDistance`, `Explorations`, `Captures`, `XP`, stats du zoo), récompenses récupérées (`Challenges.Claimed`, `Receipts`, `OneTimePacks`, calendrier du zoo, `robuxGrants`). Tout est assaini (`Profile.sanitize`), fusionné sans perte (`SaveMerge`, deltas pour pièces/gemmes/crédits, jeton d'écriture `WriteId`), protégé par verrou de session (MemoryStore) et version future jamais écrasée.
- **Doubles récompenses déjà verrouillées** : `Missions.claim` (`claimed[id]`), `claimChallenge`, `Calendar.claim`, `LionBoss` (premier clair), `endRun` (garde `run.Active`), `Purchases` (reçus idempotents), collecte du zoo (caisse décrémentée avant l'écriture).

---

## 2. Écarts avec le cahier des charges

| # | Cahier | Réalité dans le code |
|---|---|---|
| E1 | §2A : zoo = espace principal explorable, visiteurs visibles qui se déplacent dans les allées | `BoatFactory` ignore totalement `ZooLayout` (allées, décors, boutiques, thème, styles). Le bateau montre des enclos en grille fixe (`Hub.penOffset`), 4 modèles de visiteurs statiques. `Visitors.advance` calcule des `samples` de parcours (`Visitors.lua`, `SAMPLE_VISITS = 12`) mais personne ne les envoie ni ne les utilise (grep : aucune lecture). Aucun visiteur animé n'existe. |
| E2 | §2 : retour entre les parties = zoo | Après `RunEnded` le joueur reste éjecté sur la piste (PlatformStand) tant qu'il ne clique pas ZOO. Le bouton ZOO ouvre d'abord l'ancien panneau « MON ZOO » (`WildRushClient.client.lua:1042`) puis un 2e clic « OUVRIR » pour atteindre `ZooUI`. Libellés mélangés : « RETRY » (anglais) vs « REJOUER ». |
| E3 | §6 apparence évolutive, enclos visibles dans leur habitat | `Assets.Pen` n'a que 3 modèles pour 9 niveaux (`Assets.lua:32`, `math.clamp(level,1,3)`) : niveaux 4 à 9 sans changement visuel. Le bateau n'a que 3 étapes d'asset (6 enclos max), l'annexe est procédurale. |
| E4 | §6 revenus : « afficher le montant disponible ET le temps de génération » | Caisse + revenus/dépenses/bénéfice du jour affichés. Aucun taux (pièces/min réel), aucun plafond hors ligne (4 h), aucun message « pendant ton absence : +N ». Le « +X/min » par habitat est une valeur théorique, pas le revenu réel (voir B3). |
| E5 | §6 améliorations : effet exact, « aucune amélioration sans effet réel » | Voir B3 : au-delà du niveau ~5 le revenu réel baisse. Capacité d'habitat (`Habitats.Capacity`) n'est jamais limitante dans les sondes. Seul le coût et le texte sont exacts. |
| E6 | §7 ordre des îles : Savane, Jungle, Montagne, Neige, Antique | Réel : Savane, Jungle, Canyon désertique, Canyon violet, Montagnes enneigées (`GameConfig.Zones`, `ProgressionTables.Order`). « Montagne » et « Neige » sont fusionnées dans « Montagnes enneigées » (5e), « Antique » (Olympe/Grande Muraille) n'existe pas en course. Quatre listes d'îles incompatibles coexistent : course (5), `Hub.Zones` (7 : + Arctic, Aquatic vides), `ZooData.Islands` (15), `Dex.IslandOrder` (14). Désert et Canyon violet n'ont pas d'équivalent dans la référence. |
| E7 | §7 : certaines améliorations demandent un niveau ou une île ; le zoo contribue à la progression | Aucune amélioration d'habitat n'est conditionnée (`Habitats.canUpgrade` ne regarde que les pièces). Aucun objectif de `ProgressionTables` ne porte sur le zoo (types : Explorations, SpeciesDiscovered/Captured, VariantsDiscovered, CoinsEarned, BossDefeated, Run*). Le `Hub.Zones.Upgrades` (améliorations requises) ne conditionne que le bateau, pas l'accès aux îles. |
| E8 | §7 : afficher conditions de déblocage de l'étape/île suivante | La carte montre l'ile courante seulement. L'ouverture de l'île suivante n'est visible que via l'objectif « boss vaincu » du niveau 5 et l'annonce après victoire (`QuestModel.unlockText`). Aucune carte globale des 5 îles avec cadenas et condition. |
| E9 | §5 collection : nom, illustration, rareté, nombre d'exemplaires, stats, environnement, niveau si utilisé ; réparti par environnement | Le panneau COLLECTION (`WildRushClient.client.lua:1042`) liste à plat espèces + variantes (`???` si non possédée) avec rareté. Aucun compteur d'exemplaires (non stocké), aucune stat, pas de groupement par île (le module `Dex.pokedex` existe mais le client ne l'utilise pas), pas d'illustration. Les espèces des îles verrouillées sont déjà listées. |
| E10 | §5 : 115 espèces au Dex et au zoo | Seules 31 espèces sont capturables (`Catalog`). Les 84 autres (Glacier, Outback, Polar, Jurassic, etc.) n'ont ni piste ni capture : collection jamais complétable, enclos jamais ouverts. Décision produit à confirmer (cadrage de la V2 : 5 îles). |
| E11 | §8 : missions « jamais impossibles », objectifs permanents distincts | Mission quotidienne « Terminer une course avec un tigre » (`Missions.lua:57`) impossible tant que la Jungle est fermée (B7). Les missions « permanentes » se renouvellent chaque heure (B6). |
| E12 | §9 : revenus du zoo « intéressants mais ne remplaçant pas les courses » | Voir chiffres §6 : le zoo dépasse largement la course (B4). |
| E13 | §14.5 : pas de monnaie inutile | `Gems` : affichées (« GEMMES : n »), gagnées par missions, sans AUCUN puits (aucune boutique ne les dépense ; `Economy.CONFIG.Prices` « gems » est du code mort). `XP` : accumulée à chaque capture/course/mission, jamais lue ni affichée. |
| E14 | §2A : starter | 4 habitats ouverts d'emblée (Buffle, Zèbre, Éléphant, Girafe) sans capture (décision documentée), alors que la collection les affiche `???` : incohérent entre zoo et collection. |

---

## 3. Bugs probables

Légende : S = quelques lignes, M = demi-journée, L = plus.

**B1. Bateau vide au premier chargement (cause plausible de « zoo absent / mal affiché ») : M, élevé.**
`WildRushServer.server.lua:1856-1887` : `onCharacter` appelle `enterHub` dès l'apparition du personnage, AVANT la fin de `DataService.load`. `refreshHub` (L762) lit `Progress.hubLayout` (nil : états non attachés), met `hub.Dirty = false` (L773) puis construit un bateau sans enclos (`InsertService:LoadAsset` yield plusieurs secondes à froid). Quand le chargement finit (L1966) : `markHubDirty` pose `Dirty = true`, mais `enterHub` n'est rappelé que si `run.InHub` est DÉJÀ vrai ; or `InHub` n'est posé qu'à la fin du premier `enterHub`. Si la construction dure plus que le chargement, plus personne ne reconstruit. Et `HubEnterRemote` (L845) sort tôt `if current.InHub`, donc le bouton ZOO ne répare rien. Résultat : bateau tier 1 sans enclos jusqu'à la prochaine course ou à un achat de zone.
*Scénario* : premier lancement à froid (cache `AssetLoader` vide). *Correctif* : dans `refreshHub`, boucler `while hub.Dirty` après construction ; dans `onPlayerAdded` (L1966) toujours `task.spawn(refreshHub…)` puis re-poser le joueur si `InHub` ; dans `HubEnter`, appeler `refreshHub` même si `InHub` (coût nul si propre) ; ne construire le bateau qu'après profil + zoo attachés (ou afficher un écran de chargement).

**B2. Actions du zoo via `ZooUI` : trois effets de bord absents : S/M, élevé.** `WildRushServer.server.lua:99-104` ne fait que `ZooService.handle(player, request)` (le chemin historique `ZooUpgrade` → `Progress.upgrade` fait plus).
 - B2a. Pas de `Progress.push` : après ENCAISSER ou AMÉLIORER dans `ZooUI`, `lastProgress.Coins` (source de `getCoins`, `WildRushClient.client.lua:611`) reste périmé : HUD faux, boutons AMÉLIORER activés/désactivés à tort (`CanUpgrade`).
 - B2b. Pas d'événement `habitat_upgrade` : la mission permanente « Améliorer un habitat » (`Missions.lua:74`, 250 pièces + 1 gemme) est impossible depuis `ZooUI` (seul le vieux panneau, L1044, la déclenche).
 - B2c. Pas de `markHubDirty` : l'étiquette de niveau d'enclos du bateau reste fausse jusqu'au prochain aller-retour.
 *Correctif* : après `ZooService.handle`, dans le handler : si `action == "upgrade"` et ok → `Progress.event(habitat_upgrade)` + `markHubDirty` ; toujours `Progress.push`. (Mieux : déplacer dans `ZooService` un callback `onActionResult`.)

**B3. Les niveaux 6 à 9 d'un habitat font BAISSER le revenu réel : M, critique (économie).** `Habitats.lua:24-29` (revenu ×35 et coût ×500 au niveau 9) et `Visitors.lua:27` : le prix d'un arrêt = 50 % du « revenu/min » de l'habitat. Les budgets visiteurs sont 60 à 140 (`ZooData.VisitorTypes`). Sonde (4 habitats de départ, 120 min, billet 5) : niveau 1 → 1 368 pièces/h, 2 → 3 536, 3 → 6 887, 4 → 11 908, 5 → 12 558, 6 → 12 386, 7 → 10 691, 8 → 7 246, 9 → 8 706. Avec 20 espèces : niveau 3 → 50 449 pièces/h, niveau 5 → 28 838, niveau 9 → 5 539. Les 144 000 pièces de coût cumulé par habitat commun (433 000 pour un rare) n'achètent aucun gain de revenu. L'interface affiche pourtant « revenu 54 → 90 » (`Model.habitats`, `h.Revenus`) : valeur fictive. Les niveaux hauts n'apportent que des avantages de course (réels). *Correctif* : séparer « revenu par visiteur » (borné par le budget) et « capacité/attractivité » ; ou faire croître l'attractivité (arrivées, durée) au lieu du prix d'arrêt ; afficher le revenu réel mesuré (`stats`) et non `Habitats.income`.

**B4. Le zoo remplace les courses (économie) : M, critique.** Sondes : zoo de départ ~1 340 pièces/h net ; 20 espèces niveau 1 → 30 600 ; niveau 3 → 50 400 (plafond dur ≈ 48 000/h : `MAX_RATE = 8` visiteurs/min × ~100). Une course rapporte ~450 pièces (estimation : 0,2/m, 1 000 m = 200 ; pièces ramassées ~35 ; captures ~90 ; 2 à 3 missions en partie × 50) soit 8 000 à 12 000/h en jouant en continu (à mesurer en Studio). Premier achat 150 pièces : la première heure suffit à tout améliorer au niveau 4 ; les coûts de zone du bateau (400 à 3 000) sont dérisoires. Les pièces ne conditionnent pas la progression d'île (boss + objectifs), donc l'inflation est sans conséquence de blocage mais ôte tout sens aux dépenses. *Correctif* : diviser les arrivées/prix d'arrêt par ~10 au départ, lier le revenu à `reputation × habitats posés`, plafonner le total par heure, et ajouter des puits de pièces cohérents (voir backlog).

**B5. Espèces capturées sans enclos 3D : S, élevé.** `Hub.lua` `Hub.Zones[*].Species` ne contient que 19 des 31 espèces capturables. Sonde : sans enclos sur le bateau : Lion, Autruche, Vautour, Léopard, Hyène, Guépard (Savane), Hippopotame, Jaguar, Perroquet, Sanglier, Toucan, Anaconda (Jungle). De plus `Progress.hubLayout` (`Progress.lua:706`) limite la Savane à `Levels.penSlots(niveau)` = 3 enclos au niveau 1 (5, 7, 9, 11) alors que le zoo en ouvre 4 d'office : la Girafe est invisible sur le bateau au départ. *Correctif* : construire les enclos du bateau à partir de `state.habitats` (zoo évolutif) et non de `Hub.Zones`/`Levels`.

**B6. Missions « permanentes » rejouables toutes les heures (gemmes farmables) : S, moyen.** `MissionBoard.lua:203,225` : `Missions.renewClaimed` renouvelle TOUTES les missions réclamées, `p_discover` (200), `p_habitat` (250 + 1 gemme), `p_boss` (300 + 2 gemmes), `p_rare` (300 + 2 gemmes) comprises, toutes les heures (`REFRESH_DELAY = 3600`), immédiatement avec la Mule payante. Contredit « conditions permanentes ≠ missions temporaires » (§8). *Correctif* : ne renouveler que `kind == "daily"` (ou donner à chaque permanente une chaîne de paliers croissants).

**B7. Mission quotidienne impossible : S, moyen.** `Missions.lua:57` `d_tiger_run` (Tigre = Jungle). Tirée par rotation (`pickDaily`) quel que soit l'état du joueur. *Correctif* : filtrer le pool selon les îles ouvertes (`Access`), ou choisir un animal de la Savane.

**B8. Compteurs globaux : îles 3 à 5 déjà satisfaites : M, élevé (progression trop rapide).** `Progress.lua:523,527` : `Explorations` et `CoinsEarned` sont des totaux de profil, pas par île. Cibles : Savane 10, Jungle 40, Désert/Canyon violet/Neige 20 : après la Jungle (40) ces trois lignes sont vraies d'office. De plus `CapRunTargetsToLatentState` ramène à 1 les cibles « N courses de X m » (`ProgressionTables.lua:~185`) car seul le MEILLEUR résultat est gardé. Reste, pour les îles 3 à 5 : 2 à 4 espèces (plafonnées au catalogue), quelques seuils par course, 3 boss. Estimation : 40 explorations pour TOUT le jeu ; il est faisable d'avoir fini les 5 îles en quelques heures. *Correctif* : stocker une ligne de base à l'ouverture de l'île (`IslandBase = {Explorations, CoinsEarned}`) et compter la différence ; ou garder l'historique des courses (`Runs`) pour que les cibles > 1 fonctionnent.

**B9. Repli sur l'ancien zoo exploitable : S, moyen.** `Progress.lua:50` `zooOf` retombe sur `st.Zoo` (ancien `Zoo.lua`) si `ZooService` n'est pas prêt (échec de chargement du store du zoo). `Progress.collect` (L346-370) encaisse alors l'ancien revenu passif (jusqu'à 480 min × 6 à 15 pièces/min par habitat, jamais remis à zéro à la fin du repli) : des pièces créées à côté du vrai zoo, et des améliorations de l'ancien zoo qui ne sont jamais migrées (la migration `ZooSave.migrateLegacy`, `ZooService.lua:219`, ne s'applique qu'à un store VIDE). *Correctif* : supprimer le repli (afficher « zoo indisponible ») ou le désactiver.

**B10. Rappel de migration en cas de store vide : S, faible.** `ZooService.lua:215-219` : si la lecture renvoie « aucune valeur » pour un joueur qui avait déjà un zoo (écriture perdue), `migrateLegacy` re-verse `stored` de l'ancien zoo dans la caisse. Borné (une fois par perte). Marquer la migration (`data.ZooMigrated = true` dans le profil).

**B11. Limite de variantes : S, latent.** `Profile.MAX_VARIANTS = 128` (`Profile.lua:11`) pour 103 variantes aujourd'hui (31 espèces, 8 à 9 variantes pour 8 espèces seulement). Dès que 3 espèces de plus reçoivent leurs 9 variantes, `#data.Variants < MAX_VARIANTS` (`WildRushServer.server.lua:1114`) bloque silencieusement l'enregistrement : la collection est « pleine » sans message. Relever à 512 et tester `Variants.total() <= MAX`.

**B12. Écran de fin : pas de retour automatique ni d'information de revenus : S, moyen.** voir E2/E4. Le zoo accumule ~22 pièces/min mais la fin de course n'affiche pas « ton zoo a rapporté X ». `onRunEnded` pourrait envoyer `Cash` du zoo et un bouton « RETOUR AU ZOO » unique (et auto-retour après quelques secondes).

**B13. Mission « Acrobate » validée après reset : S, faible.** `Died = reason == ...` (`WildRushServer.server.lua:~1050`) : une fin « Respawn » (reset du personnage) n'est pas une mort, donc `NeedsAlive` est vrai. Ajouter `"Respawn"`, `"Left"`.

**B14. Libellé de carte : S, cosmétique.** `MapModel.nextStopTitle` produit « Prochain arrêt : Découverte 1 » (le nom + l'id) ; le commentaire prévoit « EXPLORATION 2 ».

---

## 4. Systèmes redondants à fusionner ou supprimer

1. **`Zoo.lua` (ancien zoo, 8 espèces, 3 niveaux) vs `Habitats`/`ZooService`** : encore instancié (`Progress.attach`), sérialisé (`data.Zoo`), mis à jour à chaque capture, et utilisé en repli (B9). Garder `migrateLegacy` seulement, supprimer `Zoo.deserialize/unlock/collect/handleUpgrade` côté serveur, la vue `Progress.view.Zoo` et le blob `Zoo` du profil.
2. **Deux interfaces de zoo** : panneau « MON ZOO » (`WildRushClient.client.lua:1042`, lignes par espèce + zones du bateau + ENCAISSER/AMÉLIORER) et `ZooUI`. Remote `ZooUpgrade`/`ZooCollect` doublonnent `ZooAction`. Garder `ZooUI`, le bouton ZOO l'ouvre directement.
3. **`Levels.lua` vs `ProgressionTables`/`Objectives`** : `Levels` (IslandSpecies, `VarietyThresholds = {[1] = 4}`, FamilyIncome, UnlockOrder, Visits) est mort sauf `penSlots`/`allPenSlots`. À supprimer, et `Progress.hubLayout` doit lire le zoo, pas `Levels`. `Visits` (`addVisit`) ne sert plus à rien.
4. **`Hub.Zones` (zones du bateau achetées avec des pièces) vs `Access` (îles ouvertes par les boss)** : deux déblocages parallèles et indépendants (on peut acheter la zone Désert du bateau sans la course). Arctic et Aquatic = coquilles vides (« BIENTÔT ») à 3 000 et 7 000 pièces. Fusionner : le bateau suit les îles ouvertes.
5. **Listes de déblocage multiples** : `ZoneUnlocked` (écrit en course), `ZonesReached` (idem), `UnlockedIslands`, `JungleUnlocked`, `HubZones`. `ZoneUnlocked`/`ZonesReached` sont en écriture seule (jamais lues par la logique). Garder `UnlockedIslands`.
6. **`Economy.CONFIG.Prices`, `CaptureReward`, `MaxCapturesPerRun`** : code mort (hors tests). `Catalog.ZooPerMin` : copié dans `AnimalConfig` (L130), jamais utilisé par le zoo (le vrai revenu est `Habitats.BaseIncome`). `Habitats.MAX_STORED_MINUTES = 480` : constante inutilisée qui contredit le vrai plafond (240 min).
7. **Monnaies et compteurs inutiles** : `Gems` (aucun puits), `XP` (jamais lue). Soit les brancher (XP → niveaux de joueur ? gemmes → cosmétiques/revive), soit les retirer (règle §14.5).

---

## 5. Économie : revenus et coûts chiffrés (joueur type)

Sondes Lune sur les modules purs (RNG fixe, billet 5, zoo complet et atteignable). « net/h » = revenus − dépenses d'entretien.

| Zoo | net/h |
|---|---|
| 4 habitats de départ, niveau 1 | ~1 340 |
| idem niveau 3 | ~6 830 |
| idem niveau 5 | ~12 450 |
| idem niveau 9 | ~7 080 |
| 20 espèces, niveau 1 | ~30 600 |
| 20 espèces, niveau 3 | ~50 400 |
| 20 espèces, niveau 9 | ~5 500 |

Coûts d'amélioration du niveau 2 au niveau 9 : Buffle/Zèbre 150, 530, 1 500, 4 200, 9 000, 18 000, 36 000, 75 000 (total 144 380) ; Girafe total 240 630 ; Éléphant total 433 130.
Hors ligne : au plus 240 min × taux (starter : 5 400 pièces).
Course (estimation) : ~450 pièces pour 1 000 m (distance 0,2/m plafonnée à 500, pièces ramassées, captures à 25 % si variante connue, missions en partie 50 pièces chacune). Jusqu'à 8 missions en partie par course (400 pièces).
Zones du bateau : 400 / 1 200 / 1 900 / 2 400 / 3 000 / 7 000 pièces. Boss : 100 à 400 pièces + bonus de première victoire (300 à 1 500).

Conclusions :
- Trop d'argent dès la première heure (B4) ; la valeur monétaire d'une course (~450) est faible par rapport au zoo passif, l'inverse de la demande du cahier.
- Risque de blocage : AUCUN par les pièces, la progression d'île ne dépend pas des pièces.
- Le revenu plafonne à ~50 000/h quelles que soient les améliorations (B3) : il n'y a pas de fin de partie économique.
- À mesurer en Studio : durée réelle d'une course à 1 000 m, pièces ramassées par course, nombre de captures par course.

---

## 6. Progression par îles (état réel)

| Ordre réel | Niveaux | Particularités |
|---|---|---|
| 1 Savane | 5 niveaux, 3 boss (Buffle Alpha, Éléphant ancestral, Lion ancestral) | cibles d'espèces plafonnées au catalogue (10) |
| 2 Jungle | 5 niveaux, 3 boss | 40 explorations (global) |
| 3 Canyon désertique | 5 niveaux | 4 espèces, 20 explorations (global : déjà vrai) |
| 4 Canyon violet | 5 niveaux | 3 espèces, 20 explorations (déjà vrai) |
| 5 Montagnes enneigées | 5 niveaux (copie des quotas du Désert) | 4 espèces |

Écart avec la référence (Savane, Jungle, Montagne, Neige, Antique) : voir E6. Les « étapes » (`Levels` historiques et `ProgressionTables`) sont distinctes des missions et affichées séparément (carte + tableau de fin de course). L'ordre des îles est fixe et suit les boss (pas de saut possible). Le « Zoo → progression globale » n'existe pas (E7).

---

## 7. Backlog priorisé

| P | Tâche | Taille | Fichiers | Modèle |
|---|---|---|---|---|
| 1 | B1 : reconstruction du bateau après chargement (boucle `while Dirty`, `HubEnter` sans sortie anticipée, construire après `Loaded`) | M | `WildRushServer.server.lua` (`refreshHub`, `enterHub`, `onPlayerAdded`, `HubEnterRemote`) | Sonnet |
| 1 | B2 : `Progress.push` + événement `habitat_upgrade` + `markHubDirty` après `ZooAction` | S | `WildRushServer.server.lua` L99, `ZooService.lua` | Haiku |
| 1 | B4/B3 : rééquilibrage du revenu du zoo (prix d'arrêt borné par le budget, croissance de l'attractivité, plafond/h, arrivées de départ divisées) + tests Lune de monotonie « niveau + 1 ≥ revenu » | L | `Habitats.lua`, `Visitors.lua`, `ZooData.lua`, `tests/economy.luau`, `tests/habitats.luau` | Opus |
| 1 | E2/B12 : bouton unique ZOO (sans panneau intermédiaire), auto-retour, résumé « ton zoo a rapporté X » sur l'écran de fin, « RETRY » → « REJOUER » | M | `WildRushClient.client.lua`, `ZooUI.lua` | Sonnet |
| 1 | B8 : compteurs par île (ligne de base à l'ouverture) ou historique `Runs` | M | `Progress.lua`, `Profile.lua`, `SaveMerge.lua`, `ProgressionTables.lua`, tests | Sonnet |
| 2 | B5 : bateau construit depuis `state.habitats` (toutes les espèces capturées) | M | `Progress.lua` (`hubLayout`), `Hub.lua`, `BoatFactory.lua` | Sonnet |
| 2 | B6 : ne renouveler que les missions quotidiennes ; paliers pour les permanentes | S | `MissionBoard.lua`, `Missions.lua`, tests | Haiku |
| 2 | B7 : pool des quotidiennes filtré selon les îles ouvertes | S | `Missions.lua`, `MissionBoard.lua` | Haiku |
| 2 | B9 : retirer le repli sur l'ancien zoo ; message « zoo indisponible » | S | `Progress.lua` | Haiku |
| 2 | Fusion des deux interfaces du zoo, suppression de `ZooUpgrade`/`ZooCollect` | M | `WildRushClient.client.lua`, `WildRushServer.server.lua` | Sonnet |
| 2 | Supprimer `Zoo.lua` (garder la migration), `Levels.lua` (sauf utilitaire), `Economy.Prices`, `ZoneUnlocked`/`ZonesReached`, `Visits` | M | `Zoo.lua`, `Levels.lua`, `Progress.lua`, `Profile.lua`, `SaveMerge.lua`, tests | Sonnet |
| 2 | Revenu réel affiché : taux mesuré (pièces/min), plafond hors ligne (4 h), « pendant ton absence : +N » | M | `ZooStats.lua`, `ZooUIModel.lua`, `ZooUI.lua`, `ZooService.lua` | Sonnet |
| 2 | Décider du sort des gemmes et de l'XP (puits ou suppression) | S (décision) puis M | `Economy.lua`, `MissionBoard`, `Progress.lua`, client | Opus (décision) |
| 3 | E1 : zoo 3D explorable : rendre `ZooLayout` (allées, décors) sur un terrain marchable + visiteurs légers animés à partir des `samples` du serveur | L | `BoatFactory.lua` (ou nouveau `ZooWorld`), `ZooService.lua` (envoi des `samples`), client | Opus |
| 3 | E3 : apparence des 9 niveaux d'habitat (9 variantes visuelles ou teintes/éléments procéduraux) | M à L | `Assets.lua`, `BoatFactory.lua` | Sonnet |
| 3 | E6 : décision sur l'ordre des îles (Montagne, Neige, Antique vs Désert, Canyon violet) puis alignement de `GameConfig.Zones`, `ProgressionTables`, `Hub`, `ZooData`, `Dex` | L | tous les fichiers de données d'îles | Opus (décision), Sonnet (exécution) |
| 3 | E7/E8 : conditions de zoo dans la progression (type d'objectif `HabitatLevels`), améliorations liées à l'île, carte globale des 5 îles avec conditions | M | `Objectives.lua`, `ProgressionTables.lua`, `MapUI.lua`, `MapModel.lua` | Sonnet |
| 3 | E9 : collection par île, nombre d'exemplaires (nouveau champ `CaptureCounts`), stats | M | `Profile.lua`, `SaveMerge.lua`, client collection | Sonnet |
| 3 | B11 : `MAX_VARIANTS` à 512 + test de cohérence | S | `Profile.lua`, `SaveMerge.lua`, tests | Haiku |
| 3 | B10 : marqueur `ZooMigrated` | S | `ZooService.lua`, `Profile.lua` | Haiku |
| 3 | B13, B14 : corrections mineures | S | `WildRushServer.server.lua`, `MapModel.lua` | Haiku |

---

## 8. Non testable hors Studio

- Chargement réel des assets (`InsertService:LoadAsset` du bateau, des enclos, des visiteurs) et durée de construction du bateau (courses critiques B1) ; repli procédural quand l'asset est privé.
- Ordre d'arrivée des RemoteEvents `Loaded`, `Hub`, `Progress` par rapport à la connexion du client au démarrage (aucune poignée de main : le client ne redemande pas l'état).
- Caméra du hub (`hubMode`, vue du dessus), marche sur le pont, collision des modèles d'enclos, alignement des enclos avec les emplacements du modèle de bateau.
- Rendu de `ZooUI` sur PC et mobile (tailles, défilement, boutons), lisibilité des textes à 3 lignes.
- Débit réel de revenus en jeu : durée d'une course, nombre de pièces et de captures par course, rythme de progression des îles.
- DataStore / MemoryStore réels : verrou de session, `UpdateAsync` concurrent, échec de lecture du store du zoo (chemin B9), `BindToClose` en 30 s.
- Achats Robux (Double pièces du zoo, renommage), `ProcessReceipt`.
- Combat de boss, réglage de difficulté.
