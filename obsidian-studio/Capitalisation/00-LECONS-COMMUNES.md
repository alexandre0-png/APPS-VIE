---
type: capitalisation
maj: 2026-12-12
jeux: [Jeu 1 Chipe-Œufs, Jeu 2 Rodéo]
---
# Leçons communes Jeu 1 + Jeu 2 : à lire avant tout nouveau jeu (Jeu 3 ski ou suivant)

Détails : [[REX-JEU-1-Chipe-Oeufs]] · [[REX-JEU-2-Rodeo]]. Aucun test Studio réel n'a validé les correctifs récents des deux jeux : tout ce qui suit vient de notes, de code relu et de tests purs.

## 1. Les 8 constats qui se répètent dans les deux jeux
1. **Tests verts, jeu cassé.** Le faux runtime (Lune/lupa) ne voit ni échelle FBX, ni caméra, ni physique, ni `LoadAsset`, ni réplication. Chaque lot jouable exige un playtest Studio avant le lot suivant.
2. **Échelle FBX** : cm importés ×100 (Jeu 1 étals/kiosque, Jeu 2 bateau/enclos). Export en studs + assertion `GetExtentsSize` dans un test + `ScaleTo` toujours relatif.
3. **`require` ou ordre de boot fautif** tue tout le serveur (Jeu 1 joueur dans le ciel). `check.py` résout les `require` sur l'arbre Rojo réel ; Remotes créés avant tout code risqué.
4. **Sauvegarde** : delta (jamais maximum) pour les monnaies, verrou de session appliqué (pas seulement présent), crédits gelés si verrou perdu, reçus idempotents, aucune écriture si le chargement a échoué.
5. **Produits Robux et état de vente** : créer un produit seulement une fois son effet livré et testé ; un seul drapeau d'état de vente ; ne jamais exécuter un ordre de mise en vente relayé entre sessions.
6. **Documents d'état périmés** (PROJECT_STATUS, VERIFICATION.md, SUIVI-GLOBAL) : un seul fichier d'état par jeu, réécrit d'après le code à chaque lot, entrées datées « exécuté / relu / non testé ».
7. **Économie et cibles qui changent** (3 revirements Jeu 1, D10→D12 Jeu 2) : page de règles de 10 lignes + cibles de rythme chiffrées validées AVANT le code ; simulateur comme source des chiffres.
8. **Contenu en largeur avant la profondeur** (24 boss, 8 îles, 91 espèces pour peu de jouable) : une tranche verticale jouable de bout en bout avant de générer le reste.

## 2. Socle technique à copier (ne pas réécrire)
| Besoin | Jeu 1 (branche `claude/lucid-wozniak-o23lf0`, dossier `roblox/`) | Jeu 2 (`jeu-2-rodeo/src/ReplicatedStorage/WildRush/`) |
|---|---|---|
| Sauvegarde + verrou + repli Studio | `ServerScriptService/Data.lua`, `Diag.lua` | `SaveMerge`, `SaveRetry`, `SessionLock`, `LockGuard`, `StudioFallback` |
| Achats idempotents | `Shop*`, `ProcessReceipt` | `Purchases`, `ShopCatalog` (drapeau `Sale`) |
| Revenu passif/zoo | `Rules`, `Odds`, `tools/sim_economy.py` | `ZooIncome`, `tools/economy_sim.py` |
| UI/layout testés | `Layout`, `UiStyle`, `Onboarding` | `HudLayout`, `HudText`, `TutorialCourse` |
| Chargement d'assets sûr | `Assets.lua` (parallèle, repli, rapport) | `AssetLoader`, `PartColor` (`Nom__RRGGBB`) |
| Animation procédurale de modèles non riggés | `PetAnim*` (branche blender) | `AnimGroups/AnimPivots/AnimProfiles` |
| Caméra | `CinematicKit`, `Cinema` | `CameraStabilizer`, `RideSmooth` (jamais de dérivée d'une pose répliquée brute) |
| Outils | `check.py`, `build_place.py`, `run_tests.py` | `run_tests.sh`, `publish.sh --confirmed` |
Jeu 3 (`jeu-ski/`) a déjà `Economy.grant/spend`, `PlayerData`, `RemoteRouter`, `AntiExploit` : vérifier qu'ils intègrent les points 4 et 5.

## 3. Modèles Blender
- IDs : Jeu 1 `roblox/blender/uploaded_ids_*.json` (+ `UPLOADED_IDS.md`) ; Jeu 2 `jeu-2-rodeo/art/out/assets_ids*.json` ; tout dans `obsidian-studio/Assets/Assets-crees.md`. IDs de modèles valables d'un jeu à l'autre dans le même compte ; produits Robux non réutilisables entre univers.
- Conventions communes : 1 unité = 1 stud, pivot au sol, avant = −Y Blender, `Nom__RRGGBB[__cle]`, ≤ 40 pièces, néon rare, pièces nommées par groupe animable (attention `Moustache`/`tache`, `Ecaille`/`aile`).
- Réutilisable pour un autre jeu : animaux (savane, jungle, désert, neige, îles), décor (arbres, rochers, arènes), FX de combat, œufs, icônes, textures tuilables, sons FFmpeg synthétiques. Le style des deux jeux diffère : vérifier la cohérence avant réemploi.
- `/tmp/bpyenv` disparaît : reconstruire avec `pip install bpy` (voir `Studio/Outils`).

## 4. Gameplay : décisions utilisateur qui valent pour tous les jeux
Pas de hasard payant ; contenu connu avant paiement ; joueur gratuit toujours en progression ; revenu passif ≤ 30 % du revenu actif ; pas de minimap ; pas de modèle d'autres créateurs ; cinématiques courtes et skippables ; un seul onboarding (3 à 7 étapes, passable) ; colère/jauge mortelle jouée 5 minutes avant d'être figée.

## 5. Check-list jour 1 (fusion des deux REX)
1. Page économie de 10 lignes + cibles de rythme chiffrées, validées, avant code.
2. Squelette qui boot dans Studio le jour 1 (`rojo build`, publication privée, ligne de diagnostic client).
3. `check.py` + manifeste + `run_tests` + toolchain installée avant la première feature ; manifeste à jour dans chaque commit.
4. Sauvegarde/verrou/reçus copiés d'emblée, avec tests d'invariants (un reçu = une livraison ; échec de sauvegarde = rien livré).
5. Serveur autoritaire, remotes à liste fermée, anti-rafale PAR action, message de refus.
6. Mesure d'échelle/pivot/orientation de chaque modèle importé ; `Anchored/CanCollide/CanQuery/CanTouch` explicites.
7. Un playtest Studio par lot (2 clients) ; un seul tableau « à tester dans Studio ».
8. Un fichier d'état par jeu, un CHANGELOG, un journal de décisions daté.
9. Tranche verticale jouable avant largeur de contenu.
10. Revue QA + sécurité par lot, boucle ≤ 3 tours ; Lune ET lupa avec délai global ; publication privée Open Cloud, Studio fermé, relecture par GET.

## 6. Points ouverts à signaler (au 2026-12-12)
- **Jeu 2** : `ShopCatalog.ForSale = true` dans le code (v60) alors que SUIVI-GLOBAL dit « en attente de décision ». État de vente réel des produits non vérifié côté plateforme.
- **Jeu 1** : jamais joué en entier dans Studio ; `roblox/tools/VERIFICATION.md` périmé.
- **Jeu 3** : en pause (7 sessions) jusqu'à la fin des Jeux 1 et 2.
