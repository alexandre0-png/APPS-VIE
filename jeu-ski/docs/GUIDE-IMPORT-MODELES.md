# Guide d'import des modèles 3D — MISE À JOUR 2026-12-16 : import manuel plus nécessaire
Les 41 modèles (v2 prioritaires) sont téléversés comme Models par Open Cloud et approuvés ; ids dans `Config/DecorAssets.luau` (source : `assets/models/ids.json`). Le jeu peut les charger par `InsertService:LoadAsset` côté serveur (à coder par Montagne, avec repli procédural). Reste manuel / non fait : textures (images PBR et leurs SurfaceAppearance), contrôle visuel en Studio. Le texte ci-dessous reste valable pour un import manuel de secours.
(Ancien titre : Guide d'import manuel, NON EXÉCUTÉ)
Source : `jeu-ski/assets/fbx/` (38 FBX), `assets/MESURES.txt` (tailles mesurées après réimport), `assets/textures/` (6 PNG 512×512). Cibles : `Config/DecorModels.luau` (33 modèles, 40 pièces max, `Nom__RRGGBB`). Les tailles mesurées correspondent aux tailles cibles ; seuls les `Sign_Trail_*` ont une profondeur de 1 stud (0,5 dans PLAN-STATION §7, la valeur du Config fait foi).

## Avant de commencer
1. Ouvrir la place 89525919353800 (univers 10785783231) dans Studio, puis synchroniser le code (Rojo : `rojo serve jeu-ski/default.project.json` + plugin, ou `rojo build` → .rbxl).
2. Faire le test 1 (pièces de substitution) AVANT l'import : voir `CHECKLIST-TEST-STUDIO.md`. Un défaut de physique ou de code se lit mieux sans les modèles.

## Import
1. Ordre : `sign` (6 petits, validation rapide) → `vegetation` (5 arbres + 5 LOD1) → `rock` → `lift` → `village` → `lift` stations. Un groupe à la fois, test visuel entre chaque.
2. Pour chaque FBX : Avatar/Home → **3D Importer** → *Import as* **Model**, échelle **1 (1 unité = 1 stud)**, décocher « Insert in Workspace », cocher *Anchored*. Regarder la fenêtre d'aperçu : aucune erreur de pièces ni de matériaux.
3. Contrôle de taille : la boîte englobante (`Model:GetExtentsSize()`) doit égaler `size` de `DecorModels` (tolérance 0,05 stud). Barre de commande : `print(game.Selection:Get()[1]:GetExtentsSize())`.
4. Textures : téléverser les 6 PNG (Asset Manager → Images), puis poser le `TextureID` sur les pièces concernées (aiguilles = épicéas/mélèzes, bardeaux = toits, caoutchouc = tapis/sièges, neige = neige, rondins = chalets, toile = tapis couverts). Le nom de pièce `Nom__RRGGBB` donne la teinte `Color3` multipliée par la texture.
5. Ranger dans `ServerStorage/DecorModels/<nom exact>` (nom = champ `name` de `DecorModels`). Les 5 LOD1 vont dans `ServerStorage/DecorModels/LOD/`.
6. Les repères de substitution portent l'attribut `ModelName` (TrackBuilder, VillageBuilder, SignBuilder, LiftService). **Le remplacement par le modèle nommé n'est pas encore codé** (aucun script ne lit `ServerStorage/DecorModels`) : c'est le premier développement à faire après import, par la session Montagne (`docs` : INTERFACES « Décor »).

## À brancher / surveiller (liste de l'orchestrateur, détails non revérifiés dans le code)
- Planche `Sign_*` : texte de piste (SignPlan/SignBuilder) à poser sur la face avant du panneau (SurfaceGui).
- Lueur `Lamp_Night` : `PointLight`/`SpotLight` à ajouter, activée par l'heure de jeu ; attribut `ModelName` déjà posé par SignBuilder.
- Fenêtres des chalets et bâtiments : matériau `Neon` ou lumière nocturne à brancher.
- Neige des épicéas : défaut connu, rendue en plaques. Deux réglages testés dans Blender le 2026-12-16 (seuil 0.10 : tout blanc, 4348 triangles ; seuil 0.24 : artefact de pointe + 3388 triangles, hors budget 3 k) : abandonnés, FBX d'origine conservés. Il faut changer l'algorithme `snow_on` (neige par faces), pas ses seuils.
- Falaises : défaut connu, strates visibles.
- Enseigne des bâtiments : à brancher (nom du commerce).
- `Office_Pistes` : tour enfouie CORRIGÉE dans Blender le 2026-12-16 (tour sortie du mur avant, cabine au-dessus du faite ; FBX remplacé, mêmes dimensions 60×30×44, 27 pièces, 2494 triangles ; aperçu `assets/apercu/Office_Pistes.png`). Non vérifié dans Studio. Source modifiée : `assets/src/make_buildings.py` (diff contre `roblox/blender/ski/src`, à reporter dans `roblox/` par la session propriétaire).
- Gares de télécabine : intérieur non contrôlé ; vérifier que le siège et l'accès joueur ne sont pas bloqués par une pièce solide.

## Critères de réussite
Le modèle apparaît à la place du repère, à la bonne taille et au sol, sans collision parasite sur la piste (`CanCollide` faux sur les décors hors bâtiments), ≤ 40 pièces, FPS inchangés sur mobile émulé (streaming actif).
