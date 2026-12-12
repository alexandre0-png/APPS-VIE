---
type: rex
jeu: 1
maj: 2026-12-12
---
# REX Jeu 1 : Chipe-Œufs (univers 10776613087)

Sources lues : `obsidian-studio/{00-INDEX,Studio/*,Journal/Decisions,Jeux/Jeu-2-Chipe-Oeufs,Jeux/IDEES_CHIPE_OEUFS,Jeux/audit-final/F-controles-camera}.md`, et sur la branche **`origin/claude/lucid-wozniak-o23lf0`** (dossier `roblox/`, tête 330e99b au 2026-12-12) : `CHANGELOG.md`, `README.md`, `A_FAIRE_UTILISATEUR.md`, `tools/VERIFICATION.md`, `tools/*.py`, `audit/D_DECISIONS_UTILISATEUR.md`, `publication/RESULTAT_API.md`, `blender/*`. Les branches `claude/jeu1-eclosion-3d`, `jeu1-monde`, `jeu1-tuto-calendrier`, `jeu1-ui-icones` ont 0 commit d'avance sur lucid-wozniak (déjà fusionnées). Assets Blender : `origin/claude/blender-chipe-oeufs` (`roblox/blender/`, mêmes fichiers `UPLOADED_IDS*` que lucid, plus animations `PetAnim*`). Les chemins ci-dessous sont relatifs à `roblox/` sur lucid-wozniak sauf mention.
Convention d'architecture : **logique PURE dans `src/ReplicatedStorage/*.lua` (aucun service Roblox, testée par Lune/lupa), hôte Roblox minimal dans `src/ServerScriptService` ou `src/StarterPlayerScripts`.** C'est la leçon n°1.

## 1. Ce qui a fonctionné

### 1.1 Architecture
- Hub + partie dans la MÊME expérience (ReserveServer, MemoryStore, DataStore sont limités à une expérience), rôle déduit de `game.PlaceId` : `Journal/Decisions.md` (14 nov), `src/Hub/`, `hub.project.json`, `game.project.json`, `ReplicatedStorage/Party.lua`.
- Modules purs testables, hôtes fins : p. ex. `Hatch3DPlan.lua` (plan) / `StarterPlayerScripts/Hatch3D.lua` (rendu) ; `PetGaze.lua` / `PetGaze.client.lua` ; `EnvAnim.lua` / `EnvAnim.client.lua` ; `TourPlan.lua` ; `TooltipsData.lua`. Chaque effet a un interrupteur `Config.*.enabled` et un garde-fou `Easing.guard` (désactivation de session sur erreur) : `README.md` §Animations.
- Règles serveur-autoritaires, client = affichage : `Security.lua`, `Defense.lua`, `Trade.lua`, `Raven.lua`, `Duel.lua` (purs) + `ServerScriptService/{Main.server,TradeSys,Protections,Sellers,Kiosk,HenQuest}.lua`. Revues sécurité tracées par lot : `LOT*_SECURITE.md` (1 ÉLEVÉ réel trouvé au lot 7 : collusion indemnité du corbeau, `CHANGELOG.md` ~l.596).

