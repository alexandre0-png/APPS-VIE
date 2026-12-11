# Rodéo : décisions de conception du zoo évolutif (2026-12-05)

Le zoo est réactivé par l'utilisateur. Cette note liste les choix pris sans bloquer (aucune question posée). Tout choix peut être inversé en changeant les données de `ZooData.lua`.

## Lot 1 : habitats
- Les 75 espèces du catalogue V5 sont dans `ZooData.lua` (ids anglais ASCII, noms français). Le `Catalog.lua` n'est pas modifié : pour les 9 espèces qu'il contient, la classe d'habitat = sa rareté (vérifié par test).
- Classe d'habitat des 66 autres espèces (Commun à Légendaire) : choix de conception (grands prédateurs et créatures mythiques plus hauts). Ce n'est pas une rareté de catalogue.
- 10 groupes (Herbivore, BigCat, Predator, Flying, Aquatic, Reptile, Primate, Marsupial, Dinosaur, Fantasy). Le bonus de rareté d'un habitat ne s'applique qu'aux espèces Rare et plus du même groupe, +1 % à +5 % selon le niveau, plafonné à 15 % par groupe. C'est un multiplicateur de poids, jamais une garantie.
- Réponse à H1 (buffle) : le buffle est dans le catalogue savane validé, l'exemple de la spec s'applique tel quel.
- Revenu et coût = classe × multiplicateur d'île (1,0 à 6,0 pour le revenu, 1,0 à 12,0 pour le coût) × table par niveau 1 à 5.
- `Zoo.lua` (ancien zoo, 9 espèces, 3 niveaux, revenu passif) reste en place et testé. Le nouveau système le remplace pour la logique ; l'ancien état est migré à la lecture (voir lot sauvegarde).

## Lot 2 : plan du zoo et construction
- Grille carrée de 20 cases (palier 1) à 48 (palier 8) : +4 cases par île dont un habitat est débloqué. L'expansion est automatique, sans achat.
- Un enclos = 3×3 cases, un par espèce ; les variantes se regroupent dans l'enclos (`Habitats.groupVariants`). Plan automatique : entrée en (0,4), allée principale, bandes de 8 cases avec 15 enclos par rangée de chaque côté. Les 75 enclos tiennent.
- L'entrée ne se supprime pas (elle se remplace : `swapGate`). Un objet retiré retourne à l'inventaire, jamais perdu. Les allées simples et l'entrée simple sont illimitées et gratuites.
- Accessibilité = part des habitats débloqués dont l'enclos touche une allée reliée à l'entrée (parcours en largeur).

