# Checklist unique du premier test dans Roblox Studio

Ski & Snow Battle, branche `claude/ski-jeu3`, place `build/SkiSnowBattle_34eeb81.rbxl` (ou plus récente). Le monde a été construit sur un vrai serveur Roblox (`docs/EXECUTION-REELLE.md` §0), mais **ni l'image, ni la fluidité, ni la glisse n'ont été vues** : chaque case se coche sur le résultat réellement observé.
Cette liste remplace les checklists Studio de `CHECKLIST-PLAYTEST-COMPETITIONS.md`, `UI-KIT.md`, `GLISSE.md`, `BOUTIQUE.md`, `AMBIANCE-STUDIO.md`, `PLAN-STATION.md` (§8, §11), `PERF.md`, `VERIFICATION.md`, `INTERFACES.md` et `RESSENTI_GLISSE.md`. Pour le détail visuel des 6 ambiances, voir le tableau de `AMBIANCE-STUDIO.md`.

En cas d'échec, noter : section et numéro de la case, appareil émulé, langue, texte exact de l'erreur rouge (Output ou F9), et prendre une capture.

## Test court (30 minutes) : ce que seul Studio peut juger
Les règles du jeu (achats, sauvegarde, saison, courses, bataille, freestyle, remontées, mort, reconnexion, commandes tactiles et manette) sont jouées de bout en bout par l'émulateur (`docs/EXECUTION-REELLE.md`, 20 campagnes). Il ne voit ni l'image, ni la fluidité, ni la sensation. Faire ces 10 points en premier ; le reste du document sert à approfondir.
- [ ] T1. Output filtré sur `[Monde]` 50 s après l'arrivée : `[Monde] OK`. Sinon copier le bloc.
- [ ] T2. **Point le plus important de cette version : les modèles Blender s'affichent pour la première fois** (avant, le jeu les refusait et montrait des formes simples). Village : maisons, magasins, lampadaires et forêt à leur place, textures nettes, rien qui flotte ni ne se chevauche.
- [ ] T3. **Parcours du débutant** (nouveau profil, ou Paramètres > revoir le tutoriel) : suivre la flèche et les panneaux « Débutants » jusqu'au tapis « Le Petit Pas », monter, descendre. Noter chaque endroit où tu hésites. Puis télécabine du village (niveau 3) : entrer dans la gare à pied, invite « Monter » visible à l'intérieur.
- [ ] T4. Tapis « Le Petit Pas », puis descente d'une verte : le skieur est posé sur la neige, les skis ne s'enfoncent pas.
- [ ] T5. « Retour au Village », de haut en bas : aucun mur de neige en travers. À gauche, fin de « Sous-Bois » : une berme d'environ 7 studs reste, hors de l'axe.
- [ ] T5 bis. Accès à pied, skis aux pieds : du village au téléski des Écureuils (sortie ouest, piste de retour, sentier à droite) ; du haut du télésiège des Mélèzes vers l'ouest jusqu'à Panorama, en restant derrière les lignes de départ. Attendu : on avance sans s'arrêter ni sauter ; les ouvertures dans les talus ont l'air naturelles.
- [ ] T6. Sensation de glisse : freinage, virage serré, caméra. Pour chaque gêne, la table « si tu ressens X, change Y » de `docs/RESSENTI_GLISSE.md`.
- [ ] T7. Snowpark : ollie sur les 3 tremplins avec une saisie (F) pressée dès l'envol. La saisie affichée est comptée, une descente complète est récompensée.
- [ ] T8. **Mesure guidée** : Workspace > Attributes > `PerfDebug` (booléen) coché, qualité par défaut, rester immobile au village 2 min 15 s, fenêtre au premier plan. Copier toutes les lignes `[PerfSys]` : elles classent ce qui coûte le plus. Les 14 images/s du premier test avaient été relevées sur la piste d'essai, sans village : elles ne servent pas de référence.
- [ ] T9. Test > Appareil, téléphone en paysage 800×360 puis portrait 390×844 : nom et distance lisibles à côté de la flèche, « Recommencer » et « À pied » hors du bouton Saut, aucun texte coupé dans les 10 écrans du menu.
- [ ] T10. **Animations : premier passage réel sur un avatar R15** (avant, elles ne pouvaient pas s'appliquer). Emotes, virages, saut et chute vus de l'extérieur : genoux pliés, bras et bâtons actifs, aucun membre plié à l'envers, retour normal à la marche.

**Ajouts du 2026-12-30, à regarder pendant le même test :**
- [ ] Village : congères le long des pavés, franchissables à pied ; lampadaires, bancs et bonshommes de neige posés dans la neige, sans jour dessous.
- [ ] Patinoire : bandes de bois autour de la glace, entrée par le tapis noir côté école de ski, on ne reste jamais coincé dedans.
- [ ] Mur des Bosses : bosses en quinconce visibles, petits sauts de l'une à l'autre à vive allure, côté lisse pour les éviter. Si ça secoue trop : `roughness` dans `Config/Tracks/NoireBosses.luau` (2,8 → 2,2).
- [ ] Paramètres > réduire les mouvements, puis Mur des Bosses : la caméra est plus calme qu'en mode normal.
- [ ] Téléphone couché, nouveau profil : la carte du tutoriel est au-dessus des boutons de glisse, textes lisibles, Menu et Chausser accessibles.
- [ ] Patinoire de jour : patineurs qui tournent dans le même sens, penchés dans les virages, lames au ras de la glace.
- [ ] Combe Est et Couloir des Marmottes : rochers enneigés entre les filets orange ; on les percute, on peut slalomer entre eux.
- [ ] Bas de la « Descente du Lac », tout droit après l'arrivée : lac gelé, rive naturelle, on glisse dessus.
- [ ] Lieux à découvrir : belvédères de bois, feux de camp allumés, cabane de la Combe Secrète, sommet balisé ; écriteaux lisibles.
- [ ] Écran Jouer, seul : modes de bataille grisés avec le nombre de joueurs qui manquent.
- [ ] Premiers pas : au Petit Pas, les cartes « Tourner », « Freiner », « Finir » se lisent sans se bousculer et disent « Bien joué ! » ; à l'étape 10, « Essayer La Prairie » lance la course. Ensuite, une ligne en haut de l'écran dit quoi faire : elle est discrète, lisible et ne gêne pas la vue (téléphone debout et couché). Elle se coupe dans Paramètres > Accessibilité.
- [ ] Snowpark, compte de moins de 3 figures : l'indice donne les bonnes touches (clavier, manette, doigt) et l'aide des touches revient jusqu'à la 3e figure.
- [ ] Boutique : après un achat, « Équiper » puis « Équipé » sans que la carte change de place ; l'objet se voit sur le personnage.
- [ ] Refuge du Sommet entier hors de la neige ; drapeaux des arènes sur mât d'acier.
- [ ] Première course d'un nouveau profil : jamais plus de 2 messages à la fois à gauche, on a le temps de les lire ; « Niveau 3 !  Snowpark ouvert ! » tient sur la carte, sur PC et téléphone couché.
- [ ] Toucher « Récompense du jour à récupérer… » ouvre l'écran Missions ; sur téléphone, ce message ne gêne pas le pouce gauche.
- [ ] Revenir le lendemain avec des missions terminées non réclamées : un message « Récompenses d'hier : +… » une fois le chargement levé, pièces ajoutées, rien de plus après une reconnexion.

**Ajouts du 2026-12-29 (réalisme), à regarder pendant le même test :**
- [ ] Sapins de près : aiguilles découpées, aucun rectangle visible autour des rameaux, pas de scintillement en reculant.
- [ ] Skis, planche, bâtons, casque et masque : posés au bon endroit sur le personnage, dans la couleur de l'objet équipé. En snowboard, les deux pieds sont sur les fixations. À ski, les bâtons pointent vers l'arrière.
- [ ] Figurants : skieurs avec casque et skis, membres arrondis ; un passant sur deux porte un casque. Aucun casque flottant.
- [ ] Départ et arrivée de piste : portique acier avec le nom de la piste ; panneaux de géant aux passages.
- [ ] Bords de piste : pente douce, aucun mur de neige, la neige n'entre dans aucun bâtiment du village.
- [ ] Village de nuit : guirlandes et fenêtres allumées ; éteintes le jour.
- [ ] À pied depuis la place : rejoindre chaque remontée sans être bloqué.

## Prérequis (avant d'ouvrir Studio)
- [ ] **Place publiée** : la version à tester est publiée sur la place 89525919353800 (univers 10785783231). Ouvrir ensuite la place depuis Studio, onglet Mes jeux, et non le fichier `.rbxl` local : sans place publiée, ni DataStore ni LoadAsset.
- [ ] **« Studio Access to API Services » activé** : Accueil > Paramètres du jeu > Sécurité > « Enable Studio Access to API Services » sur On, puis Enregistrer. Sinon Output affiche `[PlayerData] API DataStore inaccessibles dans Studio : stockage en mémoire, RIEN N'EST SAUVEGARDÉ.`
- [ ] **LoadAsset exige que les modèles appartiennent au créateur** : être connecté à Studio avec le compte propriétaire de l'expérience et des 41 modèles (ahmzk0). Sinon chaque modèle affiche `[DecorLoader] … échec après N tentatives, repli procédural` et le décor reste en repères.
- [ ] **Expérience privée** : Creator Hub > l'expérience > Paramètres > visibilité « Privée ». Ne pas la rendre publique avant la fin de cette checklist.
- [ ] **Ne rien acheter** : les 5 produits Robux sont **EN VENTE**. Dans toute fenêtre d'achat Roblox, cliquer **Annuler**, jamais Acheter.
- [ ] Fenêtres utiles ouvertes : Output (Affichage > Output), console F9 (onglets Log, Memory), MicroProfiler (Ctrl+F6), Rendering Stats (Maj+F2).
- [ ] Sons : 34 sur 35 approuvés au dernier contrôle. Un son en attente de modération reste muet, ce qui n'est pas un défaut.

## 1. Démarrage
- [ ] Test > Démarrer (Play Solo) : aucune ligne rouge dans Output, ni `[Main] ÉCHEC require`, ni `[Main] ÉCHEC init`, ni `… non démarré`.
- [ ] Output affiche `[Main] <service> prêt` pour les 15 services : RemoteRouter, AntiExploit, PlayerData, Economy, Boutique, Progression, Missions, PlayerSettings, Descent, Analytics, Competitions, SnowBattle, Events, Ambience, CharacterSpawn.
- [ ] Aucun `[Mountain] échec du terrain`, `[Village] échec de construction`, `[Arenas] échec de construction` ni `construction interrompue`. Le terrain est complet en moins de 20 s, sans trou ni marche visible.
- [ ] Explorer > Workspace : `Tracks` contient les pistes Prairie, Mélèzes et le snowpark. `piste_test` et `teleski_test` n'apparaissent qu'en Studio, ce qui est normal. `BattleArenas.arene_neige` existe.
- [ ] Télésiège Crête Blanche et téléski Le Couloir sont fermés : aucun accès à un secteur inachevé.
- [ ] Modèles 3D : bâtiments, gares et pylônes remplacent les repères gris, à la bonne taille et posés au sol. Aucun `[DecorLoader]` en Output, sauf `… pièces (max …), repli procédural` (accepté).
- [ ] Défauts connus à observer sans bloquer : neige des épicéas en plaques, strates des falaises, tour d'`Office_Pistes` (corrigée, non vue), intérieur des gares (le siège et l'accès ne doivent pas être bloqués).
- [ ] Écran de chargement : fond lisible sous le texte blanc. Si `TerrainReady` ou le profil n'arrive jamais, sortie forcée à 15 s. Pendant le chargement, clics et touches B/Select sont sans effet.
- [ ] Explorer > PlayerGui : un seul `SkiMenu`, un seul `SkiHud`, un seul `SkiToasts`. Ça reste vrai après redimensionnement de la fenêtre et changement de langue.

