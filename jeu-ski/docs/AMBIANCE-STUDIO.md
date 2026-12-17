# Ambiances : vérification visuelle dans Studio

Statut : tout le code est vérifié par tests logiques (Lune) et analyse statique uniquement. Aucun rendu, aucune performance ni aucun appareil mobile n'a été testé. Les couleurs, expositions et densités de `Config/Ambiences.luau` sont des valeurs de départ inspirées de photos alpines, à régler à l'œil. Cette checklist est le seul critère pour déclarer le rendu acceptable.

## Mise en place
- Lancer une partie (Play Solo) ; forcer une ambiance en commande serveur : `require(game.ServerScriptService.Ambience).setOverride("night", 600)`, puis `clearOverride()`.
- Tester deux profils : PC (qualité 4) et mobile (émulateur Studio ou téléphone, qualité 2 par défaut, puis 1). Changer la qualité dans les réglages pendant l'ambiance.
- Ouvrir la fenêtre « Rendering Stats » pour la mémoire et le nombre de particules.

## Par ambiance (PC puis mobile)
| Ambiance | À contrôler |
|---|---|
| `day` | ciel bleu profond sans être saturé, neige au soleil non brûlée (pas de blanc écrasé), ombres bleutées, quelques nuages |
| `high_altitude` | ciel plus sombre et très limpide, contraste fort, presque aucun nuage |
| `sunset` | lumière ambre/rose sur les crêtes, ombres bleutées, peu de nuages colorés, lampadaires à demi allumés (0,6) |
| `fog` | brouillard laiteux (visibilité environ 60 à 100 m), aucun soleil visible, lumière plate, pas de halo gris sale |
| `snowfall` | ciel couvert dense, flocons lisibles sans masquer le jeu, visibilité de piste suffisante |
| `night` | bleu nuit, neige lisible sans éclairage, étoiles et lune visibles, lampes, fenêtres et enseignes allumées |

## Transitions
- Enchaîner chaque paire de la rotation (override successifs) : pas de saut de ciel, de clignotement de lampes ni de passage du soleil par la nuit ; transition de 20 s fluide.
- Changer de qualité en pleine transition : bascule propre, sans doublon d'objets (`Lighting` ne doit contenir qu'un Atmosphere, un Sky, et les `Ski_*`).

