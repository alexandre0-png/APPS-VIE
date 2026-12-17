# Jeu 2 Rodéo : IDENTITÉ DES MENUS (2026-12-17)

Demande de l'utilisateur : « des menus, pas qu'ils soient colorés, en fait, qu'il y ait vraiment une identité du menu » + « les bonnes écritures, les bons graphismes ». Avant : panneaux bleu-gris et cartes cyan génériques (relief + pastilles). Après : un langage unique, reconnaissable au premier coup d'œil, sur TOUS les menus.

**Rien n'a été vu dans Studio.** Vérifié : tests Lune (vraies Instances pour MenuSkin), rendus PNG relus, maquette Pillow `art/out/identite/id_maquette_missions.png` (composition d'écran aux tailles réelles, pas une capture du jeu).

## Le concept : « affiche de rodéo / billet de fête foraine du Far West »
Un menu est une **planche de bois clouée** sur laquelle sont posés des **billets de papier crème**, un **ruban rouge** porte le titre, le **laiton** (équerres, rivets, étoile) est le seul accent. On lit la parenté entre tous les écrans sans lire un mot.

Pourquoi cette piste (et pas une autre) : elle donne des FORMES distinctives (ruban à queues d'aronde, coins en encoche, équerres de laiton, fer à cheval) au lieu d'un énième rectangle arrondi coloré ; elle est faisable avec des calques d'images au-dessus des Frame existants (aucune logique de menu réécrite) ; elle colle au thème rodéo/ranch du jeu et reste lisible (papier clair + encre foncée, bois sombre + texte clair).

## Règles
- **Matières** : bois (panneaux, `Panel`), cuir sombre (zones creusées, bandeaux, `PanelDeep`/`PanelEdge`), papier crème (cartes, `Card`, texte `CardText` encre brune), ruban rouge (titres), laiton (`Brass`, `Coin`, segments).
- **Un seul accent par panneau** : le laiton/or. Le rouge du ruban est structurel. Les états passent par le **tampon** (couleur d'encre : vert FAIT/PRÊT, rouge NOUVEAU, or MAX/POSSÉDÉ, orange EN COURS), pas par des fonds colorés partout.
- **Formes** : panneau = cadre de bois à équerres de laiton rivetées (coins du Frame 10 px, cachés par les équerres) ; carte = billet à coins en encoche + filet d'encre ; titre = ruban à queues d'aronde (texte rentré de 26 px) ; bouton = planche à lèvre (couleur d'état = fond du bouton) ; état = tampon ; icône de liste vide / médaillon = **fer à cheval** de laiton autour d'un disque de cuir ; puce de section = **étoile de shérif**.
- **Motif répété discret** : petites étoiles de shérif crème (alpha 13 %) sur les planches (`id_motif_bandana`).
- **Typographie** (inchangée côté polices, hiérarchie fixée) : `Theme.Font.Title/Body/Button/Number` = FredokaOne (titres, valeurs, boutons) ; `Theme.Font.Small` = GothamBold (légendes, consignes). Titre = crème sur ruban ; valeur = gros ; corps = encre sur papier ; muet = crème 238/224/198. Jamais sous 16 px (18 px console), cibles ≥ 44 px, zone sûre TV 5 % (`UiKit.insets`), `b.Active = enabled`, `ButtonGuard` : tout cela est inchangé.
- **Animation** : ouverture courte « on cloue le panneau » = `popIn` (échelle 0,94 → 1, `Theme.OpenTime` 0,16 s, état final forcé par le tween ET par un filet à +0,1 s). Pas de nouvelle animation longue.
- **Jamais** : cyan/bleu-gris, dégradés plastiques, fonds de couleurs vives sur toute une carte, pastilles rondes muettes, trois accents dans un panneau, texte sous 16 px, rectangle arrondi nu quand un calque existe, copie d'un asset ou logo d'un autre jeu, contenu payant aléatoire.

## Architecture (une seule porte d'entrée)
- `ReplicatedStorage/WildRush/Theme.lua` : palette (`Theme.UI`, `Theme.Buttons`, `Theme.Radius`). Changer une couleur change tous les menus.
- `ReplicatedStorage/WildRush/MenuSkin.lua` (nouveau) : habille des Frame EXISTANTS par des **calques ImageLabel sans clic** (le Frame garde classe, nom, fond opaque, enfants ; les tests et la logique ne bougent pas). `panel`, `card`, `ribbon`, `titleRibbon`, `button`, `stamp`, `well`, `stitch`, `rope`, `medal`, `star`, `rivet`. **Sans image (id absent / non approuvé) : ne pose rien**, le Frame garde fond + contour aux couleurs du thème (repli 100 % code).
- Branché dans `UiKit` (panneau, carte, titre, boutons : Carte, Album, Calendrier, Guide, Pause…) et `MenuKit` (carte, bouton, pastille=tampon, section=étoile, état vide=médaillon) ; ZooUI, ShopUI, MissionsUI, CrateUI, EndScreenUI, ReviveUI (violet → bois), HubPanel et la planche de l'écran de chargement.
- Éléments (15) : `id_cadre_planche`, `id_planches_fond`, `id_motif_bandana`, `id_papier_carte`, `id_ruban_titre`, `id_bouton_planche`, `id_tampon_etat`, `id_ombre_creux`, `id_corde_h/v`, `id_couture_h/v`, `id_medaillon_fer`, `id_etoile_sherif`, `id_rivet`. Rendus 2× (SliceScale 0,5), 9-slice à centre transparent (le fond vient du Frame, donc recolorable), tuiles sans couture.
- Fabrication : `tools/blender/v9_kit.py` + `v9_identite.py` (Pillow/numpy, relief calculé ; pas de Blender : les éléments sont de l'ombrage 2D, bpy n'apportait rien), `v9_maquette.py` (écran de contrôle). Sorties : `art/out/identite/` + `ids_identite.json`. Téléversement : `ICON_LOT=identite python3 tools/blender/upload_icones.py <noms>` (les noms contenant « planche » doivent être passés explicitement). Branchement : `tools/blender/gen_uiimages.py` (lot identité ajouté ; table `UIImages.Icons` jamais redéclarée).

## Reste faible (honnête)
- Aucune capture Studio : tailles de coupure 9-slice, ordre de dessin (ZIndex Global) du calque planches / cadre / contenu, recouvrement des rivets d'angle par un bouton proche d'un coin, lisibilité réelle sur téléphone : à vérifier en jeu.
- Rarement visible : les coins en encoche des cartes sont petits (9 px) ; le motif bandana est presque invisible (voulu).
- Les listes internes avancées du zoo (drapeau `ZOO_TABS_ADVANCED`), la pause et les bandeaux d'achat gardent leurs fonds colorés d'origine (recolorés par le thème mais sans calque).
- Titres de CrateUI, EndScreenUI, Album/Carte : ruban seulement là où une barre de titre existe (UiKit.titleBar, Missions, Zoo, Boutique, HubPanel).
- Polices : toujours FredokaOne / GothamBold (pas de police « western » : couverture des accents français non garantie).

## Tests
`tests/identitemenus.luau` (nouveau) : éléments présents et Approved, tailles et coupures cohérentes avec les PNG, palette et contrastes, MenuSkin sur vraies Instances (panneau, carte, ruban, bouton, tampon, médaillon, idempotence, Active/couleur conservés), repli sans image, cohérence des menus (tous passent par MenuSkin).
Tests existants modifiés (signalé) : `menus.luau` (la carte n'est plus « cyan » : critère « carte claire à encre sombre » conservé, R/V > 200) ; `art_icones.luau` (accepte aussi les ids du JSON du lot identité, toujours « Approved » exigé).
