# A3 : AUDIT INTERFACE ET EXPÉRIENCE JOUEUR (lecture seule)

Tête 8249046, branche claude/lucid-wozniak-o23lf0. Aucune modification de code. Je ne vois aucun rendu : chaque constat est marqué
**[CODE]** (établi par lecture/arithmétique du code) ou **[STUDIO]** (à confirmer dans Roblox Studio). Les tailles de texte « en pixels » d'un
BillboardGui sont des pixels d'écran (Size en Offset) : elles ne rétrécissent PAS avec la distance.

Priorités : P1 bloquant, P2 fonctionnement, P3 visuel, P4 finition.

---------------------------------------------------------------------------------------------------------------------------------------------

## 1. Inventaire des étiquettes monde (BillboardGui / SurfaceGui)

| # | Où (fichier:ligne) | Type | Taille | Offset / portée | AlwaysOnTop | Remarque |
|---|---|---|---|---|---|---|
| L1 | Builder.lua:53-75 `sign()` (utilisé ~25 fois : Builder 2052, 2152, 2208, 2234, 2409, 2416, 2437, 2449, 2504, 2613, 2688, 2734, 3121, 3126 ; Scenery 559, 578, 672 ; Main 753, 829, 840, 2567) | Billboard | 190 à 340 x 56 px (défaut 200), texte 18 px (parfois 20) | StudsOffsetWorldSpace Y 1,2 à 11 ; MaxDistance 70 | non | Cause principale des « textes trop grands » : taille écran constante de 0 à 70 studs |
| L2 | Builder.lua:2530-2566 `BeltPanel` (« 🛤️ TAPIS DU MARCHÉ · raretés ») | Billboard + Frame | **440 x 168 px**, textes 18/12/12/16 px | Offset monde Y 6,5 sur un poteau de 9 ; MaxDistance 80 | non | 440 px > largeur d'un téléphone portrait (360) |
| L3 | Main.server.lua:2555-2567 étiquette de chaque œuf du tapis (« Commun\n🪙 27 », « 🎁 Œuf de bienvenue de X\nGratuit ») | Billboard (via sign) | 200 x 56 px | Y 3 ; 70 | non | Jusqu'à `Config.BELT.maxEggs` = 12 étiquettes simultanées sur 60 studs de tapis |
| L4 | Main.server.lua:829, 840 (étiquette d'œuf / de pet de chaque emplacement de base) | Billboard (via sign) | 200 / 220 x 56 | Y 3 / labelY ; 70 | non | Jusqu'à 20 emplacements par base, bases voisines visibles |
| L5 | Builder.lua:2688 portails de voyage (« 🌀 Arène », « 🌀 Pont du Château\n🔒 chapitre 6 ») | Billboard | 190 x 56 | **Y 11** (arche) ; 70 | non | |
| L6 | Builder.lua:2703 tapis de retour « 🌀 Place du marché » | Billboard | 190 x 56 | Y 4,5 ; 70 | non | Texte demandé par l'utilisateur |
| L7 | Builder.lua:2208 « ✨ Le Grand Œuf ✨ » | Billboard | 340 x 56 (2 lignes à 20 px : coupé) | Y h/2+3 ; 70 | non | Hauteur 56 px pour 2 lignes de 20 px : texte rogné **[STUDIO]** |
| L8 | Builder.lua:2234 « 🐔 Mère Poule » ; 2409 nom de rival ; 2416 ★ ; 2437 « 🔒 zone » (300 px) ; 2449 « Enclos sauvage » ; 2504 « PISTE D'ENTRAÎNEMENT » (300 x 56, 2 lignes) | Billboard | 200 à 300 x 56 | Y 0 à 10 ; 70 | non | Même défaut de hauteur sur les textes à 2 lignes |
| L9 | Scenery.lua:559, 578, 672 « Boutique d'œufs », 3 étals, « ARÈNE DES PETS » (280 x 56, 2 lignes) | Billboard | 200 à 280 x 56 | Y 2,5 à 6 ; 70 | non | |
| L10 | Scenery.lua:149-162 tableau du château | Billboard | 360 x 200 | MaxDistance 110 | non | Pas de StudsOffset ; 360 px = toute la largeur d'un téléphone |
| L11 | Scenery.lua:351-361 `InteractiveIcon` (nids, secrets) | Billboard | 40 x 40, texte scalé | Y 7 ; **90** | non | Un par nid : nombreux |
| L12 | Main.server.lua:626-636 `NewbieBadge` (🐣 sur la tête) | Billboard | 44 x 44 | Y 3,2 ; 80 | non | OK |
| L13 | Main.server.lua:702-712 `CarryBeam` colonne de lumière | Billboard | 22 x 640 | ExtentsOffset ; Config.CARRY.beamRange = 120 | **oui** (voulu : « visible de loin ») | Traverse les murs par conception |
| L14 | Main.server.lua:1077-1090 `OddsBillboard` « ✦ 1 sur N ✦ » à l'éclosion | Billboard | 220 x 44, TextScaled | Y 9 ; **160** | **oui** | 6 s (HATCH_FX.billboardSeconds) ; texte traverse les murs jusqu'à 160 studs |
| L15 | Main.server.lua:4890-4895 repli de décor d'événement | Billboard | 220 x 40 | Y 5 ; 80 | non | |
| L16 | Decor.lua:738-752 `DecorLabel` | Billboard | 200 x 44, texte 20 px | Y 2,2 ; 70 | non | Ancré à la pièce la plus haute du modèle |
| L17 | Sellers.lua:299-318 `SellerBillboard` (4 lignes : 28/20/16/16 px) | Billboard + Frame | **280 x 132** | Y 3,4 ; 60 (SellersData.lua:30) | non | Carte pleine à 60 studs |
| L18 | Client.client.lua:2271 `NpcBubble` (❗ + nom) | Billboard | 140 x 64 | Y haut du PNJ +1,5 ; 90 | **oui** | Traverse les murs |
| L19 | Client.client.lua:1003 pose de victoire | Billboard | 90 x 90 | Y 3 | oui | Éphémère (1,6 s) |
| L20 | HenUi.lua:272-285 `HenAlert` ❗ | Billboard | 46 x 52 (texte 44 px) | Y 8,5 ; Config.HEN.alertRange = 150 | **oui** | Visible à 150 studs à travers tout |
| L21 | Builder.lua:2180-2205 panneau d'énigme (SurfaceGui 720 x 300, textes 40 / 29) ; 2622-2636 planche de base (SurfaceGui 720 x 168, TextScaled) | Surface | CanvasSize fixe | LightInfluence 0 | n/a | Lisibles de près seulement ; pas de distance max propre **[STUDIO]** |
| L22 | Sellers.lua:290 `EtiquetteGui` (SurfaceGui, PixelsPerStud 40, TextScaled) | Surface | échelle monde | | n/a | Déjà bon : taille liée à la planche |
| L23 | Hub (HubWorld.lua:45-69 `billboard`) : titre 360 x 70, consigne 360 x 40, amis 300 x 90, château 420 x 130, portails 230+40 x 44 / 200 x 30 (Config.PORTAL_LABEL, maxDist 40) | Billboard | px fixes | 140 par défaut, 40 portails | non | Le hub limite déjà les portails au plus proche (HubClient). Les 3 grosses planches du hub gardent 360 à 420 px |
| L24 | Hub : panneaux explicatifs (HubWorld.lua:272-310) | Surface | 600 x 360, texte 27 | | n/a | Lisible de près seulement |

Aucun script client ne redimensionne les BillboardGui selon la distance caméra (grep : Culling.client.lua ne fait qu'activer/désactiver par
zone ; LightLod idem). **Établi [CODE]**.

### A1 [P3] Étiquettes en pixels fixes : « texte trop grand »
- **Symptôme** : à 5 comme à 70 studs, « 🌀 Place du marché », « TAPIS DU MARCHÉ », noms de zones occupent 190 à 440 px de large ; plusieurs
  étiquettes proches se chevauchent ; sur 360 px elles remplissent l'écran. **[CODE]** pour la taille fixe ; ressenti exact **[STUDIO]**.
- **Cause** : `Size = UDim2.fromOffset(...)` partout (Builder.lua:57, 2530 ; Scenery 149, 351 ; Sellers 299 ; Decor 741) et MaxDistance 60 à 160.
- **Correction minimale proposée (mécanisme commun)** : un module `ReplicatedStorage/WorldLabel.lua` (pur pour le calcul, testable) + une boucle
  client unique `StarterPlayerScripts/WorldLabels.client.lua` :
  1. toute étiquette monde reçoit le tag `WorldLabel` et des attributs `Kind` (`sign` | `panel` | `icon` | `bubble`) ;
  2. 5 fois par seconde, pour chaque étiquette taguée (liste mise en cache par GetInstanceAddedSignal/RemovedSignal, jamais GetDescendants) : distance
     caméra `d` -> `scale = clamp(ref / d, 0.45, 1)` appliquée à `Size` (largeur et hauteur de base lues dans des attributs `W`, `H`), `MaxDistance`
     par `Kind` (sign 35, panel 45, icon 40, bubble 45) et fondu de `TextTransparency` entre 70 % et 100 % de MaxDistance ;
  3. sur écran étroit (`min(ViewportSize) < 500`) multiplier par 0,8 ;
  4. `sign()` (Builder.lua:53) devient la seule fabrique : hauteur calculée depuis le nombre de lignes (`#lignes * taille * 1,25`) pour supprimer le
     rognage des textes à 2 lignes (L7, L8, L9) ; AlwaysOnTop reste faux.
  Variante sans script : passer à `Size = UDim2.fromScale(w_studs, h_studs)` (taille en studs : la perspective rétrécit déjà le texte) avec
  `TextScaled` + `UITextSizeConstraint` (Min 8 / Max 22). Plus simple, mais le texte lointain devient illisible : garder MaxDistance <= 40.
- **Risque** : sous-lisibilité des étiquettes de vente (Sellers) si MaxDistance baisse ; coût CPU de la boucle (borné : ~100 étiquettes à 5 Hz).
- **Test auto** : `tests/worldlabel.luau` (fonction pure : monotone, bornes, fondu) + règle `check.py` : « tout `Instance.new("BillboardGui")` en
  serveur doit porter un tag `WorldLabel` ou un commentaire `-- label:exempt` », et « pas de `Size` Offset > 260 px ».

### A2 [P2] Panneau du tapis 440 x 168 px plus large que l'écran portrait
- **Preuve** : Builder.lua:2530 `g.Size = UDim2.fromOffset(440, 168)`, MaxDistance 80 (2534). Largeur écran portrait 360 (téléphone étroit).
- **Symptôme** : le panneau, avec titre « 🛤️ TAPIS DU MARCHÉ · raretés » (2566), est coupé sur les côtés dès qu'on regarde le poteau. **[CODE]**
  pour 440 > 360 ; coupure effective **[STUDIO]**.
- **Cause** : taille en pixels, pas de borne par écran.
- **Correction** : réduire à 300 x 120 px + `Kind = panel` (A1), MaxDistance 45, texte 14/11/11/13 ; ou le transformer en SurfaceGui sur le poteau
  (panneau fixe, taille monde, aucun souci d'écran) : option recommandée (même technique que Sellers.lua:290).
- **Risque** : `Main.beltPanelUpdate` écrit dans `world.belt.panel.*` (Main.server.lua:2575) : conserver les 4 TextLabel nommés. **Test** : assertion
  `Size.X.Offset <= 320` via check.py + test existant du tapis.

### A3 [P3] Étiquettes qui traversent les murs (AlwaysOnTop = true) et cinématiques
- **Preuve** : Main.server.lua:1081 (OddsBillboard, 160 studs), HenUi.lua:278 (❗ 150 studs), Client.client.lua:2271 (NpcBubble 90). Les
  cinématiques (Cinematics.client.lua) n'ont AUCUN texte monde : leurs textes sont des ScreenGui (légende 40-44 : `UITextSizeConstraint` 12 à 28,
  carton de titre 18 à 54, 55-77, 109-125, ZIndex plein écran) et donc bornés. Mais `grep Billboard|Label` dans Cinematics.client.lua ne trouve
  AUCUNE désactivation des étiquettes monde : pendant la caméra scriptée, toutes les étiquettes `sign()` (taille fixe) sont rendues très près, et
  les `AlwaysOnTop` apparaissent à travers les bâtiments. **[CODE]** ; rendu **[STUDIO]**.
- **Correction** : dans le mécanisme A1, un attribut `workspace:SetAttribute("CineActive", true)` (posé par Cinematics.client au début/fin) fait
  masquer tous les `WorldLabel` (Enabled = false) ; `OddsBillboard` passe à `AlwaysOnTop = false`, MaxDistance 60 ; `NpcBubble` MaxDistance 45.
  Garder AlwaysOnTop pour CarryBeam (voulu) et HenAlert mais à 60 studs.
- **Risque** : l'alerte de la Mère Poule moins visible (c'est le but). **Test** : check.py « AlwaysOnTop = true seulement dans une liste blanche ».

