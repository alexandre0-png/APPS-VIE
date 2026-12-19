# 03 - Aide à la réponse aux marchés publics pour TPE d'un métier précis (IA)

Date de l'analyse : 2026-12-19. Légende confiance : H = source primaire/officielle lue ; M = source secondaire ou extrait de recherche non recoupé ; B = hypothèse ou mémoire, à vérifier.
Limites de cette recherche : domaines inaccessibles depuis la session (lafabriquedunet.fr, kolonell.com, leto.legal, boamp-datadila.opendatasoft.com) ; aucun compte Trustmrr/IndieHackers consulté ; PDF OECP non lu en entier (seulement des extraits via moteur de recherche).

## 1. Client précis et douleur
- Cible : TPE de 2 à 20 salariés d'un seul métier (ex. nettoyage de locaux, peinture/second oeuvre, espaces verts). Le dirigeant est sur le chantier, a rarement un commercial ou un assistant, et rédige le dossier le soir.
- Douleur : DCE à lire (RC, CCAP, CCTP), pièces administratives (DUME, DC1/DC2 remplacés, attestations), mémoire technique personnalisé (un mémoire générique est une cause de rejet, source marche-public.fr, M), délai court, aucune indemnisation si perdu (questions écrites Assemblée, 2013, ancien, M).
- Chiffres du marché public (OECP, recensement 2024 publié mars 2026) : 223 383 marchés > 40 000 EUR HT, 233,3 Md EUR ; PME = 60 % des marchés en nombre mais 25 % en montant ; secteur local : 63 % des marchés attribués à des PME ; travaux = 49 % des marchés locaux en nombre (weka.fr, seban-associes.avocat.fr, economie.gouv.fr/daj ; confiance M, périmètres divergents entre articles, 41 % vs 60 % trouvés pour la part PME). Les marchés < 40 000 EUR (où les TPE sont le plus présentes) ne sont PAS dans ce recensement.
- Taux de TPE qui répondent : AUCUN chiffre récent trouvé. Ne pas inventer. À mesurer (voir test).
- Nombre d'avis BOAMP par métier : non obtenu (API boamp bloquée par le proxy). Source à interroger : data.gouv.fr/datasets/boamp et API BOAMP (JSON/CSV, mise à jour 2 fois par jour, H pour l'existence, source data.gouv.fr). Filtrer par code CPV (ex. 90910000 nettoyage, 45440000 peinture) et compter sur 12 mois : c'est la première tâche de la semaine 1 (gratuit).
- Qui paie déjà : (a) agences/consultants (tarifs non trouvés, aucun grille publique : M) ; (b) freelances Comeup (prix en USD, pas de grille standard, M) ; (c) logiciels : Mon mémoire BTP (cible 2-20 salariés, plan gratuit existe, M), Gonao (à l'unité sans abonnement, prix sur devis, M), Nextend.ai (crédits, 5 000/mois pour 4 à 10 AO, M), Palmio, Tengo, Olra (sur devis/non trouvés). Source : recherche web 2026-12-19, extraits lafabriquedunet/comparateurs.

## 2. Taille de marché bottom-up (hypothèses explicites)
- Méthode : TPE actives en marchés publics dans UN métier x taux de recours à une aide x prix annuel.
- Exemple nettoyage (valeurs B, à remplacer par le comptage BOAMP/DECP) : 3 000 entreprises répondent au moins 1 fois/an dans le métier ; 10 % paient une aide ; 700 EUR/an en moyenne (4 dossiers à ~175 EUR ou abonnement 59 EUR/mois) -> 3 000 x 10 % x 700 = 210 000 EUR/an sur un métier. Un seul métier est donc petit ; il faut 4 à 6 métiers pour atteindre 1 M EUR de marché adressable. Conclusion : marché de niche, viable pour 1 personne (objectif 30 à 60 k EUR/an), pas pour un fonds de capital-risque.
- Confiance : B (toutes les entrées sont des hypothèses).

## 3. Offre, prix et unit economics
- Offre recommandée au départ : SERVICE, pas SaaS. "Dossier prêt à signer en 48 h" : analyse du DCE, liste des pièces, pré-remplissage DUME, mémoire technique personnalisé à partir d'une bibliothèque de vos références, relecture humaine, checklist de conformité. Le client relit et signe.
- Prix de test (B) : 190 EUR HT dossier simple (< 90 k EUR), 390 EUR dossier complet, option "paiement au succès" 1 % du marché (gain majoré). Alternative abonnement 79 EUR/mois (veille CPV + 1 dossier).
- Coût variable (B) : LLM 2 à 10 EUR/dossier ; temps humain 1 à 2 h après rodage = coût de revient réel. A 390 EUR et 2 h, vous gagnez ~190 EUR/h brut, mais 3 h au début.
- Marge brute service ~ 90 % hors temps ; SaaS 85 % mais acquisition dure.
- Alternatives réelles : outil gratuit Mon mémoire BTP, freelances Comeup, agence. Votre comparaison doit être le temps du dirigeant (3 à 10 h/dossier, B) + risque de rejet.
- Point d'attention : un article cité (Kolonell, 2026, M) donne 15 000 à 35 000 EUR de mise en place d'un assistant sur mesure : cela indique que les PME/ETI paient cher, mais pas les TPE.

## 4. Concurrence et faiblesses
- Nombreux : Gonao, Palmio, Mon mémoire BTP, Tengo, Nextend.ai, Olra, Tensoria (sur mesure), Kolonell, plus agences et freelances. Le segment "mémoire technique par IA" est DÉJÀ encombré en 2026 (M).
- Faiblesses probables (B, à valider en 10 entretiens) : outils génériques tous métiers ; mémoire "à la chaîne" ; peu de référentiel métier (normes, certifications, plans de charge) ; support humain faible ; risque d'invention (un article cite invention, clause du RC ignorée, données exposées, M).
- Votre créneau : un métier unique, avec bibliothèque de formulations gagnantes et critères de notation propres à ce métier (clauses sociales, développement durable, planning), et humain dans la boucle.

## 5. Acquisition
- Canaux : (1) prospection directe sur des entreprises qui ont DÉJÀ gagné/répondu (DECP, open data : titulaires de marchés < 5 M EUR de CA) ; (2) fédérations professionnelles locales (CAPEB, FFB, FEP pour la propreté) - ouvrir par un mail et un webinaire gratuit "3 erreurs qui font rejeter votre mémoire" ; (3) LinkedIn ciblé gérants ; (4) SEO sur "mémoire technique nettoyage" (concurrents : marche-public.fr, Comeup).
- Où trouver 10 cibles : DECP/data.gouv.fr (titulaires récurrents), annuaires CCI, Pappers (SIREN, effectifs), résultats BOAMP "avis d'attribution" avec filtre CPV et montant. Je ne fournis pas de noms d'entreprises : je n'ai pas vérifié individuellement ; la liste se génère en 1 h par script (SIREN, effectif 2-20, titulaire d'au moins 1 marché).
- Open data : BOAMP (API/CSV, H via data.gouv.fr), DECP, TED. Vous pouvez construire une veille gratuite quotidienne par CPV : c'est votre produit d'appel.

## 6. Cadre légal et responsabilité
- L'entreprise candidate signe et engage sa responsabilité : fausse déclaration sur l'honneur = exclusion possible. Vous ne signez rien ; contrat avec clause "le client vérifie et valide chaque pièce ; obligation de moyens". (B pour le détail, vérifier sur service-public.fr/legifrance.gouv.fr : Code de la commande publique, art. L2141-x sur exclusions ; domaines autorisés mais non consultés ici.)
- Conseil juridique : la consultation juridique à titre habituel est encadrée (loi 71-1130) ; vous restez sur de la rédaction/administratif, pas d'avis juridique sur le contentieux (B, mémoire, à faire valider).
- RGPD : DCE contient peu de données personnelles, mais les références clients, CV de salariés et attestations en contiennent : DPA, hébergement UE, pas d'entraînement sur les données clients. Confiance B.
- Assurance RC pro recommandée (devis ~ 150 à 400 EUR/an, B).
- Statut : micro-entreprise suffisante au départ ; ACRE / statut étudiant-entrepreneur (PEPITE) à vérifier.

## 7. Trajectoire 3 ans (hypothèses B)
- 6 mois : service en 1 métier, 5 à 15 clients, 1 500 à 4 000 EUR de CA cumulé ; outil interne de génération de mémoire et veille.
- 12 mois : 25 à 60 clients récurrents, 800 à 2 500 EUR/mois ; 2e métier ; premiers abonnements veille.
- 36 mois : 150 à 400 clients, 8 à 25 k EUR/mois ; produit semi-automatisé multi-métiers ; fourchette large car aucune donnée de conversion.
- Passage service -> produit : quand le même type de mémoire est produit 20 fois avec <30 min d'humain.

## 8. Barrière et délai avant saturation
- Barrière faible côté technique (n'importe qui branche un LLM). Barrières possibles : bibliothèque de réponses gagnantes par métier (rien ne prouve encore qu'elles gagnent : à mesurer via taux de succès), relation de confiance avec fédérations, historique de résultats de clients.
- Saturation : déjà en cours au niveau générique (au moins 7 acteurs trouvés). Fenêtre pour un acteur ultra-niche : 12 à 24 mois (B).

## 9. Plan 90 jours (budget total visé < 400 EUR)
- S1 : comptage BOAMP/DECP par CPV (0 EUR), choisir 1 métier. S2 : 10 appels/entretiens de TPE du métier (0 EUR). S3 : fabriquer 1 dossier complet "témoin" sur un AO réel clos (0 EUR) ; site 1 page (domaine 12 EUR). S4 : webinaire/mail à 150 cibles (0-30 EUR outils). S5-6 : 3 premiers dossiers à prix réduit (100 EUR). S7-8 : mesurer temps réel, ajuster prix ; RC pro devis (150 EUR). S9-10 : demander un témoignage/résultat, publier 3 études de cas. S11-12 : décider : 2e métier ou abonnement veille. Budget : domaine 12, outils/LLM 60, assurance 150, divers 100 = ~320 EUR.

## 10. Critères d'arrêt chiffrés
- Fin S4 : moins de 10 entretiens obtenus sur 150 contacts, ou moins de 3 TPE disant qu'elles paieraient 190 EUR -> stop ou changer de métier.
- Fin S8 : moins de 3 dossiers payés -> stop.
- Fin S12 : < 1 000 EUR de CA cumulé ou temps humain > 5 h/dossier -> stop. Aucun client gagnant un marché après 10 dossiers -> revoir la qualité (la valeur réelle est dans le taux de succès).

## 11. Ce qui doit être vrai et test rapide
- Vrai : (a) assez d'AO dans le métier choisi (> 300 avis/an en France avec TPE éligibles) ; (b) les TPE ne répondent PAS déjà avec un outil gratuit ; (c) elles paient > 150 EUR ; (d) le mémoire IA relu ne perd pas d'AO.
- Test < 2 semaines, < 100 EUR : compter les avis par CPV, contacter 100 titulaires de marchés par mail/LinkedIn avec une offre "je prépare gratuitement votre dossier pour 1 AO en cours, vous payez 190 EUR si vous déposez". Succès = 3 acceptations payantes.
- Ce qui change la conclusion : une enquête OECP/CCI donnant un taux de réponse des TPE > 20 % renforce ; un concurrent gratuit solide dans votre métier (Mon mémoire BTP) tue le prix.

Verdict : TESTER PETIT (service ultra-niche). Raison : demande réelle (marchés publics 233 Md EUR) mais segment outillé par au moins 7 acteurs ; seule voie : un métier, service humain + IA, preuve par taux de succès.

## Sources
- https://www.economie.gouv.fr/daj/oecp-recensement-economique-commande-publique (recensement OECP, consulté via recherche 2026-12-19, M)
- https://www.weka.fr/actualite/?p=212163 (résultats 2024, M)
- https://www.seban-associes.avocat.fr/panorama-de-la-commande-publique-les-chiffres-de-2024/ (M)
- https://www.data.gouv.fr/datasets/boamp (API BOAMP, H)
- https://www.marche-public.fr/Marches-publics/Definitions/Entrees/Memoire-technique.htm (M)
- https://comeup.com/fr/service/570287/rediger-votre-memoire-technique-sur-mesure-pour-vos-marches-du-batiment (M)
- https://www.lafabriquedunet.fr/logiciels/gestion/appels-d-offres-et-marches-publics (liste d'outils, extrait seulement, M)
- https://kolonell.com/fr/blog/ia-redaction-memoire-technique-appels-offres-entreprise-btp-paris-cout-2026 (extrait, éditeur concerné, M)
- https://questions.assemblee-nationale.fr/dyn/14/questions/QANR5L14QE17395.pdf (2013, ancien)
