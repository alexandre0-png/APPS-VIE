# Rodéo : à tester dans Studio (checklist ordonnée)

Avant : publier en privé, puis ouvrir le jeu dans Studio (ou le client Roblox) avec la fenêtre Output visible. Note le numéro de version publiée : il apparaît dans les lignes `pv=` du `[HubDiag]` (ne pas se fier à une mémoire du numéro : vérifier là).

1. **Bonne version** : au lancement, cherche dans Output la ligne `WILD RUSH CLIENT READY` puis la première ligne `[HubDiag]` ; note `pv=...`. Si `pv` ne correspond pas à la version que tu viens de publier, tu testes une vieille version : arrête-toi.
2. **Rien en rouge** : toute ligne rouge dans Output (hors `StudioAccessToApisNotAllowed`, normal) est un échec : copie-la.
3. **Hub = zoo** : tu vois le bateau et les enclos à bonne taille, caméra dégagée, pas de piste, canon ni cavalier. Copie les lignes `[HubDiag]` (une toutes les 5 s pendant 20 s). Elles doivent finir par « OK » ou sans code `NO_BOAT`, `BOAT_GIANT`, `BOAT_HIDDEN`, `TRACK_VISIBLE`, `CANNON_VISIBLE`, `RIDER_VISIBLE`.
4. **Tutoriel (profil neuf)** : départ direct en course sur le buffle, une seule bulle courte à la fois ; PASSER en haut à droite termine tout de suite ; au retour le tutoriel ne revient pas. Course d'environ 200 m, 3 bulles, « Bravo ! » puis hub.
5. **Course** : le départ est net (pas d'écran beige ou flou), caméra stable, HUD simple (pièces ; pas de barre de colère ni de compteur SAISON : drapeaux masqués). Copie les lignes `[RenderDiag]` du début de course (une à 0,5 s puis toutes les 5 s pendant 30 s) ; si le verdict n'est pas « OK », garde le code tel quel.
6. **Sauter et lasso** : saute (Espace / glisser vers le haut / A), puis en l'air relance la même commande pour viser un animal (Espace en l'air = lasso ; tactile : glisser vers le haut, puis toucher) : ça marche si un cercle jaune puis une corde apparaissent et que « capturé » s'affiche.
7. **Règle « rater = perdre »** : saute sans animal à portée : tu perds (défaite, offre « Continuer ? » de 10 s, puis écran de fin). Une capture ne fait jamais perdre.
8. **Modèles importés** : au premier affichage de chaque animal / boss / bateau, copie les lignes `[AssetGauge]` (taille, `fit=`, pivot, `front=`). Un modèle trop gros, qui regarde ailleurs ou « refusé -> forme procédurale » est à signaler avec son id.
9. **Animaux et selle** : le cavalier est assis sur le dos de la monture, les animaux lointains restent animés, pas de saccade.
10. **Zoo et boutique** : AMÉLIORER un habitat, ENCAISSER (CONSTRUIRE est masqué en sortie : `ZOO_TABS_ADVANCED = false`) ; la boutique s'ouvre avec ses aperçus 3D ; n'achète rien en vrai.
11. **Carte, boss et missions** : la carte se lit, un boss (niveau 3 à 5) donne sa récompense une seule fois.
11b. **Refonte (nouveau)** : mort seulement par animal raté, animal percuté ou obstacle ; la colère secoue la monture sans tuer ; capture = rester en selle, cercle qui se remplit (boss ≥ 8 s) ; départ animé au canon ; au début seulement buffles et zèbres, peu d'animaux qui courent devant toi, vautour qui vole ; revive : tu réapparais loin de l'obstacle avec 3 s de protection ; variantes de couleur visibles (buffle doré) ; hub : bateau et enclos par biome, menus latéraux avec icônes, album avec vignettes, carte illustrée. Signale tout modèle à l'envers ou mal orienté (bateau, enclos, canon), toute icône absente ou illisible.
12. **Comment savoir si ça marche** : tout est bon si, en une partie complète, tu n'as ni ligne rouge, ni code d'alerte dans `[RenderDiag]` / `[HubDiag]`, ni « refusé » dans `[AssetGauge]`. Sinon colle-moi les lignes concernées avec la version publiée.

À faire avant la version finale (pas pour ce test) : passer `Launch.Flags.DIAGNOSTICS` à `false` (il reste à `true` pour tes tests).

## Contrôles complémentaires (hors séquence)
A. **Verrou de session** : rejoins avec le même compte dans 2 serveurs. OK si l'un est expulsé/gelé avec message, aucune pièce dupliquée ; reviens : le solde est cohérent.

B. **Mode test sans API (Studio)** : si la Sortie affiche `StudioAccessToApisNotAllowed ... GetAsync WildRush_PlayerData_V2` (accès API Studio coupé, c'est le réglage par défaut), le jeu crée un profil TEMPORAIRE en mémoire (au bout de 1 s environ) : pastille bleue « Mode test Studio : rien n'est sauvegardé » dans le hub, zoo, missions, boutique (sans achat réel), carte, niveaux et récompenses jouables pendant la session, tout est perdu à l'arrêt. OK si ZOO ouvre un panneau lisible (titre ZOO, onglets, lignes), jamais un grand rectangle noir. Si le zoo est vraiment indisponible, le panneau affiche « Zoo indisponible : la sauvegarde n'a pas pu être chargée » avec ✕ et « Réessayer » (après 4 s sans réponse du serveur). Pour tester la vraie sauvegarde : Game Settings > Security > « Enable Studio Access to API Services » (jeu publié). Sur un vrai serveur ce mode n'existe pas : un profil illisible reste en échec (pastille rouge, aucun crédit).

Noter pour chaque point : OK / à corriger + capture d'écran de la Sortie.
