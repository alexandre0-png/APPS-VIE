# Jeu 2 Rodéo : parité par appareil (2026-12-14)

Demande : « En fonction de l'appareil, le gameplay est un peu différent et les affichages aussi, adaptés à chaque appareil. » Branche `appareils` (base 0d383e9). Tests Lune seulement : **rien n'a été vu dans Studio, sur un téléphone, une tablette ou une console**.

## 1. Sélecteur unique : `DeviceProfile` (ReplicatedStorage/WildRush, module pur)

- `classify(caps)` : caps = TouchEnabled, KeyboardEnabled, GamepadEnabled, IsTenFootInterface, ViewportSize, GuiInset, dernier type d'entrée. Rend : classe (`PhonePortrait`, `PhoneLandscape`, `Tablet`, `Desktop`, `Console`), forme, orientation, support actuel (`Pc` / `Touch` / `Pad`), qualité (`Low` / `High`) et ses réglages, marge TV, texte et cible minimaux, tolérance de visée, anti-rebond.
- Règles : TenFoot = console ; tactile sans clavier = téléphone si le petit côté < 600 px, sinon tablette ; manette seule (sans clavier ni tactile) = console ; le reste = PC. Le support suit `LastInputType` (un PC passe en « Pad » dès qu'on touche la manette, un portable tactile en « Touch » dès qu'on touche l'écran).
- `fromServices(uis, gs, camera)` lit les services sous `pcall` (un service absent donne un profil de PC 1280x720).
- Il remplace les tests dispersés : `Controls.inputKind`, `TutorialUI.device`, `Scenery.isMobile` (dans SceneryClient et BiomeLighting) et le test `TouchEnabled and not KeyboardEnabled` (dans AnimalAnimator). `Scenery.isMobile` reste pour compatibilité ; un test vérifie qu'il donne le même résultat.
- L'autre agent (calendrier de retour) peut s'en servir : `DeviceProfile.fromServices(UserInputService, GuiService, workspace.CurrentCamera)`.

## 2. Tableau appareil → contrôles, affichage, qualité, tolérances

| Appareil | Contrôles de course | Pause | Menus | Affichage | Qualité | Visée du plongeon |
|---|---|---|---|---|---|---|
| Téléphone portrait (360x640, 390x844) | glisser vers le haut = saut ; glisser gauche / droite = esquive ; toucher en l'air = plonger ; un pouce immobile ne fait jamais rien | bouton « II » ; menu Roblox ouvert = pause | toucher (cibles ≥ 44 px) | caméra portrait (profil `PitchDeg`/`Fov`) ; HUD et bateau compacts ; insets Roblox | Low : 180 pièces de décor, 8 rigs animés à 60 Hz, particules ×0,4, sans Bloom, sans SunRays, sans nuages, ombres douces coupées | ×1,15 |
| Téléphone paysage (844x390) | idem | idem | idem | caméra paysage (`LandscapePitchDeg`/`LandscapeFov`) ; encoches gauche / droite par insets | Low | ×1,15 |
| Tablette (768x1024, 1180x820) | idem tactile | idem | idem | portrait ou paysage selon l'écran | Low (choix prudent, voir §5) | ×1,15 |
| PC clavier-souris (1920x1080) | Espace = saut, Espace en l'air = plonger ; A / D ou flèches = esquive ; clic en l'air = plonger ; E = alias | P (bascule), Entrée = reprendre, Échap ouvre le menu Roblox, qui met en pause | souris ; Échap ferme le panneau | caméra paysage ; insets Roblox | High : 600 pièces, 16 rigs, effets complets | ×1 (référence) |
| Manette sur PC (1920x1080) | A ou R2 = saut ; A ou X en l'air = plonger ; stick gauche ou croix = esquive | bouton Menu (menu Roblox → pause) ; A sur REPRENDRE ; B = reprendre | PadNav : sélection sur le bouton principal, A active, B ferme | comme PC ; textes « A / X / B » | High | ×1,1 |
| Console TV (1920x1080, TenFoot) | comme la manette | comme la manette | PadNav complet, aucune souris | zone sûre TV de 5 % par bord ajoutée (`UiKit.insets`, donc HUD et tous les panneaux) ; texte ≥ 18 px ; cibles ≥ 48 px | High | ×1,1 |

### Textes par appareil (`DeviceProfile.TEXT`, `Guide.HELP`, étapes du tutoriel)
- Cible du plongeon : « CIBLE : ESPACE POUR PLONGER » / « CIBLE : TOUCHE POUR PLONGER » / « CIBLE : X POUR PLONGER ». Avant, tout le monde lisait « TOUCHE ».
- Pause (nouvelle consigne sous REPRENDRE) : « P ou Entrée : reprendre » / « Touche REPRENDRE » / « A : reprendre ».
- Aide de course et bulles du tutoriel : inchangées (déjà par appareil). Elles sont désormais réécrites **à chaud** au changement d'appareil (`LastInputTypeChanged`) : aide, consigne de cible, bulle du tutoriel, consigne de pause à la prochaine pause.

## 3. Gameplay : parité des règles

- Une seule différence de jeu : la **portée du plongeon** (`Flight.DiveRange`), c'est-à-dire la fenêtre de visée du lasso en l'air. Tactile ×1,15 (le doigt cache la cible), manette ×1,1, clavier ×1. Plafond `Flight.AIM_MULT_MAX = DeviceProfile.AIM_MAX = 1,15`. Avec les avantages d'habitat, le produit reste plafonné à `RANGE_MULT_MAX` (1,5) : aucun cumul au-delà du maximum déjà permis.
- Ce qui ne change **jamais** : la zone d'atterrissage (`Radius`, donc la règle de mort « rater un animal »), la vitesse, la durée et la hauteur du saut, les obstacles, la difficulté (la portée rétrécit avec la distance comme avant), le score, les pièces et les captures. Aucune capture sans geste : la corde ne part qu'avec un maintien (test avec un contrôle positif).
- Chemin : le client envoie son support (action `Guide` « Input », seulement quand il change). Le serveur le nettoie (`sanitizeInput` : toute valeur inconnue donne « Pc ») et le pose en attribut du joueur. `startLeap` passe `AimMult = DeviceProfile.aimMult(...)` à `Flight.new`.
- Risque accepté : un joueur PC peut se déclarer « Touch ». Le gain est borné à +15 % de portée de plongeon, sans effet sur la mort ni les récompenses.
- Anti-rebond : glisser-saut répété ≥ 0,35 s (`DEBOUNCE.Touch`). Le serveur garde `Flight.Cooldown` (0,5 s) après un atterrissage, quel que soit l'appareil.

## 4. Corrections de parité trouvées à l'audit

1. **Manette bloquée en pause** : PadNav n'avait aucun contexte « pause ». La sélection n'était posée nulle part, A servait de saut (ignoré par le serveur pendant la pause), et la course restait gelée jusqu'à la reprise automatique (120 s). Désormais : contexte `pause`, avec A sur REPRENDRE et B = reprendre.
2. **Accueil des menus inaccessible à la manette** : B passait la carte, mais « Suivant » n'était pas sélectionnable. Désormais : contexte `guide`, A = Suivant, B = Passer.
3. **Aucune pause au clavier ni à la manette** (seulement le bouton « II ») : P, Entrée et l'ouverture du menu Roblox (Échap, bouton Menu de la manette, bouton Roblox du tactile) demandent la pause. Les gestes sont aussi relâchés quand le menu s'ouvre. Le serveur peut toujours refuser (PauseRules inchangées).
4. **Consigne de cible codée en dur** « TOUCHE POUR PLONGER » sur PC et manette : remplacée par le texte de l'appareil.
5. **Aide des commandes posée au ras du bas** : elle tient compte maintenant de l'inset du bas (marge TV).
6. **Tolérance tactile** absente : ajoutée, bornée (§3).
7. **Ombres douces sur mobile** : `ShadowSoftness` = 0 en qualité basse (les profils de base restent à 0,65).
8. **Particules du canon** non réduites sur mobile : débit ×0,4 (= `IslandFx.Budgets.Low.RateScale`).

## 5. Sources

- Rodeo Stampede, contrôles d'origine (guides de fans, pas de wiki officiel trouvé) : sur mobile, on maintient le doigt pour rester en selle, on relâche pour sauter, puis on touche / maintient pour lancer le lasso sur la cible surlignée ; sur PC, flèches = direction, Espace = sauter puis lasso. Notre jeu garde le **glisser vers le haut** pour sauter : un pouce posé faisait sauter par erreur (audit B n°1). Ce choix est volontaire et documenté dans TouchGesture.
  - https://www.pocketgamer.com/rodeo-stampede/review/
  - https://www.talkandroid.com/460351-rodeo-stampede-tips-hints/
  - https://148apps.com/news/how-to-ride-longer-and-tame-more-animals-in-rodeo-stampede
  - https://www.gameskinny.com/s7r9o/rodeo-stampede-tips-wield-your-lasso-and-zoo-like-a-pro
- Roblox : `GuiService:IsTenFootInterface()` est la seule détection fiable de la console (une manette sur PC ne suffit pas). Les guides console / Xbox recommandent des zones TV-safe et une interface ~1,5× plus grande pour une TV à ~3 m.
  - https://create.roblox.com/docs/production/publishing/console-guidelines
  - https://create.roblox.com/docs/production/publishing/xbox-guidelines
  - https://devforum.roblox.com/t/how-to-detect-what-device-a-player-is-using/945863
  - Ces pages ne chiffrent pas la marge TV. Les 5 % par bord (10 % par dimension) sont une convention d'industrie, à valider.

## 6. Tests : `tests/appareils.luau` (482 vérifications)

- Classification de 9 appareils simulés : Android 360x640, iPhone 390x844, iPhone couché, iPad portrait et paysage, PC, PC avec manette, console TV, portable tactile avec clavier. S'y ajoutent les entrées invalides, des services qui lèvent une erreur et la bascule dynamique.
- Textes par appareil : chaque consigne existe pour les 3 supports, nomme une commande de ce support et reste courte. Le texte tactile ne cite jamais une touche du clavier. Cohérence avec `Guide.HELP` et le tutoriel.
- Tolérance de visée bornée : plages, supports forgés ou NaN, plafond, cumul avec les habitats, rétrécissement avec la distance. Le `Radius` d'atterrissage reste identique, ainsi que la durée, la hauteur et la vitesse. Aucune corde sans geste, avec un contrôle positif.
- Parité des règles : 16 modules de règles, ainsi que Track, Progress et DataService, ne lisent ni DeviceProfile ni le support. Le serveur n'appelle que `aimMult` et `sanitizeInput`.
- Mise en page sur 360x640, 390x844, 844x390, 768x1024, 1920x1080 et 1920x1080 en manette (console) : HUD, bateau, panneaux, feuille du zoo et bulle restent dans la zone sûre. Les cibles et les textes respectent le minimum de l'appareil. La caméra suit l'orientation.
- Qualité : budgets 180 / 600, particules, rigs, ombres, effets. Les 4 modules client lisent DeviceProfile, et plus aucun ne teste `TouchEnabled` lui-même.
- Locales racine : client 94, serveur 168 (avant : 167).

## 7. À confirmer dans Studio ou l'émulateur

- **Émulateur d'appareils de Studio** : iPhone, iPad, Xbox (TenFoot) et la classe détectée. Une ligne de diagnostic serait utile ; elle n'a pas été ajoutée à RenderDiag, pour rester hors de son périmètre.
- **Manette réelle** :
  - A / X / R2 ;
  - le bouton Menu ouvre le menu Roblox et met la course en pause ;
  - A sur REPRENDRE ;
  - A sur « Suivant » de l'accueil des menus ;
  - l'anneau de sélection (focus) est visible sur fond clair.
- **Console** :
  - marge TV de 5 % : le HUD est-il trop resserré ?
  - lisibilité à distance (18-22 px).
- **Téléphone** :
  - la portée du plongeon ×1,15 est-elle sensible sans paraître « aimantée » ?
  - P et Entrée ne gênent pas la saisie du nom du zoo (les TextBox consomment les touches : `processed`).
- **Tablette** : le profil Low est prudent. Un iPad récent supporterait High : à décider après mesure (FPS).
- **Ombres coupées sur mobile** : effet visuel à juger.
- **Non traité** : `ZooUI` (« Touche un objet de la carte... » s'affiche aussi sur PC), laissé pour ne pas croiser le travail parallèle sur le hub.
