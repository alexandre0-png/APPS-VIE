# 06 - PV et comptes rendus de CSE / copropriétés / AG par IA, hébergement en France

Date : 2026-12-19. Confiance : H = source officielle lue ; M = secondaire/extrait ; B = hypothèse.
Limites : leto.legal (arrêt de cassation 2026), notta, plusieurs sites bloqués ou non lus en entier ; cnil.fr, legifrance, service-public non consultés directement (seulement via résultats de recherche) ; Otter/Fireflies non recherchés (pas de prix).

## 1. Client précis et douleur
- Segment A : secrétaire de CSE (salarié élu, pas juriste) d'entreprises de 50 à 500 salariés. Obligation : les délibérations sont consignées dans un PV établi par le secrétaire, délai par défaut 15 jours après la réunion (R2315-25), 3 jours pour PSE, 1 jour en redressement/liquidation ; PV soumis à approbation à la réunion suivante (code.travail.gouv.fr L2315-34, H/M).
- Segment B : syndic bénévole de copropriété (1 copro sur 10 serait gérée par un syndic non professionnel, ~34 000 syndics bénévoles immatriculés, SYNBIOSE mai 2025, estimation M). Les syndics professionnels rédigent déjà le PV d'AG avec leurs logiciels.
- Nombre de CSE : AUCUN effectif absolu trouvé. Pourcentage : 37,2 % des entreprises de 10 salariés et plus (privé non agricole) ont au moins une instance élue en 2024 (Dares Résultats n°43 d'après Editions Tissot, M, non vérifié à la source). Besoin d'un croisement avec INSEE SIDE (nombre d'entreprises 10 salariés+, tableau insee.fr/fr/statistiques/8655084, à télécharger).
- Copropriétés : environ 578 000 immatriculées au RNIC (ministère de la Transition écologique, M, date non précisée).
- Qui paie déjà : Noota (outil français) Pro 19 EUR/utilisateur/mois en annuel, 29 EUR en mensuel (noota.io/fr/tarifs, 2026-12, M). Les outils génériques de transcription coûtent donc ~20 EUR/mois : plafond de prix psychologique.

## 2. Taille de marché bottom-up
- Hypothèses B : entreprises 10+ salariés ~ 280 000 (à vérifier SIDE) x 37 % ~ 100 000 entreprises avec instance ; dont 50+ salariés ~ 40 000 (B) où la fonction de secrétaire est lourde. Si 5 % paient un outil dédié à 25 EUR/mois = 2 000 x 300 = 600 k EUR/an. Copros bénévoles : 34 000 x 5 % x 15 EUR/mois x 12 = 300 k EUR/an. Total ~ 0,9 M EUR/an en revenus adressables théoriques, avant concurrence. Confiance B.
- Conclusion : petit marché si vendu au prix d'un outil de transcription.

## 3. Offre, prix, unit economics
- Offre : audio ou notes -> PV conforme (ordre du jour, résolutions, votes, formules juridiques), exportable, hébergé UE. Prix B : 15 EUR/mois secrétaire CSE ou 6 EUR/PV ; 120 EUR/an copro bénévole.
- Coût variable : transcription (Whisper hébergé UE ~ 0,3 à 1 EUR/h audio, B) + LLM ~ 0,5 EUR/PV. Marge ~ 85 % ; mais hébergement UE souverain (OVH/Scaleway) a un coût fixe 50 à 150 EUR/mois (B).
- Alternatives : Noota (19-29 EUR), Otter, Fireflies (prix non vérifiés), et surtout Word + secrétaire qui le fait gratuitement.

## 4. Concurrence et faiblesses
- Noota (français), Notta, Otter, Fireflies, Teams/Zoom/Meet avec résumés IA intégrés (gratuit pour beaucoup d'entreprises déjà abonnées). Logiciels CSE (budget CSE) et logiciels de syndic (Septeo, etc.) intègrent aussi le PV (B).
- Faiblesse exploitable : les outils génériques ne produisent pas un PV de CSE respectant la forme et le vocabulaire légal ; mais cet avantage se copie en une semaine de prompts.
- Risque structurel : les assistants intégrés à Teams/Meet rendent la transcription gratuite.

## 5. Acquisition
- Canaux : forums de secrétaires CSE, formations CSE (organismes), syndicats (CFDT, CGT proposent des formations), groupes Facebook/LinkedIn de copropriétaires, ARC (Association des Responsables de Copropriété), UNPI. Longue traîne SEO ("modèle PV CSE" très concurrentiel : legalplace, juritravail, culture-rh, lamy liaisons, tissot sont en première page, M).
- 10 cibles : je n'ai pas de liste vérifiée. Où les trouver : annuaires d'organismes de formation CSE ; syndics bénévoles via RNIC (liste publique partielle, data.gouv.fr) ; unions locales syndicales ; 20 groupes d'entraide de copropriétaires.
- Cycle de vente long pour le CSE (budget voté par le CSE) ; achat impulsif pour un syndic bénévole mais faible valeur.

## 6. Cadre légal et responsabilité
- Point critique : selon un guide secondaire, les réunions du CSE ne doivent pas être enregistrées par l'employeur ; l'enregistrement relève du secrétaire pour rédiger le PV (D2315-27, L2315-34), et la Cour de cassation (2026, non vérifiée ici) aurait jugé que l'employeur n'a pas d'intérêt légitime à enregistrer pour contrôler la fidélité des PV (leto.legal, M). A vérifier sur legifrance.gouv.fr avant tout développement. Votre outil doit être vendu au SECRÉTAIRE/CSE, jamais à la direction.
- RGPD : la voix est une donnée personnelle ; information préalable des participants, base légale documentée, durée de conservation courte (suppression de l'audio à l'approbation du PV, recommandé par la CNPD luxembourgeoise, ce n'est pas la CNIL : M), hébergement UE, DPA, registre des traitements. Les données de CSE peuvent révéler des opinions syndicales (catégorie sensible, art. 9 RGPD : B, à valider avec la CNIL).
- Valeur juridique : le PV engage l'instance ; l'IA peut halluciner une résolution ou un vote -> relecture humaine obligatoire dans le produit et contrat d'obligation de moyens. En copropriété, le PV d'AG est établi par le président de séance et le secrétaire, signé par eux (loi de 1965, art. 17 et décret 1967 : à vérifier legifrance, B).
- AI Act : transparence limitée, non haut risque (B).

## 7. Trajectoire 3 ans (B)
- 6 mois : prototype, 10 à 30 utilisateurs, 100 à 500 EUR/mois (beaucoup d'essais gratuits).
- 12 mois : 100 à 300 payants, 1 500 à 5 000 EUR/mois si l'acquisition fonctionne.
- 36 mois : 500 à 1 500 payants, 8 à 25 k EUR/mois ; sans différenciation, plafonné par Teams/Noota.
- Passage service -> produit : démarrer en service (rédaction de PV à 40 EUR l'unité) pour apprendre les formats ; difficile de défendre un revenu récurrent.

## 8. Barrière et délai avant saturation
- Barrière : conformité/hébergement France (réelle mais mince), modèles de PV validés par un juriste (copiable). Le marché est déjà saturé côté transcription ; la fenêtre dans le créneau "PV juridiquement conforme" est < 12 mois (B).

## 9. Plan 90 jours (budget < 300 EUR)
S1 : lire L2315-34, R2315-25, D2315-27, fiches CNIL (0). S2 : 8 entretiens secrétaires CSE + 5 syndics bénévoles (0). S3-4 : prototype (transcription + modèle de PV) sur 3 enregistrements synthétiques (60 EUR). S5-6 : 5 pilotes gratuits ; mesurer temps gagné. S7-8 : landing + 20 EUR/mois de pub ciblée (80 EUR). S9-10 : prix test 15 EUR/mois. S11-12 : bilan et décision. Budget ~ 250 EUR.

## 10. Critères d'arrêt chiffrés
- S2 : moins de 3 sur 13 personnes interviewées disent avoir déjà cherché un outil et payé -> stop.
- S8 : moins de 5 pilotes actifs -> stop. S12 : moins de 10 payants ou conversion pilote->payant < 20 % -> stop.
- Stop immédiat si vérification juridique montre que l'enregistrement par un prestataire tiers est contesté par la CNIL pour le CSE.

## 11. Ce qui doit être vrai et test rapide
- Vrai : le secrétaire paie > 15 EUR/mois alors que Noota/Teams font la transcription ; le CSE ou la copro donnent un accord d'enregistrement ; la différence "PV conforme" est perçue.
- Test < 2 semaines, < 50 EUR : poster dans 10 groupes de secrétaires CSE/syndics une page "PV de CSE en 10 min, 1 PV gratuit contre un retour" ; 20 inscrits = signal. Sinon abandonner.
- Ce qui change la conclusion : un avis CNIL favorable + un refus des outils génériques par les DSI ; ou un partenariat avec un organisme de formation CSE.

Verdict : ABANDONNER en tant que SaaS autonome. Raison : prix plafonné par Noota (19 EUR/mois) et les assistants Teams/Meet gratuits, marché ~ 1 M EUR/an, risque RGPD/jurisprudence fort. Peut renaître comme fonctionnalité d'un autre produit.

## Sources
- https://code.travail.gouv.fr/code-du-travail/l2315-34 (via recherche 2026-12-19, H/M)
- https://www.legalplace.fr/guides/compte-rendu-pv-reunion-cse/ (délai 15 jours, M)
- https://boutique.lamy-liaisons.fr/ressources/proces-verbal-cse-redaction-delais-et-modele.html (M)
- https://www.editions-tissot.fr/actualite/representants-du-personnel-ce/instances-representatives-du-personnel-une-legere-reprise-apres-cinq-ans-de-baisse (M)
- https://www.noota.io/fr/tarifs et https://www.noota.io/fr/pricing-2026 (M)
- https://www.data.gouv.fr/datasets/registre-national-dimmatriculation-des-coproprietes (RNIC, M) ; https://www.ecologie.gouv.fr/presse/mieux-connaitre-situation-coproprietes-degradees-mieux-accompagner-valerie-letard-se (578 000, M)
- https://www.auvergne-rhone-alpes.developpement-durable.gouv.fr/IMG/pdf/20250506_synbiose_legarrec.pdf (syndics bénévoles, M)
- https://www.leto.legal/news/cour-de-cassation-enregistrement-reunions-cse-employeur-interet-legitime-2026 (non lu, bloqué ; M)
- https://luxgap.com/articles/cnpd-enregistrement-reunions-divergence-cnil-2026/ (droit luxembourgeois, indicatif seulement)
