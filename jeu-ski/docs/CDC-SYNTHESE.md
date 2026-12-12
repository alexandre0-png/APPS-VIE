# Ski & Snow Battle — synthèse du cahier des charges (source de vérité courte)

Le cahier complet (6 documents : global, systèmes avancés, monétisation, immersion, développement pro, contenu) est détenu par l'utilisateur. Cette synthèse fixe ce que toute session doit respecter. En cas de doute : demander à l'agent central (session « Neige » centrale), jamais improviser.

## Vision
Jeu Roblox multijoueur de sports d'hiver, station alpine photoréaliste (pas de low poly, pas de cartoon). Ski + snowboard, courses, freestyle, batailles de neige (second jeu dans le jeu), exploration, événements, économie équilibrée, progression longue, boutique Robux sans pay-to-win.
Priorité absolue : une glisse exceptionnelle, une montagne crédible, des activités réellement amusantes. Qualité avant quantité (10 pistes excellentes > 30 vides).

## Règles globales (non négociables)
- Jamais de pay-to-win, de vitesse/puissance payante, de lootbox/œuf/coffre/hasard payant, de fausse rareté, de faux prix barrés, de bouton d'achat fictif. Jeu 100 % jouable gratuitement jusqu'au niveau max.
- Tout serveur-autoritatif : monnaie, XP, records, résultats de course, récompenses, achats. Le client ne décide jamais d'une valeur économique.
- Achats : MarketplaceService, UserOwnsGamePassAsync, ProcessReceipt idempotent (état de traitement sauvegardé), ids de produits dans un module de config unique.
- Valeurs économiques, prix, récompenses, horaires d'événements : modules de configuration centralisés, une seule définition.
- Perf : StreamingEnabled, LOD, pooling (projectiles), qualité graphique en 4 niveaux, mobile/console jouables. Capacité serveur décidée après tests (visée 40-50, test jusqu'à 100), pas arbitrairement.
- Pas de minimap. Carte d'écran complète uniquement (menu/carte interactive).
- Aucune fonctionnalité déclarée terminée sans intégration + test réel. Statuts : À analyser, À développer, En développement, En attente de dépendance, En revue, À tester, Testée et validée, Bloquée, Abandonnée. Distinguer : code écrit / intégré / exécuté / testé / validé.
- Audio : uniquement droits compatibles ou créé en interne. Communication joueurs : filtrage Roblox obligatoire, aucun contournement.
- Publication : privée seulement et seulement sur ordre explicite de l'utilisateur tapé dans la session concernée. Public / mise en vente : phrase « publie en live » tapée par l'utilisateur. Tout prix > 300 R$ : confirmation produit par produit par l'utilisateur. Aucune clé API en clair, jamais de mot de passe demandé.

## Contenu de lancement visé (objectifs, pas obligation)
1 station, 1 village, 29 pistes/itinéraires (5 vertes, 7 bleues, 6 rouges, 4 noires, 4 freeride, 2 nocturnes, 1 snowpark), 2 disciplines, 4 types de remontées, 6 modes de compétition, 5 modes de bataille, calendrier 30 jours, 1 Season Pass, missions quotidiennes/hebdo/carrière, sponsors, classements, événements automatiques.
Premier jalon réaliste : une piste + ski + snowboard + caméra + commandes PC/mobile/manette + chrono + chute.

## Économie de départ (valeurs de test à ajuster sur données)
Pièces + jetons de compétition. Récompenses indicatives : petite descente 40-70, course 100-180 (bien classée 180-250), slalom 70-130, freestyle 80-180 (très bon combo 150-250), bataille 80-160 (victoire 180-250), exploration 100-300, mission quotidienne 200-400, hebdo 800-1500. Plafonds anti-farm. Équipements : débutant gratuit, standard 500-1500, intermédiaire 2000-4000, avancé 5000-9000, expert 10000-18000, prestige 20000-35000 (prestige = visuel).

## Monétisation (indicatif, à valider par l'utilisateur avant toute mise en vente)
Passes : VIP Station 299, VIP Premium 499, Double XP 249, +50 % pièces 299, slots équipement 149, animations 99, salon VIP 149, personnalisation avancée 199. Packs pièces : 1 000/19, 5 000/79, 12 000/149, 30 000/299, 75 000/599. Packs : Starter 99, Mountain 249, Ultimate 499. Season Pass premium 399. Abonnement mensuel (Winter Club 299) à étudier. Tout > 300 R$ exige confirmation de l'utilisateur. Éviter les passes redondants : peu de produits très lisibles, collections renouvelées par saison.
