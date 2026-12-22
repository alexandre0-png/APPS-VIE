# 04. Commerce physique (recherche du 2026-12-22)

Hypothèses : fondateur seul, en France, ≤ 1 000 €, 10 à 20 h/semaine, micro-entreprise. Aucun contact ni achat effectué.

## 0. Conclusion franche

Aucune piste ne dépasse 70/100. Le commerce physique permet une preuve de paiement en moins de 60 jours, mais les marges unitaires sont petites et le temps de manutention est le vrai coût. La meilleure voie est une **petite marque de pièces compatibles introuvables** : un fichier conçu une fois, vendu de nombreuses fois. Le revenu plausible au départ est un complément, pas un salaire (hypothèse).

## 1. Règles fin 2026 qui changent le calcul

| Sujet | Règle constatée | Source (consultée le 2026-12-22) |
|---|---|---|
| Petits colis hors UE | Droit fixe de 3 € depuis le 01/07/2026 (colis < 150 €), plus « frais de traitement » de 2 € depuis le 01/11/2026. Les deux sont comptés **par catégorie d'article** dans le colis, sur les ventes à distance. Les 3 € doivent disparaître en juillet 2028 au profit des droits normaux | https://lepetitjournal.com/fil-afp/apres-la-taxation-des-petits-colis-lue-impose-des-frais-de-traitement-457161 (AFP, 26/10/2026, maj 09/11/2026) |
| GPSR (règlement 2023/988) | Celui qui fabrique ou vend sous son nom est « fabricant » : analyse de risques, dossier technique conservé 10 ans, nom, adresse postale et e-mail sur le produit et l'annonce, numéro de lot ou de type, avertissements en français. Vaut pour l'impression 3D | https://eur-lex.europa.eu/legal-content/FR/TXT/HTML?uri=CELEX:02023R0988-20260529 ; https://eur-lex.europa.eu/legal-content/FR/TXT/HTML?uri=OJ:C_202506233 (21/11/2025) ; https://www.economie.gouv.fr/dgccrf/les-fiches-pratiques/obligation-generale-de-securite |
| Jouets | Une pièce destinée à un jouet d'enfant relève de la directive jouets (marquage CE, dossier). L'exclusion des modèles réduits de collection (14 ans et plus) figure à ma connaissance en annexe I, **non vérifiée ici** | https://omnitechs.nl/fr/gpsr (directive 2009/48/CE) |
| REP emballages | Obligation dès le premier emballage mis sur le marché, avec identifiant unique (IDU). Moins de 10 000 unités par an : forfait Citeo, minimum de facturation de 80 € ; tarif 2027 identique à 2026 | https://clients-cms.citeo.com/uploads/Guide_du_tarif_2027_des_emballages_menagers_528a2ea885.pdf (maj 08/10/2026) ; https://www.boucherie-france.org/reglementation/la-rep-emballages-menagers/ (montant 80 €) |
| PPWR | Applicable depuis le 12/08/2026, micro-entreprises comprises. Portée exacte pour un micro-vendeur **non vérifiée** (seules des sources de réseaux sociaux trouvées) | https://eur-lex.europa.eu (règlement 2025/40) |
| DAC7 | La plateforme transmet au fisc à partir de 30 ventes **ou** 2 000 € par an. Acheter pour revendre ou fabriquer pour vendre = activité professionnelle dès la première vente | https://www.clubic.com/actualite-514012-leboncoin-airbnb-vinted-ebay-et-d-autres-applications-vont-declarer-ce-que-vous-gagnez-grace-a-eux-aux-impots.html ; https://www.impots.gouv.fr/transfert-dinformations-en-application-des-dispositifs-dpi-dac7-plateformes-deconomie-collaborative |
| Micro-entreprise (marchandises) | Cotisations 12,3 % du CA (+ 0,1 % formation), franchise de TVA jusqu'à 85 000 €. Hors impôt sur le revenu et CFE | https://www.l-expert-comptable.com/a/6661-l-urssaf-et-la-micro-entreprise.html ; https://www.bmfiduciaire.fr/le-regime-de-la-franchise-en-base-de-tva/ (19/06/2026) |
| Vinted Pro | 0 % de commission vendeur, mais **interdit** : objets fabriqués soi-même, sur mesure, et articles achetés en vrac pour revente. Canal fermé à l'impression 3D | https://www.vinted.fr/help/1437 |
| Garantie | Vendeur pro : 12 mois minimum sur l'occasion, rétractation 14 jours à distance | https://www.service-public.gouv.fr/particuliers/vosdroits/F11094 |
| eBay pro | Commission 9 % (collection, jouets, maison, consoles en tant que « jeux vidéo ») ; 5 % (catégorie « Consoles » matériel) ; 7,5 % (imprimantes, accessoires) ; + 0,35 € par commande + 0,35 % de frais réglementaires, **tous HT** (TVA non récupérable en franchise). Port inclus dans l'assiette | https://www.ebay.fr/help/selling/fees-credits-invoices/frais-pour-les-vendeurs-professionnels?id=4809 |
| Whatnot | Commission de l'ordre de 8 % TTC + paiement (source tierce ; grille officielle par paliers à relire) | https://help.whatnot.com/hc/fr/articles/4847069165965-Frais-pour-les-vendeurs-Whatnot ; https://friptadium.com/blogs/actualites/frais-commission-whatnot-vendeur |

