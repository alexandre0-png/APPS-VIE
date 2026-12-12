# Interfaces entre systèmes (à compléter par les sessions responsables)

Chaque session remplit sa section dès qu'un système est exposé : nom, objectif, fonctions/événements, paramètres, retours, dépendances, permissions, état des tests, problèmes connus.

## PlayerData (Technique)        — à définir
## Economy (Économie)            — à définir
## Physique/Contrôles (Gameplay) — session Glisse, branche `claude/ski-glisse`
État : code écrit, testé en Lune (logique pure), **non testé dans Studio**. Détails et réglages : `docs/GLISSE.md`.
- **Config** `ReplicatedStorage.Modules.Glisse.GlisseConfig` (pur) : tous les réglages (monde, disciplines `ski`/`snowboard`, 7 neiges, bosses, stabilité, chute, assistance, commandes, caméra, pose, chrono, piste d'essai, débit réseau). Lecture seule pour les autres sessions ; proposer les changements de valeurs à la session Glisse.
- **Moteur** `GlissePhysics` (pur, vecteur injecté) : `newContext(cfg, Vector3, discipline, assist?)`, `newState(ctx, pos, yaw?)`, `step(ctx, state, input, sample, dt) -> events`, `collide(ctx, state, normal, events?) -> chute?`, `frame(ctx, state) -> fwd, up, right`. `input = {steer -1..1, tuck 0..1, brake 0..1, jump bool, spin? -1..1}` ; `sample(pos) -> {position, normal, snow?}|nil`. Erreurs : entrées invalides assainies, état NaN restauré (événement `nan_recovered`).
- **Événements client** `StarterPlayerScripts.Glisse.GlisseRuntime` : `events:Connect(fn(event, state))`, types `takeoff, land{airTime, airYaw, impact, misalign, switch, quality}, jump, crash{reason}, getup, collide, chrono_start, chrono_finish{time}` ; `getState()`, `getDiscipline()`, `setSpin(axis)`, `setGrab(name?)`. Accroches du **TrickSystem** (lot suivant). **Aucune récompense ne doit être déduite côté client de ces événements.**
- **Neige** : attribut `SnowType` (clé de `GlisseConfig.snowTypes`) sur une pièce ou un ancêtre ; sinon matériau -> `GlisseConfig.materialSnow`. Convention pour la session Montagne.
- **Piste** : dossier `Workspace.Tracks` ; portes `ChronoStart` / `ChronoSplit` / `ChronoFinish` (BasePart, LookVector = sens de passage, Size X/Y = largeur/hauteur) ; point de départ `GlisseStart`. Si `Tracks` est absent, `DevTrack` génère une piste d'essai.
- **Remotes (cosmétiques, provisoires)** `GlisseRemotes` : `Glisse_SetDiscipline(string ∈ ski|snowboard|none)` et `Glisse_SetState(int 0 glisse | 1 air | 2 chute)`, client -> serveur, liste blanche + débit limité (`GlisseConfig.net`). Effet : attributs de personnage `GlisseDiscipline`, `GlisseState`, équipement visible, groupe de collision `GlisseRider`. À fusionner dans le module Remotes de la session Technique sans changer les noms. Aucune donnée économique.
- **Chrono** `GlisseChrono` : chronomètre LOCAL d'essai, jamais envoyé au serveur. Les temps officiels relèvent de Compétitions (serveur), qui doit aussi contrôler la cohérence vitesse/distance (le client possède la position de son personnage).
- Dépendances : aucune (PlayerData/Config/Remotes de Technique absents de `claude/ski-integration` au 2026-12-12). Préférences joueur (assistance, caméra confort, discipline) non sauvegardées : à brancher sur PlayerData.
## Tracks/Records (Environnement + Compétitions) — à définir
