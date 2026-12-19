# 08 - Scribe IA pour professions libérales de santé (France)

Date : 2026-12-19. Niveau de confiance : F = fort (source officielle lue), M = moyen (source secondaire / extrait de recherche), H = hypothèse (non sourcée, à tester).
Limites d'accès de cette recherche : drees.solidarites-sante.gouv.fr, cnil.fr, ordremk.fr, esante.gouv.fr, macsf.fr, physitrack.com, sacra.com, servicesalapersonne.gouv.fr = non résolus (réseau bloqué) ; legifrance.gouv.fr et indiehackers.com = HTTP 403 ; insee.fr = pages non récupérables en lecture directe. Les chiffres viennent donc des extraits de moteur de recherche, pas de lecture des tableaux. À re-vérifier une fois ces domaines autorisés.

## 1. Client précis et douleur
- Cible recommandée : orthophoniste libéral(e) (cabinet seul ou 2-3 praticiens). Seconde cible : kinésithérapeute libéral.
- Douleur chiffrée :
  - Kinés : un éditeur (Physitrack) avance 49 % du temps de travail en tâches administratives ; un autre (Physiotutors) 10-12 h/semaine de paperasse. Les deux vendent du logiciel : biais. Confiance M-faible. Citation de praticiens : non trouvé.
  - Orthophonistes : 1,7 million de bilans par an (+9,3 % depuis 2022), dont 600 000 en AMO 34 (MACSF/CNAM, "chiffres clés 2025", via extrait de recherche, M). Chaque bilan débouche sur un compte rendu écrit. Temps de rédaction par bilan : non trouvé (H : 30-60 min).
  - Citations réelles (forums, Reddit) : non trouvé.
- Qui paie déjà : kinés/orthos paient des logiciels de cabinet (gestion, facturation) ; des scribes existent à 7-70 EUR HT/mois (voir 4).