## 2. Apparition et sauvegarde
- [ ] Le joueur apparaît sur la place du village, pieds au ras de la neige, sans chute dans le vide. Il apparaît à pied, pas sur les skis.
- [ ] Données : réglages modifiés (volume, langue), quitter, relancer : les réglages sont conservés et Output ne montre aucune erreur `[PlayerData]`.
- [ ] Joueur neuf : effacer les données de test, ou utiliser un 2e compte. Le tutoriel se déroule jusqu'au bout (bulle, barre animée, étapes virer, freiner, sauter détectées). Le bouton Passer fonctionne. Le tutoriel ne revient pas après reconnexion.
- [ ] HUD : 4 cartes lisibles sur neige claire et sombre. Boussole : la flèche pointe vers le prochain point. Les toasts à gauche ne masquent pas la piste.
- [ ] Menu (bouton, touche M, Start manette) : fondu et zoom à l'ouverture comme à la fermeture. Portefeuille en haut à gauche, titre et bouton Fermer ne se chevauchent pas.
- [ ] Menu ouvert en pleine descente : freinage doux, aucune chute, commandes de glisse suspendues.
- [ ] Écrans Jouer, Carte, Équipement, Boutique, Missions, Événements, Saison, Classements, Profil, Réglages, en français, allemand et portugais : aucun texte tronqué ni débordement. Les entrées « bientôt » sont grisées et sans action.
- [ ] Carte : plein écran, aucune minimap. Les filtres, la sélection d'une piste et la barre des zones découvertes fonctionnent.
- [ ] Réglages : curseurs, interrupteurs, 4 niveaux de qualité. La langue change tout le texte. « Réduire les effets » supprime toutes les animations (zoom, barres, compteurs, toasts).
- [ ] Missions : « Réclamer » anime « +N ». Série de connexion : 7 pastilles, Récupérer ne marche qu'une fois. Carnet de découvertes : « ??? » sur les points non découverts.

