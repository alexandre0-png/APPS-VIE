# Jeu 2 Rodéo : implémentation « vue v3 » (d'après la vidéo de référence)

Branche `claude/jeu2-vue-v3` (base `claude/jolly-cannon-w2wx5h`). Références : `Jeux/reference-rodeo/` (13 images lues).

## Fait
- **Caméra** : `CameraRig.lua` (pur). Élévation 60°, cap fixe -Z, FOV 50, distance selon l'écran (portrait : 44 studs de large au niveau du cavalier ; paysage : 52 studs de profondeur minimum). Cavalier à 68 % de la hauteur d'écran, suivi lissé indépendant du taux d'images, saut visible (suivi vertical mou), légère anticipation vers l'avant. Branchée dans `WildRushClient` (hub et ralenti de découverte inchangés).
- **HUD** : `HudLayout.lua` (pur, pixels, sous les insets Roblox). Distance « 447m » en gros, contour 2 px, en haut à gauche ; pièces et saison petites, sans cadre, dessous ; bouton « II » en haut à droite ; aide « ? » à sa gauche ; message, colère, photo et boutons du bateau repositionnés pour ne rien chevaucher. Bulle du tutoriel compacte, hauteur calculée (texte réduit si besoin), jamais coupée en portrait.
- **Lasso et ciblage** (`FlightFX`) : UN seul Highlight jaune sur la cible la plus proche (avant : tous les animaux du cercle, risque de dépasser 31) ; cercle de portée en pointillés jaunes + cercle de pied épais ; anneau d'impact jaune ; au rattrapage anneau de cubes dorés qui s'étend + explosion de cubes dorés/beiges + éclats verts.
- **Effets** : caisses D11 qui éclatent en cubes (noms `CrateCoin`, `CrateCounter` inchangés), poussière voxel beige derrière la monture (réserve de 14 cubes réutilisés), ombre douce sous le cavalier (rétrécit en l'air), éclats d'herbe à la chute. Budget : 90 cubes d'explosion vivants au plus.
- **Continuer ?** (`ReviveView.lua` pur + client) : panneau violet, grand compte à rebours, revive Robux à gauche (prix R$), seconde chance en pièces à droite (prix, grisé si indisponible), croix = `DeclineRevive`. Remotes et noms inchangés.

## Choix à connaître
- Le serveur n'a **pas de pause** : « II » ouvre le menu Roblox (`GuiService:SetMenuIsOpen`) et la course continue. Une vraie pause demande une logique serveur (hors périmètre).
- Ombre des animaux sauvages et `RideFX` non modifiés (ombre cavalier+monture seulement, celle des animaux vient de l'éclairage de la scène).
- FOV de course 50 (avant 70) ; le coup de FOV du saut est réduit (x0,4).

## Vérifié / non vérifié
- Vérifié (Lune) : formules de caméra (cadrage, élévation, largeur visible, lissage, anticipation), positions du HUD sous tous les insets, hauteur de bulle, modèle et boutons du panneau « Continuer ? », client mocké (HUD, pause, caméra, revive, un seul Highlight). Tests : `tests/vuev3.luau`, `tests/runtime.luau`.
- **Jamais vu** : tout le rendu (impression de la caméra, lisibilité du HUD sur téléphone, valeur réelle des insets, cubes, ombre, poussière, Highlight, UIStroke, police). À régler dans Studio : `CameraRig.PitchDeg / VisibleWidth / RiderScreenY`, `FlightFX.MaxLive`.
