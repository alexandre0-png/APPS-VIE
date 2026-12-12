# Interfaces entre systèmes (à compléter par les sessions responsables)

Chaque session remplit sa section dès qu'un système est exposé : nom, objectif, fonctions/événements, paramètres, retours, dépendances, permissions, état des tests, problèmes connus.

## PlayerData (Technique) — code écrit, testé sous Lune (cœur), colle Roblox non testée en Studio
Objectif : seul accès au DataStore des joueurs. Fichiers : `src/server/PlayerData/` (`init.luau` = service, `PlayerDataCore.luau` = logique pure testée, `Schema.luau` = forme + migrations, `MockDataStore.luau`, `DataStoreAdapter.luau`).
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
Tests : `tests/playerdata.luau` (23 cas : réessais, verrou, déconnexion brutale + zombie, doubles écritures entrelacées, réentrance, libération pendant écriture, migration v1→v3, version future, sections protégées, taille, auto-save, fermeture).
Problèmes connus : un échec de la sauvegarde finale (DataStore en panne > 3 × 5 tentatives) perd les modifications depuis la dernière sauvegarde auto (≤ 60 s).

## Economy (Technique pour le socle ; valeurs : Économie) — code écrit, testé sous Lune (cœur)
Objectif : SEUL point de modification des pièces (`coins`), jetons (`tokens`) et XP (`xp`). Fichiers : `src/server/Economy/` (`init.luau`, `EconomyCore.luau`, `ReasonTable.luau`). Valeurs : `src/config/Economy.luau`, `Rewards.luau`, `Products.luau`.

| Fonction (serveur) | Retour | Notes |
|---|---|---|
| `Economy.grant(player, reason, amounts, opts?)` | `{ ok, granted, requested, truncated, duplicate, err? }` | `reason` = clé de `Config.Rewards.Activities` ou de `Config.Economy.SystemReasons` ; `amounts = { coins?, tokens?, xp? }` entiers ≥ 0 ; `opts.txId` (≤ 64 car.) rend l'appel idempotent (ex. `"race:<raceId>:<userId>"`) |
| `Economy.spend(player, reason, amounts, opts?)` | `ok, err?` | tout ou rien ; `reason` ∈ `Config.Economy.SpendReasons` |
| `Economy.getBalance(player)` | copie du wallet ou `nil` | |
| `Economy.getJournal(player)` | liste des 200 dernières transactions de la session | 30 dernières persistées dans `data.economy.journal` |
| `Economy.rewardFor(rewardKey, quality, multiplier?)` | `amounts` | interpolation dans la fourchette Config selon `quality` ∈ [0,1], multiplicateur borné à [1, MaxMultiplier] |

Règles appliquées : versement > `max(fourchette) × MaxMultiplier` → refus `over_grant_cap` ; monnaie absente de la fourchette → `currency_not_allowed` ; plafond journalier UTC (`DailyCaps`, persisté, donc non remis à zéro en changeant de serveur) → versement tronqué (`truncated = true`) ; `MaxBalance` → tronqué ; achats et remboursements exemptés du plafond journalier, achat plafonné au plus gros pack de `Config.Products` ; `admin_test` réservé à Studio. Erreurs : `not_loaded`, `unknown_reason`, `invalid_amount`, `currency_not_allowed`, `over_grant_cap`, `studio_only`, `insufficient_funds`, `write_failed`.
Événement client : remote `WalletChanged(wallet, delta, reason)` après chaque versement/dépense.
Ajouter une activité rémunérée : ajouter sa fourchette dans `Config.Rewards.Activities` (aucun code Economy à modifier). Les multiplicateurs de passes/événements sont appliqués par l'appelant via `rewardFor` ; le plafond par versement les borne.
Tests : `tests/economy.luau` (18 cas), `tests/config.luau` (cohérence des valeurs, rien en vente).
Problèmes connus : la vérification de possession des passes (UserOwnsGamePassAsync) n'est pas dans Economy (session Boutique).

