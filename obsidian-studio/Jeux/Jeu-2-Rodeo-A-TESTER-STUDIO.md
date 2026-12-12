# Rodéo : à tester dans Studio (checklist ordonnée)

Test en privé, solo puis 2 joueurs (Test > Local Server). Garde la fenêtre Sortie (Output) ouverte : toute erreur rouge est un échec.

1. **Course** : JOUER depuis le bateau. OK si le cavalier part du canon déjà en selle, sans tomber dans le vide, caméra stable, HUD lisible (PIÈCES, SAISON). Échec : chute infinie, caméra qui saute.
2. **Caisses d'argent** : traverse-en plusieurs. OK si les pièces montent en course et au récapitulatif ; aucune pièce au sol. Échec : compteur figé.
3. **Lasso** : maintiens en l'air sur un animal. OK si cercle puis corde, capture annoncée ; raté = chute puis écran de fin. Teste clavier, tactile (haut = saut, maintenir = lasso), manette.
4. **Monture** : change de monture avant le départ (◀ ▶). OK si le modèle change, animation de selle, pas de saccade ; vérifie l'orientation des animaux des îles 3 à 5.
5. **Zoo** : ZOO > CONSTRUIRE, POSER AUTO, HABITATS > AMÉLIORER, ENCAISSER. OK si les pièces se débitent/créditent et que l'animal apparaît dans son enclos.
6. **Boutique** : ouvre la boutique. OK si les aperçus 3D s'affichent, catégories claires, les 4 passes sans effet absentes. N'achète rien en réel (privé, pas de mise en vente).
7. **Îles** : CARTE. OK si Savane, Jungle, Montagnes glacées, Terrains polaires, Antique s'affichent avec objectifs ; l'île suivante reste verrouillée tant que le niveau 5 n'est pas fini ; zones du bateau idem.
8. **Boss** : lance un boss (niveau 3, 4 ou 5). OK si bandeau des couloirs, phases du Lion, récompense versée une seule fois.
9. **Verrou de session** : rejoins avec le même compte dans 2 serveurs. OK si l'un est expulsé/gelé avec message, aucune pièce dupliquée ; reviens : le solde est cohérent.

10. **Tutoriel minimal** : profil neuf (ou efface la sauvegarde). OK si tu es mis directement au départ de la plaine sur le buffle, sans hub : bulle « esquiver » (A / D), puis « Animal sauvage : maintiens pour le lasso » une seule fois, course d'environ 200 m, « Bravo ! » puis hub. Une seule bulle à la fois, texte lisible, jamais coupée en portrait (émulateur téléphone). PASSER, petit en haut à droite, termine tout de suite. Reconnecte-toi : le tutoriel ne revient pas ; un ancien profil à mi-tutoriel arrive au hub normal. Échec : bulle coupée, deux messages ensemble, bloqué sans pouvoir avancer.

11. **Mode test sans API (Studio)** : si la Sortie affiche `StudioAccessToApisNotAllowed ... GetAsync WildRush_PlayerData_V2` (accès API Studio coupé, c'est le réglage par défaut), le jeu crée un profil TEMPORAIRE en mémoire (au bout de 1 s environ) : pastille bleue « Mode test Studio : rien n'est sauvegardé » dans le hub, zoo, missions, boutique (sans achat réel), carte, niveaux et récompenses jouables pendant la session, tout est perdu à l'arrêt. OK si ZOO ouvre un panneau lisible (titre ZOO, onglets, lignes), jamais un grand rectangle noir. Si le zoo est vraiment indisponible, le panneau affiche « Zoo indisponible : la sauvegarde n'a pas pu être chargée » avec ✕ et « Réessayer » (après 4 s sans réponse du serveur). Pour tester la vraie sauvegarde : Game Settings > Security > « Enable Studio Access to API Services » (jeu publié). Sur un vrai serveur ce mode n'existe pas : un profil illisible reste en échec (pastille rouge, aucun crédit).
11. **Colère et caméra (v81)** : cours 20 s sans obstacle touché. OK si la caméra glisse sans trembler (ni à vitesse max, ni en changeant de couloir, ni jauge COLÈRE haute) ; à jauge pleine la monture se cabre, rue et tremble ~1,2 s (« ÇA SECOUE ! », petite secousse de caméra brève), puis la jauge repart de zéro et la course continue (aucun écran de fin, aucune offre « Continuer ? »). Échec : tremblement permanent, fin de course à la colère, cavalier décollé de la monture.

Noter pour chaque point : OK / à corriger + capture d'écran de la Sortie.
