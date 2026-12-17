# Jeu 2 Rodéo : nettoyage du code inutile (v107)

Branche `nettoyage-v107`, partie de `6d70ecd` (claude/jolly-cannon-w2wx5h). Non poussée. Objectif : retirer le code mort sans aucun changement de comportement : pas de règle de jeu, de prix ni de produit modifiés, rien de publié. Méthode et exclusions reprises de `audit-final/A-code-mort.md` (l'audit A de décembre a déjà retiré Boss.lua, l'ancien apprivoisement, l'ancien panneau zoo, etc.).

## Méthode

- **`tools/deadcode.py`** (nouveau, lecture seule) : modules jamais cités, fonctions publiques jamais appelées hors de leur fichier (séparées en « aucun » et « tests seulement »), clés jamais lues de GameConfig, Theme et Assets (hors `Legacy`), remotes déclarés d'un seul côté, drapeaux Launch, TODO, `if false` et code après `return`. Les commentaires sont retirés avant la recherche. Les appels dynamiques par chaîne ne sont pas suivis : chaque résultat a été vérifié à la main (`grep -rnw` dans src, tests, notes).
- **selene** (std luau, lint `unused_variable`) pour les locales et paramètres inutilisés.
- Actions `Update` serveur → client croisées avec les handlers du client.
- Pour chaque commit : tous les tests Lune verts (lancés en parallèle pendant le travail ; `tools/run_tests.sh` officiel pour la validation finale), `stylua --check src` et `rojo build`.

## Supprimé (7 commits)

| Commit | Élément | Lignes | Raison et preuve |
|---|---|---|---|
| 52599ee | `tools/deadcode.py` (ajout) | +192 | Outil de détection, relançable : `python3 jeu-2-rodeo/tools/deadcode.py all` |
| 6051974 | `src/ReplicatedStorage/WildRush/ShopRotation.lua` | −32 | Rotation quotidienne de l'ancien panneau boutique, supprimée avec le nettoyage client. Aucun `require` ni nom dans src. 4 tests de `tests/entitlements.luau` ne couvraient que ce module : retirés |
| e8564d1 | `AssetLoader.colorizeVariant` | −36 | Doublon du chemin générique de `VariantPalette.recolor`, remplacé par `AssetLoader.applyVariant`. 0 appel (`.colorizeVariant`). Commentaire de `VariantColor.lua` corrigé |
| e8564d1 | `Habitats.islandMults`, `WildMotion.animSpeed`, `AlbumUI:ViewportCount` | −24 | 0 appel dans src ni tests |
| e8564d1 | `UiKit.shadow`, `UiKit.hexSegment` | −46 | 0 appel (la barre de niveau d'habitat passe par ZooUI / MenuKit.segBar) |
| e8564d1 | `Levels.lua` : ancien moteur de niveaux (levelsDone, unlockedSpecies, varietyThreshold, varietiesFound, bossUnlocked, islandDone, families, stats, objectives, levelDone, stars, path, current, familyIncome + VarietyThresholds, BossVarieties, Family, FamilyIncome) | −215 | Remplacé par Objectives / IslandProgress / ProgressionTables. Seuls `penSlots` et `allPenSlots` sont lus (Progress.lua). `tests/levels.luau` passe de 46 à 7 checks : les 39 retirés ne testaient que ce code |
| 63da6aa | Theme.Palette `SkyBlue`, `Cyan`, `CyanDull`, `SlateBlue`, `PadBlue`, `PadPaper`, `PadClip`, `PadInk`, `TabYellow`, `TabBlue` ; `Theme.UI.Shadow`, `Theme.ShadowOffset`, `Theme.ShadowTransparency` ; GameConfig `Flight.FallTime` | −16 | `grep -rnw` : la définition seule (le seul lecteur des ombres était UiKit.shadow). `tests/retours2menus` vérifie justement que `PadClip` n'est plus lu |
| e248c72 | `Revive.lua` : `err` de `pcall` ; `Progress.lua` : `owned, total` (vue) | −1 | selene `unused_variable`. `Variants.ownedCount` est pur : aucun effet perdu |
| 4de89a3 | Remotes `ZooUpgrade` / `ZooCollect` + handlers + `Progress.upgrade` / `Progress.collect` | −78 | Aucun script client ne les déclenche depuis la suppression de l'ancien panneau zoo. Le zoo passe par `ZooAction`. La surface d'attaque est réduite et le serveur perd 2 locales racine (168 → 166). Dans `tests/runtime.luau`, les 4 envois passent par `ZooAction` avec la même intention : prix serveur, arguments hostiles, gain de collecte calculé par le serveur. Scénario et vérifications inchangés |
| f02ce86 | `art/out/preview` : 76 vues unitaires PNG | 48 Mo | Rendus de contrôle régénérables, cités par nom nulle part (code, tests, outils, notes). Les planches contact citées par la doc sont gardées. Récupération : `git checkout 6d70ecd -- jeu-2-rodeo/art/out/preview` |
| f02ce86 | `blender/PREP.md` → `blender/README.md` | ±29 | PREP ne décrivait que la chaîne v1. Le README classe la chaîne actuelle `v5_*` et les scripts **historique** (v1 à v4). Aucun script n'est supprimé |

## Chiffres avant / après (`6d70ecd` → HEAD)

| | Avant | Après | Écart |
|---|---|---|---|
| src (.lua) | 62 454 l. | 62 012 l. | −442 |
| tests (.luau) | 51 843 l. | 51 678 l. | −165 |
| tools (.py, .sh) | 2 419 l. | 2 611 l. | +192 (deadcode.py) |
| Fichiers versionnés de jeu-2-rodeo | 791 | 715 | −76 |
| Poids versionné de jeu-2-rodeo | 95,6 Mo | 46,6 Mo | −49 Mo |
| Modules src | 176 | 175 | −1 |
| Locales racine client / serveur | 95 / 168 | 95 / 166 | serveur −2 |
| Suite `tools/run_tests.sh` (142 fichiers) | 183,6 s puis 241,1 s (2 mesures, rc=0, 0 ECHEC) | 217,8 / 233,5 / 233,3 s (rc=0, 0 ECHEC) | ≈ égal : machine partagée, l'écart entre mesures (±30 s) dépasse le gain (≈40 checks retirés, runtime.luau ≈58 s inchangé) |

## Conservé volontairement

- **Assets.Legacy** (ids de retour arrière), **Assets.bridge** (réservé, `tests/art_pose`), **Assets.MinAnimalHeight** (tests de conformité des animaux).
- **BossSkins.lua** : aucun `require` dans src, mais c'est la table de prix des skins de boss contrôlée par `tests/skins.luau` (prix du catalogue = prix BossSkins) et `seasonpass`. Ce sont des données produit : décision de l'utilisateur.
- **Modules et fonctions réactivables par un drapeau Launch** : partie avancée du zoo (`ZOO_TABS_ADVANCED` : CalendarUI, Construire, ZooShop, ZooName, ZooStats, DeckDecor), photo (`PHOTO`), compteur de saison et SeasonPass (`SEASON_COUNTER`), missions hebdomadaires et succès, `SOON_ITEMS` et les produits `Sale = false` (ForSale). Tous les drapeaux sont lus dans src : aucun drapeau obsolète.
- **Fonctions appelées seulement par les tests** (≈70, liste : `python3 tools/deadcode.py functions`). Elles sont gardées parce que ce sont des aides de conformité (ButtonGuard.*, Segments.validateChain, Objectives.validateIsland, Profile.validateTransition/clientForbiddenFields, Scenery.assetSizeOk, HudLayout.bubble…), des points d'injection des bancs de test (MissionsUI:OnProgress, Track.CachedAnimals, ProcessReceipt) ou de petites API pures documentées (Dex.*, Economy.newWallet, Spawner.rarityOf, Zones.at, Variants.odds/bossNeeded, Flight.inCircle, Guide.paceLimit, ShopCatalog.needsConfirm, ShopModel.confirmText…). Les retirer obligerait à réécrire des tests de règles sans rien gagner en exécution.
- **Zoo.lua** (ancien modèle de zoo) : il sert encore à désérialiser `profile.Zoo`, à calculer la vue `Pending/Income/NextCost` et au zoo de repli avant le chargement du zoo évolutif. `Zoo.collect` et `Zoo.handleUpgrade` ne sont plus appelés par src depuis ce nettoyage (tests `zoo.luau` seulement) : voir la dette 1.
- **Action `Update` « Brake »** : émise sans handler client. Elle est gardée volontairement comme trace pour les tests (commentaire WildRushServer, tests/sautattente).
- **Paramètres inutilisés de signatures publiques** (`Track:Animate` px/pz/dt, `LionBoss.applyVictory` cfg, `Visitors.spawn` state, `Progress.onCapture` animal, `tutorialStep` dt) : appelés avec ces arguments ailleurs, on ne change pas l'arité.
- **Doublons apparents, vérifiés, pas fusionnés** :
  - UiKit et MenuKit ont 7 noms communs (round, stroke, text, card, button, popIn, minText), mais leurs signatures diffèrent (position/taille contre rectangle `r`) et leurs effets aussi (popIn 0,92 contre 0,94, mode de contour Border). MenuKit est dans ReplicatedStorage pour être chargé par les tests et ne peut pas requérir UiKit (StarterPlayerScripts). Les fusionner changerait le rendu.
  - VariantPalette, VariantColor et VariantPalettes ne font pas doublon : ce sont trois couches (données générées par `gen_variant_palettes.py`, calcul de couleur générique, recoloration par pièce).
- **Scripts Blender v1 à v4** : ils ont produit des assets téléversés, encore référencés ou gardés comme ids de retour arrière. `make_*_v1.py` sert aussi à `dump_voxel_parts.py` (→ `tests/data/voxel_v1_parts.json`). Ils sont marqués « historique » dans `blender/README.md`.
- **build/WildRush.rbxl**, les FBX de `assets/` et `art/out/models*` (sources des assets téléversés), et `art/briefs/` (idées d'art, décision de l'utilisateur).
- **Tests** : les 144 fichiers `tests/*.luau` sont tous lancés par `run_tests.sh` ; aucun script de test cassé ; `tests/lib/fakeserver.luau` est utilisé. Aucun test qui échouait n'a été supprimé.

## Vérifications

- `tools/run_tests.sh` lancé 3 fois de suite après le dernier commit de code : rc=0 à chaque fois, aucune ligne « ECHEC », 142 fichiers.
- `stylua --check src` : propre. `rojo build default.project.json -o /tmp/x.rbxl` : OK.
- Tout a été vérifié par Lune et le faux runtime, rien dans Studio. Pour le contrôler dans Studio : ouvrir le zoo, les menus, l'album (les fonctions retirées n'y étaient pas appelées), puis améliorer un habitat et encaisser (le chemin ZooAction ne change pas).

## Dette technique restante (5 points)

1. **Ancien modèle Zoo.lua** : il double le zoo évolutif (ZooService / ZooState). Il ne sert plus qu'au repli avant le chargement et à la vue `Zoo` (Pending, NextCost) de `Progress.view`, qu'aucun script client ne semble lire (grep `progress.Zoo` vide dans StarterPlayer, à confirmer). Il faudra ensuite retirer la vue, `Zoo.collect/handleUpgrade/upgrade` et leurs tests. Le champ de profil `Zoo` doit rester pour les anciennes sauvegardes.
2. **Fonctions appelées seulement par les tests (≈70)** : il faut trier ce qui est une vraie API de règle (à brancher ou documenter) et ce qui est abandonné (Dex.pokedex/newCollection, Economy.newWallet, SeasonPass.seasonOf, Catalog.byIsland, MissionBoard.newBoard, Visitors.arrivalRate…), puis supprimer l'abandonné avec ses tests.
3. **UiKit et MenuKit** : deux boîtes à outils d'interface en parallèle. Il faudrait déplacer les briques communes (round, stroke, popIn) dans un module pur partagé de ReplicatedStorage et choisir une seule valeur d'animation, puis le valider dans Studio parce que le rendu change.
4. **Fichiers monolithiques** : WildRushServer (3 280 l., 166 locales racine sur 180), Scenery (2 198 l.), ZooUI (1 831 l.) et `tests/runtime.luau` (≈6 400 l., 60 s, la moitié de la suite). Il faudrait découper le serveur en services (course, revive, boss) et le banc de test par scénario, pour paralléliser la suite et garder de la marge sous la limite des 200 registres.
5. **Îles en sommeil (Desert, PurpleCanyon, Snow) et tests aux noms historiques** (audit2, auditv97/100/106, finalfix, d2merge, d2repeat, securityfix…). Les îles gardent des données dans Catalog, ZooData, Scenery et LightingProfiles, plus des FBX v1, pour la compatibilité des sauvegardes. Les tests se recoupent probablement avec runtime.luau. Les deux demandent une décision produit et une passe de dédoublonnage des tests, sans perte de couverture.