### 1.2 Modules réutilisables (copier, ne pas réécrire)
| Module | Rôle |
|---|---|
| `src/ServerScriptService/Data.lua` (1088 l) | DataStore avec verrou de session, migrations par version, nouvelles tentatives, autosave, classement ; mode mémoire si l'API Studio est coupée (avec `Diag.lua`). |
| `ReplicatedStorage/Rules.lua`, `Config.lua`, `Odds.lua` | Tirages, revenus, pitié, compteur « 1 sur N » ; tests de distribution (100 000 tirages). |
| `tests/Economy.lua` + `tools/sim_economy.py` | Simulation du rythme (joueur-robot) ; bornes de durée imposées par les tests. |
| `ReplicatedStorage/{Shop,ShopData,ShopView,Offers,OffersData,Season,SeasonData,Rewards,Calendar}.lua` | Boutique par catégories, offres contextuelles (3 par session), passe de combat 60 j, série 7 j, calendrier 30 j, reçus idempotents (`ProcessReceipt`). |
| `ReplicatedStorage/Onboarding.lua` + `TUTO_CALENDRIER_NOTES.md` | Tutoriel unifié 7 étapes (état `profil.onb`, rejouable, passable). |
| `ReplicatedStorage/{Hatch3DPlan,HatchFloor,HatchPlan}.lua`, `StarterPlayerScripts/{Hatch3D,HatchFx}.lua` | Éclosion 3D dans un `ViewportFrame` indépendant du monde, plancher d'animation par joueur, file d'éclosions multiples, repli 2D automatique. |
| `ReplicatedStorage/{PetAnim,PetAnimCurves,PetAnimMotion,PetAnimMap}.lua` (source : branche blender, `roblox/blender/animations/`, doc `README.md` du dossier) | Animation procédurale PAR PIÈCE de modèles non riggés (10 familles, 91 espèces, états Idle/Walk/Run/Fly/Swim/Attack1/2/Hurt/Faint/Defend/Getup). `PrimaryPart` invisible requis, avant = -Z. |
| `ReplicatedStorage/LabelFocus.lua` | Une seule étiquette détaillée à la fois selon la distance (anti-encombrement des BillboardGui). |
| `ReplicatedStorage/{UiStyle,Layout,TooltipsData}.lua` | Style d'UI commun (contrastes WCAG vérifiés par test), HUD ancré aux bords testé sur 10 écrans, infobulles souris/appui long/manette. |
| `ReplicatedStorage/{CinematicKit,Cinema,TourPlan,ZoneIntro}.lua` | Plans caméra purs, skippables, caméra toujours restituée ; visite guidée des lieux. |
| `ReplicatedStorage/{Placement,Culling,EnvAnim,Easing}.lua` | Pose planifiée du décor (grille, empreintes), masquage client sans StreamingEnabled, environnement animé plafonné, courbes. |
| `ServerScriptService/Assets.lua`→`ReplicatedStorage/Assets.lua` (1160 l), `Textures.lua` | Chargement sûr `InsertService:LoadAsset` en parallèle, plafond de Parts, repli procédural, rapport `[Assets]` par catégorie (`AssetReportUi.lua`). |
| `ServerScriptService/Telemetry.lua` | Métriques de rythme AnalyticsService sans donnée personnelle. |

