# Jeu 2 Rodéo : implémentation des retours de test v95

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`. Plusieurs agents travaillent en parallèle ; chaque lot complète sa section.

## Interface (R4, R9 visibilité, R11, guidage)

Branche `retours-interface` (base f36955f). Aucun produit, prix ou publication touché.

### R11 : croix de la boutique (cause trouvée)
- Le ScreenGui `WildRushUI` est créé par `Instance.new`, donc en **ZIndexBehavior Global**. Le panneau de la boutique est à ZIndex 21 ; sa croix, son titre et les boutons du pied restaient à ZIndex 1 et étaient **dessinés derrière le panneau**. Même défaut dans `HubPanel` (panneau à 8, croix à 1).
- Nouveau module `ZStack` (pur) : chaque descendant reçoit un ZIndex >= parent + 1 (les valeurs plus hautes, comme la fenêtre de confirmation, sont gardées) ; passe immédiate et suivi `DescendantAdded`. Branché sur ShopUI, HubPanel, MissionsUI, CrateUI et les cartes du guide.
- Boutique : croix « Close » de 52 px (image `croix` UIImageKit, sinon « X »), ferme via `hubState.closePanels()` (contrôles du bateau resynchronisés).
- Caisses (CrateUI) : croix en haut à droite en plus de FERMER. Carte (MapUI) : image `croix` si approuvée, sinon les deux barres. Zoo, Album, Missions : croix déjà présentes, vérifiées.
- Échap (clavier) ferme le panneau ouvert ; B de manette déjà géré par PadNav ; Échap / B passent aussi une carte du guide. Roblox peut ouvrir son propre menu sur Échap : le panneau est fermé dans tous les cas.

### R9 : variantes visibles
Chaîne vérifiée : `Variants.pick` → `spec.Variant` → recoloration serveur → réplication de `Part.Color`. Aucun script client ne réécrit les couleurs (ni AnimalAnimator, ni RideFX, ni AssetLoader/PartColor côté client) ; la logique pure des palettes était correcte et testée. Causes réelles ou probables corrigées :
1. **Zoo** : les enclos montraient toujours l'espèce de base (`BoatFactory.zooAnimal` sans variante). Désormais la variante la plus rare possédée (`Variants.bestOwned`), recolorée comme en course.
2. **Album** : l'aperçu mélangeait 50 % de la couleur principale (peu lisible) et utilisait l'image plate de l'espèce (base) même pour une variante. Désormais `VariantPalette.recolor` (couleurs exactes) et aperçu 3D dès qu'une variante non Base est possédée.
3. **« Tournent sur elles-mêmes »** : (a) les vignettes de l'album tournaient toutes en continu (0,5 rad/s) ; désormais immobiles, seule la fiche tourne lentement (0,25 rad/s) autour du centre de la boîte ; (b) au zoo, le cap était dérivé d'un déplacement minuscule dans un petit enclos (tours complets sur place) ; nouveau `HubScene.wanderStep` : cap seulement si l'animal avance vraiment, rotation ≤ 2,2 rad/s, immobile dans un enclos trop petit.
4. **Robustesse course / monture** : point d'entrée unique `AssetLoader.applyVariant` → `VariantPalette.recolor` : palette V5 par pièce ; si aucune pièce ne correspond, reconnaissance par la **couleur** (nom sans « __RRGGBB » après import) ; sinon recoloration générique ou teinte de repli. Texture importée (TextureID, SurfaceAppearance) retirée sur une variante non Base (elle masquerait `Color`). Attribut `VariantParts` et ligne `[Variant] id pieces=n mode=…` sous DIAGNOSTICS pour vérifier en Studio.
- Album : toutes les espèces (silhouette « ? » si non découverte) ; fiche avec **toutes les variantes** de l'espèce (pastilles de couleur, silhouette « ? » sinon, clic = aperçu), un seul compteur « Variantes n/m », badge simple Rare / Épique / Légendaire et légende courte.
- Sélecteur de monture : variante en simple pastille de couleur à côté du nom.
- Première variante capturée : carte d'explication une seule fois par profil (drapeau `VariantIntro`).
- Note : « trop de variantes dès le début » relève des poids d'apparition (lot progression), non modifiés ici.

### R4 : interface allégée et guidage
- `HudLayout.hub` : mode **compact** si le petit côté ≤ 500 px : tuiles 44 à 54 px (au lieu de 72), logo masqué ; cibles ≥ 44 px, aucun chevauchement (tests). Panneaux : déjà un seul à la fois (`openPanel` ferme les autres).
- **Tracker d'objectif** toujours visible (bateau et course), une ligne courte : « Objectif : Capture 1 animal 0/1 ! » ; priorité recette du zoo > mission à réclamer > caisse > objectif de niveau > « fais une course ». Le bouton utile **pulse** (contour jaune) : JOUER au début, ZOO quand la recette attend, etc. Place : au-dessus du sélecteur (portrait), à côté de JOUER (paysage), ou partagé avec la ligne de message sur petit paysage tactile ; en course, la ligne libre sous la distance.
- **Accueil des menus** (`HubGuide` pur + `HubGuideUI`) : 7 cartes courtes (Jouer, Zoo, Carte, Missions, Boutique, Album, Pièces / « + »), une à la fois, Suivant / Passer, anneau sur le bouton expliqué, carte jamais sur la cible. Proposé après le tutoriel de course, au bateau, sans panneau ouvert. **Une seule fois par profil** : drapeau `MenuIntro` dans `profil.Tutorial.Flags` (champ et sauvegarde existants, aucun nouveau DataStore) ; remote `Guide` : `Flags` (lecture) et `Seen` + nom autorisé (`MenuIntro`, `VariantIntro` seulement ; aucune récompense, aucune étape). Bouton « ? Aide » en haut à droite du bateau pour les revoir. Tutoriel de course (3 bulles) inchangé.
- Inspiration (recherche web, rien copié) : dans les runners à zoo du genre, l'écran du zoo est l'accueil, un seul gros bouton de course, réglages et missions regroupés, une information à la fois.

### Tests
- `tests/interface.luau` (≈15 300 vérifications) : chaque variante non Base de chaque espèce des manifests V5 (base + félins) recolore ≥ 1 pièce (palette V5 utilisée), y compris noms sans suffixe ; repli générique ; bestOwned ; album (toutes espèces, toutes variantes, badge, compteur) ; cap lisse du zoo ; ZStack ; croix de chaque panneau ; Échap ; bateau compact sur 8 écrans × tactile ; tracker et cartes sans chevauchement ; drapeaux d'interface.
- `runtime.luau` : drapeaux serveur (Flags / Seen, nom non autorisé ignoré, sauvegarde dans Tutorial.Flags) ; client : tracker, « ? Aide », accueil montré puis Passer → `Seen MenuIntro`.
- Tests adaptés (pas affaiblis) : `art_animaux_base` (branchement via `applyVariant`), `zoodeck` (wanderStep → wanderIn), `assetgauge` (zooAnimal avec variante), `runtime` album (buffle doré = aperçu 3D recoloré ; image plate vérifiée sur le zèbre de base), `artwiring` (logo masqué en mode compact : seuil 8 → 6 écrans, la pile commence au tracker).

### À vérifier dans Studio
Rendu réel des couleurs de variante (lire `[Variant] … pieces=n` : n = 0 signalerait un import sans noms ni couleurs reconnues), croix de la boutique visible, lisibilité du tracker et des cartes sur téléphone, Échap face au menu Roblox.
