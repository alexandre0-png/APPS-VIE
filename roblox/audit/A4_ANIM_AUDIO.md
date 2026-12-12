# A4 : Audit animations, éclosion, animaux, audio, effets (lecture seule)

Branche claude/lucid-wozniak-o23lf0, tête 8249046. Aucun fichier source modifié. Méthode : lecture du code uniquement.
**Je n'ai vu aucun rendu et rien exécuté dans Studio.** Chaque constat est marqué [CODE] (établi par lecture, avec fichier:ligne) ou [STUDIO] (à confirmer en jeu).
Les chemins `src/` sont relatifs à `roblox/src/`. Priorités : P1 bloquant, P2 fonctionnement, P3 visuel, P4 finition.

---------------------------------------------------------------------------------------------------------------------------------

## 1. Réponse prioritaire : l'éclosion joue-t-elle hors de la base ? Que manque-t-il ?

### 1.1 Flux complet d'une éclosion [CODE]
1. Serveur, `ServerScriptService/Main.server.lua` boucle d'état (l.2415-2420) : `if now >= sl.ends then hatch(s, i)`. Aucune condition de position : l'éclosion survient où que soit le joueur (hub exclu : autre place).
   Autres appelants : tap d'accélération (l.1223), produit `InstantHatch` (l.6253).
2. `hatch()` (l.1098-1198) tire l'espèce, met à jour le slot, appelle `refreshPad(s, i, true)` (l.1160 : le pet 3D apparaît sur le pad, tags `Bob` + `PopIn`, Main l.831-840), puis `Builder.burst` (l.1180, particules + PointLight + onde, PUBLIC, au pad), `Builder.aura` (rareté haute), et enfin `RHatch:FireClient(s.player, {...})` (l.1197) vers le seul propriétaire.
3. Client, `Client.client.lua` l.2576 : `RHatch.OnClientEvent -> hatchPop` (l.2543). Condition : `Config.REVEAL.slot.enabled`. Joue `SlotFx.play` (machine à sous 2D rareté/taille/mutation, 2D pur), puis `revealPop` (l.630) -> `L10.hatch` (l.589) -> `HatchFx.play` (écran 2D, plan de `HatchPlan`), puis à la révélation `revealCard` (l.490) : carte du pet, vignette, pulsation Bloom, secousse `CameraOffset`, `playHatchVfx` (effets 3D VfxKit).
4. `Cinematics.client.lua` l.607-620 écoute aussi `Hatch` mais retourne aussitôt car `Config.HATCH_FX.replaceCine = true` (Config l.2577). `Cinematics.client.lua` l.~519 (« firstRare ») n'a PAS cette garde : voir A4-05.