## 2. Marges unitaires (simulation)

Méthode : encaissé = prix + port facturé ; commission eBay HT + 20 % de TVA ; cotisations 12,4 % de l'encaissé ; provision retours = taux × 2 ports. **Prix de vente, coûts matière, port, emballage et taux de retour sont des hypothèses.** Hors impôt, CFE, forfait REP, assurance, amortissement, publicité.

| Cas | Encaissé | Commission TTC | Cotisations | Achat/matière, emballage, port | Retours | **Reste** | Temps |
|---|---|---|---|---|---|---|---|
| Lot de 2 pièces train HO (9 € + 2,50 € port) | 11,50 | 1,71 | 1,43 | 0,40 + 0,30 + 2,50 | 5 % | **4,91 €** | ~8 min |
| Pièce de réparation maison (14,90 + 3) | 17,90 | 2,43 | 2,22 | 0,60 + 0,40 + 3,00 | 5 % | **8,95 €** | ~8 min |
| Imprimante d'étiquettes d'occasion (150 + 13) | 163,00 | 15,77 | 20,21 | 58 achat + 10 transport + 5 consommables + 2 + 13 | 10 % | **36,41 €** | ~1 à 1,5 h |
| Console rétro (100 + 8) | 108,00 | 7,35 | 13,39 | 45 achat + 8 remise en état + 2 + 8 | 10 % | **22,65 €** | ~1 h |

Seuils : 500 €/mois nets avant impôt = environ 100 lots de pièces train (13 h de production, hors conception), ou 56 pièces maison, ou 14 imprimantes (14 à 21 h).

## 3. Fiches

### F1. Pièces compatibles pour trains miniatures HO anciens (Jouef, Lima, Mehano) : 66/100
- **Client** : modélistes et collectionneurs adultes. **Problème** : attelages, jupes, axes, détails qui n'existent plus.
- **Offre et prix** : lots imprimés (résine ou PETG), 4 à 10 € ; kits de conversion 15 à 30 €.
- **Concurrents, prix réels** (eBay.fr, 22/12/2026) : lk-3d-trains, attelage TGV ×2 à 4,45 €, jupe Duplex ×2 à 5 € ; sebcha59, crochet TGV à 2,99 € ; mac6365, kit motorisation Jouef à 26,95 € (impression 3D non établie).
- **Preuve de paiement** : quantités vendues affichées, cumulées sur une période inconnue : 465 (kit motorisation), 94 (crochet), 59, 42, 39, 21, 18.
- **Premier client** : annonces eBay sur une référence précise (marque + modèle + pièce), puis forums de modélisme.
- **Capital** : 350 à 700 € (imprimante FDM et/ou résine, matière, pied à coulisse ; prix des machines non vérifiés ; PETG 1 kg vu à 16,92 € sur machines-3d.com). Il faut acheter des locomotives d'occasion pour mesurer.
- **Marge** : environ 43 % de l'encaissé, ~5 € par commande. **Temps** : 10 h/semaine, surtout la conception au début.
- **Risque principal** : marché étroit et âgé ; volumes faibles par référence.
- **Échec possible** : précision insuffisante (retours), concurrents déjà installés sur les références populaires.
- **Pourquoi pas déjà bien fait** : catalogue long, micro-volumes, sans intérêt pour un fabricant.
- **Faire mieux** : table de compatibilité par modèle sur un site (compétence logicielle), photos de montage, conception paramétrique assistée par IA, demande de « pièce manquante » pour guider le catalogue.
- **Voisine** : vendre aussi les fichiers ; étendre aux autres échelles et aux voitures de circuit.
- **Vigilance** : écrire « compatible avec », ne copier ni logo ni décor ; droits de dessin à vérifier.
- Sources : annonces https://www.ebay.fr/itm/297029140360 , /296964050611 , /297330268977 (lk-3d-trains), /286453238215 (sebcha59), /123567996204 (mac6365) ; matière : https://www.machines-3d.com/filament-imprimante-3d-bambu-lab-petghf-1kg-couleurs-recharge-xml-367_929_1099-6854.html

