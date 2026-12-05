# Jeu 2 : Rodéo / WILD RUSH — journal des décisions

Décisions de développement prises sans demander (modifiables dans `GameConfig`).

- 2026-12-04 Saut-lasso : commande unique « maintien » (appui en selle = saut, maintien en l'air = lasso). Raté = chute et fin de partie.
- 2026-12-04 Boss : colère suspendue pendant le combat ; boss uniquement via la mission boss (6 variantes de buffle sur 9) à 500 m.
- 2026-12-04 Variantes : 9 par espèce, poids = rareté × (1 + gain × progression) ; progression = (distance + 25 % du record) / 6000 ; variantes possédées ×2.
- 2026-12-04 Départ au canon : tir à 46 studs/s, animal de départ garanti, premier lasso automatique (`CannonAutoHold`).
- Sons : aucun asset existant pour le Rodéo ; les emplacements `GameConfig.Sounds` restent vides (pas de téléversement sans accord de l'utilisateur).
- Publication : `tools/publish.sh --confirmed` (tests, build, version privée en un appel). Versions publiées : 8 (beb7b84), 9 (53e5554). Version 10 (canon, a8e2059) publiée sur autorisation durable de l'utilisateur (publication privée autonome, versions vérifiées uniquement).
- 2026-12-04 Sensation du saut : délai de grace de 0,2 s après la fin de l'arc (le cavalier glisse, le lasso reste possible) ; le maintien redescend 2x plus vite qu'il ne monte au lieu de se remettre à zéro.
- 2026-12-04 Lasso raté : chute visible de 0,9 s (roulade, décélération) avant l'écran de fin, raison `Missed`.
- 2026-12-04 Boss lisible : bandeau de 6 cases en haut de l'écran (rouge clignotant = couloir visé, blanc pendant la charge, vert = sûr).
- 2026-12-04 Pose procédurale : bras droit levé pendant le vol (R15, épaule `RightShoulder.C0`), remis à la normale à l'atterrissage, à la chute et en fin de course. Sens de rotation non vérifié (à voir dans Studio).
- Version 11 (c569bac : grace, chute visible, bandeau boss, pose) publiée en privé.
- 2026-12-04 Zoo-bateau (hub) : le lobby est un bateau volant à 160 studs, marche libre sur le pont (3D) ou vue du haut (bouton VUE HAUT). Le bouton ZOO ouvre le panneau et ramène sur le bateau depuis n'importe quelle fin de course.
- 2026-12-04 Zones : 5 zones dans l'ordre (Savane, Jungle, Canyon désertique, Toundra arctique, Zone aquatique). Coût en pièces (0, 400, 1200, 3000, 7000) et nombre d'améliorations d'habitats (0, 2, 5, 9, 14). Le bateau gagne une enveloppe plus grande et un drapeau par zone ouverte.
- 2026-12-04 Animaux de base : 4 (Buffle, Zèbre, Éléphant, Girafe) ont leur enclos dès le premier lancement. Décision prise sans demander : le texte « 4 animaux de base » est interprété comme la zone de départ.
- 2026-12-04 Enclos : une espèce par enclos. Animal affiché si capturé (variante de base), sinon « ??? ». Les zones sans espèces prévues affichent « BIENTÔT ».
- 2026-12-04 Départ : JOUER (bateau ou fin de course) lance une course au canon ; pas de retour obligatoire au zoo après une partie perdue.
- Les zones de course (Savane / Jungle) ne changent pas : les zones du zoo-bateau sont indépendantes de celles du parcours (à relier plus tard).
- Version 12 (zoo-bateau) publiée en privé.
- 2026-12-05 Capacités par animal (priorité 1) : Buffle +3 % de pièces ramassées ; Zèbre 5 % de coffre en fin de course ; Éléphant +5 % revenus du zoo (passif par espèce découverte) ; Girafe +2 % pièces ; Gorille 3 % coffre ; Crocodile +3 % zoo ; Tigre +5 % pièces ; Rhinocéros 2 % coffre. Coffre = 50 pièces. Module pur `Capacity.lua`, tests `capacity.luau`.
- 2026-12-05 Stats : chaque espèce a sa vitesse, sa colère et son apprivoisement ; le spawn dépend de la rareté et de la zone (déjà dans Segments).
- 2026-12-05 Errance (priorité 3) : chaque animal sauvage oscille autour de sa position de départ selon son espèce (Amp, Freq dans AnimalConfig). Les positions de départ changent à chaque partie. Fuite et charge réactives : pas encore faites.
- Non fait : îles 2 et 3 (jungle, montagne) et niveaux (priorité 4) ; modèles Blender (priorité 5) : Blender n'est pas installé dans cet environnement.
- Version 13 (capacités, errance) publiée en privé.
- Version 14 (rythme des niveaux, dossier de production) publiée en privé.
- 2026-12-05 CORRECTION (remplace le rythme par durée) : un niveau est une étape validée par des objectifs (quotas). Île 1 : niveau 1 = 3 visites du zoo + 3 espèces découvertes. Niveaux 2 à 5 : quotas PROVISOIRES, à confirmer sur la carte numérotée. Module pur `Levels.lua`, tests `levels.luau`. `Pacing.lua` supprimé.
- 2026-12-05 Bateau : 3 enclos au niveau 1, +2 par niveau (plafond 12). Compteurs persistés : Visits (ouvertures du zoo), Bosses (boss vaincus).
- 2026-12-05 Familles : chaque espèce appartient à une famille ; le revenu du zoo par minute compte chaque famille présente une fois (`Levels.FamilyIncome`). Pas encore branché au revenu du zoo (à faire).
- Personnalisation (peinture, sols, styles d'enclos) : volontairement reportée, comme demandé.
- Version 15 (niveaux d'objectifs, enclos par niveau) publiée en privé.
- 2026-12-05 Modèles approuvés branchés (commit 840025a) : 4 visiteurs et leur placement sur le pont du bateau ; décors (acacias, rochers, termitière, touffes, point d'eau) prévus dans `Assets.Decor` mais non posés (le décor de piste reste à faire). Tuile de carte non branchée (le zoo est un bateau). Chargement par InsertService avec repli silencieux sur les formes provisoires.
- Échelle : décors et visiteurs sont à l'échelle réelle ; les animaux sont normalisés à hauteur 1 et doivent être mis à l'échelle (non fait : les enclos utilisent encore les formes provisoires).
- Version 16 (visiteurs approuvés) publiée en privé.
- 2026-12-05 Bateau, enclos, canon approuvés branchés (commit 5c6331b) : le bateau prend l'étape 1 (2 emplacements), 2 (4) ou 3 (6) selon le nombre d'enclos affichés ; chaque enclos prend l'aspect de son niveau d'amélioration (1 à 3) ; le canon de départ est le modèle approuvé. Repli silencieux sur les formes provisoires. Le choix d'étape par niveau est à définir par l'utilisateur ; par défaut, la plus petite étape qui tient les enclos.
- Non fait : aligner les enclos provisoires sur les emplacements `Emplacement_xx` du modèle d'étape (dépend de la définition des étapes).
- Version 17 (bateau, enclos, canon approuvés) publiée en privé.
- 2026-12-05 Cahier de progression (obsidian-studio/Jeux/Jeu-2-Rodeo-PROGRESSION.md) : zoo-bateau, zones payantes et visites mis en pause par `GameConfig.Pause.Zoo`. Étape 1 (course et lasso) : fermée côté code, en attente du test de sensation dans Studio.