### 1.2 Verdict [CODE]
- **L'éclosion NE dépend PAS de la présence du joueur dans sa base** : SlotFx + HatchFx sont des ScreenGui (parent `gui` = PlayerGui) déclenchés par l'événement serveur, sans test de position. Elles jouent donc partout dans la carte principale (tapis, château, zone rivale).
- **Mais ce qui existe est une animation d'INTERFACE, pas une scène** :
  - `HatchFx.lua` l.1-3 : « 100 % dessiné par le code : Frames, TextLabels... Aucun asset ». L'œuf est un `TextLabel` « 🥚 » (l.644-646), le pet un `TextLabel` avec l'emoji `opts.petText = def.emoji` (l.655-658 ; `Client.client.lua` l.614). **L'animal 3D réel n'apparaît jamais dans l'écran d'éclosion.**
  - Les « fissures » (`K.cracks`, HatchFx l.480-488) sont N `Frame` de 3-4 px qui s'allongent d'un coup (tween unique de b.d secondes) en étoile autour du centre : pas de fissures progressives sur une coquille, pas de morceaux de coquille.
  - La « caméra » (`K.zoom`, l.377-386) ne fait qu'animer `FieldOfView` ; elle ne se rapproche d'aucun objet (aucune caméra scriptable, aucun objet 3D). Elle est même désactivée si un autre zoom est actif ou si `plan.camera == false` (portage d'œuf `still`).
  - Le seul contenu 3D est `playHatchVfx` (Client l.394-407) : `padCFrame(info.slot)` (l.368-377) = **position du pad dans la base** (`PlotCF` + `Config.padLocal`) ; hors base, ces particules ne sont ni dans le champ ni à portée (le repli sur le personnage n'a lieu que si `PlotCF` manque). C'est le sens exact du « ça ne se voit que dans la base » de l'utilisateur.
  - Le pet 3D réel (modèle Blender) apparaît sur le pad avec `PopIn` (Animations.client l.199-224, 0,7 s, échelle) : visible seulement si le joueur est dans sa base.
- Pourquoi l'utilisateur dit qu'il « manque » l'animation : (a) elle est 2D/emoji, donc perçue comme absente ; (b) la partie 3D (burst, pilier, aura, pop du modèle) est cantonnée au pad ; (c) SlotFx (5 s environ) s'intercale avant ; (d) sur mobile `reduced` = particules / 2 ; (e) `Config.Debug.forceHatch` permet de voir les 10 raretés en Studio seulement. Pas « cachée » ni « remplacée par replaceCine » : `replaceCine` remplace l'ancienne cinématique CinematicKit par HatchFx, pas par une scène 3D. [CODE] ; rendu réel : [STUDIO].

### 1.3 Ce qui manque exactement pour une scène d'éclosion indépendante [CODE]
| Besoin | Existe | Manque |
|---|---|---|
| Œuf 3D au centre | non (emoji) | modèle d'œuf par rareté : réutiliser `Builder.egg` / `Assets.cloneEgg` côté serveur dans `ReplicatedStorage.EggModels` (même schéma que `PetModels` / `VfxTemplates` : le client ne charge jamais d'asset) |
| Caméra qui se rapproche | FOV seulement | caméra Scriptable tween vers l'œuf (modèle de `Cinematics.client` : `takeCamera/giveCameraBack`, `Easing.guard`) |
| Tremblement | rotation d'emoji | `PivotTo` aléatoire amorti selon `b.amp` de HatchPlan |
| Fissures progressives | étoile de Frames | décalcomanies/`Part` fines par stade (3 stades) ou 3 variantes de mesh ; morceaux de coquille éjectés (débris Parts + Debris) |
| Ouverture avec effets | 2D (burst, flash, runes) | `ParticleEmitter` 3D dans la scène + `Highlight`/Neon, onde ; effets selon `plan` existant |
| Animal 3D réel | non (emoji) ; copie légère existe pour le combat : `ReplicatedStorage.PetModels` (`Builder.exportPets`, Parts + maillages, plafond 40) | cloner `PetModels/<espèce>` dans la scène, `fitHeight`, recolorer selon mutation (A4-07), orbiter légèrement, repli emoji/procédural si absent |
| Caméra qui met en valeur | non | travelling lent autour de l'animal (orbite 180°, FOV serré) |
| Nom et rareté | oui en 2D (`revealCard`) | à conserver tel quel, superposé à la scène |
| Indépendant de la base | OK côté déclenchement | scène posée dans un lieu fixe (cf. plan) |
| Exceptionnel (r >= 8 / secret / `info.first`) | `plan.exceptional`, `noSkip`, runes, ailes, piliers 2D | variante 3D dédiée (pilier de lumière, assombrissement, ralenti), non passable la première fois |

### 1.4 Plan d'implémentation concret (à faire dans un autre lot ; budget et mobile)
Nouveau module `StarterPlayerScripts/HatchScene.lua` (+ pur `ReplicatedStorage/HatchScenePlan.lua`, testable) appelé par `L10.hatch` à la place de (ou avant) `HatchFx.play` ; HatchFx reste en repli (`pcall` + flag `Config.HATCH_FX.scene`).
1. **Lieu** : dossier local `workspace.HatchStage` créé par le client, posé à une position fixe invisible du joueur (ex. 400 studs sous la carte ou hors-champ, cf. `Config.Map2`), fond sombre (Part ciel noir + `Atmosphere` locale ou `ColorCorrection`), éclairage propre (1 SpotLight max). Le joueur reste à sa place ; sa caméra est prise (Scriptable) puis rendue, comme `Cinematics.client` (watchdog durée + 0,6 s).
2. **Séquence** (durées existantes de HatchPlan, <= 8 s) : (0-30 %) œuf apparaît, caméra avance (Quad Out) ; (30-70 %) tremblement croissant, 3 stades de fissures (swap de 3 `Decal`/meshes ou Parts fines Neon) + `egg_shake` ; (70-85 %) coquille explose (<= 8 débris `Part` Debris 2 s), flash ; (85-100 %) animal apparaît (`ScaleTo` Back), caméra orbite, nom + rareté (déjà `popName` / `popRarity`).
3. **Rareté** : paramètres de `HatchPlan.plan(r, o, ...)` déjà fournis (particules, durées, `exceptional`). Ajouter 3 tables : couleur de lueur par rareté (`tier.color`), nombre de débris (6 à 8), intensité de lumière (0,5 à 3, comme `Config.eggGuardGlow`).
4. **Budget instances** : œuf (<= 6 Parts), débris 8, animal copié (<= 40 Parts, plafond `combatMaxParts`), scène 6, particules <= 120 desktop / 40 mobile (`VfxKit.QUALITY`), total <= 100 instances ; `HatchFx.MAX_INSTANCES` = 220 est le plafond dur existant ; détruire tout à la fin (`Debris` + `Destroy` du dossier) ; PointLight 1 seule (la scène coupe aussi les lumières `LightLod`).
5. **Mobile** : particules / 2, pas de caméra orbitale (travelling court), 2 stades de fissures, ombres coupées, durée <= 4 s pour r <= 3, SlotFx sauté (`fast`).
6. **Parallèles** : une file (un seul écran à la fois, la logique `L10.active.stop` existe ; reprendre le principe) ; éclosions en rafale (`InstantHatch`, absence) : file avec résumé (A4-04) au lieu de N scènes.
7. **Tests automatisés** : `HatchScenePlan` pur (instances <= budget par rareté, durée <= 8, croissance monotone) dans `tests/hatchvis.luau`; runtime factice : aucune instance restante après fin/skip/erreur ; caméra restituée.

---------------------------------------------------------------------------------------------------------------------------------

## 2. Animations / effets qui se déclenchent à l'arrivée (conditions)

| Effet | Fichier:ligne | Condition de déclenchement | Établi |
|---|---|---|---|
| Survol d'accueil du hub (fontaine puis portails, 5 s, caméra Scriptable) | `Hub/StarterPlayerScripts/HubClient.client.lua` l.180-245 | `Config.cineEnabled("hub")` et pas `ReturnVisit` ; **jamais mémorisé dans la sauvegarde** : rejoué à chaque arrivée fraîche dans le hub | CODE |
| Intro (ferme, Mère Poule) + tutoriel (3 plans) | `Cinematics.client.lua` l.~470-492 (`onFirstState`) | 1,5 s après le 1er état : `story.ch == 0 and hatched == 0` et `cine.intro` / `cine.tutorial` non vus ; marqués vus à la fin ou au passage (`cineSeen`) | CODE |
| Texte d'intro `showIntro` (plein écran) | `Client.client.lua` l.668, 2128-2132 | nouveau joueur et cinématique d'intro coupée | CODE |
| Carte « promesse d'accueil » + bouton Jouer | `Client.client.lua` l.641-664, 2698-2702 | toujours, une fois par session, dès l'état reçu | CODE |
| Éclosion (SlotFx + HatchFx + vignette + Bloom + secousse) pour tout œuf dont `ends` est dépassé | `Main.server.lua` l.2415-2420 -> `RHatch` l.1197 | **dès le premier tick après l'arrivée** si des œufs ont fini pendant l'absence : rafale d'éclosions dans les premières secondes (le client en termine une pour en lancer une autre, `slotActive`, `L10.active.stop`) | CODE |
| « Premier pet rare » (caméra) | `Cinematics.client.lua` l.~519-529 | première éclosion Rare+/mutée/taille >= 4 ; **pas protégée par `replaceCine`**, démarre en même temps que HatchFx (conflit de caméra/FOV) | CODE |
| Bannière de zone + transition d'ambiance (Lighting tween) | `Ambience.client.lua` l.75-113 | à l'entrée de chaque zone, y compris le spawn | CODE |
| Sons d'ambiance (prairie) | `Client.client.lua` l.2992-3006 | dès `soundReady` | CODE |
| Éclosion de l'œuf de départ | `Main.server.lua` (temps `Rules.hatchTime`) | automatique après le délai du tier ; « quelques secondes » (Client l.640 commentaire) | CODE |

Réponse à « une animation du premier jeu se déclenche dès l'arrivée, avant qu'il ait commencé à jouer » : les deux candidats établis sont (1) le **survol du hub** (rejoué à chaque arrivée, pas persisté) et (2) la **rafale d'éclosions au premier tick** des œufs terminés hors ligne / l'éclosion de l'œuf de départ. [STUDIO] pour savoir lequel l'utilisateur voit.

### A4-01 (P1) Survol du hub et intro rejoués / déclenchés avant tout geste du joueur
- Symptôme : animation plein écran à l'arrivée. Preuve : HubClient l.180-245 (seule garde : `ReturnVisit`) ; Cinematics l.470-492.
- Cause : le hub n'a pas d'équivalent de `state.cine.*` ; `ReturnVisit` est un attribut de téléportation, absent à une reconnexion.
- Correction minimale : sauvegarder un drapeau `hubSeen` côté serveur (comme `cine`, Data.lua l.201) ou limiter à 1 fois par session et exiger une première entrée (mouvement) ; par défaut `Config.Cinematics.hub = false` jusqu'à décision. Pour l'intro : conserver (nouveaux joueurs uniquement) mais démarrer seulement après un geste (bouton « Jouer » de `showPromise`).
- Risque : faible (réglage + drapeau de sauvegarde ; v5 -> v6 de migration si nouveau champ). Test : test pur de la condition (`cine.hub`), runtime factice (aucune caméra Scriptable au 2e démarrage). Fichiers : HubClient.client.lua, Config.lua, Data.lua/Main.server.lua (`cineSeen`).

### A4-02 (P2) Rafale d'éclosions à l'arrivée
- Preuve : boucle Main l.2415-2420 sans file ni plafond ; client termine l'éclosion précédente (`pcall(slotActive)` l.2549, `L10.active.stop` l.608).
- Correction minimale : côté serveur, étaler les éclosions (au plus une par 1,5 s) ou, plus sûr, au premier tick marquer les œufs terminés pendant l'absence et n'envoyer qu'un récapitulatif (« 3 œufs ont éclos ») ; côté client, file FIFO au lieu de court-circuiter. Risque : touche la logique d'éclosion (progression, quêtes) : ne retarder que le `RHatch`, pas `hatch()`. Test : e2e (`tests/lot13_e2e.luau`) vérifier N événements espacés. Priorité P2.

---------------------------------------------------------------------------------------------------------------------------------

## 3. Éclosion : problèmes

### A4-03 (P2) Pas d'animal 3D ni de scène : voir 1.2-1.4. Fichiers : nouveau HatchScene.lua, Client.client.lua (`L10.hatch`), Config.lua (flag), Builder.lua (export œuf éventuel).

### A4-04 (P3) Surcharge d'effets simultanés sur une éclosion rare [CODE]
Au moment de la révélation s'empilent : HatchFx (<= 220 instances, jusqu'à 30 particules par prise), SlotFx, `revealCard` (flash, vignette 4 Frames, `pulseLighting` Bloom + ColorCorrection, secousse `CameraOffset` jusqu'à 20 images), `playHatchVfx` (jusqu'à `maxConcurrent` 8 effets), `HatchTint` ColorCorrection, serveur : `Builder.burst` (ParticleEmitter + **PointLight** serveur, Range 26/Brightness 6 en `big`) + `Builder.aura` (<= 24 Parts) + `Highlight`. `HatchFx` zoome le FOV tandis que `revealCard` secoue `CameraOffset`. Correction : un seul « budget de révélation » (désactiver `pulseLighting` et `vignetteFlash` quand HatchFx/scène tourne), plafonner `Builder.burst` public. Test : mesure d'instances dans le runtime factice (existant : `tests/hatchvis.luau`).

