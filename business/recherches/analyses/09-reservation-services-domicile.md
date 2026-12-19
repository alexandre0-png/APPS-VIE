# 09 - Réservation et marketing pour services à domicile (France)

Date : 2026-12-19. Confiance : F = source officielle lue, M = extrait de recherche / source secondaire, H = hypothèse.
Limites d'accès : servicesalapersonne.gouv.fr, drees, sacra bloqués ; economie.gouv.fr et indiehackers.com = 403 ; insee.fr non récupérable en direct. Les chiffres INSEE/DGE viennent d'extraits de moteur de recherche. Aucune citation réelle de forum trouvée.

## 1. Client précis et douleur
- Cible recommandée : micro-entrepreneur ou TPE de services à la personne (ménage, jardinage, petits bricolages) travaillant chez des particuliers, 1-5 intervenants. Seconde cible : toiletteurs canins.
- Douleur (H, à tester) : prise de rendez-vous par téléphone et SMS pendant les interventions, devis/factures à la main, attestations fiscales annuelles, suivi du crédit d'impôt de 50 %, relances d'impayés, absence d'avis Google.
- Temps passé : non trouvé (H : 4-6 h/semaine d'administratif).
- Qui paie déjà : ils paient des plateformes par commission (type Yoopala/Frizbiz/Helpling, taux non vérifiés) ; et des logiciels de gestion (voir 4).
- Citations : non trouvé.

## 2. Taille bottom-up
- Auto-entrepreneurs en France : 2,971 millions "administrativement actifs" fin juin 2024, +221 000 sur un an (Urssaf via Bpifrance Création, M). Urssaf : 4,94 millions de travailleurs indépendants fin 2025 (Journal des Entreprises, M).
- Services à la personne : en 2022, 46 % des dépenses déclarées pour crédit d'impôt portaient sur le ménage, 27 % sur l'assistance aux personnes dépendantes, 14 % sur le jardinage (DGE/DGE-SAP, M). Un document cite environ 17 000 prestataires, dont plus de 20 % de micro-entrepreneurs : périmètre flou, ne pas utiliser (M-faible).
- Nombre de micro-entrepreneurs ménage/jardinage/bricolage : non trouvé. Calcul de travail (H) : 150 000 micro-entrepreneurs SAP actifs x 15 % ciblables (ont plus de 10 clients récurrents, accessibles en ligne) = 22 500 x 19 EUR/mois x 12 = 5,1 M EUR/an de SAM. Capture à 3 ans 2-3 % = 450-675 clients, 100-155 k EUR ARR (H).
- Toiletteurs canins : environ 7 000 en France (Bpifrance Création, M) ; 7 000 x 25 EUR x 12 = 2,1 M EUR de plafond théorique, à 5 % de capture = 105 k EUR/an.
- Déménageurs, dépanneurs/serruriers, photographes, coachs sportifs : effectifs non trouvés (pistes : codes NAF 4942Z déménagement, 9604Z, 9313Z, 7420Z, 8551Z via Sirene/INSEE). Un site secondaire cite 1 219 déménageurs, millésime inconnu (M-faible).

## 3. Offre, prix, unit economics
- Offre : page de réservation avec lien personnel, agenda, SMS de rappel, devis/facture, attestation fiscale annuelle automatique (crédit d'impôt 50 %), demande d'avis Google après intervention, module "avance immédiate" (paiement net du crédit d'impôt via Urssaf, à vérifier la faisabilité technique et l'accès API).
- Prix : 14-24 EUR/mois, essai gratuit de 30 jours, SMS en option au coût.
- Ancres : Jobber dès 29-39 USD/mois ; Housecall Pro 79-329 USD/mois ; ZenMaid dès 9 USD/mois (Appvizer) ; LawnPro dès 39 USD ; Koalendar gratuit pour indépendants (Capterra, Appvizer, comparatifs, M). Prix des solutions françaises Accès SAP : non trouvé.
- Churn : micro-entrepreneurs à forte mortalité (activité arrêtée dans l'année) : 5-8 %/mois (H). CAC cible inférieur à 40 EUR. Durée de vie 12-18 mois, LTV = 19 x 14 x 0,9 = environ 240 EUR (H).
- Coûts SMS élevés signalés par les avis (Groomsoft, Pawfinity) : facturer les SMS au prix coûtant + marge.

## 4. Concurrence et faiblesses
- Génériques : Koalendar (gratuit), Calendly, Google Agenda, Planity (beauté).
- Spécialisés services à domicile : Jobber, Housecall Pro, ZenMaid, Zenbooker, LawnPro (anglo-saxons, USD, pas de crédit d'impôt français ni de facture conforme française) ; Accès SAP (devis, factures, espace client, pour les pros de la SAP), MioCommerce (Capterra).
- Toiletage : Groomsoft, Petlinx, Pawfinity, DaySmart Pet (Capterra) ; guide français Comdewouf (octobre 2026). Déménagement : Demapp (dès 25 EUR/mois), Elromco, Tinkerer, Parc (appvizer, M) ; un avis signale un outil d'estimation imprécis.
- Coachs : Koalendar, Anolla, Mindbody, TrainMe (M).
- Faiblesse exploitable (H) : aucun outil trouvé qui combine réservation simple en français, attestation fiscale et avance immédiate à moins de 25 EUR. À vérifier en testant Accès SAP et MioCommerce.

## 5. Acquisition
- Canaux : recherche Google locale ("logiciel auto-entrepreneur ménage"), vidéos YouTube de tutoriels (déclaration Urssaf, attestation fiscale), groupes Facebook de micro-entrepreneurs, prescripteurs (comptables en ligne, banques pro, CAE, couveuses), CCI/CMA.
- 10 cibles/communautés (à vérifier) : 1) groupes Facebook "Auto-entrepreneur ménage / aide à domicile" ; 2) groupes "Jardiniers paysagistes auto-entrepreneurs" ; 3) groupes "Toiletteurs canins" ; 4) FEPEM, FESP et Fédésap ; 5) CAE (Coopaname, Oxalis) ; 6) CMA locales (ateliers numérique) ; 7) forum "Auto-entrepreneur" de Legalstart / Indy ; 8) formations de toilettage ; 9) groupes de déménageurs indépendants ; 10) forums de coachs sportifs indépendants. Premier mois : contacts directs de 100 pros via Google Maps/Pages Jaunes (démarchage B2B légal, droit d'opposition respecté).

## 6. Cadre légal
- HDS : non applicable (aucune donnée de santé) ; attention aux services pour personnes dépendantes ou aux notes sur l'état de santé du client : exclus du périmètre au départ.
- RGPD : données de contact et adresse (domicile) des clients de l'artisan. Tu es sous-traitant ; registre, contrat de sous-traitance, hébergement UE, info des clients finaux, conservation limitée (CNIL, non lu).
- Services à la personne : certaines activités (garde d'enfants, assistance aux personnes âgées/dépendantes) exigent agrément ou autorisation ; le ménage, jardinage et bricolage relèvent de la déclaration. Ne pas proposer d'attestation fiscale pour une activité non éligible (risque de responsabilité). À vérifier sur service-public.fr.
- Facturation électronique : la réforme (réception obligatoire, émission progressive) à suivre pour les micro-entreprises (calendrier non vérifié ici) ; opportunité de se mettre en conformité.
- Paiements : si encaissement via Stripe, pas besoin d'agrément en tant que simple intégrateur.

## 7. Trajectoire (H)
| Horizon | Clients payants | MRR |
|---|---|---|
| 6 mois | 20-80 | 300-1 500 EUR |
| 12 mois | 80-250 | 1 500-5 000 EUR |
| 36 mois | 300-900 | 5-17 k EUR |
Défavorable : 0-15 clients si Koalendar gratuit suffit.

## 8. Barrière et délai avant saturation
- Barrière : conformité française (attestation fiscale, avance immédiate, facturation), contenu SEO local, réseau de prescripteurs. Barrière faible côté technique.
- Saturation : marché fragmenté, concurrents étrangers peu localisés ; 18-24 mois avant qu'un acteur (Indy, Shine, Qonto, Accès SAP) ajoute la fonction (H).

## 9. Plan 90 jours
| Semaine | Action | Budget |
|---|---|---|
| 1 | 15 appels à pros (ménage, jardinage, toiletage) ; test de 3 concurrents | 0 |
| 2 | Page + liste d'attente + 3 vidéos tutoriel | 20 EUR |
| 3-4 | MVP : lien de réservation, rappels e-mail, facture, attestation fiscale PDF | 30 EUR |
| 5 | 10 bêta-testeurs gratuits | 0 |
| 6-7 | Prix à 15 EUR/mois, SMS | 50 EUR |
| 8-9 | SEO local (10 pages métier x ville), vidéos | 0-50 EUR |
| 10-11 | Démarchage 200 pros | 100 EUR |
| 12 | Revue | 0 |
Total : 250-350 EUR.

## 10. Critères d'arrêt
- Moins de 5 pros sur 15 qui disent qu'ils paieraient 15 EUR/mois.
- Moins de 10 payants à 4 mois ; CAC supérieur à 80 EUR ; churn supérieur à 10 %/mois ; MRR inférieur à 300 EUR à 6 mois.
- Impossible d'obtenir l'accès à l'avance immédiate (alors rester sur attestation fiscale) et aucun attrait pour l'attestation seule.

## 11. Ce qui doit être vrai et test rapide
- Doit être vrai : les pros font l'administratif à la main ; le crédit d'impôt et l'attestation sont une vraie douleur ; Koalendar gratuit et Accès SAP ne couvrent pas le besoin ; la clientèle est joignable à faible coût.
- Changerait la conclusion : Accès SAP ou un acteur bancaire offre l'attestation gratuitement ; l'avance immédiate verrouillée aux grands acteurs.
- Test (moins de 2 semaines, moins de 60 EUR) : 3 pages de destination par métier (ménage, jardinage, toiletage), 40 EUR de publicité locale ou posts en groupe, mesure du taux d'inscription liste d'attente ; seuil : 25 inscriptions et 5 engagements à 15 EUR/mois.