## Lot 3 : visiteurs et revenus
- Simulation par pas d'une minute, hasard injecté (reproductible). Le passif de l'ancien zoo disparaît : revenus = billets + arrêts devant les habitats (50 % du revenu/min de l'habitat par arrêt) + boutiques. Dépenses = entretien des habitats et des objets + personnel par visiteur.
- Rattrapage hors ligne plafonné à 240 minutes (une absence plus longue ne rapporte rien de plus).
- Satisfaction : 7 facteurs pondérés (qualité 20 %, diversité, décoration, propreté, accessibilité 15 % chacun, rareté et boutiques 10 %). La réputation lisse la note et module l'arrivée des visiteurs (×0,6 à ×1,4).
- Billet réglable de 0 à 50 : un billet cher réduit les arrivées et exclut les petits budgets.

## Lot 4 : calendrier et boutique
- Cycle de 30 jours à partir du premier lancement. Les jours ouverts restent réclamables jusqu'à la fin du cycle (choix : pas de perte si le joueur manque un jour). Renouvellement : réclamations et achats remis à zéro, inventaire intact.
- Les 30 entrées sont des données (`ZooData.Calendar`) : un jour sur trois gratuit, le reste en pièces (−20 %) ou en Robux (offres clairement signalées, jamais gratuites ni payables en pièces).
- Robux : seules des clés logiques existent (`deco_floor_gold`, `deco_gate_gold`). Aucun Game Pass ni Developer Product créé. `ZooShop.grantPurchase` attend un reçu validé côté serveur, idempotent par identifiant de reçu. À brancher par l'utilisateur : le gestionnaire de reçu et les identifiants de produit.

## Lot 5 : sauvegarde et actions
- Clé DataStore séparée `Zoo_<UserId>` dans `WildRush_Zoo_V1` (le blob du profil est limité à 64 clés, trop petit pour 75 habitats et un plan). L'ancien blob `Zoo` du profil reste intact (retour arrière possible) ; son revenu passif accumulé est versé dans la caisse à la première migration.
- Fusion monotone à l'écriture : niveaux et habitats en maximum, total possédé par objet jamais en baisse (inventaire + décor + objets posés), historique en maximum, cycle de calendrier le plus avancé.
- Version future : le zoo est refusé et jamais réécrit. Chargement échoué : aucune écriture, actions refusées (`save_unavailable`).

## Lot 6 : serveur
- Remote unique `ZooAction` (liste fermée de 16 actions, cadence 0,15 s). `ZooUpgrade` et `ZooCollect` (ancienne interface) passent par le zoo évolutif ; l'ancienne vue répartit la caisse entre les habitats au prorata de leur revenu (affichage seulement).
- Bonus de rencontre branché sur `Spawner.planSegment` via `WeightMultipliers` : plafonné à ×2 par espèce, absent = tirage identique à l'ancien (plans existants inchangés).
- `Pause.Zoo = false` par défaut. Les scénarios de course hérités du banc d'essai forcent `true` pour rester sans bateau ; les scénarios 6e (bateau) et 6h (zoo évolutif) couvrent le zoo actif.

## Reste à faire (hors périmètre testable sous Lune)
- Interface client du zoo évolutif (menu, construction, calendrier, boutique) : le serveur envoie `ZooView` et `ZooResult`, l'écran reste à écrire et à valider en Studio.
- Rendu des visiteurs (modèles, marche le long des allées) : `Visitors.advance` renvoie des parcours d'exemple (`samples`) prêts pour l'animation.
- Brancher `MarketplaceService.ProcessReceipt` sur `ZooService.grantPurchase` après création des produits par l'utilisateur.

---

## Notes de l'autre session (decisions de reactivation)

# Rodéo : décisions prises sans l'utilisateur (zoo et progression), 2026-12-05

Décisions de l'utilisateur : « fais tout, tu trouves la solution toi-même ». Chaque décision est un défaut documenté, à corriger si l'utilisateur le demande.

- D1. Catalogue savane = les 10 espèces de V5 (Buffle, Zèbre, Éléphant, Girafe, Lion, Autruche, Vautour, Léopard, Hyène, Guépard). Gazelle et Rhinocéros non ajoutées (une espèce, une île).
- D2. Seuils de la savane = table écrite par l'utilisateur (niveau 1 : 3 explorations, 2 espèces). « Les 8 espèces de la savane » lues comme « les 10 espèces ».
- D3. Boss savane (Lion ancestral) après validation du niveau 5. Règle des 7 variétés non appliquée à la savane.
- D4. XP = 10 pts par 100 m, 5 pts par capture, 10 pts par découverte d'espèce. Paliers du pass saisonnier sur cette XP.
- D5. Zoo réactivé : visiteurs, habitats, revenus, satisfaction, personnalisation, calendrier 30 jours, sauvegarde.
- D6. Robux : code d'achat préparé, aucun produit créé ni publié sans accord explicite (prix > 300 R$ compris).
- D7. Publication : privée uniquement, sauf « publie en live » de l'utilisateur.

## Verification point par point de la spec (parties 2 a 5) et ecarts restants (2026-12-06)
Partie 2 : arrivee progressive, billet, allees, arrets, reaction aux animaux rares (« wow », bonus de satisfaction plafonne), photos des photographes, boutiques, depart, 5 types de visiteurs, duree selon l'attractivite, budget, preferences, satisfaction, revenus automatiques (billets + arrets + boutiques), menu complet, historique 7 et 30 jours : FAIT et teste.
Ecarts : « attractions » et « services » payants (hors boutiques) n'existent pas encore comme source de revenu ; l'apparence des visiteurs et leur marche visible dependent du rendu client (non fait, les parcours d'exemple sont fournis par `Visitors.advance`).
Partie 3 : structure commune, niveaux 1 a 5, bonus plafonne par groupe (jamais applique a un groupe sans rapport), apercu avant/apres, parametres par espece et par ile : FAIT. Ecart : les ameliorations « agrandir, interactif » ne sont que des decorations d'enclos (pas de redimensionnement d'enclos).
Partie 4 : enclos et zoo personnalisables, 7 styles, panneaux, mode construction, sauvegarde automatique (60 s + a chaque encaissement ou depense) : FAIT. Ecart : 29 decorations seulement (a elargir par donnees), pas de decoration par les Robux hors lot premium.
Partie 5 : calendrier de 30 jours renouvelable, objets conserves : FAIT. Ecart : les 2 offres Robux du calendrier (sol dore, entree doree) n'ont pas de produit propre ; elles sont accordees uniquement par le Pack zoo premium.

## Produits Robux du zoo (identifiants branches, RIEN en vente)
- Pack zoo premium (3740428277) : sol dore, entree doree, 2 fontaines, statue de dragon, 4 arbres de cristal, 2 arches de glace, studio photo.
- Changement de nom du zoo (3740428310) : un jeton par achat ; nom valide (3 a 24 caracteres), filtre par TextService (refus si le filtre change le texte ou echoue), jetons = recus de renommage - renommages faits (jamais ressuscites par une fusion).
- Double pieces du zoo (Game Pass 2108198771) : possession verifiee par le serveur a l'attache ; encaissement x2 (borne a 2), aucune verification cote client.
- Les recus passent par `Purchases.process` : le zoo est ecrit AVANT de confirmer le recu ; idempotent par identifiant de recu.
- Aucun produit n'est en vente. L'interface les signale « payant (Robux), pas encore en vente ».

## Theme Zoo (branche claude/jeu2-zoo, 2026-12-11) : lot P1
- B1 : `refreshHub` reconstruit le bateau tant que le plan change pendant la construction (au plus 4 passes) ; `HubEnter` reconstruit meme si le joueur est deja au hub quand le bateau est en retard.
- B2 : apres chaque action `ZooAction` reussie : `Progress.push` (solde a jour), evenement `habitat_upgrade` (mission « Ameliorer un habitat ») sur `upgrade`, bateau marque a reconstruire apres amelioration ou changement du plan.
- B3 : prix d'un arret plafonne (`Visitors.STOP_FEE_CAP = 10`, niveau de calcul plafonne a 5). Resultat mesure : le revenu net ne baisse plus quand le niveau monte (zoo de depart : 1 345, 3 320, 6 785, 11 671, 12 639, 15 486 ... 21 515 pieces/h aux niveaux 1 a 9). C'est un NERF des niveaux 5+ pour les especes rares ; a valider par l'utilisateur.
- NON FAIT dans ce lot (decision ou travail restant) : B4 (zoo remplace les courses : diviser les arrivees, plafond par heure : decision d'equilibrage), E2/B12 (bouton ZOO unique, retour automatique, resume de fin), B5 (enclos du bateau depuis les habitats), doublon Zoo.lua / Habitats.

## Economie V2 du zoo (branche claude/jeu2-zoo-eco)

Source : `Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md` §7, §4.1 et décisions validées D2, D3, D9, D10.

- **Formule unique serveur** (`ZooIncome.lua`) : revenu/h = somme sur les habitats installés (enclos posé et relié) de `BASE_H[rareté] × île × LEVEL_MULT[niveau] × (1 + variantes ≤ 50 %) × perk billets`, puis × (1 + services ≤ 30 % + décor ≤ 15 %). Strictement croissante du niveau 1 au niveau 9 (corrige les niveaux 6-9) et avec le nombre d'animaux (D2).
- **Coûts §4.1** : `UPGRADE_BASE[rareté] × COST_ISLAND[île] × COST_FACTOR[niveau]`, arrondi à 10 (Savane Commun : 80, 160, 280, 480, 800, 1280, 2000, 3200). Pas de plafond d'habitats par île (D3), 9 niveaux.
- **Hors ligne rétabli (D12, remplace D10)** : `Visitors.offline` à la connexion (`ZooService.attach`) : 50 % du rythme en ligne, plafond 4 h (5 h / 6 h avec le coffre du zoo, `state.chest` 0..2, achat en pièces 6 000 / 20 000 via l'action serveur `chestUpgrade`, jamais en Robux). Gain versé dans `state.cash`, `lastTick` avancé AVANT le crédit (reconnexion immédiate = 0, horloge qui recule = recalage). Message de retour (`ZooUIModel.returnMessage`) effacé à l'encaissement. `MAX_STORED_MINUTES` supprimé. `Visitors.advance` garde un rattrapage de 10 min pour un raté serveur en ligne.
- **Visiteurs** : affichage et statistiques seulement (1 par tranche de 60 pièces/h, 40 au plus). Billet et boutiques n'influencent plus le montant ; les dépenses sont à 0. Le levier de rentabilité passe par niveaux, animaux, variantes, services, décor.
- **Choix pris sans validation** : valeurs de `BASE_H`, `LEVEL_MULT`, multiplicateurs d'île, paliers de services et plafonds de variantes/décor (le document V2 fixe les coûts, pas toutes les courbes) ; à rééquilibrer dans `ZooIncome.lua` seul.
- **Reste** : D9 (un seul habitat au départ), interface (billet, dépenses, personnel encore affichés), équilibrage face aux courses.

## D9 et interface (branche claude/jeu2-zoo-eco)

- **D9** : `Hub.StarterSpecies = { "Buffalo" }`. `Hub.starterSpeciesFor(data, hasZooSave)` renvoie les 4 habitats d'origine (`Hub.LegacyStarterSpecies`) pour un joueur existant (zoo déjà écrit, ancien zoo du profil, explorations, captures ou pièces gagnées) et le Buffle seul pour un joueur qui n'a jamais joué. Appliqué dans `ZooService.attach` et `Progress.attach`.
- **Interface** : le réglage du prix du billet, « Dépenses du jour » et « Bénéfice du jour » sont retirés du menu Zoo (sans effet sur le revenu, formule V2) ; les cumuls 7 et 30 jours affichent les revenus. L'action serveur `setTicket` reste acceptée (compatibilité). Aucun « personnel » n'existait dans l'interface.

## Décisions utilisateur (via l'orchestrateur) : courbes, coffre, équilibrage

- **Courbes validées** : `BASE_H` 24/36/60/96/156, `LEVEL_MULT`, multiplicateurs d'île et paliers de services inchangés. Le revenu du zoo croît avec l'avancement (test de croissance entre paliers).
- **Coffre verrouillé par île** (doc V2 : Montagne / Neige) : coffre 1 exige un habitat des Montagnes glacées (Glacier), coffre 2 un habitat des Terrains polaires (Polar). Contrôle serveur (`Visitors.chestUnlocked`, refus `locked_island`), pur et sans donnée client ; l'interface affiche « Verrouillé : <île> ».
- **Plafond de frais 10** (`STOP_FEE_CAP`, niveau 5+) conservé.
- **Équilibre face aux courses** (aucune retouche de courbe nécessaire) : sur les profils du doc §7.4 avec l'heure de courses du §9, la formule donne : Savane 290 pièces/h (9 % des courses, part passive 8,6 %), Jungle 1 428 (15 % ; 12,8 %), Montagne 3 414 (27 % ; 21 %), Neige 6 771 (21 % ; 17,6 %), Antique 13 080 (34 % ; 25,3 %). Le zoo reste sous les courses à chaque palier et sa part passive ne dépasse jamais 30 % (garde dans `tests/zooincome.luau`). Écart au doc : Savane +50 % (290 contre 193) et Antique +5 % (13 080 contre 12 465), dus au choix des espèces du profil ; à revoir seulement si les parties réelles le justifient.
