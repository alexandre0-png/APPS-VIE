# Rodéo / WILD RUSH : visuels de publication

Rendus le 2026-12-17 avec Blender (Cycles, `/tmp/bpyenv/bin/python`) à partir des **vrais modèles du jeu** (`art/out/*.fbx` : animaux v7, bateau, habitats, décors) et du logo du jeu (`art/out/icones/logo_wild_rush.png`), puis mis au format par Pillow. **Rien n'est téléversé** : l'utilisateur téléverse dans le Creator Hub (`CHECKLIST_PUBLICATION.md` §F).

Régénérer : `/tmp/bpyenv/bin/python blender/v8_publication.py <dossier_brut>` (scènes ; `PUB_PCT=25` pour un aperçu), puis `python3 blender/v8_publication_post.py <dossier_brut> publication/images` (ciel, logo, format, poids, planche). Contrôle : `tests/publication.luau` lit l'en-tête PNG ou JPEG de chaque fichier (dimensions, format, poids < 1 Mo).

## 1. Formats Roblox (documentation officielle relue le 2026-12-17)

| Visuel | Taille et format | Nombre | Source | Confiance |
|---|---|---|---|---|
| Icône de l'expérience (page du jeu, recherche, accueil) | carré, **512×512** au moins ; PNG ou JPG | 1 | create.roblox.com/docs/production/publishing/experience-icons | élevée |
| Miniatures (page du jeu, accueil) | **16:9, idéalement 1920×1080** ; .jpg, .gif, .png, .tga, .bmp ; moins de 3 Mo pour l'accueil | jusqu'à **10** (images et vidéos), 2 à 5 actives pour la personnalisation de l'accueil | create.roblox.com/docs/production/publishing/thumbnails | élevée |
| Vidéo de présentation (facultative) | vidéo de vrai jeu, sans voix off ni texte publicitaire ; pas affichée sur Xbox, PlayStation, VR | 3 téléversements par mois | même page (Videos) | élevée |
| Image de pass (Game Pass) | **512×512** au plus, rognée en **cercle** (rien d'important hors du cercle) ; .jpg, .png, .bmp | 1 par pass | create.roblox.com/docs/production/monetization/passes | élevée |
| Image de produit développeur | 512×512 au plus, rognée en cercle ; .jpg, .png, .bmp | 1 par produit | create.roblox.com/docs/production/monetization/developer-products | élevée |
| Icône de badge | modèle **512×512**, rognée en **cercle** | 1 par badge (5 badges gratuits par 24 h, puis 100 Robux l'unité (tarif Roblox)) | create.roblox.com/docs/production/publishing/badges | élevée |
| « Icône dans les recherches » | c'est la même icône de l'expérience (aucun visuel séparé) | 0 | page Icons | moyenne |

Règles de contenu (page Thumbnails) : visuels fidèles au jeu, pour tous publics, pas de texte publicitaire, **rien d'important en bas** de la miniature (le nombre de joueurs peut le couvrir). Les miniatures ci-dessous placent le logo en haut à droite.

## 2. Visuels produits ici

Statut : **produit ici** = fichier prêt dans `publication/images/`, **à téléverser par l'utilisateur**. Poids : PNG si moins de 1 Mo, sinon JPG qualité 90.

<!-- LEGENDES -->
| Fichier | Taille | Ordre | Légende | Texte alternatif |
|---|---|---|---|---|
| `images/icone_512.png` | 512×512 | icône | Logo WILD RUSH et cavalier sur un buffle | Logo WILD RUSH en lettres bleues et orange sous un cavalier cubique monté sur un buffle, dans une plaine verte. |
| `images/vignette_02_course.jpg` | 1920×1080 | 1 | Saute d'animal en animal et lance ton lasso | Un cavalier lève le bras sur un buffle qui galope sur une piste de savane, entre deux zèbres, un lasso au-dessus de lui. |
| `images/vignette_01_bateau.jpg` | 1920×1080 | 2 | Ton zoo sur un bateau volant | Bateau volant vu de trois quarts, son pont couvert d'habitats clôturés avec un lion, un gorille, un hippopotame et un zèbre. |
| `images/vignette_04_zoo_variantes.jpg` | 1920×1080 | 3 | Collectionne des variantes rares | Habitats vus d'en haut avec des animaux aux couleurs rares : buffle doré, zèbre violet, éléphant rose, lion braise. |
| `images/vignette_03_elephant.jpg` | 1920×1080 | 4 | Plus de 60 espèces à capturer | Un grand éléphant marche sur la piste de savane près d'un baobab, un autre éléphant et un zèbre au loin. |
| `images/vignette_06_lion.png` | 1920×1080 | 5 | Affronte le Lion ancestral | Un lion à crinière rousse debout sur un gros rocher, au-dessus de la savane. |
| `images/vignette_07_jungle.jpg` | 1920×1080 | 6 | Explore la Jungle et 4 autres îles | Un gorille, un tigre et un hippopotame sur une piste de jungle bordée de palmiers, un toucan posé sur un rocher. |
| `images/vignette_05_carte.png` | 1920×1080 | 7 | 5 îles, 25 niveaux | Carte stylisée : cinq îles flottantes reliées par un chemin pointillé, pictos de biome et barre de 5 niveaux. |
| `images/vignette_08_logo.png` | 1920×1080 | 8 | WILD RUSH | Logo WILD RUSH plein cadre devant un troupeau flou dans la savane. |
<!-- FIN -->

Contrôle de lecture : `images/planche.png` (planche contact des 9 visuels). Relecture visuelle faite sur chaque fichier : logo lisible (icône vérifiée aussi réduite à 64 et 128 px), pas de tache noire (décalques d'habitat retirés du rendu Cycles), animaux posés sur le sol des habitats, pas de liseré autour des nuages.

Limites honnêtes :
- **Vignette 05 (carte)** : composition stylisée (vraies îles 3D et vrais pictos du jeu, mais pas une capture d'écran). Roblox demande des visuels fidèles : la remplacer par une capture de la vraie carte (`MapAtlas`) dès qu'elle est validée dans Studio.
- Le cavalier est une figurine cubique générique dessinée pour l'image (le jeu utilise l'avatar Roblox du joueur) ; le nuage de poussière est un effet d'image.
- Les vrais rendus en jeu (éclairage Roblox) sont un peu moins chauds : une capture Studio (mode caméra libre, Maj gauche + P) pourra compléter ou remplacer ces images.

## 3. Visuels à produire ou à fournir

| Visuel | Statut | Détail |
|---|---|---|
| Images des passes et produits (27) | **produites le 2026-12-17** : `images/produits/<Key>.png` (512×512, disque transparent aux coins, marge ~10 %, lisible à 64 px), planche `images/produits/planche_produits.png`, **téléversées comme assets Image (Approved)** : ids dans `images/produits/ids_produits.json` et `ShopImages.lua`. **Non associées** aux produits Roblox (décision de l'utilisateur). | Rendu Blender (`tools/blender/v9_vente_rendu.py`, `v9_vente_post.py`, `v9_vente_upload.py`) à partir des vrais FBX du jeu ; accent par famille : pièces = or, passes = bleu, confort = vert, boss = rouge/violet, skins = couleur du skin. Test : `tests/imagesvente.luau`. Faiblesses : voir LISTING.md §7b (Lion ancestral = lion de base recoloré). |
| Icônes de badges | **à produire** si des badges sont créés (aucun badge dans le code aujourd'hui) | 512×512, sujet centré dans le cercle ; idées : première capture, île terminée, Lion ancestral battu. |
| Vidéo de présentation | **à produire par l'utilisateur** (capture Studio d'une vraie course) | 15 à 30 s : saut, lasso, capture, retour au bateau. Pas de voix off, pas de texte publicitaire. |
| Miniatures EN | facultatif | Les miniatures n'ont pas de texte hors du logo : valables pour toutes les langues. |