### F2. Recommerce B2B : imprimantes d'étiquettes et matériel d'encaissement : 64/100
- **Client** : petits commerçants, e-commerçants, ateliers. **Problème** : le neuf est cher, l'occasion est souvent non testée.
- **Offre** : matériel testé, avec pilote, guide en français, étiquette d'essai ; 100 à 300 €.
- **Concurrents, prix demandés** (eBay.fr) : Zebra TLP2844 109 € ; GK420d 103,65 € ; ZD421D jamais utilisée 279,90 € ; ZT220 pro 539 € ; ZT410 pro 659 €.
- **Preuve d'approvisionnement** : une Zebra ZD421 en vente judiciaire estimée 30 à 50 € (estimation, pas prix adjugé) : https://www.interencheres.com/en-US/biens-equipement/materiels-de-couture-restauration-et-informatique-stocks-materiels-destampes-et-gravures-691338/lot-89292040.html . Frais judiciaires 14,28 % TTC + 1,8 % internet : https://help.interencheres.com/hc/fr/articles/13226061113233-Quels-sont-les-frais-de-vente
- **Premier client** : eBay et Leboncoin ; ensuite vente directe à des e-commerçants avec pack imprimante + réglage.
- **Capital** : 500 à 1 000 € (5 à 10 appareils). **Marge** : ~36 € sur 163 € (22 %). **Temps** : 10 à 15 h.
- **Risque** : appareil mort, garantie 12 mois, stock invendu.
- **Échec possible** : enchères qui montent, lots à retirer loin, prix demandés très supérieurs aux prix réels (non vérifiés).
- **Pourquoi pas déjà bien fait** : des reconditionneurs pros existent ; l'espace restant est le petit modèle avec aide à l'installation.
- **Faire mieux** : utilitaire de configuration et d'impression depuis le navigateur, offert avec la machine.
- **Voisine** : abonnement consommables, ou le logiciel d'étiquetage seul.
- Vigilance : « reconditionné » est un terme encadré (https://www.gouache.fr/ressources/articles-avocats-le-regime-juridique-des-produits-reconditionnes/).

### F3. Pièces de réparation maison « produitisées » (volet, fenêtre de toit, électroménager) : 62/100
- **Client** : particuliers bricoleurs, petits réparateurs. **Problème** : un clip cassé condamne un équipement.
- **Offre** : 20 à 40 références testées, 10 à 40 €, expédiées en 48 h. Pas de devis.
- **Concurrent réel** : boutiquerelief, embouts de ressort de couple pour volet VELUX à 39,80 €, **60 vendus** (cumul, période inconnue) : https://www.ebay.fr/itm/178146101471 . Sur la même recherche, 1 seule annonce sur 60 affichait des ventes. Lave-vaisselle : 0 vente sur 28 annonces affichées.
- **Premier client** : eBay (référence exacte dans le titre), réponses utiles dans les forums de dépannage.
- **Capital** : 350 à 700 €. **Marge** : ~9 € sur 17,90 € (50 %). **Temps** : 10 à 15 h.
- **Risque** : responsabilité du fait du produit (assurance RC produit à chiffrer). Exclure gaz, électricité sous tension, freinage, sécurité des enfants, dépollution.
- **Échec possible** : trouver les 10 bonnes références prend des mois ; la pièce casse.
- **Faire mieux** : un formulaire « photo de la pièce cassée » qui mesure la demande avant de modéliser ; PETG ou ASA avec essais documentés (utile au GPSR).
- **Voisine** : F1, même atelier.

### F4. Refabrication de pièces obsolètes pour PME (maintenance) : 56/100
- **Client** : ateliers, agroalimentaire, exploitations. **Problème** : arrêt de machine pour une pièce introuvable.
- **Concurrents** : TH Industries, 50 à 200 € simple, 200 à 500 € avec scan : https://thindustries.fr/piece-detachee-introuvable-impression-3d/ (15/05/2026) ; 3DClypse, minimum 20 € : https://3dclypse.fr/piece-remplacement-imprimee-3d-comment-commander
- **Preuve** : offres publiées ; volumes non vérifiés. **Canal** : prospection locale (aucun réseau connu : handicap).
- **Capital** : 700 à 1 000 € sans scanner professionnel. **Marge** : élevée par pièce, temps de CAO lourd. **Temps** : 15 h.
- **Risque** : casse entraînant un arrêt ou un accident. **Échec** : compétence CAO mécanique non démontrée.
- **Pourquoi pas déjà bien fait** : service local, peu extensible. **Faire mieux** : bibliothèque numérique des pièces par client. **Voisine** : logiciel de suivi de ces pièces.

### F5. Reproduction à la demande pour particuliers : 46/100
- **Concurrents, prix** : gravit.cc 36,08 € (cas réel livré) ; 3DForge 20 à 80 € de modélisation + dès 15 € ; 3DMatch dès 60 € TTC ; Nasap3D dès 10,80 € ; AtelierFab3D 19 à 69 € ; Fabrishare, petite pièce ~11 € (16/11/2026). Sources : http://gravit.cc/ ; https://3dforge-paris.com/impression-3d-pieces-detachees ; https://3dmatch.fr/pages/impression-3d-sur-mesure ; https://nasap3d.com/impression-3d-particuliers ; https://atelierfab3d.fr/ ; http://fabrishare.com/fr/piece-detachee-impression-3d
- **Capital** 350 à 700 €. **Marge** correcte en matière, mauvaise à l'heure. **Canal** : annonces locales. **Risque / échec** : saturation, chaque commande est unique, rien ne s'accumule. **Mieux** : ne garder les demandes que comme radar pour F3. **Voisine** : F3.

### F6. Consoles rétro remises en état : 54/100
- **Client** : nostalgiques et collectionneurs. Tendance : recherches de jouets 90-2000 multipliées par ~9 sur Whatnot (source intéressée) : https://blog.teamwhatnot.com/france-blog/les-tendances-2027-selon-whatnot (09/11/2026).
- **Prix demandés GameCube** (eBay.fr) : 40 € (NTSC-J), 62,58 €, 92,55 €, 109 € PAL, 199,90 € en boîte.
- **Capital** 500 à 1 000 €. **Marge** ~23 € sur 108 €. **Temps** 10 à 15 h. **Canal** eBay, Leboncoin, live.
- **Risque** : panne sous garantie, prix d'achat en brocante proche du prix de revente (non vérifié). **Échec** : sourcing non extensible. **Pas déjà bien fait** : il l'est, concurrence dense. **Mieux** : fiche de test publiée par numéro de série. **Voisine** : kits de condensateurs et pièces (vus à 4,99 et 7,40 €).

### F7. Adaptateurs et supports 3D pour outillage : 46/100
- **Concurrents** : adaptateurs d'aspiration Festool/Mirka/Makita 7,89 € ; support batterie Parkside 11,90 € (6 vendus, https://www.ebay.fr/itm/277855520562) ; adaptateurs de batterie sur AliExpress et Amazon.
- **Capital** 350 à 500 €, **marge** ~3 à 5 € par pièce, **temps** 10 h. **Canal** eBay.
- **Risque** : adaptateurs de **batterie** = risque d'incendie, à exclure. **Échec** : fichiers gratuits, copie immédiate, prix en baisse. **Pas mieux fait** : valeur trop faible. **Voisine** : rangement d'atelier sur mesure pour artisans.

### F8. Accessoires de cartes à collectionner (supports, présentoirs) : 36/100
- **Client** : collectionneurs, vendeurs en live. **Concurrents** : supports à 3,25 à 6,99 €, lot PETG ×30 à 10,36 € ; porte-clés à 1,67 € (255 vendus).
- **Capital** 350 à 500 €, **marge** quasi nulle après port. **Risque** : marques Pokémon (contrefaçon). **Échec** : surabondance. **Mieux** : présentoirs de comptoir sans marque pour boutiques (non validé). **Voisine** : logiciel d'inventaire pour vendeurs de cartes.

### F9. Fournitures pour vendeurs en live et revendeurs (pochettes, toploaders, emballages) : 38/100
- **Client** : vendeurs Whatnot et Vinted. **Concurrents** : grossistes et Amazon (prix non relevés).
- **Capital** 800 à 1 000 € de stock. **Marge** faible (hypothèse). Vous devenez importateur si achat hors UE (GPSR, REP). **Canal** eBay, direct. **Risque** : invendus. **Échec** : guerre des prix. **Mieux** : kit complet par métier. **Voisine** : outils logiciels pour ces vendeurs.

### F10. Petite marque blanche importée d'Asie : 32/100
- **Capital** : MOQ, échantillons, tests et dossier GPSR dépassent vite 1 000 € (hypothèse). Vous êtes le fabricant au sens du GPSR. Les importations en gros paient droits et TVA normaux ; les envois directs aux clients subissent 3 € + 2 € par catégorie. **Échec** : publicité et avis nécessaires, délai > 60 jours. **Voisine** : constituer des dossiers GPSR pour d'autres vendeurs (service, à traiter par l'agent « services », avec prudence juridique).