## Nuit et éclairages
- Taguer à la main quelques parts dans le décor : `NightLamp` (avec un PointLight), `NightWindow`, `NightSign`. Vérifier : fondu de 1,5 s, couleur d'origine et matériau restaurés au retour du jour, restauration aussi si le tag est retiré.
- Plafonds : en qualité 2, pas plus de 8 lumières et 48 surfaces Neon allumées autour de la caméra (compter dans l'Explorer ou avec une commande de debug) ; les plus proches d'abord ; en se déplaçant, la sélection suit sans à-coup.
- Attribut `Ski_Night` de `ReplicatedStorage` (panneau Properties, côté client) : vrai de `sunset` à `night`, faux le jour ; pas de bascule répétée près du seuil.
- Streaming : s'éloigner puis revenir, les lampes se rallument sans erreur dans la sortie.
- Lumière tardive : avec StreamingEnabled, une lampe taguée dont la PointLight arrive après le tag est mise en attente puis enregistrée (relance à 2 Hz) ; vérifier qu'elle s'allume bien la nuit.
- Plafond de suivi : `Night.MaxRecords` (600) ; au-delà, un seul avertissement `[NightLights]` dans la sortie et les éléments suivants sont ignorés.
- Un `NightWindow` dont un autre script a changé le matériau n'est pas écrasé au retour du jour.
- Changer la caméra courante (cinématique, respawn) pendant `snowfall` : la neige continue sans plaque orpheline sous l'ancienne caméra.

## Neige
- Densité par niveau de qualité 1 à 4 et avec « Réduire les effets » ; le nombre de flocons ne dépasse jamais le plafond (240, 500, 900, 1200).
- Aucune plaque orpheline sous la caméra après un respawn ; les flocons ne suivent pas la caméra comme un nuage rigide ; le débit s'estompe pendant la transition.
- Texture : `sparkles_main.dds` peut rendre des étincelles plutôt que des flocons ronds ; si c'est le cas, à remplacer par une texture fournie par l'utilisateur (aucune n'est inventée).

## Performance
- Mobile milieu de gamme : 30 images/s tenues en `snowfall`, `fog` et `night` en pleine zone de village. Relever : FPS, mémoire, nombre de lumières actives.
- Comparer avec nuages désactivés (qualité 1) et `Haze` réduit : confirmer que le gain justifie les profils actuels.

## Ciel
- Tester un skybox photo : renseigner `Ambiences.SkyTextures.<id>` avec des assets dont l'utilisateur détient les droits ; vérifier le retour au ciel par défaut sur une ambiance sans texture.
- `Lighting.FogEnd` n'est pas utilisé : si un voile gênant apparaît malgré l'Atmosphere, c'est le point à examiner.

## Météo, vent, intérieur
- Pour chaque ambiance, observer 10 minutes : la neige varie lentement (snowfall), le brouillard monte et descend (fog), des éclaircies passent (snowfall, fog), le vent a des rafales. Deux clients (deux fenêtres Studio ou un serveur de test) doivent montrer la même météo au même instant.
- Neige et vent : les flocons dérivent dans le sens du vent et s'inclinent plus fort en rafale ; pas de ligne ou de bord de plaque visible ; pas de saccade quand le vent change de direction.
- Intérieur : entrer sous un toit (chalet, gare, tunnel) : la neige s'estompe en moins de 2 s, sans clignotement près de l'entrée ; sous un grand arbre ou un surplomb haut elle continue (sans tag). Taguer `Interior` un toit haut pour tester la zone. Ressortir : elle revient.
- Brume basse : au ras du sol (tout près de la piste) la brume est plus dense que 40 studs plus haut, transition douce ; plus légère sur mobile.
- Scintillement : jour dégagé, soleil haut, qualité 3-4 : léger éclat de la neige sans brûler les blancs ; absent avec « réduire les effets » et en qualité 1-2.
- Coucher : ombres longues et bleutées, lampes à demi allumées. Aurore : nuit, teinte verte puis violette à peine perceptible dans le ciel lointain (à retirer ou réduire `Aurora.Strength` si elle gêne) ; absente en qualité 1.
- Givre d'écran : tempête (snowfall, rafales fortes, dehors) : voile blanc discret sur les bords, apparition et disparition lentes, jamais devant les boutons ; absent à l'intérieur, en qualité 1, avec « réduire les effets » et quand `weather_frost` est décoché dans les réglages (Graphismes). Vérifier que les clics passent à travers.
- Sons : pas de silence entre deux boucles lors d'un changement d'ambiance (fondu de 4 s), vent léger puis vent fort selon les rafales, nuit très basse, étouffé à l'intérieur ; volume piloté par le curseur « Ambiance ». Si une clé de `Config/Sounds` est muette (id 0, modération), aucune erreur dans la sortie.
- Mobile : compter les couches audio actives (2 en qualité 1, 3 en qualité 2) et vérifier les 30 images/s en tempête.

## Événements, cycle et tempête
- Régler `CycleMinutes` bas (par exemple 20) pour voir un cycle entier en quelques minutes ; vérifier l'ordre brume matinale, jour, altitude, neige, coucher, nuit, et le tour d'horloge sans saut (nuit vers brume passe par l'aube).
- Lever (entrée dans la brume) et coucher : transitions plus lentes (60 s et 45 s) et sans à-coup ; lampes à demi allumées pendant le coucher, éteintes à la brume.
- Annonce : environ 120 s avant la neige, un toast « Tempête dans 2 min » en 6 langues (essayer plusieurs langues) ; avec deux joueurs, un seul toast chacun ; quitter et revenir pendant le préavis ne rejoue pas le toast. Lire `Ski_Storm` et `Ski_StormAt` dans l'Explorer (ReplicatedStorage, panneau Attributes).
- Tempête : neige dense, vent fort (flocons très inclinés, rafales), brouillard plus épais, montée en 30 s, aucune éclaircie périodique.
- Éclaircie finale (90 s) : la neige et le vent retombent, halo très discret (rayons, léger éclat chaud) sans coloration criarde ; absent en qualité 1-2 et avec « réduire les effets ».
- Arrivée en cours de transition (rejoindre un serveur de test lancé depuis 10 s, 20 s, 40 s après un changement) : l'écran apparaît dans l'état des autres joueurs, sans flash.
- Intérieur : gares et tapis couverts (tag Interior, parfois sur un Model ou une pièce invisible) coupent la neige ; sol d'une gare couverte compris ; un toit translucide ou non solide ne la coupe pas.
- Fenêtres, enseignes, lampadaires du village et des gares remplacées : s'allument avec le coucher et la nuit ; un Model entier de fenêtres s'allume d'un bloc.
- Fondus : les sons et le givre montent et descendent en douceur, sans paliers audibles même en qualité 1 (météo à 1 Hz).

## Non testé à ce jour
Tout le rendu, les événements et l'annonce de tempête réels (envoi de `Notify`, toast, langues), la reprise à l'arrivée, et tout ce qui précède dans « Météo, vent, intérieur » (météo, vent, détection d'intérieur par raycast, givre, sons, aurore, scintillement) ; tout le rendu (couleurs, exposition, nuages, étoiles, fondu des lumières, Neon, particules), l'effet de la qualité mobile, la performance réelle, la compatibilité manette et mobile des réglages, StreamingEnabled en conditions réelles, `luau-analyze` (outil absent de l'environnement).

## Défauts bas connus (non bloquants, revue 2026-12-16)
- `NightLights` : une lampe taguée déjà allumée à l'origine reste à Brightness 0 après la première nuit ; poser les `NightLamp` éteintes (comme SignBuilder).
- Une instance portant deux tags `Night*` n'est suivie que sous le premier.
- `AmbienceCore.validate` ne contrôle pas `Snow.HeightAbove`, `Night.Tags` ni `ReduceEffects.disable` (config livrée par le développeur).
- `Ski_Night` vaut nil (et non false) tant que la première bascule n'a pas eu lieu.

## Défauts bas connus — lot météo (revue 2026-12-17, non bloquants)
- `AmbienceCore.validate` accepte deux couches audio de même clé et une couche au nom inconnu (muette) : suivis par `H.known` dans `tests/ambience_qa.luau`.
- Fondus audio et givre : avancés au rythme `weatherHz` (1 Hz en qualité 1) sans interpolation, donc par paliers possibles : à écouter/voir dans Studio.
- `AmbienceController` : déclaration anticipée de `applySnow` à 2 paramètres (3 réels) ; `render()` réécrit les propriétés à chaque cycle même sans changement ; le rayon vers le bas ne filtre pas CanCollide/transparence (brume basse).

## Défauts bas connus — lot événements (revue 2026-12-17, non bloquants)
- `stormPhaseAt` ne regarde que l'étape qui précède la tempête : si `Storm.warningSeconds` dépasse la durée de cette étape, le toast part mais `Ski_Storm` n'affiche `warning` qu'en retard. Config actuelle (58 min, 120 s) non touchée ; suivi par `H.known` dans `tests/ambience_qa.luau`. `validate` devra comparer le préavis à l'étape précédente.
- `CycleMinutes` minimal valide avec la config actuelle : environ 16 min (la plage annoncée 10..240 est plus large que ce que `validate` accepte).
- Fenêtres/enseignes en Model : pièces prises en instantané à l'enregistrement (pièces streamées plus tard non pilotées).
- Fin d'override : un `storm_warning` tombant dans le dernier tick peut être annoncé pendant une tempête déjà active.
