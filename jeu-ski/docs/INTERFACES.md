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

## Economy — service socle (Technique) branché sur les valeurs de la session Économie ; cœur testé sous Lune
Objectif : SEUL point de modification des pièces (`coins`), jetons (`tokens`), XP (`xp`) et réputation (`reputation`). Fichiers : `src/ServerScriptService/Economy/` (`init.luau`, `EconomyCore.luau`, `ReasonTable.luau`). Valeurs : `Config/Economy.luau` (section « Socle technique » en fin de fichier, dérivée des valeurs Économie), `Config/Rewards.luau`, `Config/Products.luau`.

| Fonction (serveur) | Retour | Notes |
|---|---|---|
| `Economy.grant(player, reason, amounts, opts?)` | `{ ok, granted, requested, truncated, duplicate, err? }` | `reason` = activité de `Config.Rewards.Activities`, `"mission:<id>"`, ou raison de `Config.Economy.SystemReasons` (`purchase`, `refund`, `onboarding`, `admin_test` Studio seulement) ; `amounts = { coins?, tokens?, xp?, reputation? }` entiers ≥ 0, calculés par l'appelant avec `Config.Rewards.payout` ; `opts.txId` (≤ 64 car.) rend l'appel idempotent (ex. `"race:<raceId>:<userId>"`) |
| `Economy.spend(player, reason, amounts, opts?)` | `ok, err?` | tout ou rien ; pièces/jetons seulement ; `reason` ∈ `Config.Economy.SpendReasons` |
| `Economy.getBalance(player)` | copie du wallet ou `nil` | |
| `Economy.getJournal(player)` | transactions de la session (`LedgerSize` dernières) | 30 dernières persistées dans `data.economy.journal` |

Règles : plafond par versement = gain maximal possible de l'activité (`max + bonusMax + firstTime + firstOnContent`) × `MaxMultiplier` (XP × `XPRatio`), sinon refus `over_grant_cap` ; valeur non prévue pour la raison → `currency_not_allowed` ; plafond souple (`AntiFarm.dailyCoinSoftCap`, taux `softCapMultiplier`) puis plafond dur journalier UTC (`dailyCoinHardCap`, `dailyTokenCap`, `dailyReputationCap`), persistés (pas de remise à zéro en changeant de serveur), versement tronqué (`truncated = true`) ; missions, onboarding, achats et remboursements hors plafonds journaliers ; `MaxBalance` : activité tronquée, achat/remboursement refusé en bloc (`over_max_balance`, pour que ProcessReceipt ne consomme pas le reçu). Erreurs : `not_loaded`, `unknown_reason`, `invalid_amount`, `currency_not_allowed`, `over_grant_cap`, `over_max_balance`, `studio_only`, `insufficient_funds`, `write_failed`.
Événement client : remote `WalletChanged(wallet, delta, reason)`.
Intégration Missions : `Missions.claim(state, id, grant)` attend un `grant` qui LÈVE une erreur en cas d'échec ; lier avec `function(reason, amounts) local r = Economy.grant(player, reason, amounts) if not r.ok then error(r.err) end return r.granted end`. Progression : passer `r.granted` (réellement versé) à `applyActivityResult`.
Non fait dans Economy (à placer côté appelant ou à ajouter) : multiplicateurs de répétition `AntiFarm.repeatMultiplier` (dépendent du contenu : Compétitions), `minRunSeconds`, exemption du plafond pour les bonus de première fois (utiliser un versement séparé si besoin), possession des passes (Boutique).
Tests : `tests/economy.luau` (mécanique sur valeurs figées `tests/lib/econ_fixture.luau` + 2 cas sur la Config réelle), `tests/qa_extra.luau`, `tests/config.luau`.