## 4. Rejets

| Idée | Raison |
|---|---|
| Dropshipping générique | Exclu par la mission ; 3 € + 2 € par catégorie |
| Palettes de retours | Contenu non maîtrisé, nombreuses arnaques signalées (réseaux sociaux seulement), tri et déchets |
| Friperie en lot sur Vinted Pro | Règles Vinted interdisant le vrac acheté pour revente |
| LEGO au kilo | Vrac demandé 19 à 47 €/kg, tri très chronophage, marge non démontrée |
| Pièces de jeux pour enfants (ex. Docteur Maboul) | 585 vendus à 2,15 € soit ~1 260 € de CA cumulé, et directive jouets |
| Suppression de clapets d'admission BMW (vu à 19,90 €) | Touche à l'homologation et à la dépollution |
| Adaptateurs de batterie | Incendie, responsabilité |
| Cosmétiques, alimentaire, puériculture | Domaines réglementés |

## 5. Les 3 meilleures

1. **F1, pièces train HO (66)** : demande payante visible à la référence, capital bas, risque produit faible, premier paiement possible en 2 à 4 semaines après impression (hypothèse). Limite : petit marché. C'est une tête de pont, pas une entreprise à elle seule.
2. **F2, matériel d'étiquetage d'occasion (64)** : le plus gros euro par vente et aucun équipement de production. Limites : temps linéaire, prix d'achat et prix réellement payés non prouvés.
3. **F3, pièces maison produitisées (62)** : meilleure marge et plus grand potentiel de catalogue. Limites : responsabilité produit, découverte lente des bonnes références.