## 2. Taille bottom-up
| Profession | Effectif | Libéral | Source | Conf. |
|---|---|---|---|---|
| Kinés | 111 400 en activité (1/1/2026) ; 104 200 en 2024 | plus de 8 sur 10 exclusivement libéral, soit environ 90 000 | DREES via extrait de recherche | M |
| Orthophonistes | 25 348 (Adeli 2024) | 19 585 libéral exclusif (autre source : environ 21 000 au total, 85 % libéral) | INSEE/DREES, MACSF | M |
| Pédicures-podologues | 14 600 (1/1/2026) | 97 % libéral, environ 14 200 | DREES | M |
| Infirmiers | 565 553 au total (1/3/2025) | part libérale non vérifiée (H : 130 000) | Ordre infirmier via santementale.fr | M / H |
| Ostéopathes | non trouvé (pas d'Ordre, pas de source officielle lue) | - | - | - |
| Vétérinaires | non trouvé ; +13,9 % d'inscrits 2019-2023 (Ordre) | - | veterinaire.fr via Sénat | M |
- Calcul SAM réaliste orthophonistes : 19 585 libéraux x 40 % équipés d'un outil de dictée/IA potentiel (H) = environ 7 800 ; à 30 EUR/mois = 2,8 M EUR/an. Capture à 3 ans : 3-5 % du SAM = 230-390 clients = 83-140 k EUR ARR (H).
- Kinés : 90 000 x 30 EUR x 12 = 32 M EUR de plafond théorique (marché très contesté, voir 4).
- Segment le moins servi (hypothèse, à confirmer par audit de 20 sites) : orthophonistes et podologues. Les éditeurs trouvés ciblent médecins et kinés (Heidi a un modèle kiné France, KinéScribe est kiné). Pour ortho/podo : aucun scribe dédié trouvé en une recherche, ce qui ne prouve pas l'absence.

## 3. Offre, prix, unit economics
- Offre : dictée ou saisie de notes brutes, puis bilan/compte rendu/courrier au médecin prescripteur au format de la profession (trames par type de bilan, tests normalisés), export Word/PDF.
- Prix proposé : 29-39 EUR HT/mois ; offre annuelle 290 EUR. Ancres : Loquii dès 7 EUR HT (paiement unique selon La Fabrique du Net, M), Nabla 69 EUR/mois (Quotidien du Médecin, M), Heidi 70 EUR HT/mois et version gratuite (M), Freed 99 USD/mois aux USA (Sacra, M).
- Coût variable : transcription + LLM = 1-3 EUR/client/mois (H). Marge brute visée 90 %.
- Churn typique SaaS TPE santé : 2-4 %/mois (H, non sourcé). CAC : démarchage direct + communautés = 0 EUR cash mais 2-4 h par client (H) ; publicité = 80-200 EUR (H).
- Point mort : 150 EUR de coûts fixes/mois (hébergement HDS + outils) = 5 clients.

## 4. Concurrence et faiblesses
- Heidi (Royaume-Uni, hébergement HDS en Europe, modèles kiné France, dès 70 EUR HT, offre gratuite) ; Loquii (hébergement HDS chez Clever Cloud Paris, dès 7 EUR HT, données supprimées en fin de session) ; Nabla (69 EUR/mois) ; Tandem Health (serveurs HDS Europe) ; KinéScribe (spécialisé kiné, prix non trouvé). Sources : La Fabrique du Net, Capterra, Physitrack (extraits, M).
- Tendance mondiale : Sacra écrit que le scribe IA se banalise et devient une fonction gratuite incluse (Doximity gratuit pour cliniciens américains, OpenEvidence). TrustMRR : aucune fiche de scribe avec MRR exploitable (le seul résultat, MedReport AI, affiche 5,99 USD de MRR). Survie : biais, les échecs ne sont pas listés.
- Faiblesses exploitables (H) : trames génériques non adaptées aux bilans orthophoniques normés, pas d'intégration aux logiciels de cabinet français, prix en dollars, pas de service client en français.
- Le gros risque : les éditeurs de logiciels de cabinet (kiné, ortho) ajoutent un scribe natif.

## 5. Acquisition
- Canaux : groupes Facebook et LinkedIn de la profession, syndicats et URPS, congrès, organismes de formation continue (DPC), démo gratuite de 15 min, parrainage (1 mois offert).
- 10 cibles/communautés à rejoindre (noms de groupes à vérifier, non confirmés) : 1) FNO (Fédération nationale des orthophonistes) ; 2) syndicats régionaux d'orthophonistes ; 3) groupes Facebook "Orthophonistes libéraux" ; 4) FFMKR (kinés) ; 5) groupes Facebook "Kinés libéraux" ; 6) URPS orthophonistes/kinés de 3 régions ; 7) écoles d'orthophonie (jeunes installés, 4-5 ans d'activité) ; 8) ordre des pédicures-podologues et syndicat FFPP ; 9) organismes de formation continue orthophonie ; 10) forums de cabinets de groupe / maisons de santé (MSP).
- Mise en avant : économie de temps mesurée en minutes par bilan, avec démonstration sur une dictée fictive.

## 6. Cadre légal
- HDS (code de la santé publique L.1111-8) : l'hébergement de données de santé à caractère personnel sur support numérique pour un tiers doit passer par un hébergeur certifié HDS (ANS : 411 hébergeurs certifiés en mai 2026). Source : esante.gouv.fr via extraits (M). Texte consolidé non lu (Légifrance 403).
- Si tu es éditeur et fournis le service au praticien, tu es sous-traitant RGPD du praticien (responsable de traitement). Hypothèse de travail à valider par un juriste : tout stockage ou traitement de contenu clinique sur tes serveurs ou ceux de ton LLM doit être chez un hébergeur HDS (Clever Cloud, Scaleway, OVHcloud ont des offres HDS à vérifier) ; un LLM non HDS (API grand public) est exclu pour des données identifiantes.
- Ce qu'un étudiant peut faire sans HDS (H, à faire valider) :
  1. Produit "zéro donnée patient" : le praticien dicte/colle des notes sans nom, âge exact ni date, l'outil renvoie un texte avec un champ à compléter en local dans le navigateur. Réserve : un compte rendu clinique détaillé peut rester une donnée de santé si la personne est ré-identifiable (RGPD considérant 26). Anonymisation réelle exigeante (CNIL, non lu ici).
  2. Génération de trames/modèles de bilans, banques de formulations, courriers types : aucune donnée de patient.
  3. Traitement 100 % local (modèle sur le poste, Whisper en local) : aucune donnée ne quitte l'appareil, donc pas d'hébergement par toi.
  4. Version cloud pour données identifiantes : seulement sur hébergeur HDS + contrat de sous-traitance (art. 28 RGPD) + analyse d'impact (AIPD).
- Déontologie : le praticien reste responsable du contenu signé ; un scribe doit être relu (MACSF a publié des bonnes pratiques sur les assistants IA en consultation, non lu). Information du patient avant enregistrement audio.
- Règlement IA européen et dispositifs médicaux : une génération de compte rendu sans fonction diagnostique devrait rester hors dispositif médical (H, à valider).
- Statut : micro-entreprise suffit au départ ; assurance RC pro cyber conseillée.

## 7. Trajectoire (H, fourchettes à recaler après le test)
| Horizon | Clients payants | MRR | Hypothèse |
|---|---|---|---|
| 6 mois | 10-40 | 300-1 400 EUR | niche ortho, démo directe |
| 12 mois | 40-150 | 1 400-5 000 EUR | bouche-à-oreille, partenariat |
| 36 mois | 150-500 | 5-17 k EUR/mois | si pas de concurrent natif |
Scénario défavorable : 0-10 clients (prix tiré à 7 EUR par Loquii et gratuité de Heidi).

## 8. Barrière et délai avant saturation
- Barrière faible côté technique (LLM accessibles à tous). Barrière possible : trames normées par spécialité, intégrations aux logiciels de cabinet, confiance et réseau de prescripteurs.
- Délai avant saturation : kiné déjà occupé (Heidi, Loquii, KinéScribe). Orthophonie : 12-18 mois probables (H). Risque de fonction gratuite native dans les logiciels de cabinet à 24 mois.

## 9. Plan 90 jours
| Semaine | Action | Budget |
|---|---|---|
| 1 | 15 entretiens (5 ortho, 5 kiné, 5 podo) ; audit des offres existantes | 0 |
| 2 | Collecte de 10 bilans types anonymes fournis par les praticiens ; page d'attente | 20 EUR domaine |
| 3 | Prototype "notes sans identité vers compte rendu", exécution locale ou sans donnée | 30 EUR API |
| 4 | 5 praticiens testent ; chronométrage | 0 |
| 5-6 | Pré-ventes à 29 EUR/mois, objectif 5 | 0 |
| 7 | Consultation juriste/DPO (1 h) sur HDS | 100-150 EUR |
| 8-9 | Si 5 pré-ventes : version cloud HDS (Clever Cloud) | 50-100 EUR/mois |
| 10-11 | Démarchage 100 cabinets | 100 EUR (publicité test) |
| 12 | Revue des critères d'arrêt | 0 |
Total : 300-450 EUR.

## 10. Critères d'arrêt
- Moins de 3 praticiens sur 15 prêts à payer 20 EUR/mois à la semaine 6.
- Gain mesuré inférieur à 10 minutes par compte rendu.
- Moins de 10 clients payants à 6 mois ou MRR inférieur à 300 EUR.
- Avis juridique : HDS obligatoire et coût supérieur à 200 EUR/mois non amorti avant 30 clients.
- Churn supérieur à 8 %/mois sur 3 mois.

## 11. Ce qui doit être vrai et test rapide
- Doit être vrai : la rédaction des bilans prend plus de 30 min ; aucun scribe adapté ortho/podo ; le positionnement sans donnée identifiante est juridiquement sûr ; ils paieront plus de 20 EUR alors que des offres gratuites ou à 7 EUR existent.
- Ce qui changerait la conclusion : un éditeur de logiciel de cabinet lance un scribe natif ; avis juridique défavorable ; Heidi lance des modèles ortho en français.
- Test (moins de 2 semaines, moins de 100 EUR) : poster dans 3 groupes d'orthophonistes un exemple avant/après et une page "liste d'attente à 29 EUR/mois" ; seuil de réussite : 30 inscriptions et 5 acomptes/engagements.
