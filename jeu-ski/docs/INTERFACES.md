# Interfaces entre systèmes (à compléter par les sessions responsables)

Chaque session remplit sa section dès qu'un système est exposé : nom, objectif, fonctions/événements, paramètres, retours, dépendances, permissions, état des tests, problèmes connus.

## PlayerData (Technique) — code écrit, testé sous Lune (cœur), colle Roblox non testée en Studio
Objectif : seul accès au DataStore des joueurs. Fichiers : `src/ServerScriptService/PlayerData/` (`init.luau` = service, `PlayerDataCore.luau` = logique pure testée, `Schema.luau` = forme + migrations, `MockDataStore.luau`, `DataStoreAdapter.luau`).
Stockage : DataStore `SkiPlayerData`, portée `v1`, clé `u_<UserId>`, enregistrement `{ version, data, lock = { job, session, at }, savedAt }`. Verrou de session dans l'enregistrement (UpdateAsync atomique), périmé après 180 s sans rafraîchissement ; sauvegarde auto toutes les 60 s (rafraîchit le verrou) ; 5 tentatives avec attente 1/2/4/8 s ; libération au départ et à la fermeture (BindToClose, 25 s max).
Sections de `data` : `wallet` (protégée), `economy` (protégée), `inventory`, `equipped`, `progression`, `stats`, `settings`, `receipts`, `meta`. Ajouter une section = modifier `Schema.default` (+ migration si la forme d'une section existante change) : demande à la session Technique.

| Fonction (serveur) | Retour | Notes |
|---|---|---|
| `PlayerData.waitForProfile(player, timeout?)` | `boolean` | attend le chargement (30 s par défaut) |
| `PlayerData.isLoaded(player)` | `boolean` | faux pendant/après la libération |
| `PlayerData.get(player, section?)` | copie de la section ou `nil` | lecture seule : modifier la copie n'a aucun effet |
| `PlayerData.update(player, section, mutator)` | `ok, résultat \| erreur` | `mutator(sectionTable)` sans yield ; refusé pour `wallet`/`economy` ; refusé si non chargé ou en libération |
| `PlayerData.saveNow(player)` | statut | après un achat ; `coalesced` si une écriture est déjà en cours (fusionnée) |
| `PlayerData.publicSnapshot(player)` | table | vue client (sans journal ni reçus) |
| `PlayerData.languageOf(player)` | code langue | réglage joueur sinon langue du compte |
| `PlayerData.claimWalletCapability()` / `updateProtected(cap, …)` | — | **réservé à Economy** (capacité remise une seule fois, 2e appel = erreur) |
| Signaux `Loaded(player)`, `Releasing(player)`, `Changed(player, section)` | — | `Releasing` = dernier moment pour écrire avant la sauvegarde finale |

Statuts : `ok`, `locked` (autre serveur actif → joueur expulsé avec message localisé), `error` (store en panne après réessais → expulsion), `future_version` (données plus récentes que le serveur → expulsion, données intactes), `lost` (verrou repris ailleurs → expulsion, écriture refusée), `coalesced`, `not_loaded`, `too_large` (> 4 Mo, écriture refusée).
Studio sans accès API : repli automatique sur `MockDataStore` (avertissement, rien n'est sauvegardé).
Tests : `tests/playerdata.luau` (27 cas : réessais, verrou, déconnexion brutale + zombie, doubles écritures entrelacées, réentrance, libération pendant écriture, migration v1→v3, version future, sections protégées, taille, auto-save, fermeture).
Problèmes connus : un échec de la sauvegarde finale (DataStore en panne > 3 × 5 tentatives) perd les modifications depuis la dernière sauvegarde auto (≤ 60 s).

## Economy — service socle (Technique), valeurs Économie ; cœur testé sous Lune
Objectif : SEUL point de modification des pièces (`coins`), jetons (`tokens`) et XP (`xp`). Fichiers : `src/ServerScriptService/Economy/` (`init.luau`, `EconomyCore.luau`, `ReasonTable.luau`). Valeurs : `Config/Economy.luau`, `Config/Rewards.luau` (`Activities` et `ExemptActivities` dérivés de `Rewards.Model`), `Config/Products.luau`.

| Fonction (serveur) | Retour | Notes |
|---|---|---|
| `Economy.grant(player, reason, amounts, opts?)` | `{ ok, granted, requested, truncated, duplicate, err? }` | `reason` = clé de `Rewards.Activities`, `Rewards.ExemptActivities` ou `Economy.SystemReasons` (`purchase`, `refund`, `season_reward`, `admin_test` Studio seulement) ; `amounts = { coins?, tokens?, xp? }` entiers ≥ 0 calculés par le serveur (pour les activités : `Progression.reportActivity`, qui applique anti-répétition, plafond souple, premières fois et durée minimale via `Payout`) ; `opts.txId` (≤ 64 car.) rend l'appel idempotent |
| `Economy.spend(player, reason, amounts, opts?)` | `ok, err?` | tout ou rien ; `reason` ∈ `Economy.SpendReasons` |
| `Economy.getBalance(player)` / `getJournal(player)` | copie du wallet / transactions de la session | 30 dernières persistées dans `data.economy.journal` |

Règles appliquées par Economy : plafond par versement = max de la fourchette × `MaxMultiplier` (sinon `over_grant_cap`) ; valeur non prévue pour la raison → `currency_not_allowed` ; plafond dur journalier UTC `DailyCaps` (dérivé de `AntiFarm`, persisté) → versement tronqué (`truncated = true`) ; `ExemptActivities` et raisons système exemptées hors plafond journalier ; `MaxBalance` : activité tronquée, achat/remboursement refusé en bloc (`over_max_balance`, pour que ProcessReceipt ne consomme pas le reçu). Le plafond SOUPLE n'est pas appliqué ici (Payout) : `Config.Economy.DailySoftCaps` doit rester absent pour éviter une double réduction (vérifié par `tests/economy.luau`). Erreurs : `not_loaded`, `unknown_reason`, `invalid_amount`, `currency_not_allowed`, `over_grant_cap`, `over_max_balance`, `studio_only`, `insufficient_funds`, `write_failed`.
Événement client : remote `WalletChanged(wallet, delta, reason)`. Réputation : tenue par Progression (section `progression`), pas par Economy.
Tests : `tests/economy.luau` (mécanique sur valeurs figées `tests/lib/econ_fixture.luau` + cas sur la Config réelle), `tests/qa_extra.luau`, `tests/config.luau`.

## Remotes (Technique) — code écrit, validation testée sous Lune
Déclaration unique : `src/ReplicatedStorage/Remotes/Definitions.luau` (`Names` + `Definitions` : kind, direction c2s/s2c, `rate = { max, per }`, schéma `args`). Instances créées par le serveur sous `ReplicatedStorage.Remotes`. Client : `require(ReplicatedStorage.Remotes.Client).get(Names.X)`.
Serveur (`ServerScriptService.RemoteRouter`) : `on(name, fn(player, ...))` (RemoteEvent c2s), `onInvoke(name, fn)` (RemoteFunction c2s), `fire(name, player, ...)`, `fireAll(name, ...)`, `stats()`. Chaque appel client passe par : limiteur à jetons (par joueur × remote) → validation stricte (types, bornes, NaN/infini, longueur, UTF-8, liste autorisée, argument en trop refusé) → gestionnaire isolé par `pcall`. Une remote s2c appelée par un client est vidée et comptée comme infraction. Infractions → `AntiExploit.flag`.
Remotes actuelles (source : `Remotes/Definitions.luau`) — s2c : `DataReady`, `WalletChanged`, `Notify`, `MissionsUpdated`, `ProgressionChanged` (Économie), `InventoryChanged`, `SeasonChanged` (Boutique), `LiftRide`, `LiftEnd` (Montagne), `PositionCorrected` (AntiExploit) ; c2s : `RequestProfile`, `ClaimMission`, `RequestMissions` (Économie), `SeasonPreview`, `PurchaseHistory` (Functions), `ClientPerfReport`, `SetLanguage`, `SetSetting`, `SetTutorialState` (PlayerSettings), `ShopBuyItem`, `EquipItem`, `UnequipSlot`, `SaveOutfit`, `ApplyOutfit`, `PromptPurchase`, `SeasonClaim` (Boutique). Ajouter une remote : proposer la définition à l'agent central ; la session Technique l'intègre. Jamais de montant ni de résultat décidé par le client.

## PlayerSettings (Technique, pour l'Interface) — logique testée sous Lune (`tests/settings.luau`), colle non testée en Studio
Remotes c2s : `SetSetting(key: string ≤ 24, n: number 0..4)` (20 / 10 s) → `SettingsCore.decode(Config.UI.Settings.Spec, key, n)` (toggle 0/1, choix = indice 1..n, curseur dans [min, max] arrondi au pas ; clé inconnue refusée) → `data.settings[key] = valeur`. `SetTutorialState(status ∈ new|active|done|skipped, index entier 1..12)` (20 / 30 s) → `data.progression.tutorial = { status, index }` (borne = nombre d'étapes de `Config.UI.Tutorial.Steps` si présent). Lecture côté client : `snapshot.settings` / `snapshot.progression.tutorial` de `DataReady` / `RequestProfile`. Tant que `Config.UI` (branche Interface) n'est pas fusionné, `SetSetting` est refusé (journalisé) ; `SetTutorialState` fonctionne.

## AntiExploit (Technique) — logique testée sous Lune, boucle Roblox non testée en Studio
`AntiExploit.flag(player, kind, detail)` (`invalidArgs` | `rateLimited` | `movement`) ; `AntiExploit.allowMovement(player, seconds)` à appeler avant toute téléportation légitime (remontées, réapparition, départ de course, `GlisseRestart`) ; `stats()`.
Échantillonnage serveur toutes les 0,5 s : vitesse horizontale, montée, téléportation (`Config.Limits.Movement`). Limite horizontale :
- en glisse (attribut de personnage `GlisseDiscipline` ≠ `"none"`, posé par le serveur Glisse) : `GlisseConfig.world.maxSpeed` (vitesse plafond du modèle, lue à l'init dans `ReplicatedStorage.Modules.Glisse.GlisseConfig` ; repli `GlideFallbackSpeed` si absent) × `Tolerance` (1,25) — aucune marge fixe à maintenir : changer `maxSpeed` suffit ;
- hors glisse (marche, gares) : `MaxHorizontalSpeed` (40) × `Tolerance`.
Joueur assis sur un siège tagué `TrustedSeat` (remontées) : contrôle suspendu ; autres sièges : contrôlés. 2 échantillons suspects consécutifs → le serveur remet le personnage à la dernière position valide ET envoie la remote s2c **`PositionCorrected(cframe: CFrame, reason: "speed"|"upward"|"teleport")`** : le client (propriétaire de la position en glisse) DOIT réinitialiser son contrôleur à `cframe` avec vitesse nulle, sinon il réécrit l'ancienne position. Expulsion au seuil de points seulement pour abus de remotes (`KickOnMovement = false`).

## Analytics / perf (Technique)
`Analytics.snapshot()` : joueurs, FPS serveur (p10/p50/p90), mémoire, budget DataStore, FPS/ping clients (remote `ClientPerfReport` toutes les 30 s), compteurs remotes/anti-triche/profils. Imprimé dans la console serveur toutes les 60 s. `Analytics.registerProvider(name, fn)` pour ajouter un compteur. Rapport CPU sous Lune : `docs/PERF.md`.

## Boutique (session Boutique) — code écrit, logique testée sous Lune, colle Roblox NON testée en Studio
Fichiers : `src/ServerScriptService/Boutique/` (`init`, `InventoryService`, `ShopService`, `GamePassService`, `DeveloperProductService`, `SeasonPassService`, `HistoryService` + cœurs purs `InventoryCore`, `ShopCore`, `GamePassCore`, `ReceiptCore`, `SeasonCore`, `PurchaseHistory`). Config : `Items` (catalogue), `Products`, `Season`, `Shop`. Rien en vente (`id=0`, `onSale=false`). Détails : `docs/BOUTIQUE.md`, `docs/PRODUITS-ROBUX.md`.
| Fonction (serveur, via `Boutique.<Service>`) | Retour / notes |
|---|---|
| `Inventory.grant(player, itemId)` / `grantMany(player, ids)` | `ok, "added"\|"owned"\|err` ; idempotent ; pour récompenses de succès/missions (objets `source="reward"`) |
| `Inventory.owns(player, itemId)` | `true/false/nil` (nil = profil non chargé) |
| `Inventory.equip/unequip/saveOutfit/applyOutfit` | `ok, err?` |
| `Inventory.loadout(player, "ski"\|"snowboard")` | `{ [clé] = itemId }` pour Glisse/rendu (compatibilité par discipline) |
| `Shop.buy(player, itemId)` | `ok, err?, price?` (pièces via `Economy.spend "shop_item"`) |
| `GamePasses.owns(player, key)` / `multiplier(player, "xp"\|"coins", activité)` (roam seulement) | possession vérifiée serveur ; multiplicateur à passer à `Economy.rewardFor` |
| `Season.onActivity(player, activityKey)` | points de saison (plafond jour) ; à appeler après chaque activité récompensée |
| `Season.preview/claim` | aperçu des deux pistes ; récupération (accorder puis marquer, txId idempotent) |
Remotes ajoutées à `Definitions` : `ShopBuyItem`, `EquipItem`, `UnequipSlot`, `SaveOutfit`, `ApplyOutfit`, `PromptPurchase`, `SeasonClaim`, `SeasonPreview`, `PurchaseHistory` (c2s), `InventoryChanged`, `SeasonChanged` (s2c).
Modifications hors périmètre à valider par Technique/Économie : `Main.server.luau` (démarrage Boutique), `Definitions.luau` (remotes), `Config/Economy.luau` (raison `season_reward`), `Config/Locale.luau` (clés boutique), `tests/config.luau` et `tests/economy.luau` (plus gros pack dérivé de la config au lieu de 75000).
Tests : `tests/shop.luau` (24 cas), `tests/receipts.luau` (15 cas ProcessReceipt, sur un produit de pièces de test local : aucun pack de pièces n'existe en config : réussi, annulé, interrompu, déconnexion, reconnexion, répété, concurrent, réponse perdue, coalesced, refus, pack, saison, élagage).
Limites connues : `ProcessReceipt` suppose que `PlayerData.update` et `Economy.grant` ne yieldent pas (vrai dans le code actuel) ; non testé avec le vrai MarketplaceService ; `progression.outfits`/`.season` partagent la section `progression`.

## Progression et Missions (Économie) — code écrit et branché, logique testée sous Lune, glue Roblox non testée en Studio
Valeurs (Économie) : `src/ReplicatedStorage/Config/{Rewards,Economy,Progression,Prices,Missions}.luau`. `Rewards.Model` = modèle détaillé ; `Rewards.Activities` et `Rewards.ExemptActivities` en sont DÉRIVÉS (jamais édités à la main). Fichiers : `src/ServerScriptService/Progression/` (`init`, `Payout` pur, `ProgressionCore` pur), `src/ServerScriptService/Missions/` (`init`, `MissionsCore` pur). Données : section `progression` de PlayerData (`reputation`, `mastery`, `rewardedMilestones`, `unlocks`, `af` anti-farm, `missions`) ; le total d'XP reste `wallet.xp` (Economy).

| Fonction (serveur uniquement) | Retour | Notes |
|---|---|---|
| `Progression.reportActivity(player, req)` | `{ ok, granted?, detail?, duplicate?, err? }` | `req = { activity, difficulty 0..1, factor 0..1, result "finish"\|"podium"\|"win", content (≤64 car.), durationSec, discipline?, txId? }`. Appelé par Compétitions avec des valeurs MESURÉES PAR LE SERVEUR (place, score, durée). Applique anti-répétition, plafond souple, premières fois, puis `Economy.grant(player, activity, …)` |
| `Progression.completeTutorial(player)` | résultat de grant | `onboarding`, idempotent (`txId = onboarding:<userId>`) |
| `Progression.payProEntry(player, activity)` | `ok, err?` | droit d'inscription pro (`Economy.spend` `competition_entry`), licence `pro` requise |
| `Progression.hasLicense(player, id)` / `summary(player)` | bool / `{ level, rank, reputation, reputationTier, licenses }` | niveau dérivé de `wallet.xp` |
| `Missions.report(player, event, payload)` | ids passés à « prêt » | événements : `descent_finished`, `race_finished`, `slalom_finished`, `freestyle_scored`, `battle_finished`, `poi_discovered`, `lift_ridden`, `trick_landed` (+ `level_reached`, `rank_reached`, `reputation_gained` émis par Progression). Payload ex. `{ place, difficulty, discipline, trackId, score, win, night, distance }` |

Remotes : `ClaimMission(id: string) -> ok, raison` et `RequestMissions() -> vue` (c2s, limitées, argument unique validé) ; `MissionsUpdated(vue)` et `ProgressionChanged(résumé)` (s2c). Le client ne transmet jamais de montant ni de progression : la récompense est lue dans `Config.Missions`, versée par `Economy.grant` avec un `txId` (`mission:<id>:<jour>:<userId>`), annulée proprement si le versement échoue.
Raisons Economy ajoutées (dérivées de `Rewards`) : `descent`, `slalom`, `freestyle`, `battle` (+ alias `descent_small`), `mission_daily`, `mission_weekly` (comptées dans les plafonds) ; `mission_career`, `mission_sponsor`, `mastery`, `onboarding` (exemptées des plafonds journaliers via `Rewards.ExemptActivities`, `ReasonTable` étendu). Plafonds `DailyCaps` coins/tokens dérivés de `Economy.AntiFarm`.
Tests : `tests/economy.test.luau` (353), `tests/services.test.luau` (61), simulateur `tools/simulate_economy.luau`. Limites : missions quotidiennes/hebdomadaires prêtes mais non réclamées perdues au changement de jour/semaine ; aucune interface client (session Interface) ; appels réels de Compétitions à brancher.

## Physique/Contrôles (Gameplay)  — à définir
## Tracks/Records (Environnement + Compétitions) — à définir

## Compétitions : courses, batailles de neige, événements (session Compétitions) — Phase A : logique pure testée sous Lune, colle Roblox NON écrite
Config : `src/ReplicatedStorage/Config/Competitions.luau` (seuils de règles uniquement ; aucun montant : les montants restent dans `Config/Rewards`). Cœurs purs sans `require` Roblox, dépendances injectées (`geo`, `plausibility`, `validator`, `pool`, `ballistics`, `zonesModule`, `matchmaker`) : `src/ServerScriptService/Competitions/` (`Geometry`, `TrackValidator`, `RaceCore`, `RaceRewards`, `Records`), `src/ServerScriptService/SnowBattle/` (`BattleCore`, `ProjectilePool`, `Ballistics`, `ZoneControl`, `Matchmaker`, `BattleRewards`), `src/ServerScriptService/Events/EventSchedule`.

**Courses (RaceCore).** Phases `lobby → countdown → running → closed`. Modes : `classic`, `slalom` (portes), `time_trial` (solo), `cross` (tours). Le service alimente `race:sample(key, pos, t)` avec la position SERVEUR du personnage et l'horloge SERVEUR ; le client n'envoie ni temps ni position. Contrôles : ordre des points de contrôle (un raccourci empêche l'arrivée), vraisemblance via `AntiExploit/Plausibility`, trous d'échantillonnage, borne physique de temps (`TrackValidator.minTime`), faux départ (+pénalité), portes manquées (+pénalité, DQ au-delà de `MaxMissedGates`). Temps interpolé au franchissement (indépendant de la fréquence d'échantillonnage). `race:reposition(key,pos,t)` après une réapparition légitime. Résultats `race:results()` : `{ key, rank, status finished|dnf|dq, time, rawTime, penalty, reason, splits }` (égalités = même rang).
Données de piste attendues dans `Config/Tracks.List[i].race` (session Montagne) : `{ start={X,Y,Z}, checkpoints={ {pos, radius?} }, finish={pos, radius?}, gates={ {a={X,Z}, b={X,Z}, y?} }, laps?, parTime={fast,slow}? }`. `TrackValidator.validate/modesFor` indiquent les modes jouables (la piste `test_slope` n'a pas de section `race` : aucun mode tant que Montagne ne la fournit pas).
Récompenses : `RaceRewards.plan(results, opts)` renvoie `{ key, rewardKey, quality, txId }` ; le service appelle `Economy.rewardFor(rewardKey, quality, mult)` puis `Economy.grant(player, rewardKey, amounts, { txId = "race:<raceId>:<key>" })`. Clés utilisées : `race`, `slalom`, `battle` ; le résultat (`result` = `finish|podium|win`) est fourni séparément : le plan est à raccorder au nouveau contrat Économie/Progression (`Progression.reportActivity`, base + bonus de performance), PAS encore fait. `RaceCore.new` accepte `glideMax` (GlisseConfig.world.maxSpeed) pour la plausibilité et la borne de temps. Anti-farm : qualité solo plafonnée, délai par piste/mode, podium seulement si ≥ 3 arrivants. À ajouter côté Économie si souhaité : clés dédiées `cross`, `time_trial`. À faire par le service avant `Progression.reportActivity` : `repeatMultiplier` et `minRunSeconds` (message de l'agent central, non encore appliqué).
Records : `Records.submit(book, trackId, mode, time, now)` → `{ isPersonalBest, isDayBest, isWeekBest }` ; `book` à stocker dans `PlayerData` section `stats` clé `records` (via `PlayerData.update`) ; classements jour/semaine en mémoire (`newRegistry`), globaux = service Leaderboards.
Remotes à proposer à l'agent central (non ajoutées à `Definitions.luau`) : c2s `RaceJoin(trackId:string, mode:enum)`, `RaceLeave()`, `BattleJoin(mode:enum)`, `BattleLeave()`, `ThrowSnowball(dir:Vector3 maxMagnitude 1.5, charge:number 0..1)` (rate ≈ 3/s) ; s2c `RaceState`, `RaceResult`, `BattleState`, `BattleEvent`, `EventAnnounce(id, startAt UTC, kind, secondsLeft?)`.

**Batailles (BattleCore).** Modes `ffa`, `teams`, `fort_capture`, `koth`. Serveur-autoritatif : origine du tir = position serveur du joueur, vitesse/dégâts/touches/éliminations décidés ici. Projectiles poolés (`Pool.Size`, plafond par joueur), trajectoire `Ballistics` (gravité + amortissement, sous-pas 1/60 s, collision segment-sphère donc pas d'effet tunnel), dégâts modérés décroissants avec la distance, munitions régénérées (même règles pour tous, aucune arme payante), réapparition `Respawn.Delay` + protection (levée par un tir), tirs amis désactivés, plafond de points par victime. Les clients rejouent la trajectoire depuis l'événement `throw` (origine, vitesse) : aucune réplication par frame. Le service appelle `setPosition` puis `update(now)` à chaque Heartbeat et `throw(key, dir, charge, now)` depuis la remote. `Ballistics.solveAim` sert aux PNJ. Matchmaking par niveau optionnel (`Config.Competitions.Matchmaking.Enabled`, désactivé). Récompenses : `BattleRewards.plan` (conditions anti-AFK ; clés `battle`, `battle_win` ; `txId = "battle:<matchId>:<key>"`).

**Événements automatiques (EventSchedule).** Horloge UTC unique (`os.time()`/`GetServerTimeNow()`) : tous les serveurs calculent les mêmes occurrences sans MessagingService. Schéma proposé pour `Config/Events.Schedule` (l'ancien `Rotation` reste accepté) : `{ id, activity={type="race",trackId,mode}|{type="battle",mode}, recurrence={type="interval",everyMinutes,offsetMinutes?}|{type="daily",at={"HH:MM"}}|{type="weekly",days={1..7},at={...}}|{type="once",at=utc}, durationMinutes, rewardKey?, multiplier?, announceMinutes?, group?, enabled?, validFrom?, validUntil? }`. `newScheduler(defs, Config.Competitions.EventRuntime):tick(now)` → actions uniques `announce|countdown|start|end|skipped` (annonces 10/5/1 min, décompte 10..1 s, démarrage tardif toléré, un seul événement par `group`). `upcoming` alimente l'écran de calendrier.

Tests : `tests/race.luau` (23), `tests/records.luau` (10), `tests/battle.luau` (19), `tests/events_matchmaking.luau` (15), Lune, tous verts ; stylua/selene/rojo verts.
Checklist Studio (non testé) : (1) échantillonnage serveur des positions à 4-10 Hz sans lag pour 12 coureurs ; (2) calage de `MaxHorizontalSpeed` avec la glisse réelle (faux DQ) ; (3) rayons de contrôle et portes sur la vraie piste ; (4) réapparition après chute + `AntiExploit.allowMovement` + `race:reposition` ; (5) affichage client de la trajectoire des boules (parts poolées) et cohérence avec le serveur ; (6) touche à latence 100-200 ms (pas de compensation de latence) ; (7) forts/colline : rayons et hauteur ; (8) compte à rebours client synchronisé sur `GetServerTimeNow` ; (9) charge à 40 joueurs.
Risques connus : pas de compensation de latence pour les touches ; une position d'échantillon suppose un personnage non téléporté ; `Progression.reportActivity` pas encore branché ; service Roblox (init, remotes, UI) à écrire en Phase B.

## Interface (HUD, menu, carte, tutoriel, paramètres) — code écrit, modèles testés sous Lune, vues Roblox NON testées en Studio
Fichiers : modèles purs `src/ReplicatedStorage/Shared/UI/` (Text, Layout, Platform, Settings, Menu, Hud, Tutorial, MapModel — sans require entre eux, config injectée), vues `src/StarterPlayer/StarterPlayerScripts/UIController/` (+ `UIBootstrap.client.luau`), config `src/ReplicatedStorage/Config/UI.luau`, `MapLayout.luau`, textes `LocaleUI.luau` (fusionnés dans `Locale.Strings` via `Locale.merge`). Tests : `tests/ui_models.luau`, `tests/ui_locale.luau`.
API client (`require(script.Parent.UIController)`) : `Hud.setMode/setSpeed/setDiscipline/startTimer/stopTimer/resetTimer/setScore/setRank/setCheckpoint/setVisible`, `registerScreen(id, renderer(container, ctx))` (déclare aussi le service requis), `registerService(name)`, `notifyAction("turn"|"brake"|"jump"|"start_run"…)`, `openMenu/closeMenu`, `getSetting(key)`, `onSettingChanged:connect(key, value)`. Les réglages sont aussi publiés en attributs du joueur local : `Ski_CameraSensitivity`, `Ski_Assist`, `Ski_ReduceEffects`, `Ski_ReduceCameraMotion`, `Ski_Quality`, `Ski_ParticleScale`, `Ski_Discipline` ; volumes = SoundGroups `Music/Effects/Ambience/Voice/Announcer` de SoundService.
Écrans sans service = « bientôt », sans action : play, equipment, shop, missions, events, season, leaderboards (services `play`, `equipment`, `shop`, `missions`, `events`, `season`, `leaderboards`). Carte : `Config.MapLayout` — **schéma de la session Interface (décision centrale 2026-12-14) ; les données (tracés, remontées, lieux, zones) sont fournies par Montagne dans ce même fichier**, zones découvertes lues dans `snapshot.progression.discovered`.
**Remotes de persistance — FAIT par Technique (service `PlayerSettings`, voir section PlayerSettings ; la clé est validée contre `UI.Settings.Spec` côté serveur au lieu d'une liste recopiée dans le schéma) :**
`SetSetting` c2s Event `rate {max=20, per=10}` args `{string maxLen 24 enum = UI.Settings.Order}, {number min 0 max 4}` → serveur : `Settings.decode(cfg, key, n)` (module partagé) puis `PlayerData.update(player, "settings", …)` ; `SetTutorialState` c2s Event `rate {max=20, per=30}` args `{string enum {"new","active","done","skipped"}}, {number min 1 max 12 integer}` → `progression.tutorial = {status, index}`. Aucune valeur économique n'y transite.
Non testé Studio : tout le rendu (HUD, menu, carte, réglages, tutoriel), navigation manette, tactile, ButtonStart (peut être réservé par Roblox sur console), qualité de rendu `settings().Rendering`.
## Tracks (Montagne) — proposé, session `claude/ski-montagne` (code écrit, tests Lune écrits, non testé dans Studio)

Objectif : décrire chaque piste en données (une source de vérité), la valider, générer son terrain. Aucune valeur économique ici.

**Fichiers** : `Config/Tracks/init.luau` (registre : `Tracks.get(id)`, `Tracks.list(includeDev)`), `Config/Tracks/<id>.luau` (une piste), `Shared/TrackKit.luau` (géométrie + validation, module pur), `ServerScriptService/Tracks/TrackBuilder.luau` (`TrackBuilder.build(id)`) et `TrackBootstrap.server.luau`. Décision Technique : dossier `ServerScriptService/Tracks` conservé (mappé par `src/ServerScriptService`).

**Schéma d'une piste** (unités : studs ; `s` = distance le long de l'axe, 0 à la ligne de départ ; latéral > 0 = droite dans le sens de la descente) :
| Champ | Type | Sens |
|---|---|---|
| `id`, `name`, `nameKey` | string | identifiant interne stable, nom fr de repli, clé `Config/Locale` |
| `difficulty` | `green`/`blue`/`red`/`black`/`freeride` | couleur et classement |
| `length`, `drop`, `avgTimeSec` | number | longueur départ→arrivée, dénivelé, temps moyen visé ; `length`/`drop` validés contre la géométrie (2 %) |
| `trace` | `{x,y,z}[]` | points de contrôle de l'axe (spline Catmull-Rom) ; apron avant le départ, run-out après l'arrivée |
| `start`, `finish` | `{pointIndex, halfWidth}` | point de `trace` qui sert de ligne, largeur de la porte |
| `checkpoints` | `{id, s, halfWidth}[]` | ordre obligatoire, `s` croissant, espacement >= `minCheckpointGap` |
| `bounds` | `{pisteHalfWidth, playableHalfWidth, sideBank, ridgeHeight, ridgeRamp, outOfBounds}` | piste, limite jouable, crête infranchissable |
| `features` | `{id, kind="bump"/"tabletop", s, ...}[]` | reliefs ; ligne de contournement imposée |
| `zones` | `{id, kind="deepSnow", s0, s1, lat0, lat1, depth, intensity, roughness}[]` | zones à comportement spécial lues par la Glisse |
| `objectives`, `medals` | listes | objectifs (ids pour Missions/Compétitions) ; seuils de médailles en secondes |
| `reward` | `{key}` | clé dans `Config/Rewards` (Économie) ; versement par `Economy.grant` |
| `devOnly`, `loadAtStart`, `seed` | | exclue des builds joueur ; chargée au démarrage ; graine du décor/bruit |

**API `TrackKit`** (pure, utilisable client et serveur) : `prepare(track, step?)` → `Prepared` ; `project(prep, x, z)` → `{s, y, dist, lateral, ...}` ; `pointAt(prep, s)` ; `worldPoint(prep, s, lateral)` ; `isInside(prep, x, z)` (limites, à appeler côté serveur pour hors-limites) ; `zoneAt(track, s, lateral)` ; `heightAt(prep, x, z)` → `(hauteur, matériau)` ; `validate(track)` → liste d'erreurs vide si OK.
**Portes** : parts taguées `TrackGate` dans `Workspace.Tracks.<id>.Markers`, attributs `TrackId`, `Kind` (`start`/`checkpoint`/`finish`), `Index`, `CheckpointId`. Elles servent au signalement ; **le serveur décide** (position joueur vs `TrackKit.project`, jamais un Touched seul). Point d'apparition : part taguée `TrackSpawn`.
**Hors-limites** : le serveur de Compétitions renvoie le joueur au dernier point de contrôle validé si `isInside` est faux plus de 2 s.
**Demandes aux autres sessions** : Économie : clé `Rewards.DESCENTE_PETITE` (indicatif CDC 40-70). Technique : fait (`StreamingEnabled = true`, `Config/Tracks` chargé, schéma adopté tel quel ; remotes `LiftRide`/`LiftEnd` déclarées dans `Remotes/Definitions`). Glisse : lit `zones` (intensité de la neige profonde) et la hauteur réelle par raycast, pas par `heightAt`.
**Problèmes connus** : voir `PLAN-STATION.md` §9.

## Lifts / Village / Signalétique (Montagne) — Phase B, code écrit et testé sous Lune (logique pure), NON testé dans Studio

**Remontées** : `Config/Lifts.luau` (`Lifts.get(id)`, `Lifts.list(includeDev)`), logique pure `Shared/LiftLogic.luau`, serveur `ServerScriptService/Lifts/LiftService.server.luau`, client `StarterPlayerScripts/Lifts/LiftClient` et `LiftVisuals`.
- Définition : `id, name, nameKey, type (gondola|chair|drag|carpet), sector, bottom/top {x,y,z}, speed (studs/s), interval (s entre porteurs), seats (1..8), arch (bombement, studs), seatHeight, enabled, devOnly, boardLead, maxWait, exitDistance`. Toutes fermées (`enabled=false`) sauf `teleski_test` (dev) tant que le secteur desservi n'est pas validé : aucune zone inachevée accessible.
- Mouvement : déterministe en fonction de `Workspace:GetServerTimeNow()` (attribut `T0` du dossier `Workspace.Lifts.<id>`), aucune physique par siège, aucune réplication par siège.
- Embarquement : `ProximityPrompt` sur `StationBottom` (tag `LiftBoard`) → serveur : `LiftLogic.board` réserve un siège dans le prochain porteur ; remonte `LiftRide` au client `{liftId, boardT, arrivalT, seat, carrier}`. Refus : `LiftEnd(liftId, "complet"|…)`.
- Trajet : le client propriétaire place son personnage sur la position attendue ; le serveur contrôle l'écart toutes les 0,5 s (tolérance 22 studs, 4 contrôles) puis éjecte (`desync`) vers la gare basse. Attente annulée si le joueur s'éloigne (`left`). Arrivée : serveur place le joueur à la sortie de la gare haute, `LiftEnd(liftId, "arrived")`.
- Déconnexion / mort / respawn : `release` immédiat (siège libéré, aucun état sauvegardé).
- **Remotes demandés à Technique** (créés en repli par LiftService si absents, dossier `ReplicatedStorage.Remotes`) : `LiftRide` (S→C), `LiftEnd` (S→C). Aucun remote client→serveur (le `ProximityPrompt` suffit ; anti-spam 1 s par joueur côté serveur).
- Interface (session UI) : attributs du joueur local `LiftStatus` (`idle|waiting|riding`), `LiftId`, `LiftLastEnd` ; panneaux de gare : texte `lift.board` à traduire.
- Débit/trajet : `LiftLogic.throughput(lift)`, `LiftLogic.prepare(lift).rideTime`.

**Village** : `Config/Village.luau` (plateau 500×400 à y=120, cuvette infranchissable, place, 13 bâtiments de remplacement + gare de la télécabine), `Shared/VillageKit.luau` (hauteur + validation), `ServerScriptService/Village/VillageBuilder` + `VillageBootstrap.server.luau`. Points d'accroche UI : modèles taggés `VillageHub` avec attribut `Hub` (`office|rental|vip`). Point d'apparition : `SpawnLocation` taguée `VillageSpawn` (repli ; Technique décide). Les bâtiments portent `ModelName` (Blender) et `PlaceholderBuilding`.

**Signalétique** : `ServerScriptService/Tracks/SignPlan.luau` (pur) + `SignBuilder.luau` : panneau de piste (nom, difficulté, glyphe), arrivée, dangers (bosse, saut, neige profonde) 45 studs avant, flèches de virage côté extérieur, limites de zone tous les 150 studs. Textes : `Label` fr + attribut `LabelKey` à brancher sur `Config/Locale` (Interface).

## Records (Compétitions) — à définir
