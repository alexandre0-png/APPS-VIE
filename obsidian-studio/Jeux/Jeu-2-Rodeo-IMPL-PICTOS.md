# Jeu 2 Rodéo : pictogrammes d'interface (lot pictos, 2026-12-17)

Retours de test T9, T10 et T11 (troisième série) : « des designs trop carrés ou ronds, sans que ce soit clair », « plus d'images et de pictogrammes parlants », « sur la carte des îles, on ne comprend pas les points de couleur ».

Ce lot fournit **55 pictogrammes** rendus avec Blender, dans le style des 44 icônes du lot art4 : objets brillants et chauds, contour sombre, ombre douce. Les 55 sont téléversés en **Image** et tous sont **Approved**. Ils sont rangés dans `UIImages.Icons`.

**Aucun module d'interface n'est modifié** (MenuKit, MapUI, ZooUI…) : ce document sert de cahier de branchement pour l'agent d'interface.

Branche `pictos` (base 336016b). Aucun produit, aucun prix, aucune publication.

## Utilisation dans le code

```lua
local id = UIImages.get("ile_actuelle") -- "rbxassetid://…" ou nil
UIImages.apply(imageLabel, "etat_pret") -- true si l'image est posée ; sinon l'UI garde son repli dessiné
```

- Tailles :
  - fichiers de 256 px pour les pictos ;
  - fichiers de 512 px pour `caisse`, les 5 `biome_*` et les 4 `cadre_*`.
- Les pictos sont pensés pour être **lisibles à 32 px**. Tous ont un fond transparent. Voir la planche `jeu-2-rodeo/art/out/pictos/pictos_planche_32.png`.
- Garde toujours le repli existant (forme dessinée et texte). Un picto ne remplace pas le **texte** d'un statut quand la place le permet : il le précède.

## Table des clés : clé → où l'utiliser → remplace quoi

### Carte des îles (MapUI / MapAtlas) : retour T10