## Remotes (Technique) — code écrit, validation testée sous Lune
Déclaration unique : `src/ReplicatedStorage/Remotes/Definitions.luau` (`Names` + `Definitions` : kind, direction c2s/s2c, `rate = { max, per }`, schéma `args`). Instances créées par le serveur sous `ReplicatedStorage.Remotes`. Client : `require(ReplicatedStorage.Remotes.Client).get(Names.X)`.
Serveur (`ServerScriptService.RemoteRouter`) : `on(name, fn(player, ...))` (RemoteEvent c2s), `onInvoke(name, fn)` (RemoteFunction c2s), `fire(name, player, ...)`, `fireAll(name, ...)`, `stats()`. Chaque appel client passe par : limiteur à jetons (par joueur × remote) → validation stricte (types, bornes, NaN/infini, longueur, UTF-8, liste autorisée, argument en trop refusé) → gestionnaire isolé par `pcall`. Une remote s2c appelée par un client est vidée et comptée comme infraction. Infractions → `AntiExploit.flag`.
Remotes actuelles : `DataReady`, `WalletChanged`, `Notify`, `LiftRide`, `LiftEnd`, `PositionCorrected` (s2c) ; `RequestProfile` (Function), `ClientPerfReport`, `SetLanguage` (c2s). Ajouter une remote : proposer la définition à l'agent central ; la session Technique l'intègre. Jamais de montant ni de résultat décidé par le client.

