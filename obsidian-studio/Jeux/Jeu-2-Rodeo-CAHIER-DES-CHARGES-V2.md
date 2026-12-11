# Rodéo : cahier des charges complet V2 (texte de l'utilisateur, 2026-12-11) — référence unique

## 1. Objectif
Jeu Roblox inspiré de Rodeo Stampede, deux activités complémentaires et indispensables à la progression :
1. RODÉO : courses dans différents environnements, chevaucher des animaux sauvages, esquiver, changer de monture, capturer de nouvelles espèces.
2. ZOO : développer son zoo, y accueillir les animaux capturés, améliorer les installations, générer des revenus via les visiteurs.
Le joueur a toujours un objectif compréhensible. PAS de jeu de collection d'œufs, PAS de simulateur de vol, PAS de monde ouvert classique.

## 2. Organisation : deux espaces
- A. ZOO / espace principal (retour entre les parties) : voir son zoo, observer ses animaux, gérer les habitats, accueillir des visiteurs, récupérer ses revenus, améliorer ses installations, consulter missions et progression, accéder aux îles, boutiques et améliorations. Base de la progression. Organisation simple ; pas de bâtiments ni de PNJ sans utilité réelle.
- B. RODÉO : accessible depuis un point clairement identifiable du zoo. Parcours structurés (pas d'exploration libre) : chemin principal, obstacles, animaux sauvages, changements de terrain, difficulté croissante, embranchements/variations si pertinent. Caméra : obstacles et animaux compris immédiatement.

## 3. Tutoriel (premier lancement ; progressif, interactif, intégré ; une mécanique apprise, pratiquée, puis la suivante ; jamais de longue cinématique)
1. Arrivée dans le zoo : espace principal, installation de départ, zone de rodéo, premiers habitats, interfaces. Personnage guide bref. Objectif : « Bienvenue dans ton zoo ! Commence par découvrir ton premier animal. »
2. Découverte du zoo : à quoi sert un habitat, y placer un animal, consulter ses animaux, contribution au développement ; posséder une espèce ≠ améliorer un habitat.
3. Économie : pièces = monnaie principale. Gains : visiteurs, courses, missions, activités. Dépenses : habitats, développement du zoo, installations, progression. Pas de multitude de monnaies au début.
4. Zone de rodéo : découvrir, chevaucher, capturer, obtenir des espèces, récompenses, progresser ; lien rodéo ↔ zoo.
5. Commandes : démonstration contrôlée. PC : ZQSD/WASD, Espace = saut, commande lasso. Mobile : joystick virtuel, bouton de saut, commande tactile de lasso. Commandes configurables, manettes compatibles. Le personnage commence sur une première monture qui avance automatiquement ; le joueur dirige pour éviter les obstacles.
6. Saut : obstacle simple, saut lisible, animation fluide ; les collisions mettent en danger joueur et monture.
7. Lasso et capture (mécanique centrale) : un animal sauvage apparaît ; le jeu indique qu'il est capturable ; le joueur déclenche saut + lasso ; le personnage est projeté vers l'avant ; cercle de ciblage jaune ; maintenir le ciblage sur l'animal ; si capture réussie, le personnage rejoint la nouvelle monture, atterrit dessus et poursuit la course. Dynamique, sans interface longue.
8. Changement de monture : chaque animal a ses caractéristiques (vitesse, résistance, contrôle, comportement, franchissement d'obstacles) ; pas toutes les stats d'un coup ; le choix influence le style de jeu.
9. Première course complète : courte et accessible, vraies mécaniques (direction, saut, lasso, capture, changement de monture, obstacles) ; ne doit pas ressembler à un autre jeu.
10. Fin de première course : récapitulatif (distance, animaux rencontrés, capturés, récompenses, objectifs) ; expliquer que les nouveaux animaux vont au zoo ; guider.
11. Première installation d'un animal : retour au zoo, placer l'animal dans l'habitat approprié ; espèces, habitats compatibles, intérêt, revenus.
12. Première amélioration : investir ses pièces, effets sur capacités et rentabilité.
13. Fin : « Développe ton zoo, découvre de nouvelles espèces et deviens le meilleur rodéo de la réserve ! » Ne se répète pas à chaque connexion ; explications consultables dans un menu d'aide.

## 4. Partie normale de rodéo (mêmes mécaniques, sans assistance permanente)
- A. Lancement : rejoindre la zone, choisir l'environnement accessible, consulter environnement / espèces présentes / objectifs / conditions de progression, lancer ; transition rapide.
- B. Début : le joueur commence sur une monture qui avance automatiquement ; il contrôle sa trajectoire ; environnement lisible ; difficulté progressive avec la distance.
- C. Déroulement : éviter les obstacles, sauter au bon moment, anticiper les terrains, repérer les animaux, lasso, capturer, changer de monture. Dynamique. Apparition des animaux cohérente avec l'environnement et la progression (pas aléatoire incohérent).
- D. Animaux : identité propre, pas seulement visuelle (plus rapides, résistants, difficiles à contrôler, adaptés à certains terrains, difficiles à capturer). Rareté = fréquence et difficulté d'obtention. Caractéristiques conservées pendant les courses.
- E. Difficulté progressive : vitesse, obstacles complexes, passages étroits, animaux plus difficiles, combinaisons, densité maîtrisée. Premières minutes faciles ; jamais injuste.
- F. Fin de partie : collision ou autre défaite définie. Écran de résultats : distance, meilleure distance, animaux rencontrés, capturés, récompenses, objectifs de course, progression des missions. Captures validées toujours enregistrées dans la collection (jamais perdues par un retour au zoo ou une fermeture normale).

## 5. Collection
Chaque animal enregistré : nom, illustration/modèle 3D, rareté, nombre d'exemplaires, statistiques principales, environnement d'origine, niveau/progression si utilisé. Espèces réparties selon leurs environnements naturels (pas de mélange arbitraire). Raison de retourner dans les anciens environnements. Variantes rares intéressantes sans rendre les espèces normales inutiles.

## 6. Zoo
- Habitats : capacité maximale, catégorie compatible, niveau d'amélioration, revenus, apparence évolutive ; animaux visibles dans leur habitat avec animations d'attente et comportements simples ; pas de surcharge.
- Visiteurs : source de revenus, présence visible mais légère, se déplacent dans les allées ; pas de simulation complexe ; performances préservées.
- Revenus : selon animaux, niveau des habitats, améliorations, capacités d'accueil, bonus. Récupération manuelle ; revenus hors ligne possibles avec plafond ; afficher clairement le montant disponible et le temps de génération.
- Améliorations : effets compréhensibles et réels (capacité, revenus, accueil des visiteurs, bonus de progression, attributs). Afficher coût, niveau actuel, prochain niveau, effet exact. Aucune amélioration sans effet réel.

## 7. Progression générale (longue ; pas de déblocage de tout en quelques parties)
- Courses : objectifs (distance, captures, espèces découvertes, objectifs spécifiques, performances), clairement affichés.
- Zoo : habitats, installations, revenus ; certaines améliorations demandent un niveau ou une île débloquée ; le zoo contribue à la progression globale.
- Îles, ordre de référence : 1 Savane, 2 Jungle, 3 Montagne, 4 Neige, 5 Antique. Chacune : identité visuelle, espèces spécifiques (animaux associés à leur île), obstacles adaptés, parcours uniques, difficulté croissante, objectifs. Accès = progression réelle.
- Étapes : plusieurs par île, distinctes des missions de course. Afficher séparément : étape actuelle, objectifs nécessaires, progression réalisée, conditions de déblocage de la suivante.

## 8. Missions
- En partie (pendant une course) : capturer plusieurs animaux, distance, changer plusieurs fois de monture, réussir des passages, capturer une espèce particulière ; compréhensibles, jamais impossibles.
- Objectifs de progression (déblocage d'étapes et d'îles) : captures spécifiques, distance cumulée, améliorations du zoo, progression générale. Ne pas confondre missions temporaires et conditions permanentes.

## 9. Économie
Longue durée. Éviter : trop d'argent (tout débloqué vite) et trop peu (bloqué). Coûts croissants. Revenus du zoo intéressants mais ne remplaçant pas les courses. Encourager l'alternance rodéo / zoo.

## 10. Activités secondaires (évolutions possibles, sans obligation) : missions quotidiennes et hebdomadaires, récompenses de connexion, événements temporaires, défis de course, visites des zoos d'autres joueurs, invitations d'amis, comparaison de performances.

## 11. Boutique et monétisation (secondaire ; jeu entièrement jouable sans Robux)
Bonus optionnels, cosmétiques, apparences, décorations, packs de confort, récompenses premium clairement identifiées. Aucun animal indispensable à la progression réservé au paiement ; rien qui déséquilibre les courses.

## 12. Interface
Simple et lisible : argent, progression, objectifs, animaux, habitats, améliorations, îles, récompenses toujours identifiables. En course : informations utiles seulement, aucune fenêtre/notification/menu qui cache le parcours. Adaptée PC et mobile.

## 13. Sauvegarde et fiabilité
Sauvegarder : animaux capturés, collection, habitats, améliorations, monnaies, îles débloquées, étapes, missions, statistiques, récompenses récupérées. Sauvegarde serveur fiable, pas de doubles récompenses, une déconnexion n'efface pas la progression validée.

## 14. Règles fondamentales
1 pas de mécanique inutile ; 2 pas de monde ouvert ; 3 pas d'œufs ; 4 pas de PNJ en excès dans le zoo ; 5 pas de monnaies inutiles ; 6 pas de mélange d'espèces entre îles ; 7 progression pas trop rapide ; 8 objectifs jamais confus ; 9 pas d'interfaces inutiles ; 10 ne pas modifier une mécanique sans vérifier les conséquences sur les autres systèmes.

## 15. Ordre de priorité
P1 base (déplacement, montures, saut, lasso, capture, changement d'animal, obstacles, fin de course) ; P2 tutoriel (arrivée → première amélioration) ; P3 boucle (courses répétables, récompenses, collection, habitats, visiteurs, revenus, améliorations) ; P4 progression (missions, étapes, niveaux, îles, espèces, difficulté) ; P5 complémentaire (événements, quotidien, social, monétisation, contenus).

## 16. Consigne finale
Analyser l'ensemble du projet avant de développer. Ne pas supposer qu'une fonctionnalité marche parce qu'elle existe visuellement : vérifier scripts, interactions, sauvegardes, déblocages, liens entre systèmes. Mécanique existante = l'améliorer (pas de système parallèle) ; incomplète = la terminer ; deux systèmes contradictoires = corriger globalement ; pas de fonctionnalités gadgets. Tutoriel, courses normales, zoo et progression forment UN SEUL JEU COHÉRENT.

## Méthode de travail (instruction utilisateur, 2026-12-11)
Un agent indépendant par spécialité (animation, zoo, tutoriel, etc.), chacun sur sa seule tâche ; ils rendent compte à la session principale (« session 2 ») qui commite tout et relance la boucle ; modèle adapté à la difficulté (Haiku / Sonnet / Opus) pour limiter la consommation.
