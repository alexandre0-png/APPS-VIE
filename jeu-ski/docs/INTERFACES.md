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

## Progression et Missions (Économie) — code écrit et branché, logique testée sous Lune, glue Roblox non testée en Studio
Valeurs (Économie) : `src/config/{Rewards,Economy,Progression,Prices,Missions}.luau`. `Rewards.Model` = modèle détaillé ; `Rewards.Activities` et `Rewards.ExemptActivities` en sont DÉRIVÉS (jamais édités à la main). Fichiers : `src/server/Progression/` (`init`, `Payout` pur, `ProgressionCore` pur), `src/server/Missions/` (`init`, `MissionsCore` pur). Données : section `progression` de PlayerData (`reputation`, `mastery`, `rewardedMilestones`, `unlocks`, `af` anti-farm, `missions`) ; le total d'XP reste `wallet.xp` (Economy).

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
