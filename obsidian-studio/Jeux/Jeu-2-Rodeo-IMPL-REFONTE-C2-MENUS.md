# Jeu 2 Rodéo : refonte C2 des menus 2D (branche claude/jeu2-refonte-c2-menus)

Source : REGLES-DE-BASE R41-R43, retour v91 (« menus moches, album vide, carte incompréhensible »), références zoo_ref_habitat / zoo_ref_avantages.

## Fait
- **Style unique** : `Theme.UI` / `Theme.Buttons` / `Theme.textSize` (panneaux bleu-gris à bord sombre, cartes cyan, boutons à relief vert « Jouer » / brun « Retour », pastilles rouges, polices ≥ 16 px, ouverture 0,16 s). Briques `UiKit` : panel, card, titleBar, bigButton, badge, chevron, hexSegment, icon (Zoo/Missions/Album/Carte/Boutique dessinées en Frame), popIn.
- **Bateau** : `HudLayout.hub` en colonne latérale (2 colonnes si l'écran est trop bas), bouton « + » des pièces (ouvre la boutique), `HudLayout.bottomSheet`. Module `HubMenu` (tuiles + pastilles `MenuModel.hubBadges` : mission à réclamer, caisse à ouvrir, recette du zoo).
- **Album** (`AlbumModel` pur + `AlbumUI`) : 51 espèces des 5 îles, vignettes 3D (modèle de `WildRushShopPreview` ou forme de repli colorée), silhouette « ? », badge Doré/Variante, « n/51 découvertes », filtres par île, pages, fiche détaillée ; ≤ 12 ViewportFrame actifs (grille ≤ 11 + fiche), détruits à la fermeture. La vue Progress envoie `Discovered` et `Seen`.
- **Carte** (`MapModel.Biomes`, `MapUI`) : 5 grandes cartes illustrées (savane, jungle, montagnes, banquise, marbre), chemin, cadenas dessiné, niveau n/5 en 5 segments, boss, pastille de récompense, grand ✕ dessiné.
- **Zoo** (`ZooUI`) : panneau du bas (la scène 3D reste visible), recette en gros, habitats en cartes, écran « Habitat des X » (◀ ▶, « n/m domptés », revenu, Niveau n + 9 segments, AMÉLIORER / Niveau max, Avantages, Retour, Jouer), écran Avantages Lv 9 → Lv 1. API `ZooUI` : `detail` + `detailMode` (pour une sélection future depuis la scène 3D).
- **Harmonisation** : Missions, Boutique, Caisses, fin de course, « Continuer ? » (palette, bords, polices ≥ 16).

## Tests
`tests/menus.luau` (127 vérifications pures : thème, pastilles, segments, bateau + panneau du bas sur 5 écrans, album, carte, sources). `runtime.luau` rejoue l'album, la carte et l'écran d'habitat sur de **faux Instances** (mocks) : rendu jamais vu.

## À vérifier dans Studio
Rendu réel (ViewportFrame, losanges des segments, chevrons et icônes en Frame tournées), lisibilité de la colonne sur téléphone, `ZIndexBehavior`, textes TextScaled à 16 px minimum dans les petites cartes de la boutique. Sélection d'un habitat depuis la scène 3D : non branchée (scène = autre lot).