### A4-05 (P2) « Premier pet rare » démarre en même temps que HatchFx
- Preuve : `Cinematics.client.lua` l.~519-529 (aucun test `replaceCine`), alors que le gestionnaire voisin l.607-610 le teste. Deux prises de caméra (Scriptable vs FOV de HatchFx) ; `giveCameraBack` restitue le FOV `saved.fov` qui peut être le FOV zoomé de HatchFx si l'ordre est défavorable.
- Correction minimale : différer `begin("firstRare", ...)` jusqu'à `L10.active == nil` ou jusqu'à `isDone()` (BindableEvent), ou ignorer si `replaceCine`. Test : runtime factice, FOV final == FOV initial. P2.

### A4-06 (P3) HatchFx : `egg_shake` joué à chaque éclosion même sans tremblement ; pas d'ouverture sonore dédiée
`HatchFx` l.~700 appelle `opts.sound("hatch")` au départ -> `L10.hatchSound` (Client l.570) joue `egg_shake` quel que soit l'état. Acceptable ; à cadencer sur le beat `shake` réel. P4.

---------------------------------------------------------------------------------------------------------------------------------

## 4. Animaux : orientation, hauteur, dorure

### A4-07 (P2) « Mouton doré pas réellement doré » : la mutation ne colore pas les modèles Blender [CODE]
- Preuve : `Builder.lua` l.455-462 : `Builder.pet` appelle d'abord `customPet(...)` et **retourne immédiatement** le modèle Blender (`return custom, ...`). Tout le code de mutation (couleur `mut.color`, matériau Neon, particules `mut.color or mut.rainbow`, l.471-476 et l.607-626) n'existe que dans le chemin procédural. `Config.MUTS[2]` Doré = (255, 208, 0) (Config l.226).
- Constat : sur les 78 espèces Blender, une mutation n'a **aucun effet visuel sur le modèle** ; seuls le nom (`Config.petName`), le flash de révélation, `Builder.burst` (couleur mutation), l'étiquette et l'éventuel `Highlight` d'aura (rareté >= `Config.AURA.minTier`) réagissent. Le mouton « Doré » est blanc (`color = 250,250,250`, Bestiary l.80).
- Correction minimale : dans `Builder.pet`, après `customPet`, appliquer `Builder.tintMutation(custom, mut)` : pour chaque `MeshPart`/`BasePart`, `Color3 = original:Lerp(mut.color, 0.6)` (Doré/Néon/Alien/Céleste), `Material = Neon` (ou `SmoothPlastic` + `Highlight` pour garder la lisibilité), arc-en-ciel via `UIGradient`-équivalent impossible en 3D : `TextureID` conservée + `Highlight` de teinte animée côté client par le tag `RainbowPet`. Attention aux `MeshPart` texturés : `Color3` multiplie la texture ; pour de l'or vif il faut `Material = Metal` + `Color3 = 255,208,0` + `ParticleEmitter` « étincelles » (réutiliser le bloc l.607-626 pour les deux chemins). Budget : 1 ParticleEmitter par pet (cap par `Culling`/LightLod côté client). Aussi pour `PetModels` en combat (`Builder.exportPets` copie sans teinte).
- Risque : moyen (apparence de toutes les mutations, `PetModels` partagé). Test : test mock `tests/mobs.luau` (une copie de modèle teintée != couleur d'origine pour mut > 1, couleur d'origine inchangée pour mut == 1, aucune instance partagée modifiée). Fichiers : Builder.lua, Config.lua (table de teintes), tests/mobs.luau.

