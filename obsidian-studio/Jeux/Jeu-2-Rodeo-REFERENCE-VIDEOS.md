# Rodéo Stampede : analyse des vidéos de référence et prompts de développement (2026-12-05)

## Méthode et limites
- 4 vidéos fournies par l'utilisateur : `d5b09ab5` (63 s, gameplay + barres de quêtes + zoo), `d78cdad2` (13 s, partie en vol), `2c33fad0` (28 s, partie en savane), `1406801e` (21 s, vue en 3D, zoo et cabane).
- Analyse faite sur des planches de contact (1 image / 3 s, et 1 image / 2 s pour la 4e). Le mouvement fin, le son et les animations ne sont PAS analysés : à compléter si besoin.

## Ce que montrent les vidéos (à reproduire, sans copier les ressources)
1. **Caméra de course** : vue légèrement en plongée, derrière et au-dessus du cavalier, le chemin défile vers le bas de l'écran. Virage visible par le décor (falaises rouges, sable). Vue verticale sur mobile.
2. **Monture et cavalier** : le cavalier est assis sur l'animal, on voit les pattes bouger. Les animaux sont en mouvement continu (troupeaux, zèbres qui traversent, girafes sur les bords).
3. **Lasso** : un anneau jaune au sol autour de la cible (animal) et une corde visible vers le cavalier. Un anneau rose/magenta indique la capture en cours ou la cible réussie.
4. **Captures et annonces** : texte d'annonce en haut (« ALMOST GOT SUPER RARE LEGENDARY » dans les vidéos TikTok, marque du montage) ; un petit texte de capture apparaît au-dessus de l'animal.
5. **HUD de course** : distance en mètres en haut à gauche (« 1705m », « 1813m ») ; compteur de pièces en haut à droite (« 275 », « (+18) » = gain de la course) ; bouton pause en haut à droite ; un bouton « Retry » en rouge/vert en fin de partie.
6. **Écran de fin** : panneau central avec les boutons « Zoo » et « Retry » en bas ; grand panneau de quêtes à étoiles en haut de l'écran (« Tame Bluecan : found only beyond 900m », « Jump over 5 trees in the jungle in one run », « Ride 8 goats in a row », « Build a goat habitat ») : chaque quête a 1 à 3 étoiles, un bouton d'accueil en bas à droite.
7. **Carte d'île** : une île de sable en forme de losange, avec des nœuds jaunes reliés par un chemin (les niveaux), un bouton « Play » sur la carte. Chaque île est une carte de ce type.
8. **Zoo** : vue en 3D du dessus, enclos clôturés en bois et en pierre, une entrée avec un panneau « ZOO » en arche, des animaux dans les enclos, des chemins de terre, un petit train ou un bateau sur l'eau.
9. **Animaux** : style low-poly coloré, animaux reconnaissables (zèbre rayé, girafe, buffle, éléphant, crocodile, gorille, lion, tigre). Certains ont des accessoires (chapeau, couronne).
10. **Mode vertical** : écrans 576×1024 (portrait) et un écran carré (1 vidéo) : les éléments HUD sont en haut et en bas, rien au milieu.

## Ce qui est déjà couvert par notre jeu
Course et lasso, animaux qui bougent, capture, HUD de base (distance, pièces, animal), zoo, quêtes et étoiles (en partie), carte d'île (à construire), boss (fait), sauvegarde (fait).

## Écarts à corriger (priorité)
A. Carte d'île en chemin de niveaux avec nœuds (pas de liste de texte).
B. Quêtes à 1 à 3 étoiles dans un panneau visible sur l'écran de fin et pendant la course (suivi).
C. Annonce de capture rare (texte qui apparaît à la capture, couleur par rareté).
D. Écran de fin avec boutons Zoo et Retry, et gains de la course affichés (+N).
E. Lasso : anneau au sol sur la cible, corde visible.
F. Zoo : vue de dessus, enclos clôturés, entrée avec panneau.

## Prompts prêts à l'emploi

### Prompt 1 : session Jeu 2 (intégration du gameplay)
Implémente, dans jeu-2-rodeo, les écarts A à E ci-dessus, dans cet ordre, un commit non-WIP vérifié par étape (tests Lune 0 échec, run_tests, rojo build). Carte d'île : une grille de nœuds reliés par chemin, un nœud par niveau, états verrouillé / en cours / fini, données lues depuis la progression (obsidian-studio/Jeux/Jeu-2-Rodeo-PROGRESSION.md). Quêtes : un panneau à étoiles (1 à 3) visible en fin de course et sur la carte. Annonce de capture : texte court au-dessus de l'animal, couleur de la rareté (Commun gris, Peu commun vert, Rare bleu, Épique violet, Légendaire or). Écran de fin : distance, gains de la course (« +N »), boutons Zoo et Retry. Lasso : anneau au sol sur la cible et corde. Aucune nouvelle logique de progression sans la liste des objectifs de l'utilisateur. Publication privée autorisée après étape verte. Rapport court.

### Prompt 2 : agent Blender (modèles)
Produis les modèles 3D manquants pour Rodéo, en styles low-poly coloré cohérent avec les modèles existants (jeu-2-rodeo/assets). Animaux de l'île 1 et 2 à raffiner : silhouettes nettes, couleurs vives, une pièce par membre. Enclos au niveau 1, 2 et 3 : clôture bois, pierre, arche « ZOO ». Carte d'île (losange de sable avec nœuds jaunes reliés par un chemin) : un modèle par île, 150 studs. Chaque modèle ≤ 40 pièces, origine au sol, devant −Y, upload Assets API (clé injectée par le proxy, jamais en clair), ids dans obsidian-studio/Assets/Assets-crees.md, section « Rodéo modèles v2 ».

### Prompt 3 : Claude Design (visuels 2D)
Crée avec l'outil Design : (1) une fiche de carte d'animal (nom, rareté avec couleur, capacité, vitesse, capture, zoo, illustration) ; (2) une interface de fin de course (distance, gains « +N », boutons Zoo et Retry, panneau à étoiles de quêtes) ; (3) une carte d'île en losange avec nœuds reliés ; (4) l'arche « ZOO » et les pancartes d'enclos. Style : low-poly coloré, lisible sur téléphone en portrait, aucune marque tierce. Exporte chaque visuel en PNG, ids Decal dans Assets-crees.md, section « Rodéo visuels v2 ».