## AntiExploit (Technique) — logique testée sous Lune, boucle Roblox non testée en Studio
`AntiExploit.flag(player, kind, detail)` (`invalidArgs` | `rateLimited` | `movement`) ; `AntiExploit.allowMovement(player, seconds)` à appeler avant toute téléportation légitime (remontées, réapparition, départ de course, `GlisseRestart`) ; `stats()`.
Échantillonnage serveur toutes les 0,5 s : vitesse horizontale, montée, téléportation (`Config.Limits.Movement`). Limite horizontale :
- en glisse (attribut de personnage `GlisseDiscipline` ≠ `"none"`, posé par le serveur Glisse) : `GlisseConfig.world.maxSpeed` (vitesse plafond du modèle, lue à l'init dans `ReplicatedStorage.Modules.Glisse.GlisseConfig` ; repli `GlideFallbackSpeed` si absent) × `Tolerance` (1,25) — aucune marge fixe à maintenir : changer `maxSpeed` suffit ;
- hors glisse (marche, gares) : `MaxHorizontalSpeed` (40) × `Tolerance`.
Joueur assis sur un siège tagué `TrustedSeat` (remontées) : contrôle suspendu ; autres sièges : contrôlés. 2 échantillons suspects consécutifs → le serveur remet le personnage à la dernière position valide ET envoie la remote s2c **`PositionCorrected(cframe: CFrame, reason: "speed"|"upward"|"teleport")`** : le client (propriétaire de la position en glisse) DOIT réinitialiser son contrôleur à `cframe` avec vitesse nulle, sinon il réécrit l'ancienne position. Expulsion au seuil de points seulement pour abus de remotes (`KickOnMovement = false`).

## Analytics / perf (Technique)
`Analytics.snapshot()` : joueurs, FPS serveur (p10/p50/p90), mémoire, budget DataStore, FPS/ping clients (remote `ClientPerfReport` toutes les 30 s), compteurs remotes/anti-triche/profils. Imprimé dans la console serveur toutes les 60 s. `Analytics.registerProvider(name, fn)` pour ajouter un compteur. Rapport CPU sous Lune : `docs/PERF.md`.

## Économie (valeurs, Progression, Missions) — session Économie
Config (lecture seule, ReplicatedStorage/Config) : `Rewards` (activités, `payout`, `placeFactor`), `Economy` (anti-farm, plafonds, budgets de missions, onboarding, XPRatio), `Progression` (`xpToNext`, `levelFromXp`, `totalXpForLevel`, `rankForLevel`, licences, maîtrise, réputation), `Prices` (`priceOf(tier, slot)`, `kitCost`), `Missions` (données, `pickDaily`, `pickWeekly`).
Service : `Economy.grant` du socle (signature et règles : section précédente). Applique anti-farm et plafonds, journalise la transaction, refuse toute valeur venue d'un Remote. Appelants : Compétitions (résultat de course serveur), Missions, Boutique (jamais de prix en pièces codé en dur).
Dépend de : PlayerData (solde, XP, réputation, historique anti-farm). Permissions : aucun Remote ne transporte de montant.
Services Phase B (logique pure, config et grant injectés) : `Progression.new(cfg)` (`addXp`, `addReputation`, `addMasteryXp`, `applyActivityResult`, `licenses`, `canAccess`, `rank`), `Missions.new(cfg)` (`refresh`, `onEvent`, `claim(state, id, grant)`, `view`). Remote client unique prévu : `ClaimMission(id: string)`, aucune autre donnée ; le serveur ne lit aucun montant du client.
Tests : `lune run tests/economy.test` (353 réussis), `lune run tests/services.test` (40 réussis). Problèmes connus : voir docs/ECONOMIE.md §6.
## Physique/Contrôles (Gameplay) — session Glisse, branche `claude/ski-glisse`
État : code écrit, testé en Lune (logique pure), **non testé dans Studio**. Détails, réglages et checklist Studio : `docs/GLISSE.md`.
- **Config** `ReplicatedStorage.Modules.Glisse.GlisseConfig` (pur) : tous les réglages (monde, disciplines `ski`/`snowboard`, 7 neiges, bosses, stabilité, chute, assistance, commandes, caméra, pose, chrono, piste d'essai, réseau). Lecture seule pour les autres sessions ; proposer les changements de valeurs à la session Glisse.
- **Moteur** `GlissePhysics` (pur, vecteur injecté) : `newContext(cfg, Vector3, discipline, assist?)`, `newState(ctx, pos, yaw?)`, `step(ctx, state, input, sample, dt) -> events`, `collide(ctx, state, normal, events?) -> chute?`, `frame(ctx, state) -> fwd, up, right`. `input = {steer -1..1, tuck 0..1, brake 0..1, jump bool, spin? -1..1}` ; `sample(pos) -> {position, normal, snow?}|nil`. Entrées invalides assainies, état NaN restauré (événement `nan_recovered`).
- **Événements client** `StarterPlayerScripts.Glisse.GlisseRuntime` : `events:connect(fn(event, state))` (Shared.Signal), types `takeoff, land{airTime, airYaw, impact, misalign, switch, quality}, jump, crash{reason}, getup, collide, chrono_start, chrono_finish{time}` ; `getState()`, `getDiscipline()`, `setSpin(axis)`, `setGrab(name?)`. Accroches du **TrickSystem**. **Aucune récompense ne doit être déduite côté client de ces événements.**
- **Neige** : attribut `SnowType` (clé de `GlisseConfig.snowTypes`) sur une pièce ou un ancêtre ; sinon matériau -> `GlisseConfig.materialSnow`. Convention pour la session Montagne.
- **Piste** : dans `Workspace.Tracks` ; portes `ChronoStart` / `ChronoSplit` / `ChronoFinish` (BasePart, LookVector = sens de passage, Size X/Y = largeur/hauteur) ; point de départ `GlisseStart`. Si `Tracks` est vide, `DevTrack` génère une piste d'essai.
- **Remotes** (déclarées dans `Remotes.Definitions`) : `GlisseSetDiscipline(string ski|snowboard|none)`, `GlisseSetState(int 0 glisse | 1 air | 2 chute)`, `GlisseRestart()` (c2s) ; `GlisseRestartOk(startCFrame)` (s2c, départ imposé par le serveur). Le client applique `PositionCorrected(cframe)` d'AntiExploit. Effets serveur : attributs `GlisseDiscipline` (spawn : `none`), `GlisseState`, équipement visible, groupe de collision `GlisseRider` (collidable avec Default : visible des requêtes spatiales par défaut ; non collidable entre skieurs). Règles : `ServerScriptService.Glisse.GlissePolicy` (pur). Aucune donnée économique.
- **Portes compatibles** : le chrono local lit les portes Montagne `TrackGate` (`Kind`) et les portes nommées `ChronoStart`/`ChronoSplit`/`ChronoFinish` ; départ serveur : `TrackSpawn` puis `GlisseStart`.
- **Chrono** `GlisseChrono` : chronomètre LOCAL d'essai, jamais envoyé au serveur. Les temps officiels relèvent de Compétitions (serveur), qui doit contrôler la cohérence vitesse/distance (le client possède la position de son personnage).
- **Dépendances** : `Config.Limits.Movement` (limite de glisse dérivée de `GlisseConfig.world.maxSpeed`, cohérence testée), `RemoteRouter`, `AntiExploit`, `Shared.Signal`. Préférences joueur (assistance, caméra confort, discipline, stance) non sauvegardées : à brancher sur PlayerData (section `settings`).
- **Demande à Technique** : fenêtre de téléportation ANCRÉE dans AntiExploit (référence = destination imposée) pour fermer le risque résiduel du retour au départ (2 s libres / 5 s, signalées).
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
