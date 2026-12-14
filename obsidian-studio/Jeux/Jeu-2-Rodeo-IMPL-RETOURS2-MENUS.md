# Jeu 2 Rodéo : retours v98, deuxième série, partie interface (S1, S2, S3, S14)

Branche `retours2-menus` (base 0e00634). Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md` § « Deuxième série » et les 3 captures du 2026-12-14. Aucun produit, prix ni publication touché. Fichiers serveur, Track, AngerProfiles, SpawnProgression, CameraRig, MissionsModel, ProgressionTables, Assets : non modifiés.

## S1 : anneau du tutoriel des menus décalé (cause trouvée)
- Le ScreenGui `WildRushUI` a `IgnoreGuiInset = true` : son repère local commence en haut de l'écran. Roblox mesure `AbsolutePosition` **sous** la barre Roblox. `HubGuideUI` recopiait `AbsolutePosition` du bouton dans la `Position` de l'anneau. Résultat : l'anneau était posé **trop haut, de la hauteur de la barre** (58 px avec la nouvelle barre), sur le compteur de pièces au lieu du bouton Carte (capture 1).
- Correctif à la source : fonction pure `HubGuide.localRect(absPos, absSize, origine, inset, ignoreInset)`. Elle utilise l'inset explicite (`GuiService:GetGuiInset().Y`, fourni par le client via `deps.getGuiInset`). Replis : l'`AbsolutePosition` du voile plein écran, puis la zone sûre du haut. `HubGuide.ringRect` calcule l'anneau.
- La carte et l'anneau sont recalculés **à chaque image** tant que la carte est ouverte (`HubGuideUI:_place`). Ils suivent donc la fin de la mise en page, l'animation d'ouverture, la rotation et le redimensionnement. Un calcul n'est refait que si la cible ou l'écran a changé.
- Autres éléments vérifiés : la pulsation du bouton utile est un `UIStroke` posé sur la cible (pas de coordonnées). Le tracker d'objectif et les annonces sont placés par `HudLayout` (repère local). `PadNav` compare seulement des positions entre elles. Aucun autre écran ne recopie `AbsolutePosition` (vérifié par un test).

## S2 : refonte de la disposition des menus
- **Zone sûre unique** : `HudLayout.panel(viewW, viewH, insets, opts)` (pure). Le haut du panneau est toujours sous la barre Roblox. Les marges sont égales et le panneau est centré dans la zone sûre. Il fournit une seule barre de titre (titre à gauche, croix ≥ 48 px à droite), puis le corps, puis la hauteur des boutons d'action (≥ 48 px). Polices : titre ≥ 24, corps ≥ 18.
- `UiKit.insets()` : une seule lecture des insets (GetGuiInset, zones sûres, TopbarInset, 58 px par défaut). Le HUD (`readInsets = UiKit.insets`) et tous les panneaux s'en servent.
- **Missions** (capture 2) : le « rectangle gris flou » en haut était la **pince** du bloc-notes (`Frame` PadClip à cheval sur le bord). Elle est supprimée. Le panneau centré à 0,9 × 0,9, qui passait sur la barre Roblox, est remplacé par `HudLayout.panel`. La nouvelle barre de titre « Missions » contient les pièces à droite et la croix. Viennent ensuite la feuille défilante, puis les onglets en bas (seulement s'il y en a plusieurs). Les lignes sont plus hautes (84 px), avec un libellé de 24 px max, le bouton FAIT / EN COURS / RÉCLAMER à 52 px et une barre de progression lisible.
- **Liste (HubPanel), Album, Boutique, fin de course** : posés par `HudLayout.panel`. L'Album remplace son « 64 px » en dur. La Boutique perd l'ancrage au centre et sa contrainte, qui pouvaient passer sur la barre.
- **Carte** : `MapModel.layout(w, h, insetTop)`. **Zoo** : `bottomSheet` avec l'inset réel au lieu de 58 en dur ; le module se charge sans attendre UiKit.
- Noms d'instances et API publiques gardés (MissionsPad, Tab_*, Close, Paper, EndScreen, EndRetry, EndHub…).

## S3 : écran de fin « fantomatique » (cause trouvée)
- Sous le ScreenGui en ZIndex **Global**, le panneau de fin était à ZIndex 5 et tout son contenu (titres, lignes, objectifs, boutons) à ZIndex 1. Le contenu était donc **dessiné derrière** le fond et vu à travers ses 4 % de transparence : panneau bleu-gris, texte quasi illisible, boutons pâles (capture 3).
- Correctif : `ZStack.watch(frame)` (contenu toujours devant), fond plein (`BackgroundTransparency = 0`, attribut `OpaqueBg`), fond `PanelDeep` plus contrasté. `EndScreenUI:Open()` affiche le panneau opaque et cliquable tout de suite, avec une courte animation d'échelle. L'**état final est forcé** : `UiKit.settle` est appelé à la fin du tween, même s'il est annulé (`Completed`), et à chaque image après `Theme.OpenTime`.
- Le compteur de distance « 486 m » chevauchait les pièces : `HudLayout.raceHud("end").Distance = false`. La distance du HUD est cachée, puisque le panneau l'affiche. Le compteur de pièces du bateau est caché tant que l'écran de fin est visible (le panneau donne le total).
- Voile de transition (`HubZoo`, `RunReveal`) : nouvelle règle pure `RunReveal.settle`. Un voile « retiré » mais resté partiellement visible (fondu interrompu) plus de 1,2 s est remis à transparence 1 de force. « Continuer ? » : voile et flou remis à zéro de force à la fermeture, panneau plein.

## S14 (interface du bateau)
- Bandeau « Mode test Studio » : fond `PanelDeep` à 0,1 avec un bord sombre (au lieu d'un bleu à 0,25 flou sur la scène). Il est caché sous un panneau ou l'écran de fin, pour qu'une seule barre de titre soit visible à l'écran.

## Tests
- Nouveau `tests/retours2menus.luau` (147 vérifications) :
  - `localRect` sur de faux objets avec une barre de 36 et de 58 px : inset explicite, origine du voile, décalage de l'ancien calcul, anneau, carte hors cible ;
  - `HudLayout.panel` sur 8 écrans × 2 insets × 3 profils : sous la barre, dans l'écran, titre, croix et corps en ordre, tailles minimales, marges égales ;
  - Carte et Zoo sous la barre ;
  - sources : plus de pince, une barre de titre, plus d'ancrage central ;
  - `RunReveal.settle`.
- `runtime.luau` (faux Instances du client complet) :
  - S1 : barre de 58 px, l'anneau est calé sur JOUER (y = 394 et non 336), il suit la cible qui bouge, et la carte n'est jamais sur la cible ;
  - S3 : fond plein, aucun contenu derrière le fond, échelle 1 et opacité forcées alors que le faux TweenService ne joue jamais (tween interrompu), distance et pièces du HUD cachées, boutons visibles, panneau sous la barre.
- Seuil modifié, expliqué : `hublisible.luau`, « écran de fin : distance du HUD » passe de `nil` (laissée visible) à `false` (cachée), pour la raison du S3. Aucun autre test affaibli.

## À vérifier dans Studio
- Valeur réelle de `GetGuiInset` avec la nouvelle barre (anneau sur Carte 3/7) sur PC et téléphone.
- Lisibilité des lignes de missions sur téléphone.
- Animation d'ouverture de la fin de course (échelle 0,92 → 1).
- Bandeau Studio discret.
