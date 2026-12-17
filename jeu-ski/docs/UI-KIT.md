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

## État de l'implémentation (session Interface, mis à jour)
Fait : kit v2.1 photoréaliste (2x) lu depuis `Config/UIAssets` ; Theme/Widgets ; Toast, HUD, menu, tous les écrans, tutoriel, course ; système typographique (`Config/UI.Typography`, `Shared/UI/TextModel`, tests `ui_text`, `ui_skin`, `ui_qa_kit`) ; icônes 3D couronne/pièce non teintées ; logo avec repli texte.
Les découpes viennent de `UIAssets` ; échelle réelle = échelle 1x / densité (`SkinModel.density`). `RewardFeed` inchangé.
Couleurs personnalisées (écran Tenues, `Screens/OutfitsScreen`, modèle pur `Shared/UI/ColorsModel`, tests `ui_colors`) : section codée mais DÉSACTIVÉE par défaut (`Config/UI.Colors.Enabled = false`) : aucun affichage, aucun appel `ColorsState`/`SetColor`, aucune promesse dans l'interface. À passer à `true` seulement quand le rendu des couleurs existe côté personnage (aucun modèle 3D d'objet aujourd'hui). Lecture seule des données serveur ; pas de mise à jour optimiste ; anti-rebond 1,4 s sur SetColor, cache 10 s sur ColorsState.
Connu : hauteurs de cartes estimées (marges 9-slice non vues en rendu réel) ; pas de fondu d'apparition des cartes en liste (conflit UIListLayout) ; toasts : fondu + rebond, sans glissement ; pas de curseur « Taille du texte » (réglage serveur requis) ; `TextModel.withUnit` (unités en RichText) disponible sans appelant (balise `<font size>` avec TextScaled non vérifiée) ; logo aligné à gauche sur l'écran Jouer.

## Checklist Studio (rien n'a été testé dans Studio)
Cocher chaque point sur : PC (souris + clavier), téléphone 800x360 et 390x844, tablette, manette/console. Noter l'écran, la langue et la capture en cas d'échec.

### A. Chargement et images
1. Premier lancement : l'interface s'affiche sans attendre le préchargement ; aucune image blanche ou vide durable.
2. Forcer l'échec des images (ids invalides ou hors ligne) : boutons, panneaux, onglets, barres, interrupteur en cadres unis arrondis, couleur suivant la variante (or, rouge) et l'état ; aucun écran vide.
3. Icônes `icon_crown` et `icon_coin` (3D) : jamais teintées ; si la couronne n'est pas approuvée, pastille dorée ronde à la place.
4. Logo (écran Jouer) : >= 240 px de large ; sinon ou si l'image échoue, nom du jeu en texte stylé.
5. Aucune coupure de la neige en haut de la fenêtre du menu, du bandeau de titre et des cartes (CanvasGroup, listes défilantes).

### B. Menu et navigation
6. Ouverture (bouton, touche M, Start) : fondu + zoom 0,16 s ; fermeture ; titre = écran courant, qui entre en fondu avec une montée de 8 px sans fantôme ni ombre devant le texte, même après plusieurs changements d'onglet rapides.
7. Pas de chevauchement entre portefeuille (haut gauche), bandeau de titre, bouton fermer (haut droite).
8. Cibles interactives >= 44 px (56 tactile). Manette : anneau doré visible, D-pad liste -> contenu et retour, la sélection reste après un achat, un équipement, un filtre de carte.
9. Entrées « bientôt » : grisées, tag visible, aucune action possible.
10. Boutons : survol (absent au tactile), appui avec enfoncement du contenu, désactivé grisé, états hover/press sans coins carrés ni décalage de neige.