### A4 [P3] Étiquettes en grand nombre : tapis (12 œufs) et bases (20 emplacements)
- **Preuve** : L3, L4 ci-dessus. **Correction** : n'afficher le prix/nom que pour l'œuf le plus proche de la caméra (A1, `Kind = sign`,
  `maxVisible = 3` triées par distance), les autres réduits à une pastille couleur. **Test** : pur (sélection des 3 plus proches).

### A5 [P4] Textes de cinématiques longs en écran étroit
- Légende : TextScaled borné 12 à 28 dans 0,84 x 0,8 de la barre (0,2 de l'écran) : sur 360 x 640, boîte ~302 x 102 px ; un texte long
  descend à 12 px (lisible mais petit) ou est rogné s'il dépasse même à 12. Longueurs des textes de plans non auditées. **[STUDIO]**.
  Correction : plafond de 110 caractères par plan dans `Cinema.lua` + test (liste des textes). Priorité P4.

---------------------------------------------------------------------------------------------------------------------------------------------

## 2. Textes répétitifs ou permanents (Client.client.lua)

| # | Élément | Fichier:ligne | Condition / fréquence |
|---|---|---|---|
| R1 | Carte « objectif » (`objCard`) | Client 1815-1900, 2899 | Permanente tant qu'un objectif existe ; rafraîchie toutes les 0,5 s (2 boucles) ; 6 sources se la disputent (voir §4) |
| R2 | Conseil `hint` (jaune, bas gauche) | Client 305, 2746-2758 | Permanent tant que `Config.nextHint` renvoie un texte ET `Config.tutorial(stats)` est terminé : « Cours sur la piste d'entraînement 🏃… » tant que Speed < 8 ; masqué seulement si un panneau ou une offre est ouvert |
| R3 | Bannière d'événement (haut droite, décompte à la seconde) | Client 2711-2724 | Événement 60 s toutes les 120 à 200 s (Config.lua:272-273) : visible environ 25 à 33 % du temps, en continu |
| R4 | Flèche de guidage Beam jaune | Client 2799-2880 | Permanente : `home` pour les étapes gift / hatch / income / house, même quand le joueur est dans sa base |
| R5 | Toasts (`toast`) | Client 308-330, 2527 | 183 appels `notify(` dans Main ; 3,2 s ; AUCUNE déduplication ni cooldown côté client ; max 3 empilés |
| R6 | Annonce monde d'éclosion rare : `notify` à TOUS les joueurs | Main 1067-1071 | À chaque pet de rareté « serverBanner » ou m >= 5 ou s == 5 : fréquence dépend du serveur |
| R7 | Bandeau de zone (« LA PLACE DU MARCHÉ ») | Ambience.client.lua 61-79, 126-136 ; Config 1306-1312 | 2,6 s à chaque changement de zone après le premier (retour du domaine d'un rival vers la place, etc.) |
| R8 | Carte de promesse (« 🥚 Chipe-Œufs » + slogan + ▶ Jouer) | Client 639-665, 2698-2701 | **Chaque session et chaque joueur**, 7 s, même un vétéran |
| R9 | Message de bienvenue du tapis | Main 2666-2672 | 1 fois (20 s après l'arrivée si éclosions < 5) : OK |
| R10 | Gains d'absence « 💤 … : touche « Récupérer » » | Main 6470 | À chaque connexion si pendingAway >= 1 : acceptable |

### B1 [P2] Les 6 systèmes de guidage se superposent et l'ancien onboarding « revient »
- **Preuve [CODE]** : `onboardStep()` (Client 1838-1858) renvoie `state.onb` (nouveau, 5 étapes) si présent ; sinon, si le joueur n'a pas passé
  localement, il appelle `Config.onboarding` (Config.lua 1334-1359, **ancien** onboarding 4 étapes, textes ONBOARD2 Config.lua 2518-2523). Or
  `Onboarding.view` retourne nil quand le tutoriel est terminé ou passé (Onboarding.lua:178-180 : `if not O.active(st) then return nil`), donc
  `state.onb` est absent (Main 540). Résultat : un joueur qui TERMINE ou PASSE le nouveau tutoriel mais n'a jamais chipé (`stolen == 0`) revoit à
  la session suivante « 🎯 Étape 2/4 : prends l'œuf de bienvenue » puis « 4/4 Chipe un œuf dans l'enclos sauvage » ; le bouton « Passer » ne fixe que
  `onboardSkipped` en mémoire locale (Client 1825-1836), non sauvegardé pour l'ancien. Idem les profils « legacy » finis d'office (Onboarding.lua:130).
- **Cause** : l'ancien chemin n'a pas été retiré au lot 17. **Correction minimale** : dans `onboardStep()`, ne plus appeler `Config.onboarding`
  (supprimer les lignes 1842-1857) ; garder `Config.tutorial` (stats) seulement si le joueur n'a PAS de `onb` terminé ET n'est pas veteran, ou le
  retirer aussi (le plan §5 le remplace).
- **Risque** : l'étape « chiper » n'est plus enseignée : à replacer comme étape facultative après le tutoriel (§5, étape 10, une seule fois).
  **Test auto** : test Lune du Client impossible ; ajouter un test pur : `Onboarding` + simulation de la priorité (fonction pure
  `Guide.pick(state)` extraite de `refreshObjective`, avec test « un profil terminé ne reçoit plus l'ancien onboarding »).

### B2 [P3] Conseil permanent « piste d'entraînement » et événement permanent
- **Preuve** : Client 2746-2758 (R2) et 2711-2724 (R3). **Correction** : `hint` affiché 6 s puis masqué, réarmé au plus une fois par 10 min et
  une fois par type (`hintShown[id]`), jamais pendant un événement, un combat ou une étape de tutoriel. Bannière d'événement : 8 s à l'ouverture
  puis une pastille 🎉 (24 px) avec décompte à la minute. **Risque** : joueur qui rate l'événement : la pastille reste. **Test** : fonction pure
  `HintGate.allow(id, now, history)` testée (cooldown, 1 fois par session).

### B3 [P4] Toasts sans anti-répétition ; carte de promesse à chaque session ; bandeau de zone à chaque passage
- **Correction** : `toast(msg)` ignore un message identique reçu depuis moins de 4 s (table `lastToast[msg]`) ; préfixer par clé pour « une fois
  par session » (`🎁`, `💤`) ; `showPromise` seulement si `state.hatched == 0` ou premier lancement du jour ; bandeau de zone : cooldown de
  120 s par zone (`Ambience.client.lua:132`). **Risque** : faible. **Test** : pur (`lastToast`).

---------------------------------------------------------------------------------------------------------------------------------------------

## 3. Panneaux, boutons, petit écran (360 px)

Calculs faits à partir de `Layout.rects` (ReplicatedStorage/Layout.lua) : `scale = clamp(min(vw/900, vh/520), 0,85, 1,25)`.
- Portrait 360 x 640 : scale 0,85, HUD 423 x 753 px de conception. Compteurs 196 x 52 à gauche (8..204), bannière 203 de large à droite
  (x 212), nav 52 x 332 en bas à droite, conseil 260 x 44 bas gauche. Aucun chevauchement entre éléments du `Layout` **[CODE]** (la matrice
  d'appareils de tests/run.luau le vérifie déjà). Boutons de menu 52 x 0,85 = 44 px : à la limite tactile.
- Paysage 640 x 360 : scale 0,85 (plancher) ; la colonne de menu (6 x 52 + 5 x 4 = 332 px) occupe y 71 à 353 px sur 360 : toute la hauteur.
- La ScreenGui principale (`ChipeUI`) a `ScreenInsets = DeviceSafeInsets` (Client 248) : zone sûre OK pour le HUD.

### C1 [P2] Mini-carte hors du système de disposition : chevauche la colonne de menu en paysage téléphone
- **Preuve [CODE]** : MiniMapUi.lua:21-45 : bouton 34 x 34 à `UDim2.new(1, -8, 0.3, 0)` et carte à `(1, -8, 0.3, 40)` ; Client 3054-3064 :
  ScreenGui `MiniMapGui` **séparée**, `DisplayOrder = 5` (au-dessus de ChipeUI), sans `ScreenInsets`, ni `Layout`. En 640 x 360 :
  bouton x 598..632 / y 108..142 ; carte x 520..632 / y 148..260 (taille 112 car `small = ViewportSize.X < 500` est faux en paysage, ligne 14) ;
  colonne de menu x 589..633 / y 71..353. **Les deux zones se recouvrent** et la mini-carte (DisplayOrder 5) vole les appuis des boutons de menu.
  En portrait 360 x 640 : carte y 232..344, menu y >= 351 : 7 px de marge seulement.
- Seuil inversé : on choisit « petit » selon X seul : un téléphone en paysage reçoit la grande carte.
- **Correction** : voir §6 (repositionnement coin haut-droit sous la bannière, taille 72 à 84 px, `min(X, Y)`), rattacher à `Layout.rects`
  (nouvelle clé `minimap`) pour hériter de la zone sûre et du scale. **Test** : ajouter `minimap` à la matrice d'appareils de tests/run.luau
  (aucun recouvrement avec nav, banner, toasts, objective).

### C2 [P2] Texte d'objectif débordant de la carte (196 x 78)
- **Preuve [CODE]** : Client 1815-1820 : `objText` 180 x 34 px, TextSize 14, TextWrapped, sans troncature ni TextScaled ; barre de progression à
  y 63 (`objBarBg`). Largeur utile 180 px = ~23 caractères GothamBold 14 px par ligne : les textes d'Onboarding.lua:33-50 font 49 à 71 caractères
  (3 à 4 lignes de ~16 px = 48 à 64 px) alors que la zone en fait 34 (2 lignes) : le texte coule sur la barre et sous la carte. **[STUDIO]**
  pour le rendu exact.
- **Correction** : voir §4 (carte compacte à ligne unique, 22 caractères maximum, détail en toast une fois). Provisoire : `TextTruncate = AtEnd`
  + `MaxVisibleGraphemes`, ou `TextScaled` avec `UITextSizeConstraint` 10..14. **Test** : pur : longueur de chaque texte d'étape <= 28
  caractères (extension de tests onboarding).

### C3 [P3] Cibles tactiles trop petites
- « Passer › » 62 x 18 (Client 1824), fermeture d'offre 26 x 26 (1962), bouton 🗺 34 x 34 : après UIScale 0,85 : 15 px, 22 px, 29 px, sous
  les 44 px recommandés (le commentaire de Layout.lua:8 les fixe comme minimum). **Correction** : zone d'appui invisible 44 x 44 autour (TextButton
  transparent) sans changer l'aspect. **Test** : check.py « TextButton Size.Y.Offset < 36 sans zone d'appui ».

### C4 [P3] Notifications qui dépassent leur cadre
- Cadre `toasts` 76 px de haut (Layout.lua:34) mais 3 toasts de 1 à 2 lignes font 3 x (30 à 50) + 8 = 98 à 158 px, `ClipsDescendants = false` :
  ils coulent vers le bas (jusqu'à y ~173 px écran en portrait), et en paysage téléphone sur la mini-carte (x 520..582, y 148..173). **[CODE]**
  arithmétique ; rendu **[STUDIO]**. Correction : hauteur du cadre 3 x 44 + marges dans Layout (tests de recouvrement mis à jour).

### C5 [P3] MiniMapGui et ScreenGuis secondaires sans zone sûre
- `MiniMapGui` (Client 3056) n'a pas `ScreenInsets = DeviceSafeInsets` (le HUD, lui, oui) : sur téléphone à encoche, bouton et carte à 8 px du
  bord peuvent passer sous l'encoche. Ambience bannière : `IgnoreGuiInset = false` (Ambience.client.lua:20) OK. **[STUDIO]** à confirmer sur appareil.

### C6 [P4] Panneau central 0,92 x 0,8 (MaxSize 560 x 470)
- Client 676 : en 640 x 360 le panneau fait 589 x 288 px pour un contenu conçu pour ~470 px de haut : défilement/rognage des onglets non audité.
  **[STUDIO]** (profils Boutique, Missions, Bestiaire à 640 x 360).

### Scale contre Offset (h)
- HUD : Offset dans un conteneur mis à l'échelle (UIScale unique, plancher 0,85 : décision documentée, testée).
- Panneaux : Scale (0,92 x 0,8) + UISizeConstraint : bon.
- UiStyle.lua : constantes pures (rayons, tailles 11 à 22 px, polices) ; aucune notion de zone sûre ni d'écran ; tailles de texte du HUD
  (14, 13, 12) en dessous de 14 px à l'échelle 0,85 -> 10 à 12 px réels : lisibilité limite **[STUDIO]**.
- Étiquettes monde : Offset partout (A1). C'est le point faible.

---------------------------------------------------------------------------------------------------------------------------------------------

## 4. Comment le jeu guide aujourd'hui, et comment le rendre discret

Chaîne de priorité réelle (Client `refreshObjective`, 1859-1900, + boucle de la flèche 2840-2880) :
1. `state.onb` serveur : 5 étapes (Onboarding.lua:32-52) : gift (« Ton œuf offert est prêt ! Reste près de lui. ») -> hatch -> income (10 pièces) ->
   house (niveau de maison 2) -> arena (premier combat de tour). Une étape reste 3 s minimum ; texte d'aide après 45 s.
2. Ancien `Config.onboarding` 4 étapes (voir B1, **ne devrait plus s'afficher**).
3. `Config.tutorial(stats)` : hatch1 / steal2 / hatch3 / species3 (Config.lua:1324-1329).
4. Énigme de la Mère Poule (`henUi.objective`).
5. Chapitre d'histoire (`Config.objective`).
6. `hint` bas gauche (`Config.nextHint`) en plus.
La flèche (Beam) : `home` pour toutes les étapes sauf `arena`, pour laquelle le code retombe sur « aucune cible » (Client 2875 `elseif ob then
target = nil`) : **l'étape « Arène » n'a pas de flèche alors que l'étape l'annonce** (Onboarding.lua:44-50 `target = "arena"`). **[CODE]**

### D1 [P2] Étape « Arène » sans flèche ; étapes `home` avec flèche permanente
- Preuve : Client 2854-2877. Correction : cible `arena` = le portail 1 « Arène » de la place (`Config.portalPad(1)` ou l'entrée `Map2.arena.entry`
  (-235, 135)) ; masquer la flèche quand la distance à la cible < 12 studs ou quand le joueur est dans sa base pour `home`. **Test** : pur
  (`Guide.target(state, root)`).

### D2 [P3] Le texte « Achète un œuf au marché et pose-le dans ta base » n'apparaît qu'après 45 s d'inactivité
- Preuve : Onboarding.lua:42 (`hint` seulement quand `stalled`, 33-37 de `view`). Il ne dit pas : quel œuf, où est le marché, quel tapis,
  comment acheter (maintenir l'invite « Acheter »/« Prendre »), où poser (rien : entrer dans la base dépose l'œuf, Main 2319-2328 ; ce
  n'est pas une action), à quoi servent les slots. Insuffisant, comme dit l'utilisateur. Voir §5.

### Rendre les missions discrètes (proposition)
- **Une carte compacte** de 150 x 34 px en haut à gauche sous les compteurs (au lieu de 196 x 78), une seule ligne (<= 24 caractères) :
  `🎯 2/9 Prends l'œuf`, barre fine de 3 px dessous ; appui = ouvre Missions (comportement actuel). Texte détaillé : **un toast de 4 s au début de
  l'étape**, une fois (clé `onbHint[id]`), pas de texte long permanent.
- **Disparition progressive** : la carte passe à 60 % de transparence après 8 s sans changement et revient à 100 % au changement d'étape ;
  après la dernière étape elle fond en 1,5 s (Tween de `BackgroundTransparency` et `TextTransparency`).
- **Priorité unique** : fonction pure `Guide.pick(state)` (extraite de `refreshObjective`) qui retourne UNE source ; supprimer l'ancien
  onboarding (B1) ; `hint` jamais en même temps (B2). **Risque** : régression de l'objectif d'histoire ; tests pur de priorité.

---------------------------------------------------------------------------------------------------------------------------------------------

## 5. TUTORIEL : séquence demandée et plan de modification

### État actuel face à la séquence demandée
| Étape demandée | Existe aujourd'hui ? | Preuve |
|---|---|---|
| 1 arrivée au hub | Le joueur apparaît dans SA BASE (spawn 20 studs devant son centre : Builder.lua:2602), pas sur la place ; promesse 7 s (Client 639) | Config.Map2.spawnForward = 20 |
| 2 « récupère ton premier œuf » | Partiellement : l'œuf de départ est déjà dans l'emplacement 1 (Data.lua:250, éclôt en 12 s : Config.FIRST_EGG_SECONDS). L'œuf de bienvenue du tapis arrive 20 s après (Main 2666 ; Config.BELT.welcome.delay) mais **n'est plus une étape** du nouveau tutoriel | Onboarding.lua:32-52 |
| 3 flèche discrète vers le marché | Non : flèche `belt` seulement dans l'ancien onboarding (Client 2856-2863) | |
| 4 achat du premier œuf | Non guidé (aucune étape « buy ») ; achat = maintenir le prompt du tapis (Main 2641 `beltBuy`) | |
| 5 guidage vers la base | `home` pendant toutes les étapes (flèche permanente) | |
| 6 placer l'œuf | Non expliqué : le dépôt est automatique en entrant dans la base avec un œuf (Main 2319) | |
| 7 découvrir l'éclosion | Étape « hatch » : « Il va éclore : regarde bien ce que tu obtiens ! » (OK) | Onboarding.lua:34 |
| 8 premier animal | Implicite (étape income) | |
| 9 comprendre les slots | Absent. Capacité = 4 + améliorations + niveau de maison + pass (Main 290) ; emplacements verrouillés marqués « 🔒 » (Builder.lua:2613) | |

### Plan précis (extension de Onboarding.lua en 9 étapes, une seule indication à la fois)
Principe : le SERVEUR décide (aucun fait client), la logique reste pure dans `ReplicatedStorage/Onboarding.lua` (même `event`, même
`sanitize`) ; ajouter les événements `buy` et `place` appelés depuis Main. Textes <= 24 caractères pour la carte, détail en toast unique.

| # | id | Déclencheur de VALIDATION (serveur) | Carte (1 ligne) | Détail unique (toast 4 s) | Flèche | Disparition |
|---|---|---|---|---|---|---|
| 1 | arrive | `tick` joueur vivant 2 s (aucun fait) | (aucune carte, promesse seule) | « Bienvenue ! Ton œuf éclot dans ta base. » | aucune | auto après 2 s |
| 2 | egg | `tick` `hatched >= 1` (le départ éclôt en 12 s) puis `welcome` offert | `🎯 Prends l'œuf gratuit` | « Un œuf gratuit t'attend sur le tapis du marché, sur la place. » | `belt` (Beam vers l'œuf `ForUser`) dès que `s.welcome == "offered"` | dès `buy` |
| 3 | market | `tick` distance au tapis < 25 studs | `🎯 Garde l'invite sur l'œuf` | « Maintiens le bouton Prendre sur l'œuf « Gratuit » (tapis du marché). » | Beam sur l'œuf, MaxDistance ; cache la flèche à < 8 studs | à l'approche |
| 4 | buy | événement `buy` envoyé par `beltBuy` (Main 2688-2731) après succès (`egg.forUser` ou prix payé) | `🎯 Rapporte-le à ta base` | « Œuf pris ! Porte-le jusqu'à ta base : il se pose tout seul. » | `home` | dès `place` |
| 5 | home | (fusionnée avec 4 : étape de guidage) | | | | |
| 6 | place | événement `place` au dépôt (Main 2319-2328, `freeSlot` réussi) | `🎯 Il est posé !` | « Entre dans ta base avec un œuf : il se place sur un emplacement libre. » | aucune | auto 2 s |
| 7 | hatch | `tick` `hatched >= 2` (ou éclosion de l'œuf du tapis) | `🎯 Regarde l'éclosion` | « Touche l'œuf pour accélérer l'éclosion. » (déjà dans nextHint) | aucune | à l'éclosion |
| 8 | pet | `tick` : au moins 1 pet en emplacement ET revenu versé (`earn` >= 1) | `🎯 Ton 1er animal` | « Ton animal rapporte des pièces tout seul, même quand tu es actif. » | aucune | à la 1re pièce |
| 9 | slots | `tick` `near` + ouverture de la fiche des emplacements OU 8 s | `🎯 Les emplacements` | « 🔒 = emplacement verrouillé : améliore ta maison pour en ouvrir. 4 au départ, 20 au maximum. » Ouvre le panneau « Base » (existant) une fois | halo sur le 1er emplacement 🔒 (Highlight temporaire, pas de Beam) | validation = fermeture du détail |
| 10 | arena | existant (combat de tour) | `🎯 Va à l'Arène` | existant | Beam vers `Map2.arena.entry` (corrige D1) | existant |

(L'étape 5 « guidage vers la base » est le rôle de la flèche de l'étape 4 ; on garde donc 9 étapes de validation : arrive, egg, market, buy,
place, hatch, pet, slots, arena ; la maison niveau 2 et le revenu à 10 pièces deviennent des objectifs d'histoire ordinaires, pas du tutoriel.)

- **Flèche/Beam guide** : conserver le Beam existant (Client 2799-2832) mais : Width 0,35, Transparency 0,55, `Beam.Segments = 1`, visible
  uniquement si le joueur est à plus de 12 studs de la cible, clignotement doux 1 Hz, et **fondu en 1 s** à la validation ; cible `Highlight` doux
  (FillTransparency 0,85) sur l'œuf du tapis. Aucun Beam pour les étapes sans déplacement.
- **Disparition progressive** : texte -> 60 % de transparence à 8 s, Beam -> alpha 0,8 après 20 s d'immobilité, tout disparaît 2 s après la
  dernière étape ; « Passer » reste (zone d'appui 44 px) et ne rejoue jamais (comportement déjà garanti par `skip`).
- **Rétrocompat** : `Onboarding.VERSION = 2` ; `sanitize` accepte `step` 1..10 ; un profil en cours à l'étape 3 de l'ancienne version est converti
  par table (gift->arrive, hatch->hatch, income->pet, house->slots, arena->arena) ; un profil terminé reste terminé (jamais rejoué : règle
  d'Onboarding.lua:12). Telemetry.ONBOARDING (noms fermés) à étendre (`tut_stepN`).
- **Risque** : tests de non-régression de `Onboarding` (tests/ existants) ; compteurs de télémétrie ; œuf de bienvenue uniquement si
  `hatched < 5` (Belt.welcome) : si l'œuf gratuit a déjà été pris/tombé (`welcome == "gone"`), l'étape `egg` doit proposer l'achat au prix du
  tapis (45 pièces de départ : START_COINS 50, prix tapis = 0,6 x EGG_PRICE Commun 45 = 27) -> texte « Achète un œuf (27 🪙) » et étape `buy`
  validée par l'achat. **Test auto** : tests purs d'Onboarding (ordre, dwell, événements `buy`/`place`, migration v1->v2, aucun saut), plus un test
  de `Guide.target` (arrow selon étape et distance).

---------------------------------------------------------------------------------------------------------------------------------------------

## 6. Mini-carte (f)

**État actuel [CODE]** : disque rond 112 px (84 px si largeur d'écran < 500), bord droit, à 30 % de la hauteur, bouton 🗺 de 34 px au-dessus, touche
M pour masquer (MiniMapUi.lua). Rayon représenté Config.MINIMAP.radius = 260 studs (Config.lua:1996), 4 Hz, 24 pastilles max. Contenu
(MiniMap.landmarks, MiniMap.lua:15-37) : ta base 🏠, les autres bases ⬜, les 3 territoires (emoji du rival, grisés si verrouillés), les 4 portails
🌀 (grisés si verrouillés), plumes 🪶 (<= 90 studs), gardiens 🔴 (<= 90 studs). **Absents** : le marché / le tapis, la boutique, l'arène (hors territoire
`arena`), le Grand Œuf, les objectifs de mission. Les repères importants sont ramenés au bord (`clamp`), jamais d'étiquette.

### F1 [P3] Mini-carte grande, mal placée, incomplète
- **Plan** : (1) coin haut-droit sous la bannière d'événement, 72 px (64 px si `min(X,Y) < 420`), cadre en `Layout.rects.minimap` (pas de GUI à part ;
  `ScreenInsets` hérités) ; bouton 🗺 de 28 px à son coin bas-gauche (zone d'appui 44 px) ; (2) repères : 🏠 base, 🛒 marché (Map2.belt centre
  (8, 0)), ⚔️ arène (Map2.arena), objectif de mission actif (point doré clignotant = cible du Beam, fournie par `Guide.target`), portails
  🌀 seulement à moins de 120 studs, gardiens à 60 studs ; (3) opacité 55 % (`BackgroundTransparency` 0,45) et 35 % après 5 s sans mouvement ;
  (4) masquée d'office pendant tutoriel étapes 1 à 4 (une seule indication à la fois), cinématique, combat (`s.battle`) ; (5) rayon dynamique :
  260 studs en extérieur, 130 sur la place. **Risque** : lisibilité des points à 72 px (16 px chacun) : réduire à 12 px. **Test** : pur
  (`MiniMap.landmarks` avec marché/arène ; place hors rayon -> clamp) + matrice d'appareils de Layout.

---------------------------------------------------------------------------------------------------------------------------------------------

## 7. Voyages rapides (g)

### Chaîne des coordonnées
- Pas d'arrivée : `Config.TRAVEL2.portals` (Config.lua:2392-2397) = 4 portails `{ name, to, back, chapter }` :
  | k | Nom | pad de départ (Config.portalPad : x0 = 0, gap 13, z = -50) | `to` (arrivée) | `back` (tapis de retour) | chapitre |
  |---|---|---|---|---|---|
  | 1 | Arène | (0, -50) | (-225, 135) | (-215, 128) | 0 |
  | 2 | Pont du Château | (13, -50) | (205, -95) | (195, -90) | 6 |
  | 3 | Lac du Moulin | (26, -50) | (-245, -75) | (-238, -68) | 0 |
  | 4 | Lac des Saules | (39, -50) | (240, 175) | (232, 170) | 0 |
- Place : `Map2.plazaArrival` (28, -34) ; fontaine (10, -38) rayon 7 ; arches de retour « Retour à la base » `Config.homeArch(i)` = (-30 + (i-1) x 15, 50).
- Construction : MapGeo.lua:332-341 -> Builder.lua:2672-2716 (`pad()` : cylindre `TravelPad` à y = **0,55** (2680), `TravelRing` y 0,52, arche
  (piliers 9 de haut + linteau Neon y 9,4), étiquette `sign(p, label, ..., arch and 11 or 4.5, 190)` (2688), prompt « Voyage rapide »
  `MaxActivationDistance` 8).
- Téléportation : Main.server.lua:1262-1310 `fastTravel` : `root.CFrame = CFrame.new(x, 4, z)` (**y fixe = 4**, 1305), jamais `groundY`.
- Collines `Map2.hills` : (-300, -232), (120, -238), (-330, 235), (330, 240) ; plateau du château (215..345, -250..-135) h = 10 ; aucune ne
  couvre les 4 arrivées.

### Vérifications arithmétiques [CODE]
- Les 4 `to` sont hors des lacs (distance 50 > 38+5 pour le Moulin ; 47 > 32+5 pour les Saules), hors de la rivière du Nord pour le Pont (rive
  à z ≈ -113 au droit de x = 205, arrivée à -95), hors des bases (la plus proche, base 5 (175, 135), à 76 studs des Saules).
- `to` (Arène) = (-225, 135) est à 10 studs du bout de la route `Arena` (-235, 135) et du panneau `ArenaSign` (-229, 129) : devant l'arène,
  hors du sable (centre (-265, 165) rayon sol 28 ; distance 50).
- Sol : Ground au sommet y = 0 (Builder.lua:2357 : Position y -1, épaisseur 2). Routes pavées jusqu'à y 0,40 (Scenery.lua:520), place 0,52
  (Scenery.lua:543), tapis de voyage 0,40 à 0,70 : **aucun élément de ce code ne place le panneau ou l'arche sous le sol**.

### G1 [P2] « Le drapeau et l'inscription Arène sont sous le sol » : cause non établie par le code procédural
- **Constats [CODE]** : (a) il n'existe PAS de « drapeau d'Arène » procédural : les seuls drapeaux sont `KeepFlag` (donjon, Scenery.lua:641),
  `Flag` des territoires (Builder.lua:2408 : y 8) et `DecorFlag` (Decor.lua:870, modèle de repli) ; l'inscription Arène procédurale est
  `ArenaSign` (Scenery.lua:670 : poteau 8 de haut à y 4, texte à +6) et le texte de portail `sign(p, "🌀 Arène", …, 11)`. (b) Le décor Blender
  `arena_colosseum` (DecorData.lua:77, id 105443469311651, ancre `arena`, `y0 = 0`, `hide = { ArenaWall, ArenaSteps }`) est posé sur l'ancre
  `Map2.arena` : drapeau et inscription sont donc très probablement DANS ce modèle (pas dans Builder/Scenery).
- **Hypothèses à vérifier en Studio** (par ordre de probabilité) :
  1. Le modèle `arena_colosseum` est posé avec son point bas à y = 0 alors que `ArenaSand` (Scenery.lua:650, cylindre y 0,12, épaisseur 0,3) et le sol
     le recouvrent ; ses drapeaux/inscriptions de bas niveau (ou le modèle entier si son pivot est au centre de la boîte) sont alors sous Ground.
     Regarder `putModel` (Decor.lua) : le mode ancre utilise-t-il bien le bas de la boîte englobante ?
  2. **Double addition de `y0`** : les ancres créent `s.y = f.y0` (Decor.lua:552, 561, 571) puis `putModel(..., (s.y or 0) + num(f.y0, 0), ...)`
     (Decor.lua:1164) : y0 compté DEUX fois. Sans effet quand y0 = 0 (arène), mais `hub_dome` (y0 = 15) et `grand_oeuf` (y0 = 2,1) seraient posés à 30
     et 4,2 : à vérifier en Studio, correction triviale (supprimer l'un des deux ajouts), même si hors périmètre UI.
  3. Si l'inscription vue est celle de l'arche `Arène` du portail (L5) : son offset de 11 studs part du TravelPad à y 0,55, donc au-dessus du sol ;
     ne peut pas être « sous le sol » : à exclure par capture.
- **Correction minimale** : avant tout, relever dans Studio le `BoundingBox` du modèle posé (`workspace.World` -> chercher « Arena ») et le y de
  `ArenaSign`. Si le modèle est enterré : monter `y0` de `arena_colosseum` du (bas de boîte négatif) mesuré, ou masquer `ArenaSand` (ajouter à
  `hide`). **Test auto** : test Lune de `Decor` : pour chaque famille ancre, `min Y` de la boîte englobante posée >= 0 (modèle factice à pivot centré).
- **Risque** : décaler l'arène sur les chemins (-235, 135).

### G2 [P3] Arrivée de voyage à hauteur fixe 4 studs, sans lancer de rayon
- Main.server.lua:1305 : si une arrivée tombe sur une colline ou le plateau (aucune aujourd'hui, mais `Map2.hills`/`TRAVEL2` sont des données),
  le joueur apparaît dans le relief ou tombe de 4 studs. **Correction** : `y = G.groundY(x, z) + 4` ou un `workspace:Raycast` vers le bas
  (MapGeo n'est pas accessible de Main : `Config` expose `Config.Map2` ; refaire le calcul de MapGeo.groundY, déjà pur). **Test** : pur : pour
  chaque `to`/`back` de TRAVEL2, `MapGeo.groundY` retourne 0 (garde contre un futur déplacement).

### Points à vérifier en Studio (voyages)
1. Chaque pad : étiquette lisible à 8 studs (§A1), arche non coincée contre la fontaine (pad 2 à (13, -50) vs fontaine (10, -38) rayon 7 : 12,4 studs
   centre à centre, soit 5,4 de marge pour un pad de 3,5 de rayon + anneau de 4,2).
2. Arrivée `to` de chaque portail : pas dans un prop (arbres de forêt proches de (-245, -75) ? forêt de l'Ouest x -350..-310 : non) ; `back` à moins
   de 10 studs de `to` pour le tapis retour (maxDistance 10).
3. Pont du Château : pad `back` (195, -90) et route `Castle` (…(215, -103)) ; le portail est verrouillé chapitre 6 (Config.TRAVEL2 portals[2].chapter) :
   texte « 🔒 chapitre 6 » dans l'étiquette (Builder 2700-2702) ; message serveur « Portail verrouillé » OK (Main 1294).
4. L'étiquette « Place du marché » et le tapis rond de retour de chaque portail visibles à l'arrivée, hauteur 4,5.
5. Aucune UI de menu de voyage (pas de liste de destinations) : seul le prompt « Voyage rapide » existe ; la mini-carte montre les portails 🌀.

---------------------------------------------------------------------------------------------------------------------------------------------

## 8. Limites de cet audit
- Rien n'a été exécuté ni vu : aucun rendu, aucune capture ; les dimensions écran sont des calculs.
- Non audités : `HenUi` en dehors de l'alerte, `EvolveUi`, `BattleUi`, panneaux de boutique/calendrier, `Cinema.lua` (longueur des textes de plans),
  HubClient (interface du hub) au-delà des étiquettes, rendu des polices emoji sur mobile.
- Le bloc `tests/` n'a pas été lancé (pas de modification demandée).

---------------------------------------------------------------------------------------------------------------------------------------------

## 9. Synthèse triée par priorité

| ID | Prio | Problème | Fichiers à toucher | Test auto |
|---|---|---|---|---|
| B1 | P2 | Ancien onboarding 4 étapes réaffiché après le nouveau (et « Passer » non persisté pour lui) ; 6 sources de guidage superposées | Client.client.lua (onboardStep, refreshObjective), Config.lua (ONBOARD2/onboarding), nouveau ReplicatedStorage/Guide.lua | Guide.pick pur |
| C1 | P2 | Mini-carte hors Layout : recouvre le menu en paysage 640 x 360, seuil « petit » inversé, sans zone sûre | MiniMapUi.lua, Client.client.lua (3054-3064), Layout.lua, tests/run.luau | matrice d'appareils |
| C2 | P2 | Texte d'objectif (49 à 71 caractères) déborde de la carte 196 x 78 | Client.client.lua (1815-1900), Onboarding.lua (textes) | longueur <= 28 |
| D1 | P2 | Étape « Arène » sans flèche ; flèche `home` permanente | Client.client.lua (2840-2880), Guide.lua | Guide.target |
| D2 / §5 | P2 | Tutoriel incomplet par rapport à la séquence voulue (marché, achat, pose, slots) | Onboarding.lua, Config.lua (ONBOARDING), Main.server.lua (events `buy`, `place`, 2319, 2688), Telemetry.lua, Client.client.lua | tests Onboarding v2 + migration |
| A2 | P2 | Panneau du tapis 440 x 168 px > écran portrait | Builder.lua (2530-2566), Main.server.lua (2575) | Size.X <= 320 |
| G1 | P2 | « Drapeau et inscription Arène sous le sol » : cause à relever en Studio (modèle `arena_colosseum`, double addition y0) | Decor.lua (552/561/571/1164), DecorData.lua (77) | min Y >= 0 |
| A1 | P3 | Étiquettes monde en pixels fixes, trop grandes de près comme de loin | nouveau WorldLabel.lua + WorldLabels.client.lua, Builder.lua (53-75), Scenery.lua, Sellers.lua, Decor.lua, SellersData.lua | worldlabel pur + check.py |
| A3 | P3 | AlwaysOnTop traversant les murs ; étiquettes non masquées en cinématique | Main.server.lua (1081), Client.client.lua (2271), HenUi.lua (278), Cinematics.client.lua | check.py liste blanche |
| A4 | P3 | 12 étiquettes de tapis + 20 d'emplacements simultanées | Main.server.lua (2567, 829, 840), WorldLabels | sélection des 3 plus proches |
| B2 | P3 | Conseil « piste d'entraînement » et bannière d'événement permanents | Client.client.lua (2746-2758, 2711-2724) | HintGate pur |
| C3 | P3 | Cibles tactiles < 44 px (Passer, ✕ offre, 🗺) | Client.client.lua (1824, 1962), MiniMapUi.lua | check.py |
| C4 | P3 | Cadre des toasts (76 px) plus petit que 3 toasts | Layout.lua, Client.client.lua (302) | matrice |
| C5 | P3 | MiniMapGui sans ScreenInsets (encoche) | Client.client.lua (3056) | [STUDIO] |
| F1 | P3 | Plan mini-carte : coin, petite, discrète, marché + arène + objectif | MiniMap.lua, MiniMapUi.lua, Layout.lua, Config.lua (MINIMAP) | MiniMap pur |
| G2 | P3 | Arrivée de voyage à y fixe 4 sans lecture du relief | Main.server.lua (1305), tests | groundY = 0 aux arrivées |
| B3 | P4 | Toasts sans dédup, carte de promesse à chaque session, bandeau de zone à chaque passage | Client.client.lua (308, 639-665, 2698), Ambience.client.lua (126-136) | lastToast pur |
| A5 | P4 | Légendes de cinématiques longues en écran étroit | Cinema.lua, tests | longueur <= 110 |
| C6 | P4 | Panneau central 560 x 470 en 640 x 360 | Client.client.lua (676) | [STUDIO] |

Décompte : P1 = 0 ; P2 = 7 (B1, C1, C2, D1, D2/§5, A2, G1) ; P3 = 9 (A1, A3, A4, B2, C3, C4, C5, F1, G2) ; P4 = 3 (B3, A5, C6) ; total 19.
(Aucun P1 : le blocage « le jeu ne se lance pas » est clos selon l'utilisateur et rien dans cette zone n'empêche de jouer.)

Ordre de correction conseillé : B1 + D1 + C2 (guidage lisible) -> §5 (tutoriel) -> C1/F1 (mini-carte) -> A1/A2/A3 (étiquettes) -> G1 après relevé Studio.