## 3. Remontée
- [ ] Téléski des Écureuils, au bas de la Prairie : le prompt « Monter » est traduit. Le bandeau « Prochain siège dans X s » s'affiche avec un bouton Annuler qui fonctionne. Attente inférieure à 15 s.
- [ ] Trajet fluide : passager à hauteur du siège (pas sous le quai), aucune saccade, aucune bascule de position. Le câble ne traverse pas le terrain et les pylônes sont posés au sol.
- [ ] Arrivée en haut : sortie orientée vers la piste. Console serveur : aucun recalage `movement` de l'anti-triche.
- [ ] Télécabine, gare haute : la cabine entre dans la halle sans toucher ni mur ni machinerie, demi-tour sous la roue, sortie à pied dégagée vers l'amont.
- [ ] Arène de neige : murs en blocs taillés ; une boule tirée au ras de la crête s'arrête là où on voit la neige ; dos à un mur, la caméra garde le joueur en vue (sinon : `docs/REALISME.md` § 9).
- [ ] Tapis Le Petit Pas : trajet d'environ 12 s. Tapis Le Flocon, télécabine Express du Village et télésiège des Mélèzes : même contrôle que ci-dessus.
- [ ] Test > Clients and Servers, 3 joueurs : les trois voient les sièges aux mêmes positions. Fermer la fenêtre d'un passager pendant le trajet : le siège se libère aussitôt. Mourir en trajet (`Humanoid.Health = 0`) : pas de corps qui reste sur le câble.

## 4. Glisse
- [ ] Touche 1 : skis rouges sous les pieds. Touche 2 : planche bleue, corps de profil. G déchausse (marche normale), puis G rechausse.
- [ ] Sur une verte : accélération progressive. Z (W ou ↑) donne la recherche de vitesse. Un tapotement sur Q ou D (A, ←, →) fait un petit virage, un appui maintenu un virage serré. Le HUD affiche « carving » et le virage ne fait pas perdre de vitesse visible.
- [ ] S freine : chasse-neige à faible vitesse, dérapage-arrêt à vitesse élevée. En snowboard, la planche part en travers et la transition gauche/droite se sent sans être pénible.
- [ ] Animation : genoux pliés vers l'avant, buste penché, corps incliné vers l'intérieur du virage. Si un pli est inversé, corriger `GlissePose.SIGNS`.
- [ ] Zones de neige : la glace est rapide, la poudreuse et la neige profonde ralentissent (la planche nettement moins), les bosses secouent. Une remontée de pente fait perdre de la vitesse sans blocage.
- [ ] Chute (réception à plat de haut, barrière percutée vite) : personnage couché. Espace relève après environ 0,6 s, sinon relèvement automatique. Aucune chute sans fin dans le vide.
- [ ] R remet au départ (annulé si on est mort ou à pied, délai de 5 s) : pas de recalage après la remise.
- [ ] Descente rapide sur glace (100 studs/s ou plus) : console serveur sans `movement` ni recalage. Collision à 125 studs/s contre un joueur à pied : pas de projection absurde. Mur percuté de biais : pas de traversée.
- [ ] Caméra : recul et FOV augmentent avec la vitesse, léger roulis en virage. C (mode confort) retire roulis, FOV et secousses. Clic droit pour orbiter, puis recentrage. La caméra ne traverse pas le décor, forêt comprise.
- [ ] Sons : vent selon la vitesse, glisse, carre, dérapage, réception, chute, interface. Volumes équilibrés à l'oreille (`vol` dans `Config/Sounds`).
- [ ] 2 à 3 clients : les autres skieurs glissent sans saccade, avec équipement et poses visibles. Aucune collision parasite entre skieurs, aucune erreur de débit de remote.

## 5. Trick (figures)
- [ ] Tremplin : décollage net à vitesse, réception dans la pente sans chute. Pas de décollage sur les petits raccords.
- [ ] Ollie : maintenir puis relâcher Espace. Un saut chargé monte plus haut.
- [ ] En l'air, Maj gauche + virage fait une rotation, F (ou bouton Grab) fait un grab : avant = nose, arrière = tail, gauche = mute, droite = indy, neutre = method. La caméra suit la trajectoire, pas la rotation.
- [ ] Une figure isolée est comptée une seule fois. Combos : multiplicateur affiché, fenêtre de 2,5 s au sol. Une chute fait perdre le combo.
- [ ] Une réception de travers à basse vitesse ne donne pas de points. Une réception parfaite affiche une gerbe de neige, renforcée en poudreuse.
- [ ] Récap de descente : carte centrée 6 s (un tap la ferme), barre d'XP animée, niveau et rang. Absente pendant le menu et le tutoriel.

## 6. Course
- [ ] Rejoindre une course (écran Jouer ou portique de départ) : lobby, puis compte à rebours. Joueur figé pendant 3-2-1, avec sons et pulsation. Libéré exactement au signal, placement sans recalage.
- [ ] Faux départ : bandeau rouge, puis retour au blanc.
- [ ] Course complète : chaque point de contrôle donne un temps intermédiaire. Résultat avec temps et record personnel.
- [ ] 2e passage : écarts verts ou rouges cohérents avec le 1er. Nouveau record annoncé avec l'écart à l'ancien. Après avoir quitté et être revenu, le record persiste.
- [ ] Raccourci (porte sautée) : pas d'arrivée, DNF au délai. Une chute légitime suivie d'une remise en piste ne disqualifie pas.
- [ ] Slalom sur `verte_prairie` : une porte manquée affiche un toast orange « +5 s » et la course continue. Plus de 4 portes manquées : disqualification.
- [ ] 3 clients en course classique : placement côte à côte sur la ligne, départ commun, classement, « PHOTO-FINISH » si l'écart est inférieur à 0,15 s, podium. Un joueur qui quitte en cours de course est DNF et les autres terminent.
- [ ] Rejoindre deux fois de suite rapidement : refus avec un message traduit (pas de clé brute `race.error.*`). Récompense : un seul versement par arrivée, visible dans le portefeuille.
- [ ] Classements : top 20, ligne du joueur local surlignée, meilleur temps qui remplace l'ancien.

## 7. Freestyle
- [ ] Snowpark Le Park, par le télésiège Le Park : zone `FreestyleZone` présente. Des figures dans la zone donnent un `FreestyleResult` (score, figures, meilleur combo). Session de moins de 10 s ou de moins de 300 points : aucune récompense.
- [ ] Concours, 3 joueurs ou plus : 2 manches. Carte de manche à l'entracte (4 barres de notes, rang), puis carte finale (médaille, total, podium) avec un bouton Fermer.
- [ ] Concours à 2 joueurs : ni médaille ni podium. Un joueur qui quitte en cours de concours ne laisse ni écran orphelin ni erreur.