| Clé | Où l'utiliser | Remplace |
|---|---|---|
| `ile_actuelle` | Marqueur de l'île en cours (sur l'île et dans la légende) | Le halo doré seul, le drapeau dessiné en Frames |
| `ile_terminee` | Badge sur une île terminée (coin de la plaque de nom) | La plaque verte seule, sans signe |
| `ile_a_venir` | Île future non visible (brume « ? »), dans la légende | Le gris uni |
| `cadenas` (existant) | Île verrouillée, avec la condition | Le cadenas dessiné |
| `boss_crane` | Le boss de l'île (fiche, et sur l'île à côté du nom) | La couronne grise de « boss non vaincu » ; garder `couronne` pour « boss vaincu » |
| `biome_savane` | Vignette ou légende de l'île Savane, en-tête de la fiche | La forme de biome en Frames (ovale, rond) si on veut une vignette |
| `biome_jungle` | Idem, pour la Jungle | Le trèfle de lobes |
| `biome_montagne` | Idem, pour les Montagnes | Les losanges des sommets |
| `biome_banquise` | Idem, pour la Polaire | Les plaques de banquise |
| `biome_ruines` | Idem, pour l'Antique | Le plateau et les colonnes |
| `niveau_1` … `niveau_9` (`niveau_1`, `niveau_2`, `niveau_3`, `niveau_4`, `niveau_5`, `niveau_6`, `niveau_7`, `niveau_8`, `niveau_9`) | Le médaillon « n/5 » de l'anneau (niveau atteint), les étapes de la fiche (« Niveau 3 ») | Le médaillon rond et ses 5 points de couleur |
| `explorations` | Compteur « explorations » du bandeau | `carte` (boussole, qui reste l'icône du bouton Carte) |
| `especes_rencontrees` | Compteur « rencontrées » | `patte` |
| `especes_capturees` | Compteur « capturées » | `coche` |
| `recompense_prete` | Pastille de l'île avec des caisses prêtes | La pastille rouge unie |

**Légende proposée pour la carte (T10)** : une ligne de 4 pictos avec leur mot.

- `ile_actuelle` « Tu es ici » ;
- `ile_terminee` « Terminée » ;
- `cadenas` « Verrouillée » ;
- `ile_a_venir` « À découvrir ».

Le chemin entre les îles gagne à porter une flèche (`fleche_droite`, existant) vers l'île suivante.

### Objectifs et missions (MissionsUI, fiche d'île, MenuStyle.missionIcon)

| Clé | Où l'utiliser | Remplace |
|---|---|---|
| `objectif_termine` | Objectif atteint (ligne d'objectif) | La coche seule ou une case vide colorée |
| `objectif_en_cours` | Objectif en cours (sablier) | Une pastille grise « EN COURS » sans signe |
| `especes_capturees` | Type d'objectif ou de mission **capturer** (`capture`) | `patte` |
| `especes_rencontrees` | Type **découvrir** (`discover`, `species`) | `patte` |
| `obj_courir` | Type **courir / distance** (`distance`) | `fleche_droite` |
| `distance` | Compteur de mètres (fin de course, record) | La flèche seule |
| `obj_sauter` | Type **sauts** (`jumps`) | `fleche_droite` |
| `explorations` | Type **explorer** (`explore`) | `carte` |
| `niveau_habitat` | Type **améliorer un habitat** (`upgrade`) | `zoo_maison` |
| `obj_variantes` | Type **collectionner des variantes** (`variant`, `rare`) | `etoile` |
| `boss_crane` | Type **boss** (`boss`) avant victoire | `couronne` |
| `caisse` | Type **caisses** (`crate`) et cartes de caisses | `caisse_argent` (garder `caisse_argent` pour la recette du zoo) |
| `mission_journaliere` | Onglet ou en-tête des missions du jour | Le texte « Journalières » seul |
| `mission_hebdo` | Onglet ou en-tête des missions de la semaine | Le texte « Hebdomadaires » seul |
| `succes` | Onglet des succès (missions permanentes, `dailies`) | `missions` |
| `calendrier` | Bouton et titre du calendrier de connexion | `etoile` (état vide du calendrier) |
| `recompense_prete` | Récompense prête à réclamer (ligne de mission, calendrier) | La carte teintée en vert seule |

### Zoo et habitats (ZooUI) : retour T9

| Clé | Où l'utiliser | Remplace |
|---|---|---|
| `pieces_minute` | Gain par minute d'un habitat, recette du zoo | `piece` suivie du texte « /min » |
| `niveau_habitat` | « Niveau n » de l'habitat, en tête des 9 segments | Le texte « Niveau n » seul |
| `niveau_1` … `niveau_9` | Médaillon du niveau de l'habitat et médaillons « Lv n » des avantages | Le rond doré « Lv n » |
| `jeton_amelioration` | Coût ou jeton d'amélioration | Une pastille colorée avec une lettre |
| `amelioration_possible` | Amélioration payable (à côté d'AMÉLIORER) | La pastille texte « POSSIBLE » seule |
| `niveau_max` | Habitat au niveau maximum | La pastille « MAX » |
| `perk_eclair` | Avantage de vitesse (`LateralSpeed`, `StartBoost`, `LeapSprint`) | Le médaillon « Lv n » sans image |
| `perk_aimant` | Avantage aimant à pièces (`Magnet`) | Idem |
| `perk_lasso_grand` | Avantage lasso agrandi (`Lasso`, `AirLasso`) | Idem |
| `perk_saut` | Avantage de saut (`Jump`, `HighJump`) | Idem |
| `perk_bouclier` | Avantage de résistance ou de casse (`BreakWood`, `BreakObstacle`, `ChargeBreak`, `WaterCrossing`) | Idem |
| `perk_sac_pieces` | Bonus de pièces (`CoinBonus`) | Idem |
| `coffre_ferme` (existant) | Avantage « coffre » ou caisse bonus | Idem |
| `especes_capturees` | « Domptés » dans l'écran d'habitat | `patte` |

### Raretés et album (AlbumUI, variantes)

| Clé | Où l'utiliser | Remplace |
|---|---|---|
| `rarete_commun` | Pastille de rareté commune (gemme grise ronde) | La pastille de couleur unie |
| `rarete_rare` | Rareté rare (gemme bleue) | Idem |
| `rarete_epique` | Rareté épique (cristal violet) | Idem |
| `rarete_legendaire` | Rareté légendaire (étoile dorée à 4 branches) | Idem |
| `cadre_commun` | Cadre de portrait, commun (0 gemme) | Le contour uni (UIStroke) du portrait |
| `cadre_rare` | Cadre rare (1 gemme) | Idem |
| `cadre_epique` | Cadre épique (2 gemmes) | Idem |
| `cadre_legendaire` | Cadre légendaire (3 gemmes et une étoile) | Idem |

Les cadres ont un centre **transparent** large de 60 % de l'image, contour compris. Pose le cadre en ImageLabel par-dessus le portrait, environ 1,4 fois plus grand que lui et centré, pour que le trou dégage tout le portrait.

Rappel des règles : **aucune variante n'est montrée sur la carte**, et une espèce d'île fermée reste en silhouette. Ces pictos ne changent rien à ces règles.

### Pastilles d'état (MenuStyle.STATUS, MenuKit) : retour T11

| Clé | Où l'utiliser | Remplace |
|---|---|---|
| `etat_pret` | État PRÊT, à réclamer (sceau vert à festons et « ! ») | La pastille verte arrondie « PRÊT » |
| `etat_bloque` | État VERROUILLÉ (octogone gris et cadenas) | La pastille grise et le cadenas dessiné |
| `etat_termine` | État FAIT ou terminé (écusson doré et coche) | La pastille bleue « FAIT » |

Ces 3 pastilles ont **trois silhouettes différentes** (sceau, octogone, écusson) : elles se distinguent sans la couleur, ce qui aide aussi les daltoniens.

Garde le mot à côté quand la place le permet.

## Ce qui existait déjà (lot art4, non refait)

- `cadenas`, `couronne`, `coffre_ferme` et `coffre_ouvert` ;
- `etoile` (étoile pleine), `gemme`, `trophee`, `piece`, `coche` et `croix` ;
- `missions`, `carte`, `patte` et `zoo_maison`.

Les noms des pictos ne recouvrent aucun nom d'icône (le générateur le vérifie).

**Ruban « NOUVEAU » : volontairement non fait** (inutile en course ; l'existant `notif_nouveau` suffit hors course).

## Fabrication

- **Modèles** : `jeu-2-rodeo/blender/v5_pictos.py`, avec la boîte à outils `v5_kit_pictos.py` (qui étend `v5_kit_icones.py`). On y trouve un cadre à trou, une corde, un lasso, un ressort, une flèche, un rectangle arrondi, un écusson, un sceau à festons et une île miniature.
  - Rendu Cycles orthographique, éclairage chaud doux.
  - Rendu brut en 2x dans `art/out/preview/pictos/raw/` (non versionné).
- **Finition** : `blender/v5_pictos_post.py` réutilise `v5_icones_post.finish` (contour sombre, ombre portée douce, réduction 2x). Il écrit :
  - les PNG dans `art/out/pictos/<clé>.png` ;
  - la planche `pictos_planche.png` (fonds clair et foncé) ;
  - la planche de lisibilité `pictos_planche_32.png` (chaque picto en 32 et 48 px) ;
  - les mesures dans `manifest_pictos.json`.
- **Téléversement** : `ICON_LOT=pictos python3 tools/blender/upload_icones.py`.
  - Type Image, userId 11905484366.
  - Le script écrit `art/out/pictos/ids_pictos.json` et ne renvoie pas un PNG inchangé (sha256).
- **Génération** : `python3 tools/blender/gen_uiimages.py` lit `ids_icones.json` **et** `ids_pictos.json`.
  - Il écrit une seule table `UIImages.Icons`, où les pictos forment une section commentée.
  - Il ne garde que les ids Approved.
  - Il s'arrête si un nom existe dans les deux lots.

## Relecture des planches (ce qui a été vu)

**Premier passage**, défauts corrigés :
- l'écusson (`perk_bouclier`, `etat_termine`) sortait en triangle : profil refait ;
- le « ? » gris de `ile_a_venir` était invisible sur le nuage blanc : il est maintenant dans un disque sombre ;
- la banquise était blanc sur blanc : dessus bleuté, joints d'igloo, trou d'eau et icebergs bleus ;
- les flèches de `perk_lasso_grand` pointaient vers l'intérieur : elles pointent maintenant vers l'extérieur, et il y en a 4 ;
- la pointe de flèche de `obj_sauter` était décollée de l'arc : elle est maintenant dans l'axe de la fin de l'arc ;
- « MAX » était illisible : ruban et lettres plus grands, biseau fin ;
- `distance` était trop large, donc minuscule à 32 px : il est plus compact ;
- `rarete_commun` ressemblait à un caillou : c'est maintenant une gemme ronde à facettes ;
- le lasso était trop fin : corde épaissie ;
- les acacias ressemblaient à des champignons : feuillage plat à facettes.

**Mesures à 32 px** (`manifest_pictos.json`) :
- contraste interne (écart de luminance du 5e au 95e centile) de 115 à 244, pour un seuil de test de 90 ;
- couverture de la silhouette de 0,22 à 0,66, pour un seuil de 0,18.

## Défauts restants (à juger en jeu)

- `perk_sac_pieces` : les pièces au pied du sac sont un peu confuses à 32 px. Le sac reste lisible.
- `caisse` et `coffre_ferme` sont deux objets en bois et or. Ils se distinguent par leur forme (cube contre coffre bombé), mais pas au premier coup d'œil à 24 px.
- `niveau_habitat` (marches) est clair en 48 px. À 32 px, il se lit surtout comme « barres qui montent ».
- `biome_banquise` reste la plus claire des 5 vignettes. Sur un fond de mer clair, l'agent d'interface doit lui garder un fond foncé ou un contour.
- `obj_courir` : la botte est lisible, l'éperon l'est peu (détail).
- Rien n'a été vu dans Studio : rendu d'ImageLabel, ScaleType (Fit conseillé) et netteté réelle à 32 px.

## Tests

`jeu-2-rodeo/tests/art_pictos.luau` vérifie :
- la liste exhaustive des 55 clés, sans clé en trop dans le JSON ni dans le manifeste, et sans collision avec les icônes ;
- les PNG : signature, IHDR, taille 256 ou 512 selon la clé, RGBA ;
- les ids : Approved, de type Image, numériques, uniques (y compris face aux icônes), et identiques dans `UIImages.Icons` et `UIImages.get` ;
- la lisibilité :
  - part opaque entre 0,15 et 0,85 (ni vide ni carré plein) ;
  - couverture à 32 px d'au moins 0,18 ;
  - contraste interne à 32 px d'au moins 90 ;
  - contour sombre présent ;
- une seule déclaration de `UIImages.Icons`, et un générateur qui lit `ids_pictos.json` ;
- chaque clé citée dans ce document.

**`tests/art_icones.luau`, extension (pas d'affaiblissement)** :
- *avant* : la boucle « UIImages ne contient que des ids approuvés » acceptait seulement les ids de `ids_icones.json` ;
- *maintenant* : elle accepte un id de `ids_icones.json` **ou** de `ids_pictos.json`, avec la même exigence « Approved » et la même valeur.