### C. Écrans (en fr, de et pt au minimum)
11. Jouer, Carte, Équipement, Boutique, Missions, Événements, Saison, Classements, Profil, Réglages, Bientôt : aucun débordement ni texte tronqué, cartes à la bonne hauteur, défilement fluide.
12. Boutique : prix en style or avec séparateur de milliers de la langue ; bouton Acheter or avec icône pièce ; possédé en bouton clair ; double clic sans double achat.
13. Missions et Saison : barres animées (remplissage), bouton réclamer désactivé tant que non prêt, montants formatés.
14. Classements : onglets, top 3 (couronne non teintée, trophées argent/bronze), ligne du joueur local surlignée.
15. Réglages : curseurs au doigt (zone >= 44 px, boutons − / + grisés aux bornes), interrupteurs On/Off, 4 niveaux de qualité, langue (change tout le texte), volumes séparés.
16. Carte plein écran : dessin, filtres 48 px, sélection, pastilles de difficulté, barre des zones découvertes.

### D. Typographie
17. Titres en dégradé blanc -> glace avec contour marine ; vérifier que le contour reste marine (dégradé constant sur UIStroke) et non dégradé.
18. Sous-titres en MAJUSCULES : allemand (« Kostenlos », « Gesperrt », « Abholen »), portugais, espagnol sans débordement ; ß -> SS.
19. Contraste : texte blanc/or sur le panneau de glace et la bulle du tutoriel (mesuré 3 à 4,2:1, sauvé par le contour) ; texte bleu sur cartes pâles ; jamais de texte or sur carte pâle sans contour.
20. Nombres : fr avec espace insécable, en avec virgule, de/es/pt/it avec point ; aucun carré « tofu » dans les polices.
21. RichText + TextScaled : si un écran affiche un chiffre avec unité (`TextModel.withUnit`), vérifier que la balise `<font size>` est respectée ; sinon ne pas l'utiliser.

