# Système typographique (2026-12-17, demande utilisateur : « améliore les écritures »)
Objectif : texte lisible, premium, cohérent avec la glace et la neige, sans friction (jamais tronqué, 6 langues, mobile à manette).

## Polices (Roblox)
- **Titres, boutons, chiffres** : `FredokaOne` (arrondie, épaisse, déjà dans `UIAssets.Fonts`).
- **Sous-titres de section** : `BuilderExtrabold` (si absente, `BuilderSans` en gras) en MAJUSCULES, 70 % du corps de titre.
- **Texte courant, descriptions, listes** : `BuilderSans` (Medium), jamais en dessous de `MinFont` (14 px réels).
- **Chiffres d'argent, scores, temps** : `FredokaOne`, séparateur de milliers selon la langue (espace fine en fr, virgule en en), unités plus petites (80 %) et alignées sur la ligne de base (RichText `<font size=...>`).

## Styles (à centraliser dans `Theme.text`)
| Style | Taille de base (px à 1x) | Remplissage | Contour | Ombre |
|---|---|---|---|---|
| `title` (H1) | 44 | dégradé vertical blanc → glace (250,253,255 → 186,224,255) via `UIGradient` | marine `Palette.textOutline`, 4 px | copie décalée (0,4) marine à 50 % |
| `heading` (H2) | 30 | blanc pur | marine 3 px | légère (0,2) |
| `button` | 26 | blanc | marine 3 px | aucune (le bouton a déjà du relief) |
| `price` | 26 | or `Palette.gold` → ambre (255,214,80 → 255,176,40) | marine 3 px | (0,2) |
| `body` sur glace | 20 | blanc | marine 2 px | aucune |
| `body` sur carte pâle (`panel_frost`) | 20 | bleu `Palette.textDark` | aucun | aucune |
| `caption` | 16 | blanc 80 % | marine 2 px | aucune |
| `number_big` (score, chrono) | 56 | blanc → glace | marine 5 px | (0,5) |

## Règles
1. Contour toujours `ApplyStrokeMode = Contextual`, `LineJoinMode = Round`, épaisseur proportionnelle à la taille (≈ 9 % du corps), jamais de contour sur du texte foncé.
2. Hiérarchie : une seule taille `title` par écran, 2 à 3 niveaux au maximum ; interlignage 1,1 pour les titres, 1,25 pour le corps ; marges internes ≥ 12 px.
3. Anti-troncature : `TextScaled` avec `UITextSizeConstraint` (Min = 14, Max = taille du style), `TextWrapped` pour le corps, largeur des boutons extensible (le 9-slice le permet) ; tester l'allemand (+35 %) et le portugais.
4. Animations : les titres entrent par un fondu + montée de 8 px (0,18 s) ; les chiffres d'argent et de score défilent (tween du compteur) avec un léger rebond d'échelle à l'arrivée ; rien de tout cela si `reduceMotion`.
5. Casse : titres en majuscules via une fonction localisée (`utf8`-safe : « ß » → « SS » acceptable), jamais en dur dans les clés de `LocaleUI`.
6. Logo : `UIAssets.Images.logo` (« SKI & SNOW BATTLE », lettres de glace 3D) pour l'écran d'accueil, le menu principal et le chargement ; ne l'affiche jamais en dessous de 240 px de large.
7. Accessibilité : contraste ≥ 4,5:1 ; ne jamais coder une information par la couleur seule (icône ou texte en plus) ; taille réglable (curseur « Taille du texte » 90 à 130 % déjà prévu par `UI.Scale`).