### A4-08 (P2) Animaux qui volent / regardent le sol (hauteur et orientation) [CODE pour la mécanique, STUDIO pour confirmer]
- Mécanique : `Main.server.lua` l.831-833 : `model:PivotTo(pad.part.CFrame * CFrame.new(0, 0.2 + lift, 0))` ; `lift = height / 2` pour les modèles Blender (`Builder.lua` l.409-428, retour `height / 2, height + 1.2`). **Le code suppose que le pivot du modèle est le centre de sa boîte englobante.** Or `BLENDER_REQUESTS.md` l.8 demande « origine au centre du socle » (pivot aux pieds). Si le pivot est aux pieds, le pet est soulevé de `height/2` (1 à 1,5 stud pour les raretés courantes) : il « vole ». Comparaison : `Builder.exportPets` (combat) recentre explicitement le pivot sur la boîte (CHANGELOG MOBS 1) ; `customPet` ne le fait pas. `Assets.fitHeight` (Assets.lua l.39-64) ne touche que l'échelle.
- Orientation : `PivotTo` aligne le **repère du pivot** (CFrame du modèle) sur le pad, pas la géométrie. Si un export Blender garde une rotation parasite (axe Z haut, -90° sur X), le pivot reste droit mais la géométrie « regarde le sol » (symptôme décrit). Rien dans `customPet` ne redresse ni ne détecte (aucun contrôle du devant vers -Z ni de l'axe haut). De plus `Bob` (Client.client.lua l.2779-2802) capture `base = m:GetPivot()` à la première frame puis applique `base * CFrame.Angles(pose.pitch, pose.yaw, 0)` : le pitch d'une capacité de rareté haute (`Easing.petPose` « ability », saut en vrille) s'ajoute à une base éventuellement erronée.
- Correction minimale : dans `customPet`, après `fitHeight`, calculer `cf, size = clone:GetBoundingBox()`, recentrer : `clone:PivotTo(CFrame.new() * cf:ToObjectSpace(clone:GetPivot()))` (comme Builder.lua l.110-111 et `exportPets`), et poser le bas de la boîte à `pad + 0.2` (lift = size.Y/2 réel mesuré, pas `height/2`). Ajouter un attribut par espèce `Config.Assets.petYaw[idx]` / `petPitch` (défaut 0) pour corriger les rares modèles tournés. Journaliser (`assets.report`) toute boîte dont `size.Y` mesuré s'écarte de `height` > 10 %.
- Risque : moyen (la pose de tous les pets). Test : fonction pure `Placement`-like `petRestY(bbox, pivot)` ; test mock : pivot aux pieds ou au centre -> bas de la boîte à `pad.Y + 0.2` +- 0,05 ; pet procédural inchangé. Fichiers : Builder.lua, Main.server.lua l.831-833, Config.lua, tests/mobs.luau.
- Peut dépendre de chaque modèle : [STUDIO] pour savoir quelles espèces ont un pivot/axe incorrect (rapport `[Assets]` F3 existant).

### A4-09 (P3) Pas de marche / repos / idle propre dans le monde ni les bases [CODE]
Les pets de base n'ont qu'une « respiration » : `Bob` (l.2779) + `Easing.petPose("idle")` (sinusoïde y 0,25, yaw 0,12) ; capacité périodique pour tier >= `PET_STATES.abilityMinTier` ; visage animé (clignement, regard, bouche) **seulement pour le modèle procédural** (tag `PetFace` ajouté l.~633 de Builder, jamais pour `customPet`, qui n'a ni `EyeL` ni `Mouth`) ; aucun pet ne marche dans la base ; les pets de combat ont leurs poses (BattleScene). Les yeux des modèles Blender sont donc statiques par construction. Contact au sol : jamais recalculé (voir A4-08) ; le bobbing + `base` capturé une fois (cache faible par modèle) fait osciller de +-0,25 stud autour d'un point déjà potentiellement trop haut. P3/P4. Amélioration : repli `Bob` à amplitude réduite pour les modèles Blender, contact ombre (disque sous le pet).

---------------------------------------------------------------------------------------------------------------------------------

## 5. Audit audio complet

### 5.1 Mécanisme [CODE]
- `Client.client.lua` l.125-195 : un seul `Sound` réutilisé par clé, parenté à `SoundService` (donc **2D, non spatialisé**), `playSound(key)` fait `TimePosition = 0; Play()` : **un nouveau déclenchement coupe et redémarre le précédent** (aucun chevauchement, mais aussi aucune file ni priorité ; deux sons différents jouent en parallèle sans limite). Volume = `def.vol x MasterVolume` (menu Plus : 100/60/30/0 %). Avant `soundReady` seuls `click` et `menu` passent.
- Boucles : `setLoop(key, factor)` (l.176-193) par un thread à 0,5 s (l.2987-3040) : `ambMeadow`/`ambCastle`, `blade`, `ball`, `belt_loop`, `kiosk_ambience` ; arrêt sous 1 % de volume ; **le thread se désactive pour la session au premier pcall en erreur** (l.3036).
- Serveur : `RNotify:FireClient(player, msg, sfx)` (Main l.277) = n'importe quelle clé jouée côté client sans cause visuelle propre ; `Kiosk.lua` l.309-333 crée un `Sound` serveur 3D (`Looped`, `Playing = true`).
- Musique : `Music.client.lua` ; `Config.MUSIC.tracks` = ids vides (Config l.2900) : le script s'arrête aussitôt (silence total de musique). Alias : `Config.SOUND_ALIAS` (l.553) : click/menu -> ui_click, refuse -> ui_error, coin -> coin_pickup, levelup -> house_levelup, event -> npc_ping (volume de l'ancienne clé).
- Usage statique (occurrences de la clé entre guillemets hors Config) : berceuse_note1-4 = 0 (clés construites par concaténation HenUi l.250/429 : OK), hatch_r1..r10 = via `Config.hatchSoundR`, atk_* via `Config.ATK_SOUND`, house_levelup / coin_pickup / ui_click / ui_error = via alias. Clés vraiment inutilisées : aucune confirmée hors `portal` (id vide).

### 5.2 Tableau : clé | id | volume | boucle | déclencheur | problème | action
| Clé | id (rbxassetid) | Vol | Boucle | Déclencheur | Problème | Action |
|---|---|---|---|---|---|---|
| hatch | 84390525214058 | 0,55 | non | `Config.hatchSoundKey` (révélation sans HatchFx), `notify` | doublon fonctionnel avec hatch_r1/r2 | garder (repli), limiter |
| rare | 111600385012831 | 0,6 | non | idem | idem ; aussi envoyé à TOUS les joueurs par `beltAnnounce` | garder |
| epic | 111875674907537 | 0,65 | non | idem | idem | garder |
| legendary | 90908436660215 | 0,7 | non | idem + `beltAnnounce` (tous) | son fort sans cause visible pour 99 % des joueurs | baisser (0,4) pour les annonces |
| hatchSecret | 124766540033525 | 0,7 | non | idem | idem | baisser pour annonces |
| coin | 110088134711268 | 0,5 | non | SlotFx onStop (3e rouleau), alias coin_pickup | même id que `claim` | garder |
| buy | 113679524214656 | 0,55 | non | 8 `notify` | OK | garder |
| refuse | 75136819922416 | 0,5 | non | 67 `notify` + UI | spam possible (refus répétés), redémarre le son | limiter (cooldown 0,25 s) |
| growl / bark | 72413498813091 / 114298173898782 | 0,6 | non | alerte gardien (`notify`) | peut se répéter à chaque détection | limiter (cooldown 1,5 s) |
| hurt | 97370499111519 | 0,65 | non | `notify` | OK | garder |
| spikes | 115413112102226 | 0,5 | non | `notify` | OK | garder |
| blade | 84863036780507 | 0,5 | oui | `setLoop` par distance (<= 32 studs, tags `CastleBlade`) | 2D, pas de direction ; une seule boucle pour toutes les lames | garder, passer en 3D plus tard |
| ball | 93517357278251 | 0,5 | oui | `setLoop` (<= 40 studs) | idem | garder |
| fanfare | 126605194205875 | 0,7 | non | `notify` victoire château | même id que `levelup` (vitesse 1,15) | garder |
| levelup | idem fanfare | 0,7 | non | notify -> alias house_levelup | OK | garder |
| ambCastle | 123273835786709 | 0,3 | oui | dans le château | tourne aussi pendant un **combat** (musique coupée, pas l'ambiance) | baisser en combat (x0,3) |
| ambMeadow | 89353143614427 | 0,3 | oui | dehors dès `soundReady` | idem ; joue même dans une scène d'éclosion/menu plein écran | baisser pendant révélation |
| steal | `rbxasset://sounds/action_jump.mp3` | 0,5 (x1,5 vitesse) | non | `afterTake` défaut | **son intégré Roblox, pas un son du jeu**, vérification non faite (« non vérifiés ici » Config l.447) | remplacer par un id approuvé (A_FAIRE) |
| caught | `rbxasset://sounds/uuhhh.mp3` | 0,6 | non | `notify` x9 | idem, son parodique intégré | remplacer |
| claim | 110088134711268 | 0,55 | non | 30 `notify` + bouton intro | vitesse 1,15, même id que `coin` ; très fréquent | garder, cooldown |
| click | 123764673506668 | 0,4 | non | `pressFx` (chaque pression de bouton) + SlotFx + BattleScene | alias ui_click ; **double avec `menu`** quand un bouton ouvre un panneau (l.206 + l.1741) | limiter (cooldown 0,05 s), supprimer le doublon menu |
| menu | 123764673506668 | 0,4 | non | ouverture de panneau | même id que click | garder via alias |
| event | `rbxasset://sounds/electronicpingshort.wav` | 0,7 (x0,8) | non | 8 `notify` | remplacé par alias npc_ping (OK), id d'origine inutile | alias OK, supprimer l'id intégré |
| portal | "" | 0,6 | non | hub (crochet) | silencieux | garder (crochet) |
| berceuse_note1..4 | 85257974839127 / 101445210941604 / 139374738574752 / 82316993375303 | 0,55 | non | HenUi énigme | OK | garder |
| plume_ramassee | 118620801437766 | 0,55 | non | ramassage | OK | garder |
| poule_glousse | 125679862476345 | 0,3 | non | chaque page de dialogue Mère Poule | OK | garder |
| secret_decouvert | 119606421875553 | 0,65 | non | énigme, secret, plume | OK | garder |
| atk_ciel/eau/feu/foudre/glace/lumiere/ombre/plante/terre | ids lot 10 | 0,6 | non | `BattleUi` l.219 (TypeFx) | 9 sons ; en rafale rapide, redémarrage du même son | garder |
| battle_start | 133857375212321 | 0,7 | non | BattleUi l.149, 179, 633, 699 (4 sites) | **possible double déclenchement** (intro + transitions) | limiter (cooldown 1 s) |
| battle_win / battle_lose | 74841129152048 / 75714072353851 | 0,7 / 0,6 | non | fin de combat | OK | garder |
| belt_buy | 73924816898255 | 0,6 | non | achat sur le tapis | OK | garder |
| belt_loop | 127299224836728 | 0,3 | oui | `setLoop`, 40 studs du segment du tapis | 2D (pas de panoramique) | garder |
| calendar_claim / milestone / open | 97907407134977 / 134993322632871 / 119109992802741 | 0,6-0,7 | non | calendrier | OK | garder |
| coin_pickup | 95726825095665 | 0,6 | non | alias de `coin` | OK | garder |
| egg_shake | 101268169244225 | 0,6 | non | début HatchFx (toujours) | joué même pour une éclosion banale | garder, cadencer |
| hatch_r1..r10 | ids lot 10 | 0,7 | non | HatchFx à la révélation, une fois | doublon avec hatch/rare/epic... si révélation sans HatchFx (sûr : `viaFx` évite le double) | garder |
| house_levelup | 110371127961423 | 0,7 | non | alias de `levelup` | OK | garder |
| jackpot_rare | 90004480091860 | 0,7 | non | secret / fanfare, une fois par éclosion | OK | garder |
| kiosk_ambience | 82723287691994 | 0,25 | oui | **double** : `Kiosk.lua` l.309-333 (Sound serveur 3D `Playing = true`, `Volume <= 0,5`, 14-75 studs) **et** `setLoop("kiosk_ambience")` client (2D, 30 studs) | **le même son joue deux fois** près du kiosque ; le son serveur ignore le volume général et le muet du menu Plus | supprimer l'un des deux (garder le son 3D serveur et le brancher au volume général, ou garder la boucle client) |
| npc_ping | 79333917653019 | 0,6 | non | alias de event ; Client l.2394 (offre qui s'approche) | joué dès que l'offre PNJ spawn, sans interaction | garder |
| special_hit / special_ready | 86601967046565 / 131456268494739 | 0,6 | non | combat | OK | garder |
| ui_click / ui_error | 127134008433069 / 85896764648966 | 0,4 | non | alias | OK | garder |
| Music hub / arena / castle | "" | 0,15 | oui | Music.client | aucune piste : script inactif | garder (en attente d'ids) |

### A4-10 (P2) Boucle du kiosque jouée deux fois, hors réglage du volume
Preuve : Kiosk.lua l.309-333 (`Playing = true`, `Looped = true`, parent un Part du kiosque) et Client.client.lua l.3028-3032 (`setLoop("kiosk_ambience", nearKiosk)`). Cause : lot 8B ajouté côté serveur, lot 10 côté client. Correction minimale : supprimer `setLoop("kiosk_ambience", ...)` côté client (le son 3D a déjà l'atténuation par distance `RollOffMax 75`) ; régler son volume via un attribut `MasterVolume` côté client (parcourir les `Sound` taggés). Test : mock, un seul Sound `kiosk` actif. Fichiers : Client.client.lua, Kiosk.lua, KioskData.lua. Risque : faible.

### A4-11 (P2) Sons intégrés Roblox non validés (`steal`, `caught`, `event`)
Preuve : Config.lua l.470, 471, 474 (`rbxasset://sounds/...`). `steal` (action_jump) est joué par défaut à chaque prise d'œuf (`afterTake`, Main l.917) et `caught` x9 ; sons de saut/uuhhh parodiques ; l'id n'est pas garanti dans toutes les versions du client. Correction : fournir des ids approuvés (à ajouter dans `A_FAIRE_UTILISATEUR.md`) ; en attendant `steal` -> `claim` à vitesse 1,5. Risque faible. Test : un test lit Config.SOUNDS et refuse tout id hors `rbxassetid://` numérique (ou liste blanche de 3 clés). P2/P3.

### A4-12 (P3) Annonce du tapis : son de rareté joué à tous les joueurs sans cause visible
Preuve : Main.server.lua l.2520-2523 (`beltAnnounce` : `notify(p, ..., Config.hatchSoundKey(tier, false))` pour chaque joueur) appelé si `rare` (l.2571). Le joueur entend « legendary »/« hatchSecret » (0,7) alors que rien n'éclôt près de lui. Correction : utiliser un son discret dédié (`npc_ping`/`event`) ou volume x0,5 ; ou seulement les joueurs proches du tapis. Risque faible. Test : unitaire sur la clé choisie. Fichier : Main.server.lua.

### A4-13 (P3) Boucles et ambiance en combat / plein écran
`ambMeadow`/`ambCastle` continuent pendant un combat (BattleScene) et une révélation. Correction : facteur 0,3 quand `BattleGui.ArenaPanel.Visible` ou `HatchFx` actif. Risque faible. Fichier : Client.client.lua l.2992.

### A4-14 (P3) Boucles d'ambiance 2D (pas de spatialisation) et thread fragile
Le thread unique l.2987-3040 s'arrête définitivement à la première erreur (`failed = true`) : toutes les ambiances disparaissent jusqu'à la reconnexion. Correction : `pcall` par boucle et réessai. Fichier : Client.client.lua. P3.

### A4-15 (P4) Pas de limite globale de sons simultanés
Éclosion rare : SlotFx (3 sons) + egg_shake + hatch_rN + jackpot_rare + fanfare + ambiance + éventuellement `notify` : jusqu'à 6-8 sons en 2 s, tous 2D. Pas de priorité (un événement critique ne coupe rien).

### 5.3 Gestionnaire audio central proposé (`ReplicatedStorage/AudioPlan.lua` pur + `StarterPlayerScripts/Audio.lua`)
- **Données** : `Config.AUDIO = { maxVoices = 8, groups = { ui = {max=2, cooldown=0.05}, sfx = {max=4}, alert = {max=2}, ambient = {max=4, loop=true}, music = {max=1} }, keys = { refuse = {group="ui", cd=0.25, prio=1}, battle_start = {cd=1, prio=3}, jackpot_rare = {prio=5, duck="ambient"}, ... } }`.
- **API** : `Audio.play(key, opts)` (opts : `pos` pour 3D, `vol`, `prio`) ; `Audio.loop(key, factor)` ; `Audio.duck(group, factor, seconds)`.
- **Règles** (fonction pure `AudioPlan.admit(state, key, now) -> "play" | "drop" | "steal"`) : cooldown par clé ; plafond de voix par groupe ; si plein, le son de priorité la plus basse est coupé (`steal`) ; priorité haute (révélation Secret+) baisse l'ambiance de 70 % pendant sa durée (ducking via fondu 0,3 s).
- **Atténuation par distance** : sons du monde (`blade`, `ball`, `belt_loop`, `kiosk_ambience`, gardiens, vol) joués comme `Sound` 3D (`RollOffMode.InverseTapered`, Parent = Part source) au lieu de boucles 2D : supprime le thread de polling de 0,5 s et le facteur manuel ; un `SoundGroup` « Master » reçoit `MasterVolume` (le seul point de volume).
- **Pool** : `Sound` réutilisés par clé et par instance (plusieurs voix du même son pour `refuse` plutôt que redémarrage).
- **Migration sans casse** : `playSound` / `setLoop` deviennent des enveloppes de `Audio` ; `Config.SOUNDS` et `SOUND_ALIAS` inchangés ; `BattleLayout.soundKey` et `Config.soundVolume` conservés. Test pur : `tests/audio.luau` (cooldown, steal par priorité, plafond de voix, ducking, `SOUNDS_ENABLED=false` -> jamais de Sound).

---------------------------------------------------------------------------------------------------------------------------------

## 6. Effets visuels / particules : plafonds et lumières

- **Plafonds existants** [CODE] : `HatchFx.MAX_INSTANCES = 220`, 30 prises max/`n` (HatchFx l.~700 `math.min(30, ...)`), `VfxKit.QUALITY` (high 8 effets simultanés, 120 particules ; medium 5, 70 ; low 3, 40 ; tactile = low) ; `Config.AURA.maxParts = 24`, `maxRate = 40`, `maxRunes = 12` ; `Config.GRAPHICS.perf` : au plus 4 `PointLight` allumées (`LightLod.client`, rayon 90), effets coupés > 150 studs, `mobilePartsBudget = 7000` ; pets monde 120 Parts (`petsMaxParts`).
- **A4-16 (P3) Lumières serveur dans les éclosions publiques** : `Builder.burst` (Builder.lua l.2804-2808) crée une `PointLight` (Range 26, Brightness 6 pour `big`) dans `workspace` à chaque éclosion de tous les joueurs, détruite après 2,5 s ; `LightLod` ne garde que 4 lumières, donc plusieurs éclosions simultanées ou une base voisine n'ajoutent pas de surcharge GPU durable, mais l'éclairage « saute » (la lumière la plus proche est choisie). Correction : brightness x0,5 hors base du joueur, ou lumière créée côté client seulement pour le propriétaire. Test : mock (`CountInstances(PointLight) <= 4`). P3.
- **A4-17 (P3) Empilement de flashs plein écran** : flash `Frame` (Client l.529-531), `vignetteFlash` (4 Frames, `DisplayOrder 40`), `HatchFx` `Flash` (ZIndex 60) + `HatchTint` ColorCorrection, `pulseLighting` (Bloom et ColorCorrection : attribut `Pulsing` protège la double exécution mais pas l'empilement avec `HatchTint`). Surcharge lumineuse perçue sur éclosions rares consécutives. Correction : un seul flash plein écran par révélation (priorité à HatchFx) et file d'éclosions (A4-02). Risque faible. Test : runtime factice, 0 `ColorCorrectionEffect` restant après 10 éclosions. P3.
- **A4-18 (P4) `CameraOffset` secoué par `revealCard`** (boucle de 8-20 pas, `task.wait(0,03)`) peut rester non nul si le personnage meurt pendant la boucle (le `hum` capturé est détruit : aucun retour à zéro nécessaire) ; sans risque, finition seulement.
- **Test automatisé** disponible : `tests/hatchvis.luau` (instances, particules monotones) ; à compléter par le budget de scène (§1.4).

---------------------------------------------------------------------------------------------------------------------------------

## 7. Synthèse triée par priorité

| # | Prio | Problème | Fichiers à toucher | Établi | Risque |
|---|---|---|---|---|---|
| A4-01 | P1 | Survol du hub / intro à l'arrivée, non persistés (hub) ou avant geste du joueur | HubClient.client.lua, Cinematics.client.lua, Config.lua, Data.lua, Main.server.lua | CODE (condition) / STUDIO (ressenti) | faible |
| A4-03 | P1 | Éclosion = écran 2D emoji ; ni œuf 3D, ni animal 3D, ni caméra, fissures non progressives, 3D seulement au pad de la base | nouveau HatchScene.lua + HatchScenePlan.lua, Client.client.lua, Config.lua, Builder.lua | CODE | moyen |
| A4-02 | P2 | Rafale d'éclosions au premier tick (œufs finis hors ligne) | Main.server.lua (envoi `RHatch`), Client.client.lua (file) | CODE | moyen |
| A4-05 | P2 | « Premier pet rare » sans garde `replaceCine` : double caméra/FOV | Cinematics.client.lua | CODE | faible |
| A4-07 | P2 | Mutation (Doré...) sans effet visuel sur les modèles Blender | Builder.lua, Config.lua, tests/mobs.luau | CODE | moyen |
| A4-08 | P2 | Pets qui volent / regardent le sol : pivot supposé au centre, aucune correction d'orientation | Builder.lua, Main.server.lua, Config.lua | CODE (mécanique) / STUDIO (espèces touchées) | moyen |
| A4-10 | P2 | Boucle du kiosque jouée deux fois, hors volume général | Client.client.lua, Kiosk.lua, KioskData.lua | CODE | faible |
| A4-11 | P2 | Sons intégrés non validés (steal, caught, event) | Config.lua, A_FAIRE_UTILISATEUR.md | CODE | faible |
| A4-04 | P3 | Empilement d'effets à la révélation (budget unique) | Client.client.lua, HatchFx.lua | CODE | faible |
| A4-09 | P3 | Pets Blender : pas d'yeux animés, idle minimal, pas de contact au sol | Builder.lua, Client.client.lua (Bob), Animations.client.lua | CODE | faible |
| A4-12 | P3 | Annonce tapis : sons de rareté à tous sans cause visible | Main.server.lua | CODE | faible |
| A4-13 | P3 | Ambiance non atténuée en combat / révélation | Client.client.lua | CODE | faible |
| A4-14 | P3 | Thread des boucles désactivé pour la session à la 1re erreur | Client.client.lua | CODE | faible |
| A4-16 | P3 | PointLight serveur à chaque éclosion | Builder.lua | CODE | faible |
| A4-17 | P3 | Flashs plein écran empilés | Client.client.lua, HatchFx.lua | CODE | faible |
| A4-06 | P4 | egg_shake systématique | Client.client.lua | CODE | faible |
| A4-15 | P4 | Aucun gestionnaire audio central (limite de voix, cooldown, priorité, distance) | nouveau Audio.lua + AudioPlan.lua, Client.client.lua, Config.lua | CODE | moyen |
| A4-18 | P4 | Secousse CameraOffset (finition) | Client.client.lua | CODE | faible |

Totaux : **P1 = 2, P2 = 6, P3 = 7, P4 = 3 (18 problèmes).**

## 8. Ce qui reste à confirmer en Studio (non vu ni exécuté)
- Quelle animation l'utilisateur voit exactement à l'arrivée (survol du hub ? rafale d'éclosions ? intro ?).
- Pivot et axe réels des 78 modèles Blender (quels mobs volent / regardent le sol) : rapport `[Assets]` (F3) et un playtest du bestiaire.
- Rendu de la teinte dorée une fois appliquée sur des `MeshPart` texturés (Color3 multiplie la texture).
- Audibilité réelle du son 3D du kiosque, niveaux relatifs (0,25 à 0,7), doublons battle_start.
- Performances mobiles d'une scène 3D (budget du §1.4 est une estimation, non mesurée).