**Recommandation** : tester F1 et F3 sur le même atelier. Avant d'acheter l'imprimante, faire imprimer 3 références chez un prestataire (30 à 80 €, hypothèse).

### Plan de test (≤ 60 jours, avec l'accord du fondateur avant toute dépense)
1. S1 : choisir 5 références F1 et 2 F3 ; relever 30 jours de ventes chez les concurrents (les compteurs actuels sont cumulés).
2. S2-3 : prototypes, ajustage sur modèle réel, fiche GPSR, IDU emballages.
3. S3-6 : mise en ligne.
4. **Critère de poursuite** : ≥ 15 commandes payées en 30 jours et < 1 retour sur 10. **Arrêt** : < 5 commandes.

Pour F2 : noter les prix **adjugés** de 20 lots avant tout achat ; continuer seulement si le coût rendu est < 40 % du prix de revente constaté.

## 6. Incertitudes principales
- Rythme de vente réel : les quantités eBay sont cumulées, sans date.
- Prix d'annonce ≠ prix payés (F2, F6).
- Coûts de machine, port, emballage, RC produit : non vérifiés.
- Exclusion « modèle de collection » de la directive jouets et portée du PPWR : à confirmer sur les textes.
- Compétence de modélisation 3D du fondateur : inconnue, décisive pour F1, F3, F4.