### E. HUD et course
22. HUD : 4 cartes de verre lisibles sur neige claire et sombre, chiffres en gros style, pas de collision avec les boutons de Glisse (`Ski_TopRightInset`).
23. Course/bataille/freestyle : bandeau, décompte 3-2-1 qui pulse avec son ombre, faux départ rouge puis retour au blanc, carte de résultat (titre, lignes avec icônes, Continuer or, Quitter rouge), focus manette sur la carte de résultat (absent aujourd'hui, comme avant).
24. Portefeuille : un gain avec le menu ouvert fait défiler le compteur avec rebond ; un 2e gain en cours de défilement reste correct.
25. Tutoriel : bulle, barre de progression animée, Passer, détection d'étapes, offre initiale.

### F. Robustesse
26. Rotation, changement de langue, redimensionnement : pas de doublon de `SkiMenu`, `SkiHud`, `SkiToasts` dans l'Explorer ; l'état de course est rejoué.
27. « Réduire les effets » : plus aucune animation (zoom, tweens de barres, compteurs, pulse, entrée de titre, fondu des toasts).
28. Plusieurs minutes d'utilisation et ouvertures répétées du menu : pas de hausse de mémoire ni de threads qui tournent (compteurs).

## Checklist Studio : compléments (lots Robux, récap, chargement, économie, tenues)
### G. Chargement et fonds
29. Chargement : fond `loading_bg` (ArtAssets) lisible sous le texte blanc sur les 6 ambiances ; sommets stylisés si l'image échoue ; sortie forcée à 15 s si `TerrainReady` ou le profil n'arrivent jamais ; B/Select/clics sans effet pendant le chargement.
30. Bannières (Boutique, Saison, Événements, Missions) et `home_bg` (Jouer) : voile sombre lisible, disparition propre si l'image échoue (onglets de la Boutique remontent), absentes en 800x360 pour la Boutique.
### H. Boutique complète
31. Onglets Objets / Premium / Tenues / Historique : 4 libellés non coupés à 390x844 (fr, de, it), onglet retenu entre deux ouvertures.
32. Premium : 5 cartes « R$ n » exact ; achat réel sur un compte de test (fenêtre Roblox, annulation, réussite, fermeture pendant l'achat, > 90 s) ; « Équiper maintenant » ; « Essayer » (clone du personnage, rotation, repli sans personnage, focus manette au retour) ; icônes téléversées affichées, repli sinon.
33. Tenues : enregistrer, écraser (confirmation inline, Annuler), appliquer (toast « ignorés » si objet non possédé) ; 3 emplacements, 6 avec Station VIP ; double clic = un seul envoi.
34. Historique : après un achat, réouvrir (cache 10 s) ; produit inconnu = libellé générique ; profil non chargé = liste vide.
### I. Économie et HUD
35. Récap de descente : carte centrée 6 s (tap pour fermer), barre d'XP animée, niveau/licence/rang, note « piste répétée », absente pendant le menu et le tutoriel, tient sur 390x844.
36. Missions : réclamer anime « +N », une mission retirée par le serveur reste 3,5 s ; toast discret `MissionReady` ; série de connexion (7 pastilles, Récupérer une seule fois, compte à rebours).
37. Carnet de découvertes : n/total, « ??? » sans nom ni position pour les points cachés, défilement au stick (aucun élément focusable), erreur + Réessayer.
38. Indices : un indice par mécanique (freestyle, remontée, carte, course), jamais pendant le tutoriel, ne revient pas après reconnexion (RequestHints/MarkHint) ; `UIController.hint("lift")` appelé à l'embarquement par Montagne.
39. HUD : boussole (flèche vers le prochain point : à 0° l'icône `icon_arrow` doit pointer devant), chiffres « +N » flottants du score, toasts à gauche sans masquer la piste, pas de collision avec les toasts de Compétitions (haut, 20 %) ni les boutons de Glisse.
40. Freestyle : `round_result` sans effet sur le HUD, `left` ferme sans message, carte `ended` masquée quand `notes`/`medal`/`rounds` sont présents.

### J. Succès, saisons passées, événements en direct, réglages (derniers lots)
41. Profil > Succès : chargement, n/total, barres, « Terminé » en texte+icône, objet de récompense ; débloquer un succès : toast discret puis onglet à jour ; titre absent de Locale = libellé générique.
42. Saison : section « Récompenses des saisons passées » visible seulement s'il y en a ; « Récupérer » un seul envoi, ligne retirée après la réponse serveur, clé périmée = message d'erreur.
43. Événements > En direct : week-end double XP (compte à rebours seulement si actif, date UTC sinon, rien sans date), défi du jour (Réclamer actif seulement si terminé et non réclamé), course communautaire (meilleur temps, rang, top 5, ligne « (Toi) »), pas de rafale d'appels (relecture >= 5 s).
44. Réglages > Accessibilité : « Taille du texte » (reconstruction de l'interface 0,4 s après le dernier mouvement, aucun texte coupé à 1,3), « Aide au virage » et « Secousses de caméra » : effet réel en glisse (attributs Ski_TurnAssist, Ski_CameraShake, branche Glisse a5bf9ab3 requise).
45. Icônes d'emplacement 3D avec liseré de rareté (Équipement, Boutique > Objets, Tenues : 4 icônes puis « +N ») ; image en échec = nom seul sans trou.

### K. Couleurs personnalisées (désactivées par défaut)
46. Avec `Config/UI.Colors.Enabled = false` (état livré) : l'écran Tenues n'affiche aucune section « Couleurs » et l'Output ne montre aucun appel `ColorsState`/`SetColor`.
47. Après passage temporaire à `true` (test uniquement) : sous les emplacements, titre « Couleurs », indice, 3 cartes (Veste, Casque, Pantalon) de 8 pastilles + bouton « Aucune » ; sélection = contour doré + coche, nom de la couleur dans l'en-tête de la carte (aussi au survol/focus manette).
48. Sans passe Station VIP : pastilles estompées, un clic donne le toast « Réservé au passe Station VIP » sans appel serveur, « Aucune » reste utilisable ; avec passe : la pastille choisie ne change qu'après la réponse serveur (pas d'optimisme), rien n'est appliqué sur le personnage (rendu inexistant : raison du gating).
49. Cibles >= 44 px (390x844 : pastilles sur 2 lignes sans coupure ; 800x360), manette : D-pad entre pastilles, focus conservé après un choix, clics rapides = un seul SetColor par 1,4 s, serveur coupé = « Réessayer » (état) ou toast (choix), 6 langues sans texte coupé.