### 1.3 Outils de build et tests (ce qui a vraiment servi)
- `python3 roblox/tools/check.py` : syntaxe Luau (compilateur officiel), classes/enums contre le dump d'API, cohérence des Remotes, **résolution de chaque `require` dans l'arbre Rojo simulé** (garde-fou du piège n°1), variables inutilisées, place à jour. Testé par mutation (`tools/VERIFICATION.md`).
- `python3 roblox/tools/build_place.py` (manifeste `SHARED`), `tools/run_tests.py` (lupa, ~5 min pour ~6 279 assertions), `tests/run.luau` (Lune), `tests/FakeRuntime.lua` (vrai `Main.server.lua`/`Hub.server.lua` exécutés dans un Roblox factice, DataStore/MemoryStore/Teleport simulés), tests e2e par lot (`tests/*_e2e.luau`), tests par mutation (copie de travail, jamais le dépôt).
- Racine du dépôt (branche main) : `scripts/setup-roblox-toolchain.sh`, `scripts/check-game.sh`, `.claude/agents/roblox-*.md` ; Blender/FFmpeg : `scripts/blender_lib.py`, `scripts/blender_make_*.py`, `scripts/blender_update_all.py`, `scripts/audio_synth*.py`, `scripts/audio_upload*.py` (liste via `git ls-tree origin/main scripts/`).
- Publication Open Cloud : `obsidian-studio/Studio/Procedure-publication.md` (POST version `octet-stream` d'un `.rbxl` rojo ; GET de contrôle). Publié en privé le 12 déc. : hub v65, partie v53 (`A_FAIRE_UTILISATEUR.md` l.1-4).

## 2. Ce qui n'a pas fonctionné ou coûté cher (cause → règle)

| # | Problème | Cause | Règle |
|---|---|---|---|
| 1 | Joueur dans le ciel, « Infinite yield Remotes » | `require` mal résolu dans Shop.lua tuait tout le script serveur (`Studio/Pieges.md` n°1) | `check.py` doit résoudre les `require` sur l'arbre Rojo réel ; jamais de code avant la création des Remotes sans `pcall`. |
| 2 | Pets « énormes » (~20 studs) | `ScaleTo(1)` absolu côté client écrasait l'échelle serveur (`CHANGELOG.md` ~l.912, commit 0ff72a1) | Échelle par hauteur cible ; toute échelle client est RELATIVE (`GetScale()`) ; test qui interdit `ScaleTo(1)`. |
| 3 | Étals et kiosque 100x trop grands | Échelle FBX Blender (cm vs studs) non vérifiée (commit 35c36e0, 2026-12-12) | Mesurer `GetExtentsSize` de chaque modèle chargé, assertion de taille dans un test, pas à l'œil. |
| 4 | 13 modèles catalogue tiers refusés (`LoadAsset` « Requester does not have permission ») | Modèles d'autres créateurs non autorisés pour l'expérience (`Pieges.md` n°10 ; commit a60e72b `decorHubEnabled=false`) | Aucun modèle d'un autre créateur : tout en Blender maison ou procédural. Repli procédural obligatoire. |
| 5 | Grenier ne se lançait plus après publication de modèles | Chargement des modèles avant la carte / script client jamais exécuté (`Decisions.md` 20 nov) | Publier par commits séparés : socle stable, puis modèles ; retour arrière immédiat sur la dernière version sûre. |
| 6 | Chargement lent / base jamais reconstruite | `LoadAsset` séquentiel (8 s chacun), plafonds de Parts trop bas (`CHANGELOG.md` ~l.762) | Chargement parallèle, rapport « Blender N/M » à l'écran, plafonds calés sur les modèles réels. |
| 7 | « Combattre » sans effet | Anti-rafale GLOBAL des Remotes jetait la 2e action de la même image (`CHANGELOG.md` ~l.221) | Anti-rafale PAR ACTION ; tout refus serveur renvoie un message. Test e2e de clic réel. |
| 8 | Tapis du marché : œuf figé, invite mal placée | Tag d'animation client mémorisait la 1re position (`CHANGELOG.md` ~l.212) | Le serveur envoie origine + vitesse + temps ; le client recalcule x(t). Jamais d'animation locale sur un objet porté par le serveur. |
| 9 | Renaissance effaçait achats payés et passe | Profil reconstruit avec liste noire partielle (`CHANGELOG.md` ~l.389) | Remise à zéro par LISTE BLANCHE en place ; test e2e avec profil riche (`tests/rebirth_e2e.luau`). |
| 10 | Suite de tests figée sous Lune, verte sous lupa | `fs.readFile` async appelé depuis une coroutine factice (`CHANGELOG.md` ~l.991) | Lire les fichiers dans le thread principal ; délai global et nom de suite affiché ; lancer sous Lune ET lupa. |
| 11 | Fausses validations | Statuts de `tools/VERIFICATION.md` périmés (stylua/selene « non exécuté » alors que lancés plus tard ; « Lune non exécutable ») ; « Vérifié » = tests purs seulement | Dater chaque ligne, dire « exécuté / relu / non testé » séparément ; ne jamais écrire « vérifié » sans Studio pour le rendu. |
| 12 | `check.py` rouge de manière chronique (9 problèmes « antérieurs », modules absents du manifeste) | Nouveaux modules non ajoutés à `build_place.py` | Ajouter le module au manifeste dans le même commit ; relancer `check.py` avant de conclure. |
| 13 | Publication écrasée / 409 / 500 | Studio ouvert ; `.rbxlx` refusé par l'API (`RESULTAT_API.md`, `A_FAIRE` l.3) | Studio fermé ; publier des `.rbxl` rojo en `octet-stream` ; relire par GET après. |
| 14 | Lieu de départ non modifiable, Studio ne téléporte pas | Limites Creator Hub (`Pieges.md` n°2-3) | Inverser les rôles des lieux ; tester la téléportation depuis roblox.com. |
| 15 | Tutoriels qui se superposent | Cinématique + tuto 5 étapes + astuces HUD indépendants | Un seul système d'onboarding (`Onboarding.lua`), une seule carte d'objectif. |
| 16 | Boucles de correction par lot | Cible économique changée 3 fois (Légendaire 19 min → 10 h → 1,5-2,5 h) ; baisse de poids du tapis annulée car cassait 18 tests (`BESTIAIRE_V2_NOTES.md` §3) | Fixer le rythme cible chiffré AVANT le code ; tests de rythme (maisons, raretés) = contrat. |
| 17 | SurfaceAppearance non modifiable par script | `CHANGELOG.md` ~l.171 | Textures via `MeshPart.TextureID` lu depuis un Decal ; teinte à valider dans Studio (non vérifié). |
| 18 | Outils parfois inutilisables en session | stylua plante sur `//` sans `--features luau` ; binaires GitHub refusés (`Pieges.md` n°7-9) | Installer via `scripts/setup-roblox-toolchain.sh` ; si refus, la gestion relance. |
| 19 | Entrées tactiles/clavier (jeu Rodéo, même méthode) | Audit `Jeux/audit-final/F-controles-camera.md` : touches coincées après perte de focus, textes d'aide faux | Un seul `inputKind()` partagé ; remettre à zéro les entrées sur `WindowFocusReleased` ; tester le texte d'aide par plateforme. |

## 3. Catalogue d'assets réutilisables
- **IDs** : `roblox/blender/UPLOADED_IDS.md` (23 modèles du 2026-12-09) et 12 fichiers `roblox/blender/uploaded_ids_*.json` (format `{clé: {id, state}}`, tous `Approved` à la lecture ; `final_blender` imbrique sous `fbx`). Historique par lots (35+31+130 modèles, pets, textures, 31 sons, VFX) : `obsidian-studio/Assets/Assets-crees.md`. Créateur userId 11905484366. Les IDs sont des **assets du compte**, utilisables dans un autre jeu du même compte (non vérifié : droits d'usage inter-expériences).
- **Sources FBX/scripts** (branche blender) : `roblox/blender/{pets,pets_v2,eggs,houses_v2,trees,trees_v2,groves,decor,decor_8b,hub,arena,security_kit,combat_fx,icons,textures,animations/hatch,publication_images}/`. 10 œufs `eggs/oeuf_r1..r10.fbx` ; fragments de coquille `animations/hatch/` ; icônes PNG 256 par pet/œuf/PNJ dans `icons/`.
- **Règles de modélisation** : `roblox/blender/STYLE.md` : 1 unité = 1 stud, pivot au sol, face avant -Y Blender (= -Z Roblox), transformations appliquées, nom de pièce `Nom__RRGGBB` (couleur lue par le code) ou `Nom__RRGGBB__cle` (texture tuilable `textures/*.png`), budgets (pet ≤ 40 pièces, arbre ≤ 60, maison ≤ 100), noms réservés `SlotPet`, `SlotMob`, `Teleport`, `Porte`, `Vitre`. Palette unique dans le même fichier.
- **Matières** : `Metal` seulement pour pièces explicitement métalliques, `Neon` seulement pour flammes/auréoles, reste `SmoothPlastic` (`CHANGELOG.md` ~l.914).
- **Sons** : 31 puis 37 sons synthétiques FFmpeg (`scripts/audio_synth*.py`) ; ids dans `Assets-crees.md` et `Config.SOUNDS`. Musique : décision utilisateur « aucune ».
- **Icônes** : Decals `Decal.Texture` lus via `LoadAsset` (`Icons`, repli emoji) ; l'image doit être approuvée par la modération. Visuels de fiche : `roblox/publication/art/`.
- **Achats créés (univers 10776613087)** : 46 produits/passes renommés (`publication/rename_log.json`) ; ids principaux dans `Journal/Decisions.md`. Non réutilisables pour un autre univers.

## 4. Gameplay : ce qui a marché, ce qu'il faut abandonner
**Marché / à reprendre** (jugement des notes, aucune donnée de joueurs réels : non vérifié) :
- Œuf → éclosion avec raretés, compteur « 1 sur N », pitié après 12 éclosions (`README.md`, `Odds.lua`).
- Éclosion 3D avec plancher d'animation par joueur et file pour éclosions multiples (décision utilisateur 11 déc.).
- Règles de design de l'utilisateur (26 nov.) : revenu/force strictement croissants avec la rareté (≥ x1,8 / ≥ x1,25), profils différents au sein d'une rareté, économie pièces 4 à 12 fois plus lente que le chemin Robux, joueur gratuit toujours en progression (`Decisions.md`).
- Monétisation transparente : plus aucun hasard payant, contenu connu avant paiement, œuf garanti ou à 3 choix (`audit/D_DECISIONS_UTILISATEUR.md`).
- Gardiens à IA par états (patrouille, alerte, poursuite, interception, retour), verrou de rareté du nid selon la progression, protection débutant, calendrier 30 j + série 7 j + agenda, énigme quotidienne de la Mère Poule, bestiaire 91 espèces, protections de base achetables.
- Cinématiques courtes, skippables, jamais bloquantes.

**À abandonner / à ne pas refaire** :
- Tapis roulant d'œufs payants au hasard : supprimé (`Config.BELT.enabled=false`), remplacé par un carrousel d'offres fixes.
- Hasard payant (potions de chance, double chance, relances) : retiré par décision utilisateur.
- Minimap : supprimée définitivement. Musique : aucune.
- Systèmes livrés puis désactivés faute de test : vitrine, évolution (« Évoluer »), classé en direct (`PvpLive.enabled=false`), bestiaire v2 (`petsV2Enabled=false`). Ne pas coder un système qu'on ne peut pas tester avant le lancement.
- Décor catalogue d'autres créateurs ; carte trop grande (1200 x 1200 → 188-269 puis 700 x 500) : viser petit dès le départ.
- Fonctions de combat/duel/échange très lourdes avant d'avoir validé la boucle de base (le jeu n'a jamais été joué en entier dans Studio).

## 5. Check-list du premier jour (10 règles)
1. Créer `obsidian-studio/Jeux/<jeu>.md` (ids univers/lieux) et un dossier dédié ; ne jamais réutiliser les fichiers d'un autre jeu.
2. Écrire d'abord le CONTRAT : boucle de jeu en 10 lignes, cibles de rythme chiffrées (temps pour chaque rareté/niveau), règles de monétisation. Les figer.
3. Copier la structure : modules purs `ReplicatedStorage` + hôtes fins ; `Data.lua`, `Layout`, `UiStyle`, `Onboarding`, `Assets`, `Easing.guard`.
4. Installer `scripts/setup-roblox-toolchain.sh`, créer `check.py` (avec résolution des `require` Rojo) et `build_place.py` avant la 1re feature ; manifeste mis à jour dans chaque commit.
5. Un seul système d'onboarding et une seule carte d'objectif dès le début.
6. Hub + partie dans la même expérience ; `StreamingEnabled=false` dans les `.project.json` ; Remotes créés avant tout `require` risqué.
7. Assets : uniquement Blender maison (STYLE.md) ou procédural, test de taille `GetExtentsSize`, repli procédural, rapport `[Assets]`.
8. Chaque action client : validée serveur, anti-rafale PAR ACTION, message de refus, reçus Robux idempotents ; revue sécurité par lot.
9. Un playtest Studio (2 clients) à CHAQUE lot, pas à la fin ; tenir `A_FAIRE_UTILISATEUR.md` et `VERIFICATION.md` datés (exécuté / relu / non testé).
10. Publier en privé par Open Cloud (`octet-stream`, Studio fermé), relire par GET, un commit « stable » avant tout lot de modèles, tag `backup/<jeu>-<date>` avant intervention importante.

## 6. Jamais testé dans Studio (tout le jeu : seulement tests purs et runtime factice)
Source : `tools/VERIFICATION.md` (« Playtest Roblox Studio : Non fait »), `A_FAIRE_UTILISATEUR.md` (chaque section « rien n'a été vu dans Studio »). Principaux points :
- Rendu : éclosion 3D (ViewportFrame, sens des rotations, fluidité mobile), textures teintées, lumières, eau animée (sens du courant), particules, environnement vivant, regard des pets.
- Réseau/Roblox réels : DataStore (verrou de session, migrations), MemoryStore, TeleportService hub→partie et amis, achats Robux et `ProcessReceipt`, PolicyService, `GetFriendsAsync`.
- Multijoueur : vol à 2 comptes, échanges, duels, boss collectif, corbeau, alarmes/protections, 10 joueurs.
- Modèles Blender chargés pour de vrai : taille, pivots, orientation des animations de combat (signes de rotation « non vérifiés »), PNJ, mobs, gardes, château/salon (`castle_interior_r2`, pièce `Teleport`).
- UI : téléphone portrait/paysage, cibles de 44 px, manette, infobulles par appui long (dépend de `GuiObject.Interactable`, non vérifié).
- Visite guidée, tutoriel 7 étapes, cinématiques de zone, écran de chargement (Decal à approuver).
- Économie réelle (la simulation est un modèle sans vol ni événements) et prix des protections (valeurs indicatives).
- Outils : selene (std Roblox non téléchargeable), stylua en écart sur des dizaines de fichiers, Lune récent non relancé sur tout (`VERIFICATION.md`, passes 2026-12-11/12) ; publication : visibilité PUBLIC et vignettes à faire par l'utilisateur.
