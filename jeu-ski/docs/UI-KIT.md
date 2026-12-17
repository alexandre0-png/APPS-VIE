# Kit d'interface « Hiver » (2026-12-17, demande utilisateur : vrais menus, intérieur compris, belle écriture, style glace et neige)
Référence de style : un « Winter UI Kit » (panneaux de glace givrée, neige posée sur les bords, boutons biseautés avec 3 états default / hover / pressed, barres, coeurs, icônes rondes). Base uniquement, rien de copié : toutes les images sont générées par `assets/src/gen_ui_kit.py` (PIL) et téléversées (52, Approved). Aperçu : `assets/ui/_apercu_kit.png`.

## Données
`Config/UIAssets.luau` : `Images[nom] = { id, size, slice = {l,t,r,b}, padTop, pressedOffset }`, `Fonts`, `Palette`. Usage 9-slice : `ImageLabel.Image = "rbxassetid://" .. id`, `ScaleType = Slice`, `SliceCenter = Rect.new(l, t, W - r, H - b)` (pixels de l'image, `size = {W, H}`), `SliceScale` ≈ 0,5 à 1 selon l'écran. `padTop` = neige qui déborde au-dessus du corps : ajoute-la au-dessus du cadre logique (ClipsDescendants faux).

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