## Remotes (Technique) — code écrit, validation testée sous Lune
Déclaration unique : `src/remotes/Definitions.luau` (`Names` + `Definitions` : kind, direction c2s/s2c, `rate = { max, per }`, schéma `args`). Instances créées par le serveur sous `ReplicatedStorage.Remotes`. Client : `require(ReplicatedStorage.Remotes.Client).get(Names.X)`.
Serveur (`ServerScriptService.RemoteRouter`) : `on(name, fn(player, ...))` (RemoteEvent c2s), `onInvoke(name, fn)` (RemoteFunction c2s), `fire(name, player, ...)`, `fireAll(name, ...)`, `stats()`. Chaque appel client passe par : limiteur à jetons (par joueur × remote) → validation stricte (types, bornes, NaN/infini, longueur, UTF-8, liste autorisée, argument en trop refusé) → gestionnaire isolé par `pcall`. Une remote s2c appelée par un client est vidée et comptée comme infraction. Infractions → `AntiExploit.flag`.
Remotes actuelles : `DataReady`, `WalletChanged`, `Notify` (s2c) ; `RequestProfile` (Function), `ClientPerfReport`, `SetLanguage` (c2s). Ajouter une remote : proposer la définition à l'agent central ; la session Technique l'intègre. Jamais de montant ni de résultat décidé par le client.

## AntiExploit (Technique) — logique testée sous Lune, boucle Roblox non testée en Studio
`AntiExploit.flag(player, kind, detail)` (`invalidArgs` | `rateLimited` | `movement`) ; `AntiExploit.allowMovement(player, seconds)` à appeler avant toute téléportation légitime (remontées, réapparition, départ de course) ; `stats()`. Échantillonnage serveur toutes les 0,5 s : vitesse horizontale, montée, téléportation (seuils `Config.Limits.Movement`, à caler avec Glisse) ; joueur assis ignoré ; 2 échantillons suspects consécutifs → remise à la dernière position valide. Expulsion au seuil de points seulement pour abus de remotes (`KickOnMovement = false`).

## Analytics / perf (Technique)
`Analytics.snapshot()` : joueurs, FPS serveur (p10/p50/p90), mémoire, budget DataStore, FPS/ping clients (remote `ClientPerfReport` toutes les 30 s), compteurs remotes/anti-triche/profils. Imprimé dans la console serveur toutes les 60 s. `Analytics.registerProvider(name, fn)` pour ajouter un compteur. Rapport CPU sous Lune : `docs/PERF.md`.

## Physique/Contrôles (Gameplay)  — à définir
## Tracks/Records (Environnement + Compétitions) — à définir

## Compétitions : courses, batailles de neige, événements (session Compétitions) — Phase A : logique pure testée sous Lune, colle Roblox NON écrite
Config : `src/config/Competitions.luau` (seuils de règles uniquement ; aucun montant : les montants restent dans `Config/Rewards`). Cœurs purs sans `require` Roblox, dépendances injectées (`geo`, `plausibility`, `validator`, `pool`, `ballistics`, `zonesModule`, `matchmaker`) : `src/server/Competitions/` (`Geometry`, `TrackValidator`, `RaceCore`, `RaceRewards`, `Records`), `src/server/SnowBattle/` (`BattleCore`, `ProjectilePool`, `Ballistics`, `ZoneControl`, `Matchmaker`, `BattleRewards`), `src/server/Events/EventSchedule`.

