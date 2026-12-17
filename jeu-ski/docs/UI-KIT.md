# Kit d'interface « Hiver » v2 PHOTORÉALISTE (rendu Blender Cycles : glace givrée à relief et fissures, neige volumétrique, SliceScale 0.5 ; v1 vectorielle remplacée) (2026-12-17, demande utilisateur : vrais menus, intérieur compris, belle écriture, style glace et neige)
Référence de style : un « Winter UI Kit » (panneaux de glace givrée, neige posée sur les bords, boutons biseautés avec 3 états default / hover / pressed, barres, coeurs, icônes rondes). Base uniquement, rien de copié : panneaux, boutons, barres, coeurs et icônes sont RENDUS sous Blender Cycles (`assets/src/ui_render.py`, 64 px par unité), toggles et curseur restent vectoriels (`gen_ui_kit.py`) ; 52 images téléversées (Approved), ids régénérés dans `Config/UIAssets.luau` (`assets/src/gen_ui_config.py`). Roblox ne permet pas de mettre à jour une image en place : les ids de la v1 (`assets/ui/ids_v1.json`) ne sont plus utilisés. Aperçu : `assets/ui/_apercu_kit.png`.

## Données
`Config/UIAssets.luau` : `Images[nom] = { id, size, slice = {l,t,r,b}, padTop, pressedOffset }`, `Fonts`, `Palette`. Usage 9-slice : `ImageLabel.Image = "rbxassetid://" .. id`, `ScaleType = Slice`, `SliceCenter = Rect.new(l, t, W - r, H - b)` (pixels de l'image, `size = {W, H}`), les images sont en 2x : `SliceScale = 0.5` pour garder les bords fins ; dimensionne les éléments par leur taille logique, jamais par la taille de l'image. `padTop` = neige qui déborde au-dessus du corps : ajoute-la au-dessus du cadre logique (ClipsDescendants faux).

## Pièces
- Panneaux : `panel_ice` (menu principal), `panel_frost` (cartes claires), `panel_dark` (zones de contenu/HUD), `toast`, `title_bar` (bandeau de titre avec stalactites).
- Boutons : `button_ice` (défaut), `button_gold` (action principale, achat), `button_red` (danger/quitter), chacun en `_hover` et `_press` (contenu décalé de `pressedOffset` px). `input` (champ), `tab_off` / `tab_on`.
- Barres : `bar_track` + `bar_fill` (bleu), `bar_fill_gold` (XP/saison), `bar_fill_red` (vie/danger). `toggle_on/off`, `slider_knob`.
- `heart_full/half/empty` (vie en bataille). `round`, `round_hover`, `round_press` (boutons ronds avec calotte de neige) + 22 icônes `icon_*` (close, check, gear, help, sound_on, sound_off, coin, star, trophy, lift, board, map, bag, crown, snowflake, snowball, clock, arrow, plus, lock, menu, bolt), blanches cerclées de bleu nuit, teintables.
- Polices : titres `FredokaOne` (arrondie, épaisse), corps `BuilderSans`, chiffres `FredokaOne` ; texte blanc avec contour bleu nuit (UIStroke 2 à 3 px, couleur `Palette.textOutline`) sur fond de glace, bleu `Palette.textDark` sur `panel_frost`.

## Travail demandé à Interface
1. Remplacer le contenu de `Theme.luau` et `Widgets.luau` par ce kit : fabriques `Panel`, `Button(variant, état)`, `IconButton`, `Tabs`, `Input`, `Toggle`, `Slider`, `Bar`, `Hearts`, `Toast`, `TitleBar`. Hover (survol/focus manette) = `_hover`, appui = `_press` avec décalage du contenu ; au tactile pas de survol.
2. Refaire TOUS les écrans (MenuView et Screens : Play, Map, Missions, Boards, Events, Equipment, Season, Shop, Profile, Settings, Soon) et HudView/RaceOverlay/Toast/TutorialView/RewardFeed avec ce kit, intérieur compris : cartes, listes, onglets, prix en boutons dorés, jauges, icônes. Cohérence : même marges, même rayon, une seule hiérarchie (titre, sections, actions).
3. Animations : ouverture du menu (fondu + léger zoom 0,16 s), survol et appui, apparition des toasts (glissement), remplissage des barres (tween), compteur animé des pièces ; respecter reduceMotion.
4. Lisibilité : contraste (texte blanc contouré sur glace), tailles ≥ MinFont, 6 langues (textes longs en allemand), mobile/manette (focus visible), pas de chevauchement. Aucun gameplay modifié.
5. Chargement : précharge les images du kit (ContentProvider:PreloadAsync) en arrière-plan sans bloquer ; repli propre (cadre uni arrondi) si une image échoue.
Livraison par lots testés (Lune pour la logique pure), `check-game` vert, QA + sécurité, rien affirmé testé en Studio. Je valide visuellement ce qui peut l'être par rendu hors moteur ; le rendu réel est jugé par l'utilisateur dans Studio.

## État de l'implémentation (session Interface)
Fait : Theme/Widgets (panel, card, titleBar, button 3 états, iconButton, tabs, input, toggle, bar, hearts), Toast, HudView, MenuView, tous les écrans, TutorialView, RaceOverlay. Les découpes viennent de `Config/UIAssets` ; l'échelle réelle = échelle 1x / densité (`SkinModel.density`), donc une révision 2x ne change pas l'épaisseur des bords. `RewardFeed` est inchangé (pas d'icône dans le texte du compteur).
Connu : hauteurs de cartes estimées (marges 9-slice non vues en rendu réel) ; pas de fondu d'apparition des cartes en liste (conflit avec UIListLayout) ; toasts : fondu + rebond, pas de glissement.

## Checklist Studio (rien n'a été testé dans Studio)
Pour chaque plateforme (PC souris/clavier, téléphone 800x360 et 390x844, tablette, manette/console) :
1. Menu : ouverture (bouton, touche M, Start), zoom + fondu 0,16 s ; fermeture ; titre = écran courant ; aucun chevauchement titre / portefeuille / bouton fermer.
2. Navigation : cibles >= 44 px (56 tactile) ; manette : sélection visible (anneau or), D-pad liste -> contenu et retour, la sélection reste après un achat ou un filtre.
3. Chaque écran en fr et de (textes longs) : pas de débordement ni de texte sous le contour ; cartes à la bonne hauteur ; défilement.
4. Boutons : survol (pas au tactile), appui avec enfoncement, désactivé grisé, « bientôt » grisé sans action.
5. Réglages : curseurs au doigt (zone >= 44 px), boutons − / +, interrupteurs, qualité 4 niveaux, langue.
6. HUD : 4 cartes lisibles sur neige claire et sombre, pas de collision avec les boutons de Glisse (Ski_TopRightInset).
7. Course/bataille/freestyle : bandeau, décompte, faux départ rouge, carte de résultat, Continuer / Quitter.
8. Tutoriel : bulle, barre de progression, Passer, détection d'étapes.
9. Replis : images invalides -> cadres unis, aucun écran vide. Rotation / changement de langue : pas de doublon de `SkiMenu`, `SkiHud`, `SkiToasts`.
10. « Réduire les effets » : plus aucune animation (zoom, tweens de barres, compteur, pulse).