## 8. Bataille
- [ ] Arène de neige (sentier depuis le village) : rejoindre en `ffa` avec 3 clients. Apparition sur les spawns, compte à rebours, protection de 3 s. Impossible de skier dans l'arène (NoGlide).
- [ ] 4 joueurs en mode équipes, sur téléphone en paysage : « Abandonner » et « Lancer » tous deux touchables, scores des camps et « Ton camp » lisibles, « ● Allié » ou « ▲ Allié » au-dessus du coéquipier seulement. Tirer aux jambes puis à la tête : chaque tir touche. Abandonner : HUD, bouton et repères disparaissent tout de suite. Fin de match : seule la fiche de résultat reste.
- [ ] Lancer (clic, F, gâchette R2, bouton tactile) : viseur au centre, jauge de charge. La boule est visible chez tous au même endroit. Une touche donne un chiffre de dégâts et une flèche rouge vers le tireur. Élimination en 5 touches, réapparition protégée après 2,5 s.
- [ ] Barre de vie en alerte sous 30 %, killfeed, score, manche et chrono.
- [ ] Zone qui rétrécit : avertissement « hors de la zone » et dégâts continus à l'extérieur, aucun dégât pendant la protection.
- [ ] Modes `teams`, `fort_capture`, `koth` : pas de tir ami en équipes. La jauge de capture et la zone contestée fonctionnent. « Manches x – y » s'affiche 6 s.
- [ ] Sortie volontaire de l'arène pendant 3 s : « Remis sur le terrain ».
- [ ] Network Simulator à 100-200 ms (Paramètres de Studio > Réseau) : les touches restent crédibles (il n'y a pas de compensation de latence).

## 9. Boutique, sans achat réel
- [ ] Boutique > Objets : avec 0 pièce, l'achat est refusé avec un message traduit. Barre de commande serveur : `require(game.ServerScriptService.Economy).grant(game.Players:GetPlayers()[1], "admin_test", { coins = 2000 })`. Acheter un objet : débit, objet possédé, prix en or. Un 2e achat est refusé (« déjà possédé »). Un double-clic ne produit qu'un achat.
- [ ] Équiper un objet possédé. Un objet de ski ne peut pas aller sur la planche. Après avoir quitté et être revenu, l'équipement est conservé.
- [ ] Tenues : enregistrer, écraser (confirmation, Annuler), appliquer. 3 emplacements sans Station VIP.
- [ ] Onglet Premium : 5 cartes avec le même prix que la fenêtre d'achat Roblox (« R$ … » un instant, puis prix réel du compte ; prix de base : Station VIP 299, Double progression 299, Season Pass 399, Pack Départ 99, Pack Montagne 249) et icônes affichées. « Essayer » montre le clone du personnage qui tourne.
- [ ] Cliquer Acheter sur une carte : la fenêtre Roblox affiche le bon nom et le bon prix. Cliquer **Annuler** : le bouton revient à l'état normal, sans erreur. **Ne pas valider l'achat.**
- [ ] Historique : liste vide ou entrées existantes, libellé générique pour un produit inconnu, aucune erreur.

## 10. Ambiances
- [ ] Barre de commande serveur : `require(game.ServerScriptService.Ambience).setOverride("day", 600)`, puis `high_altitude`, `sunset`, `fog`, `snowfall`, `night`, et enfin `clearOverride()`. Chaque rendu correspond au tableau de `AMBIANCE-STUDIO.md`.
- [ ] Transitions de 20 s fluides : pas de saut de ciel, de clignotement de lampes, ni de soleil qui passe par la nuit. Explorer > Lighting contient un seul `Atmosphere`, un seul `Sky` et les `Ski_*`, même après un changement de qualité pendant la transition.
- [ ] Nuit : lampadaires, fenêtres et enseignes s'allument avec un fondu, et s'éteignent au retour du jour. En qualité 2, au plus 8 lumières sont actives autour de la caméra. Elles se rallument après un aller-retour hors streaming.
- [ ] Neige : flocons plafonnés selon la qualité (240, 500, 900, 1200 ; Rendering Stats) et réduits par « Réduire les effets ». Pas de plaque orpheline après un respawn. La neige s'estompe sous un toit en moins de 2 s.
- [ ] Givre d'écran (tempête, dehors) : discret, sur les bords, les clics passent à travers. Absent à l'intérieur, en qualité 1 et avec « Réduire les effets ».
- [ ] Sons d'ambiance : aucun silence au changement d'ambiance (fondu de 4 s), son étouffé à l'intérieur, volume réglé par le curseur Ambiance. Deux clients voient la même météo au même instant.

## 11. Forêt et performances
- [ ] Forêt locale au client : en traversant le village, la Prairie et les Mélèzes, aucun « pop » brutal ni à-coup. MicroProfiler (Ctrl+F6) : pas de pic de plus de 16 ms lié à la création des blocs de forêt (40 éléments par image au plus).
- [ ] Dameuses : aller-retour continu sur leurs pistes, jamais hors piste, positions identiques sur deux clients, phares allumés la nuit. Canons à neige : au plus 14 actifs autour de la caméra, cycles décalés.
- [ ] F9 > Memory, sur PC : mémoire client stable après 10 minutes de descentes répétées et d'ouvertures du menu (pas de hausse continue). Rendering Stats : environ 1,5 M triangles au plus dans le rayon visible.
- [ ] Serveur de test lancé 30 minutes ou plus : mémoire serveur stable (F9 > Memory, onglet Server). Le rapport `Analytics` en console serveur toutes les 60 s ne montre aucune erreur. Le rapport `PerfReporter` client arrive toutes les 30 s.
- [ ] Clients and Servers, 6 joueurs (une course et une bataille en même temps) : pas de chute de FPS serveur visible. Après 3 courses et 1 match, aucune erreur en Output.

### 11 bis. Performance client (branche claude/ski-perf-client ; rien n'a tourné dans Studio)
Mesure : `docs/PERF.md` § « Procédure de mesure en Studio ». Un joueur, qualité par défaut, portable, test local, attribut Workspace `PerfDebug` = true.
- [ ] Lignes `[PerfSys]` toutes les 10 s dans Output (un format unique) ; sans `PerfDebug`, aucune ligne et aucun surcoût.
- [ ] **fps p50 ≥ 30** en qualité par défaut sur portable (avant : 13-14), p10 ≥ 24 ; **p50 ≥ 45** en qualité basse (réglage 1). Relever p10 / p50 / p90 de la ligne `_total` après 3 min au village et 3 min en descente.
- [ ] Mémoire (`totalMb`) : montée de moins de ~100 Mo entre la 1re et la 3e minute (avant : +250 Mo) ; stable ensuite jusqu'à 10 min.
- [ ] `forest` : `tris` ≤ 420 000 et `frameMs` < 2 en défaut ; `created` retombe à 0 à l'arrêt ; `poles` ≤ 470 pièces ; `npc` + `pedestrians` + `ambient` + `avalanche` < 1 ms au total.
- [ ] Adaptation : forcer une machine lente (qualité 4, fenêtre réduite ou VM) : un toast « Qualité réduite automatiquement… » apparaît après ~15-25 s, une seule fois par cran ; pas de va-et-vient avant plusieurs minutes ; le réglage affiché dans le menu ne change pas.
- [ ] Lisibilité : les pistes restent lisibles (forêt dégagée de part et d'autre, aucun arbre sur la piste), les panneaux de piste et piquets de limite se lisent à 150 studs, y compris à la qualité 1.
- [ ] Pas de pop visible gênant à 80-150 studs quand les arbres passent de LOD0 à LOD1/LOD2 ; pas de reconstruction de blocs en boucle (surveiller `created` en roulant en ligne droite : valeur modérée et régulière).
- [ ] MicroProfiler : 3 captures (village, mi-pente, descente rapide) ; noter le cadre le plus long et son script.

## 12. Mobile
- [ ] Émulateur (Test > Appareil) en 390x844, puis 800x360 et une tablette : HUD, menu, boutique (4 onglets non coupés) et carte de résultat sans chevauchement. Cibles tactiles de 56 px ou plus.
- [ ] Glisse tactile : joystick à gauche (haut = vitesse, bas = frein, côtés = virage), bouton Saut (maintenir = charger), glissé à droite = caméra. Boutons Figure, Grab, Recommencer et À pied atteignables au pouce, sous les boutons Menu et Quitter.
- [ ] Discipline au doigt (800x360) : bouton « Snowboard » à côté de « Recommencer », puis Menu > Équipement > Ski : l'équipement aux pieds change à chaque fois, en l'air seulement à la réception ; quitter et revenir : même discipline. Paramètres : faire défiler avec le pouce posé sur une piste de curseur ne change rien ; « Taille du texte » à 1,30 : la page ne saute pas.
- [ ] Salto au tactile : Figure + joystick tiré vers le bas pendant environ 0,85 s, sans lâcher par erreur. Bataille : bouton « Lancer » accessible au pouce.
- [ ] Qualité 2 par défaut (mobile) : 30 images/s ou plus sur le tronçon de départ, au village en `snowfall`, `fog` et `night` (Rendering Stats). Environ 600 k triangles au plus. Particules et forêt réduites.
- [ ] Manette (si disponible) : stick gauche analogique, R2 et L2, A pour sauter, Y pour changer de discipline, X pour recommencer, R1 pour une figure, B pour un grab. Dans le menu, anneau doré visible, D-pad entre la liste et le contenu, et la sélection reste après un achat ou un équipement.
- [ ] Téléphone réel, si possible (application Roblox, expérience privée, compte propriétaire) : mêmes contrôles qu'aux 3 premières lignes, et chauffe ou FPS acceptables après 10 minutes.

## 13. Monde vivant : panneaux, figurants, avalanche (lot claude/ski-finition-monde)
- [ ] Panneaux de piste : au départ de chaque piste verte, bleue, rouge, noire et freeride, le modèle `Sign_Trail_*` apparaît (pas la planche procédurale), le texte (nom de piste, longueur) est lisible à 60 studs, de DEVANT en descendant ET de derrière (le sens d'import de la façade est à confirmer ; le texte est double face). Si le texte flotte mal devant la planche, ajuster `SignPlan.PLATE`. Le snowpark garde son panneau procédural.
- [ ] Piquets : les piquets de limite orange (`Pole_Marker`, un tous les 60 studs) n'existent QUE près de la caméra (≈ 420 studs, 250 pièces au plus ; 120 sur mobile) et disparaissent au loin ; debout, enfoncés d'au plus 0,3 stud. Explorer > Workspace > PolesLocal : jamais plus de 250 pièces. Filets des zones de rochers : modèle `Net_Fence_8`, face vers la piste.
- [ ] Langue : changer la langue (menu) fait changer les panneaux (Arrivée / Finish, Rochers / Rocks, Risque d'avalanche / Avalanche risk) sans erreur en Output.
- [ ] Skieurs PNJ : sur les pistes vertes/bleues/rouges proches, des figurants descendent en virant doucement, apparaissent et disparaissent en fondu aux extrémités, laissent une trace fine, ne bloquent jamais le joueur (aucune collision). Jamais plus de 12 (6 sur mobile qualité 2). Désactiver les effets : moins de figurants, plus de traces.
- [ ] Remontées : sièges et cabines montrent des passagers (blocs colorés) dans environ 60-70 % des porteurs ; aucun saut ni tremblement par rapport au porteur.
- [ ] Avalanche : sur Combe Est et Couloir des Marmottes, le panneau « Risque d'avalanche » est visible avant la zone de neige profonde ; environ 7 s avant la coulée une cloche retentit, puis un nuage de neige descend le talus HORS de la zone jouable, avec grondement. Aucun effet sur la glisse, aucune chute de vitesse, aucun dégât. Si la cloche ou le grondement sont muets, la modération du son est probablement en attente (aucune erreur attendue).
- [ ] Village de jour : au plus 8 piétons marchent le long des rues entre 7 h 30 et 17 h 30 (`Lighting.ClockTime`), ils disparaissent en fondu le soir ; la nuit les fenêtres et lampadaires sont allumés, fumées de cheminées visibles.
## 14. Emotes (branche claude/ski-emotes ; rien n'a tourné dans Studio)
Prérequis : profil de test avec `emote_wave` (départ) plus 2 ou 3 autres emotes possédés et équipés dans emote1..4 (donner par `InventoryService.grant` en Studio, ou acheter en pièces). Un emote VIP et un emote de saison pour la tasse.
- [ ] Output serveur : `[Main] Emotes prêt`, aucun avertissement. `Analytics` : le rapport de 60 s contient `emotes = { played, active, refused }`.
- [ ] PC : V ouvre la barre (4 cases), 1..4 jouent l'emote, V referme ; les touches 1 et 2 gardent leur rôle (discipline) barre fermée. Souris : clic sur le bouton rond puis sur une case. La barre se referme seule après 6 s.
- [ ] Les 8 animations en R15 : salut (bras droit levé, avant-bras qui oscille), victoire (deux bras en V, petits sauts), révérence, ange des neiges (couché sur le DOS, bras et jambes balaient, retour debout), danse, salto (un tour complet vers l'AVANT, tuck), toast avec tasse en main. **Signes à valider** : épaule droite vers le haut, genoux vers l'arrière, taille vers l'avant, tasse à la bonne place dans la main (`Config/Emotes.Cup.offsetR15`).
- [ ] Mêmes animations en R6 (Game Settings > Avatar > R6) : bras et hanches suivent, pas de coudes ni genoux ; tasse à la main (`offsetR6`) ; aucun bras tordu (repère de `C0` converti).
- [ ] Un second client proche (à moins de 80 studs) voit l'emote ; un client à plus de 80 studs ne l'anime pas ; au-delà de 6 joueurs qui font un emote en même temps, les plus éloignés ne jouent pas (pas de chute de FPS).
- [ ] Cooldown : un deuxième emote avant 3 s est refusé (case en compte à rebours, rien ne part du bouton) ; spammer la touche 20 fois : au plus un emote toutes les 3 s, aucune erreur de débit en Output, aucun kick.
- [ ] Interruptions : marcher, sauter, glisser, monter dans une remontée pendant un emote arrête l'animation en moins de 0,3 s ; le personnage retrouve sa pose normale (idle) sans bras ni jambes figés ; sur les skis, la pose de glisse revient (GlisseAnimator reprend la main).
- [ ] Refus : en course (compte à rebours compris), en bataille, en file freestyle, sur la remontée, en l'air (saut, figure), pendant la chute : la barre est grisée, le toucher donne le message « épreuve » ou « reste immobile » ; aucun emote ne démarre côté serveur (vérifier `refused` dans le rapport Analytics).
- [ ] Triche : depuis la console client, `PlayEmote:FireServer(5)`, `("1")`, `(1.5)`, 2 arguments : rien ne se produit, et le routeur compte une violation ; un emote non équipé ou non possédé (retirer l'équipement puis demander) ne démarre pas.
- [ ] États : cases « Vide » avec le toast « Équipe un emote… » quand rien n'est équipé ; case verrouillée pendant une épreuve ; compte à rebours 3, 2, 1 sur les cases après un emote.
- [ ] Mobile 390×844 et 800×360 (émulateur) : le bouton rond (56 px) est visible en bas à gauche, ne couvre ni la ligne d'état, ni Recommencer / À pied, ni les boutons Saut / Figure / Grab, ni les indices, ni Menu / Quitter ; la barre ouverte tient à l'écran (grille 2×2 ou colonne) ; noms d'emotes lisibles en allemand (« Schneeengel ») sans texte coupé. Cases >= 56 px.
- [ ] Manette : DPadUp ouvre, DPadLeft/Right changent la case (anneau doré), A joue, B ferme ; A ne fait PAS sauter pendant que la barre est ouverte ; la barre ne vole pas le focus du menu.
- [ ] Menu ouvert ou tutoriel actif : le bouton disparaît, la barre se ferme. Rotation, changement de langue : pas de doublon `SkiEmotes` dans PlayerGui, V ne déclenche pas deux fois.
- [ ] Fuites : 50 emotes de suite (mêmes joueurs) puis respawn pendant un emote : aucune pièce `SkiEmoteCup` orpheline dans l'Explorer, mémoire client stable, `Controller.counts()` revient à 0 sessions et 0 tasse.
- [ ] 6 langues : textes des cases et des messages sans débordement.

- [ ] Aller au départ : au sommet du télésiège des Mélèzes, un panneau « Départs » (plateforme à côté de la sortie) ; son invite ouvre la carte. Sélectionner une piste (rouge, noire, freeride…) : le bouton « Aller au départ » apparaît (≥ 48 px, manette : focus possible) ; cliquer place le joueur à ≈ 3 studs de la porte de départ, face à la pente, avec un fondu bref et le menu fermé. Le bouton se grise 8 s. Aucune erreur en Output.
- [ ] Refus : depuis le village, ou en bas d'une remontée, « Aller au départ » refuse avec un message traduit (zone). Piste dont la licence manque : message licence. Pendant une course, une remontée, une bataille ou une chute : refus (« busy »). Spam du bouton : pas de double placement. Compte en dessous du niveau : aucune piste de licence supérieure accessible.
- [ ] Piquets : de bord (couleur de difficulté) et de limite (modèle) n'existent qu'autour de la caméra, jamais plus de ≈ 470 pièces (Workspace > PolesLocal) ; aucune pièce de piquet de bord côté serveur (Workspace > Tracks > <piste> > Poles_* ne contient que les portes d'entrée freeride).

## 15. Récompense de rang de la course hebdomadaire (branche claude/ski-rang-hebdo ; rien n'a tourné dans Studio)
Prérequis : accès API aux DataStores activé (Game Settings > Security). Une vraie semaine passée n'existe qu'après un lundi 00:00 UTC : pour tester tout de suite, jouer la course de la semaine avec 2 à 4 comptes de test, puis modifier le profil de test pour reculer `progression.live.weekly.week` d'une semaine (la carte l'archive) et utiliser un `Config/LiveEvents.WeeklyRank.settleSeconds` de test ; remettre 3600 avant toute publication. La semaine reculée doit avoir un palmarès dans `LiveWR1_W<semaine>_<piste>` (écrire des temps à la main dans l'inspecteur DataStore si besoin).
- [ ] Output serveur : `[Main] Live prêt`, aucune erreur ; `RequestLive` renvoie `lastWeek` (nil pour un profil neuf).
- [ ] Profil de test avec une semaine passée (`past` : `week` = semaine précédente, `trackId` de cette course, `best` plausible) : la carte « Votre rang de la semaine dernière » apparaît dans Événements sous la course ; rang, pièces et objets annoncés correspondent au classement partagé réel (comparer avec le palmarès `LiveWR1_W<semaine>_<piste>` dans l'inspecteur DataStore).
- [ ] Réclamer : pièces versées une seule fois (portefeuille + journal `live_rank`), objets du top 3 dans l'inventaire (badge, titre pour le top 1) ; la carte passe à « vide » avec le message de résultat ; recliquer ou relancer le jeu ne verse rien de plus.
- [ ] Interruption : tuer le serveur ou quitter pendant la réclamation, revenir : au pire la carte est encore là, la réclamation aboutit sans double versement (txId `semaine-<iso>-<userId>`).
- [ ] Classement illisible (couper l'accès API ou Studio sans API) : la carte affiche « Classement partagé indisponible… » avec Réessayer, AUCUN bouton Réclamer, aucun montant ; rien n'est versé. Le rétablir : la carte devient réclamable sans reconnexion.
- [ ] Rangs pas définitifs : une semaine qui vient de finir (moins d'une heure) affiche la date UTC de disponibilité et aucun bouton.
- [ ] Plusieurs semaines en attente : la plus ancienne s'affiche d'abord, « Autres semaines à réclamer : n », la suivante apparaît après la réclamation.
- [ ] Triche : depuis la console client, `ClaimLive:InvokeServer("rank")` sans semaine à réclamer, avec 2 arguments, `ClaimLive:InvokeServer("rank")` 10 fois de suite : refus (`no_rank`), aucune erreur de débit côté serveur, aucun versement ; un type inconnu est refusé par le routeur.
- [ ] 6 langues, 390×844 et 800×360 : carte sans texte tronqué ni débordement, bouton Réclamer à la taille tactile ; manette : le bouton prend la sélection comme les autres cartes En direct.

## 16. Audit du monde (branche claude/ski-audit-monde ; rien n'a tourné dans Studio)
Contexte : un test Studio a montré un monde presque vide (neige, montagnes lointaines, quelques piquets verts, un portique chrono). Le monde se vérifie maintenant lui-même et le journal dit exactement ce qui manque. Commencer ici avant tout autre point de la checklist.

**À faire** : Test > Démarrer (Play Solo), ne pas bouger, attendre 50 s après la fin du chargement, ouvrir Output (View > Output), filtrer sur `[Monde]`.
- [ ] Apparition AU VILLAGE (place dallée, bâtiments tout autour), pas sur une piste. Si Output affiche `[Monde] joueur … replacé au village (apparu en …)`, le filet a servi : noter la ligne, la SpawnLocation `VillageSpawn` n'a pas été utilisée.
- [ ] Le serveur imprime un bloc `[Monde] ===== rapport du monde (serveur) =====` à 45 s après `TerrainReady`, puis à +120 s, +240 s, +360 s, +480 s (5 passes, puis plus rien). Le client imprime son bloc `(client)` aux mêmes instants.
- [ ] Lignes serveur attendues (une par catégorie, format `[Monde] catégorie : trouvé N / attendu ≥ M`), chaque N ≥ M : terrain (blocs écrits), terrain (matière sous le village), village (bâtiments), mobilier du village, fontaine, panneaux du village, remontées (gares), remontées (pylônes), remontées (segments de câble), pistes (18), balisage des pistes (Start/Finish), portes de départ, panneaux de piste, panneaux « Départs », arènes, zones freestyle, rails et boîtes, repères (refuge, jardin), point d'apparition (village), modèles de décor chargés (serveur).
- [ ] Lignes client attendues : forêt locale (éléments vivants), piquets (plan), piquets (vivants autour de la caméra), PNJ/dameuses/canons (définitions planifiées), cabines et sièges (remontées proches), modèles de décor côté client, traînées (TrailFx prêt).
- [ ] Dernière ligne de chaque bloc : `[Monde] OK`, ou `[Monde] INCOMPLET : <catégories>`. Les « modèles de décor » sont des manques SOUPLES : le repli procédural (cône vert pour un arbre, murs et toit pour un bâtiment, abri rouge pour une gare) reste affiché ; ils apparaissent après « repli procédural actif : … ». Un manque souple n'est pas un bug de construction.
- [ ] Regarder ce que disent les lignes : village avec ses chalets, hôtels et fontaine ; au moins une gare de remontée avec son abri rouge et son câble ; forêt d'épicéas vert sombre autour des pistes dans les 40 s ; piquets de bord de piste de la couleur de la difficulté ; panneaux de piste lisibles au départ de chaque piste.
- [ ] Désactivation : `workspace:SetAttribute("WorldAudit", false)` dans la barre de commandes avant la première passe : plus aucun bloc `[Monde]` n'apparaît. Passe manuelle (barre de commandes serveur) : `require(game.ServerScriptService.WorldAudit).run()`.

**Si INCOMPLET : copier-coller à l'agent** (Output filtré sur `[Monde]`, et en plus les lignes rouges qui les précèdent) :
1. Toutes les lignes `[Monde]` du dernier bloc serveur ET du dernier bloc client (y compris les lignes `⚠ … Cause probable : …`).
2. Les lignes rouges apparues AVANT le premier bloc, surtout : `[Monde] étape « … » en échec`, `[Mountain] échec du terrain`, `[Village] échec de construction`, `[Tracks] échec de construction`, `[Lifts] échec de construction`, `[Arenas]`, `[Landmarks]`, `[Forest] monde indisponible`, `[Decor]`, `[DecorLoader]`, `[CharacterSpawn]`.
3. La valeur de l'attribut `Workspace.WorldStages` (Explorer > Workspace > Attributes) : liste `étape=ok;étape=ECHEC`.
4. Pour les catégories client : l'état de `Workspace.ForestLocal` (attributs Alive, Planned, EnvReady) et de `Workspace.PolesLocal` (Planned, Wanted, Alive).
5. Une capture du village et d'une remontée si le bloc affiche OK mais que le monde paraît vide (ce serait alors un problème de streaming ou de rendu, pas de construction).

**Lecture rapide des causes** : `terrain` bas = MountainBuilder ; `village` bas = VillageBuilder ; `gares/pylônes/câbles` bas = LiftService (attend `TerrainReady` 180 s au plus) ; `pistes/balisage/panneaux de piste` bas = TrackBuilder d'une piste précise (voir la ligne `[Monde] étape « piste … » en échec`) ; `modèles de décor` bas = `InsertService:LoadAsset` refusé (les modèles doivent appartenir au créateur de l'expérience ; en Studio, être connecté avec ce compte) ; `forêt` basse = `[Forest] monde indisponible` ou ForestClient arrêté.

## 17. Animations par clips (branche claude/ski-animations ; rien n'a tourné dans Studio)
À regarder, dans l'ordre (R15 par défaut ; refaire en R6 : ancien rendu procédural attendu) :
1. Glisse à ski : au repos `ski_idle` (respiration, regard), départ (`ski_push`), glisse puis tuck à haute vitesse (fondu continu), virage gauche/droite (inclinaison progressive du corps, des skis).
   **Si le corps penche du mauvais côté dans les virages : mettre `AnimGraphs.leanSign = 1`** (Config/AnimGraphs).
2. Chasse-neige, dérapage, saut (préparation, vol, réception amortie), vrille, salto groupé, grind, chute (culbute puis étalé), relevé.
3. Snowboard : repos, glisse, carre orteils/talons, saut, grabs (mute, indy, nose, tail, melon pour la méthode). Réglage goofy (`stanceSide = -1`) : tout doit être en miroir.
4. Autres joueurs (deux clients) : même rendu, qualité réduite au loin (15 Hz), rien au-delà de `halfRadius`.
5. Emotes (8) : même durée qu'avant, tasse bien en main pour trinquer et VIP, arrêt immédiat au déplacement.
6. Figurants : skieurs et piétons articulés près de la caméra (≤ 2/3/6/10 selon la qualité), silhouettes simples au-delà ; pas de saccade en les traversant.
7. À pied : marche et course (pas de glissement des pieds, cadence qui suit la vitesse), arrêt, skis sur l'épaule après G en zone piétonne (`don_skis`), G pour les retirer (`doff_skis`),
   saut (Animate reprend en l'air), siège, remontée (`lift_sit`, jambes visibles). Respawn pendant chaque cas : `Animate` doit être activé à pied, coupé seulement à ski ; vérifier l'attribut `SkiAnimTakeover`.
8. Course : `race_ready` au compte à rebours, `race_go` au top puis retour à la glisse sans pop gênant, `finish_celebrate` à l'arrivée, `podium_<rang>` sur le podium ; en bataille : `snow_aim`, `snow_throw`, `snow_hit`.
9. Boutique, aperçu sur le personnage : le clone doit tenir la pose `ski_idle` (si le ViewportFrame ignore `Motor6D.Transform`, le clone reste en pose neutre : à signaler).
10. Signe de taille : `GlissePose.SIGNS.waist` corrigé (−1) pour le repli R6 : le buste doit se pencher vers l'avant en tuck.
Défauts probables : signes d'axes inversés (membre qui plie à l'envers, buste qui part en arrière), pieds qui flottent ou s'enfoncent dans les skis, glissement des pieds à pied (vitesses de référence 7 / 15 studs/s),
saccade au changement d'état (fondus dans `AnimGraphs.fade`), bâtons non tenus (prise définie par le jeu), Animate qui reprend la main après un respawn, torsion brusque d'un bras sur les grabs.
Mesure : `MicroProfiler` ou `PerfReporter`, étiquette `npc` / `pedestrians` ; budget 0,3 ms par personnage plein, 1,0-3,0 ms au total selon la qualité.

## 18. Réalisme visuel (branche claude/ski-realisme ; rien n'a tourné dans Studio)
Référence : `docs/REALISME.md`. Planches hors moteur : `assets/apercu/realisme/`.
1. Sortie serveur au démarrage : `Workspace.TerrainVariants` doit valoir 7. S'il vaut 0 : les `MaterialVariant` du projet ne sont pas dans `MaterialService` (place construite sans `default.project.json` à jour).
2. Explorateur > MaterialService : 23 variantes `Ski_*`, chacune avec ColorMap, NormalMap, RoughnessMap non vides. Texture grise ou damier : l'expérience n'a pas le droit d'utiliser l'image (Creator Hub > image > Permissions > ajouter l'expérience).
3. Neige : grain visible de près, blanc froid sans brûlure à midi (`day`), pas de gris. Trop sombre ou trop bleue : `Config/Terrain.Colors`.
4. Pistes : bandes de 12 studs alternées, velours côtelé (stries fines) et damé dur ; les stries doivent suivre la pente. En travers : `Terrain.Variants.Limestone = "Ski_Damee_T"`.
5. Glisse sur piste : même adhérence qu'avant sur les deux bandes (aucune bande ne doit freiner ni glisser davantage).
6. Hors-piste : congères et bosses visibles, aucune marche au bord des pistes (raccord sur 36 studs), aucun trou. Longer le bord de 3 pistes et le tour du village.
7. Roche : faces au vent (ouest-nord-ouest) plus dénudées que les faces opposées ; schiste sur les parois ; éboulis en bas ; glace bleue rare en haut. Aucune roche sur une piste.
8. Bâtiments : bardage, rondins, pierre, enduit, lauzes, tavaillons lisibles à 20 studs, sans étirement sur les grandes façades ni motif géant ou minuscule (`tile` dans `Config/Materials`).
9. Fenêtres : verre sombre avec reflet de ciel le jour ; chaudes et lumineuses la nuit et au coucher ; retour au verre sombre au matin.
10. Remontées : acier galvanisé mat sur les pylônes, laque sur les cabines, vitres transparentes.
11. Forêt : plusieurs verts côte à côte, écorce sur les troncs ; aucune saccade en traversant la forêt (cache de gabarits × 4).
12. Ciel : pour chacune des 6 ambiances, tourner la caméra sur 360° et regarder le zénith : pas de couture, pas de face retournée, massifs à l'horizon continus. Au coucher, le halo peint doit être sous le soleil du moteur : régler `Ambiences.SkyYawDegrees`.
13. Noms des pièces importées : ouvrir un modèle (ex. Chalet_A) et relever le nom d'une MeshPart (`Murs__D2B48C` ou `Murs__D2B48C__rondins`) ; les deux sont gérés, mais une troisième forme laisserait la pièce en aplat.
14. Conifères v3 : silhouette d'épicéa (rameaux retombants, neige sur le dessus), pas de trou vu de dessous, bascule LOD0 → LOD1 → LOD2 sans saut de teinte ni de volume choquant ; pied au sol (ni flottant ni enterré).
15. Toits : plaques de neige irrégulières, couverture visible (lauzes, tavaillons, tôle), stalactites en rive ; aucun bâtiment déplacé ni décalé par rapport à son emplacement (boîte englobante ±0,25 stud) ; fumées de cheminée toujours au bon endroit.
16. Pylônes et cabines : rouge patiné, encore lisible ; piquets et balises de piste aux couleurs vives d'origine.
17. Performance : relever fps p50 avant / après sur le même appareil (PerfReporter) et la mémoire (`F9 > Memory > GraphicsTexture`). Budget : aucune baisse de fps mesurable, + 60 Mo au plus.
Défauts probables : textures non autorisées (point 2), stries en travers (4), couture de ciel ou face tournée (12), teinte multipliée deux fois (neige grise, 3), motif trop répété sur les grandes pentes de roche (passer `Ski_Roche.tile` à 32).
## 19. Exécution réelle (branche claude/ski-execution-reelle ; rien n'a tourné dans Studio)
Contexte : le jeu a été exécuté en entier dans un émulateur de Roblox sous Lune (`docs/EXECUTION-REELLE.md`). Les points ci-dessous sont ce que l'émulateur ne peut pas trancher. Pour chacun : la ligne de Sortie attendue, et ce qu'elle signifie si elle manque.

**À faire** : Test > Démarrer (Play Solo), Output ouvert sans filtre, noter l'heure de début.
- [ ] Durée de construction du monde : noter le nombre de secondes entre le début du test et l'apparition du personnage au village (55 s de calcul mesurées dans l'émulateur ; la vraie durée dans Roblox est inconnue). Attendu : aucune ligne `[CharacterSpawn] TerrainReady absent après 180 s : apparition quand même`. Si elle apparaît : la construction dépasse 3 minutes ; noter si `[Monde] joueur … replacé au village` suit. Si le personnage n'apparaît jamais : défaut bloquant, copier tout l'Output.
- [ ] Aucune ligne rouge contenant `is not a valid member of`, `invalid argument #3`, `attempt to index nil`, `Infinite yield possible`. L'émulateur n'en produit aucune sur 300 s de scénario ; une seule dans Studio est un écart entre l'émulateur et Roblox : copier la ligne entière avec le nom du script.
- [ ] Aucune ligne `[Monde] étape « … » en échec` ni `[Tracks] échec de construction de …` (les 18 pistes échouaient avant le correctif de `SignBuilder`).
- [ ] Rapport serveur : `[Monde] panneaux de piste : trouvé 348 / attendu ≥ 348` (0 avant correctif).
- [ ] Rapport client : `[Monde] forêt locale (éléments vivants) : trouvé N / attendu ≥ N` avec les deux nombres égaux ou N supérieur (avant correctif : 666 / 675 et `INCOMPLET : forêt locale` à chaque passe).
- [ ] Dernière ligne des deux blocs : `[Monde] OK`, ou `[Monde] INCOMPLET : aucun élément bloquant (repli procédural actif : modèles de décor …)`. Toute autre catégorie citée après `INCOMPLET :` est un défaut.
- [ ] Modèles de décor : aucune ligne `[DecorLoader] … échec après 3 tentatives` si les 61 modèles appartiennent au créateur de l'expérience. Si elles apparaissent : `InsertService:LoadAsset` est refusé (droits) ; le jeu reste jouable avec le décor procédural.
- [ ] Prix : aucune ligne `prix réel … <> configuré … : vente bloquée` (l'émulateur sans catalogue en affiche une, son prix fictif vaut 99 R$ ; dans Studio elles signifient un vrai écart entre Roblox et `Config/Prices`).
- [ ] Carte > une piste verte > « Aller au départ », depuis le sommet d'une remontée : le joueur est placé au départ, aucune ligne `[RemoteRouter] RequestGoToStart : gestionnaire en erreur`.
- [ ] Carte > bouton « retour » de la fiche d'une piste : retour à la liste, aucune erreur rouge (le bouton lisait une variable nil avant correctif).
- [ ] Remontée « Les Écureuils » (téléski près du village) : invite « Monter », trajet, arrivée en haut ; aucune ligne `[Lifts]` en alerte ; le joueur n'est pas renvoyé en bas.
- [ ] Descente d'une piste verte, 30 s : le joueur reste posé sur la neige (ne traverse pas le sol, ne flotte pas), aucun retour au départ non demandé, aucune ligne `[AntiExploit]`.
- [ ] Performance (non mesurable par l'émulateur) : relever `fpsClients p50` et `mémoire` sur la ligne `[Perf]` après 2 minutes. Référence du premier test : 14 fps p50, 3,2 à 3,4 Go.
- [ ] Téléphone (ou émulation d'appareil de Studio), place du village, réglage 2 puis 1 : tourner la caméra et marcher vers un chalet éloigné. Attendu : volets, menuiseries et bancs apparaissent vers 100 studs sans gêner, aucun trou dans une façade, sapins de la place sans branche trouée. Réglage 3 : tout est là à toute distance.
- [ ] Deux joueurs habillés, l'un en réglage 2 : à plus de 90 studs l'autre garde corps, casque et skis ; en approchant, sac et bâtons reviennent.
- [ ] Console serveur après 2 minutes : ligne `[Perf] clients | tactile q2 : fps …, p10 …`. Relever p10 et la mémoire du téléphone.
- [x] Talus de bord de piste : levé par `tests/glisse_talus.luau` (18 pistes, 144 passages en travers, aucun sous la neige).
