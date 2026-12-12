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

## Physique/Contrôles (Gameplay) — session Glisse, branche `claude/ski-glisse`
État : code écrit, testé en Lune (logique pure), **non testé dans Studio**. Détails, réglages et checklist Studio : `docs/GLISSE.md`.
- **Config** `ReplicatedStorage.Modules.Glisse.GlisseConfig` (pur) : tous les réglages (monde, disciplines `ski`/`snowboard`, 7 neiges, bosses, stabilité, chute, assistance, commandes, caméra, pose, chrono, piste d'essai, réseau). Lecture seule pour les autres sessions ; proposer les changements de valeurs à la session Glisse.
- **Moteur** `GlissePhysics` (pur, vecteur injecté) : `newContext(cfg, Vector3, discipline, assist?)`, `newState(ctx, pos, yaw?)`, `step(ctx, state, input, sample, dt) -> events`, `collide(ctx, state, normal, events?) -> chute?`, `frame(ctx, state) -> fwd, up, right`. `input = {steer -1..1, tuck 0..1, brake 0..1, jump bool, spin? -1..1}` ; `sample(pos) -> {position, normal, snow?}|nil`. Entrées invalides assainies, état NaN restauré (événement `nan_recovered`).
- **Événements client** `StarterPlayerScripts.Glisse.GlisseRuntime` : `events:connect(fn(event, state))` (Shared.Signal), types `takeoff, land{airTime, airYaw, impact, misalign, switch, quality}, jump, crash{reason}, getup, collide, chrono_start, chrono_finish{time}` ; `getState()`, `getDiscipline()`, `setSpin(axis)`, `setGrab(name?)`. Accroches du **TrickSystem**. **Aucune récompense ne doit être déduite côté client de ces événements.**
- **Neige** : attribut `SnowType` (clé de `GlisseConfig.snowTypes`) sur une pièce ou un ancêtre ; sinon matériau -> `GlisseConfig.materialSnow`. Convention pour la session Montagne.
- **Piste** : dans `Workspace.Tracks` ; portes `ChronoStart` / `ChronoSplit` / `ChronoFinish` (BasePart, LookVector = sens de passage, Size X/Y = largeur/hauteur) ; point de départ `GlisseStart`. Si `Tracks` est vide, `DevTrack` génère une piste d'essai.
- **Remotes** (déclarées dans `Remotes.Definitions`, cosmétiques) : `GlisseSetDiscipline(string ski|snowboard|none)`, `GlisseSetState(int 0 glisse | 1 air | 2 chute)`, `GlisseRestart()` (c2s) ; `GlisseRestartOk()` (s2c). Effets serveur : attributs de personnage `GlisseDiscipline`, `GlisseState`, équipement visible, groupe de collision `GlisseRider`, `AntiExploit.allowMovement` avant un retour au départ. Aucune donnée économique.
- **Chrono** `GlisseChrono` : chronomètre LOCAL d'essai, jamais envoyé au serveur. Les temps officiels relèvent de Compétitions (serveur), qui doit contrôler la cohérence vitesse/distance (le client possède la position de son personnage).
- **Dépendances** : `Config.Limits.Movement` (MaxHorizontalSpeed ≥ `GlisseConfig.world.maxSpeed`, testé), `RemoteRouter`, `AntiExploit`, `Shared.Signal`. Préférences joueur (assistance, caméra confort, discipline, stance) non sauvegardées : à brancher sur PlayerData (section `settings`).
- **Problème connu** : la correction de position d'AntiExploit est réécrite par le contrôleur client ; une remote s2c de recalage est à prévoir (Technique).
## Tracks/Records (Environnement + Compétitions) — à définir