**Courses (RaceCore).** Phases `lobby → countdown → running → closed`. Modes : `classic`, `slalom` (portes), `time_trial` (solo), `cross` (tours). Le service alimente `race:sample(key, pos, t)` avec la position SERVEUR du personnage et l'horloge SERVEUR ; le client n'envoie ni temps ni position. Contrôles : ordre des points de contrôle (un raccourci empêche l'arrivée), vraisemblance via `AntiExploit/Plausibility`, trous d'échantillonnage, borne physique de temps (`TrackValidator.minTime`), faux départ (+pénalité), portes manquées (+pénalité, DQ au-delà de `MaxMissedGates`). Temps interpolé au franchissement (indépendant de la fréquence d'échantillonnage). `race:reposition(key,pos,t)` après une réapparition légitime. Résultats `race:results()` : `{ key, rank, status finished|dnf|dq, time, rawTime, penalty, reason, splits }` (égalités = même rang).
Données de piste attendues dans `Config/Tracks.List[i].race` (session Montagne) : `{ start={X,Y,Z}, checkpoints={ {pos, radius?} }, finish={pos, radius?}, gates={ {a={X,Z}, b={X,Z}, y?} }, laps?, parTime={fast,slow}? }`. `TrackValidator.validate/modesFor` indiquent les modes jouables (la piste `test_slope` n'a pas de section `race` : aucun mode tant que Montagne ne la fournit pas).
Récompenses : `RaceRewards.plan(results, opts)` renvoie `{ key, rewardKey, quality, txId }` ; le service appelle `Economy.rewardFor(rewardKey, quality, mult)` puis `Economy.grant(player, rewardKey, amounts, { txId = "race:<raceId>:<key>" })`. Clés utilisées : `race`, `race_podium`, `slalom` (existantes). Anti-farm : qualité solo plafonnée, délai par piste/mode, podium seulement si ≥ 3 arrivants. À ajouter côté Économie si souhaité : clés dédiées `cross`, `time_trial`. À faire par le service avant `Progression.reportActivity` : `repeatMultiplier` et `minRunSeconds` (message de l'agent central, non encore appliqué).
Records : `Records.submit(book, trackId, mode, time, now)` → `{ isPersonalBest, isDayBest, isWeekBest }` ; `book` à stocker dans `PlayerData` section `stats` clé `records` (via `PlayerData.update`) ; classements jour/semaine en mémoire (`newRegistry`), globaux = service Leaderboards.
Remotes à proposer à l'agent central (non ajoutées à `Definitions.luau`) : c2s `RaceJoin(trackId:string, mode:enum)`, `RaceLeave()`, `BattleJoin(mode:enum)`, `BattleLeave()`, `ThrowSnowball(dir:Vector3 maxMagnitude 1.5, charge:number 0..1)` (rate ≈ 3/s) ; s2c `RaceState`, `RaceResult`, `BattleState`, `BattleEvent`, `EventAnnounce(id, startAt UTC, kind, secondsLeft?)`.

**Batailles (BattleCore).** Modes `ffa`, `teams`, `fort_capture`, `koth`. Serveur-autoritatif : origine du tir = position serveur du joueur, vitesse/dégâts/touches/éliminations décidés ici. Projectiles poolés (`Pool.Size`, plafond par joueur), trajectoire `Ballistics` (gravité + amortissement, sous-pas 1/60 s, collision segment-sphère donc pas d'effet tunnel), dégâts modérés décroissants avec la distance, munitions régénérées (même règles pour tous, aucune arme payante), réapparition `Respawn.Delay` + protection (levée par un tir), tirs amis désactivés, plafond de points par victime. Les clients rejouent la trajectoire depuis l'événement `throw` (origine, vitesse) : aucune réplication par frame. Le service appelle `setPosition` puis `update(now)` à chaque Heartbeat et `throw(key, dir, charge, now)` depuis la remote. `Ballistics.solveAim` sert aux PNJ. Matchmaking par niveau optionnel (`Config.Competitions.Matchmaking.Enabled`, désactivé). Récompenses : `BattleRewards.plan` (conditions anti-AFK ; clés `battle`, `battle_win` ; `txId = "battle:<matchId>:<key>"`).

**Événements automatiques (EventSchedule).** Horloge UTC unique (`os.time()`/`GetServerTimeNow()`) : tous les serveurs calculent les mêmes occurrences sans MessagingService. Schéma proposé pour `Config/Events.Schedule` (l'ancien `Rotation` reste accepté) : `{ id, activity={type="race",trackId,mode}|{type="battle",mode}, recurrence={type="interval",everyMinutes,offsetMinutes?}|{type="daily",at={"HH:MM"}}|{type="weekly",days={1..7},at={...}}|{type="once",at=utc}, durationMinutes, rewardKey?, multiplier?, announceMinutes?, group?, enabled?, validFrom?, validUntil? }`. `newScheduler(defs, Config.Competitions.EventRuntime):tick(now)` → actions uniques `announce|countdown|start|end|skipped` (annonces 10/5/1 min, décompte 10..1 s, démarrage tardif toléré, un seul événement par `group`). `upcoming` alimente l'écran de calendrier.

Tests : `tests/race.luau` (23), `tests/records.luau` (10), `tests/battle.luau` (19), `tests/events_matchmaking.luau` (15), Lune, tous verts ; stylua/selene/rojo verts.
Checklist Studio (non testé) : (1) échantillonnage serveur des positions à 4-10 Hz sans lag pour 12 coureurs ; (2) calage de `MaxHorizontalSpeed` avec la glisse réelle (faux DQ) ; (3) rayons de contrôle et portes sur la vraie piste ; (4) réapparition après chute + `AntiExploit.allowMovement` + `race:reposition` ; (5) affichage client de la trajectoire des boules (parts poolées) et cohérence avec le serveur ; (6) touche à latence 100-200 ms (pas de compensation de latence) ; (7) forts/colline : rayons et hauteur ; (8) compte à rebours client synchronisé sur `GetServerTimeNow` ; (9) charge à 40 joueurs.
Risques connus : pas de compensation de latence pour les touches ; une position d'échantillon suppose un personnage non téléporté ; `Progression.reportActivity` pas encore branché ; service Roblox (init, remotes, UI) à écrire en Phase B.
