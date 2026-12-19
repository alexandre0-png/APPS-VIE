# 05 - Diagnostic et kit de preuves NIS2 / loi Résilience pour PME sous-traitantes

Date de l'analyse : 2026-12-19. Confiance : Haute / Moyenne / Faible. "Hypothèse" = non sourcé, à tester.

## 0. Limites de la recherche
- Non accessibles ici : legifrance.gouv.fr, senat.fr, assemblee-nationale.fr (pages), cyber.gouv.fr, monespacenis2.cyber.gouv.fr, messervices.cyber.gouv.fr (fetch), service-public, economie.gouv.fr, it-connect.fr. Aucun texte final de la loi lu. Tout vient de résumés de presse via moteur de recherche. Promulgation, saisine éventuelle du Conseil constitutionnel et décrets : NON vérifiés (Journal officiel inaccessible).
- Aucun test terrain n'a été fait.

## 1. Client précis et douleur
Deux sous-segments :
A. PME de 50 à ~250 salariés (ou >10 MEUR de CA) dans les secteurs listés (industrie, transport, énergie, numérique, déchets, agroalimentaire, etc.) : "entités importantes" directement soumises. [Moyenne]
B. PME sous-traitantes/fournisseurs d'entités soumises, qui reçoivent des questionnaires cyber et clauses d'audit (24 h/72 h, droit d'audit) de leurs donneurs d'ordre. Elles ne sont PAS soumises directement, mais subissent l'effet contractuel. [Moyenne, sources CCI Paris IDF et cabinets]
Fait : le Parlement a adopté définitivement le projet de loi Résilience (transposition NIS2) : Assemblée lundi 14/12/2026 (230 voix contre 58), Sénat mardi 15/12/2026 (342 voix contre 1), CMP le 10/12 (Clubic, Le Monde Informatique, IT-Connect, Banque des Territoires, DHnet, consultés 2026-12-19) [Moyenne-Haute]. Seuils de taille (50 salariés ou 10 MEUR de CA et bilan) inchangés [Moyenne, source unique de synthèse]. Amendes : jusqu'à 10 MEUR ou 2 % du CA mondial (essentielles), 7 MEUR ou 1,4 % (importantes) (Le Monde Informatique) [Moyenne]. Incidents : alerte sous 24 h, notification sous 72 h, rapport final sous 1 mois [Moyenne]. Calendrier de mise en conformité : fixé par décret, la ministre a écarté un délai dans la loi [Moyenne] : donc date d'obligation EFFECTIVE INCONNUE, risque de demande qui tarde (2027-2028).
Périmètre : ~15 000 entités selon Sénat/IT-Connect/Next, 18 000 selon Banque des Territoires ; ANSSI estimait ~2 000 entreprises privées "essentielles" (compte rendu AN) [Moyenne]. Beaucoup sont des collectivités (hors cible).
Qui paie déjà : cabinets (audit d'écart PME 10-50 salariés 3 500-8 000 EUR ; RSSI externalisé 1 500-2 500 EUR HT/mois pour <50 salariés, 2 500-4 000 pour 50-200) : source UNIQUE et commerciale (ayinedjimi-consultants.fr) [Faible].

## 2. Taille de marché bottom-up
- Segment A : entités privées visées ~15 000 - collectivités (hypothèse 20 % public) = ~12 000 privées dont ~2 000 essentielles (grandes, hors cible) -> ~10 000 PME "importantes" cibles. Achetant un kit/diagnostic externe : 10 % = 1 000 x 990 EUR = ~1 MEUR (SAM A, hypothèse).
- Segment B : 12 000 entités x 20-100 fournisseurs critiques = 240 k à 1,2 M relations ; dédoublonnage x0,2 = 50-250 k PME fournisseuses (hypothèse totale, Faible). Si 3 % achètent un kit à 490 EUR : 1 500-7 500 clients = 0,7-3,7 MEUR.
- SAM combiné hypothétique : 1,7-4,7 MEUR en ponctuel + récurrent possible (maintien 49 EUR/mois x 20 % = ~0,3-1,5 MEUR/an). Fourchette large : aucune donnée primaire. Part atteignable seul sur 12 mois : 30-80 clients = 15-45 kEUR.

## 3. Offre, prix, unit economics
Gratuit/officiel concurrent : MonEspaceNIS2 (pré-enregistrement des entités depuis 24/11/2025, Banque des Territoires) ; MesServicesCyber : diagnostic "cyberdépart" gratuit 1 h avec aidant cyber bénévole (fiche ANSSI) ; simulateur public gratuit (service-public, entreprises >=2 salariés) ; ReCyF (Référentiel Cyber France, ANSSI, mars 2026) ; Cybermalveillance.gouv.fr.
Offre proposée "Kit preuves fournisseur" :
- Diagnostic 90 min visio : 190 EUR (qualification du statut + écarts par rapport aux 10 mesures usuelles).
- Kit de preuves : politique SSI, procédure incident 24 h/72 h, PCA/PRA light, registre des fournisseurs, charte, trame de réponse aux questionnaires clients : 490 EUR.
- Pack 2 (diagnostic + kit + 2 réponses à questionnaire client) : 790 EUR. Maintien annuel 49 EUR/mois (mise à jour, revue trimestrielle).
Unit economics (hypothèses) : première livraison ~2 jours, ensuite 3-4 h par client avec modèles + IA ; CAC par LinkedIn/cold e-mail 80-200 EUR ; marge brute > 70 % après le 5e client. Prix 4-10x inférieur à un audit de cabinet.

## 4. Concurrence
Cabinets (Wavestone, etc. : hors cible PME), petits RSSI externalisés et freelances (tarifs 800-1 500 EUR/jour : source commerciale), éditeurs GRC (Vanta, Drata, Secureframe, Orbiq, Legiscope ; prix non trouvés, "sur devis"), offre publique ANSSI gratuite, CCI/CPME (sensibilisation). Faiblesses : cabinets trop chers pour une PME de 60 salariés ; outils GRC anglo-saxons peu alignés sur ReCyF ; la gratuité ANSSI ne livre pas de documents de preuve prêts. Faiblesse de mon offre : zéro crédibilité initiale (étudiant, aucune certification ISO 27001/ANSSI/PASSI).

## 5. Acquisition
Canaux : LinkedIn (dirigeants/DAF/QSE de PME industrielles), partenariats avec experts-comptables et assureurs cyber, fédérations (UIMM, FIM, France Chimie, FNTR... : non vérifié), webinaires CCI/CPME, SEO ("questionnaire cyber fournisseur", "NIS2 sous-traitant"), contenu gratuit (modèle de réponse).
Où trouver 10 cibles : (1) annuaire-entreprises.data.gouv.fr + codes NAF des annexes NIS2 (C, H, E, D...) filtrés 50-249 salariés ; (2) liste des fournisseurs publiés par grands donneurs d'ordre (Airbus, Thales, Naval Group, SNCF... : exemples plausibles, aucune exigence vérifiée) ; (3) pôles de compétitivité ; (4) CCI industrie locales ; (5) groupements d'achats PME ; (6) clusters cyber régionaux ; (7) syndicats UIMM territoriaux ; (8) salons industriels ; (9) experts-comptables spécialisés industrie ; (10) pages "fournisseurs - exigences qualité/cyber" des ETI. Aucune cible nominative validée.

## 6. Cadre légal et responsabilité
- Ne jamais certifier "conformité NIS2" ni garantir l'immunité aux amendes ; livrer "documents types + guide d'écarts", non un avis juridique. Faire relire le kit par un avocat ou un RSSI senior (budget 300-600 EUR, hypothèse).
- Régime : l'ANSSI est l'autorité ; un "kit" ne remplace pas la désignation de l'entité sur MonEspaceNIS2 ni les mesures techniques. Attention aux marques (ne pas utiliser "ANSSI" comme label).
- RC pro cyber/conseil : devis indispensable (150-600 EUR/an, hypothèse). Confidentialité : NDA, pas d'accès aux systèmes (pas de test d'intrusion : activité réglementée/risque pénal).
- Micro-entreprise étudiant à confirmer (plafonds, ACRE).

## 7. Trajectoire 3 ans (hypothèses, Faible)
- 6 mois (06/2027) : 5-15 clients, 3-9 kEUR ; décrets d'application peut-être publiés.
- 12 mois (12/2027) : 25-70 clients, 15-40 kEUR + 10-20 abonnements maintien (6-12 kEUR/an).
- 36 mois (12/2029) : si décrets effectifs : 150-400 clients cumulés, 80-250 kEUR/an avec 50-150 abonnés (outil SaaS "dossier de preuves" : questionnaire -> réponses pré-remplies -> pièces versionnées). Produit défendable : bibliothèque de preuves et réponses mutualisée (donnée propriétaire). Sans décret ou si l'obligation glisse à 2029, CA < 20 kEUR.

## 8. Barrière à l'entrée et saturation
Barrière faible au départ (modèles copiables) ; moyenne via crédibilité (certifications, références), base de réponses aux questionnaires, partenariats comptables/assureurs. Saturation : l'offre NIS2 explose déjà (blogs, cabinets, GRC). Fenêtre : 12-18 mois avant que les éditeurs proposent du "supplier-side kit" ; avantage : personne n'adresse bien le sous-traitant de 20-50 salariés à < 1 000 EUR.

## 9. Plan 90 jours (budget 450 EUR max)
- S1 : lire (à la source, si débloqué) loi, décrets annoncés, ReCyF ; liste d'écarts ; 0 EUR.
- S2 : MVP kit v0 (10 documents) via Claude + trame questionnaire ; 0 EUR.
- S3 : relecture par un RSSI/avocat (message à 5 contacts ; 150-300 EUR).
- S4 : landing + 50 messages LinkedIn ciblés (dirigeants PME industrielles) ; 12 EUR + LinkedIn gratuit.
- S5-S6 : 10 appels découverte (script : "avez-vous reçu un questionnaire cyber ?") ; kit proposé à 190 EUR diagnostic pilote.
- S7-S8 : 3 pilotes payants (190-490 EUR) ; collecter les vraies questions clients.
- S9-S10 : contenu SEO (3 articles) + webinaire CCI/CPME ; partenariats 5 comptables.
- S11-S12 : devis RC pro, création micro-entreprise, décision. Total ~450 EUR.

## 10. Critères d'arrêt chiffrés
- < 5 réponses sur 50 messages LinkedIn et < 3 appels obtenus : revoir cible, 2e vague max.
- < 4 sur 10 appelés ont reçu un questionnaire/clause cyber depuis 12 mois : demande insuffisante, abandonner segment B.
- 0 vente à ≥ 190 EUR après 12 appels qualifiés : abandon.
- Décrets d'application non publiés avant 06/2027 ET moins de 10 prospects "pressés" : geler.
- Relecteur refuse de valider les documents / assurance RC refusée : abandon.

## 11. Ce qui doit être vrai et test rapide
1. Les PME reçoivent déjà des questionnaires/clauses cyber (test : 10 appels). 2. Elles paient 190-790 EUR pour des documents prêts plutôt que le gratuit ANSSI (test : 3 pilotes). 3. Pas de déchéance du texte (Conseil constitutionnel) ni décrets très tardifs (vérifier JO et ANSSI). 4. Je peux inspirer confiance sans diplôme (relecture externe nommée, preuves de méthode). 5. Marge confirmée avec temps de livraison < 4 h après 5 clients.
Test < 500 EUR / 2 semaines : 50 messages + 10 appels ; succès = 3 prospects qui demandent un devis et 1 pilote payé.

## Verdict
TESTER PETIT, priorité sur 02 : ticket plus élevé (190-790 EUR), récurrent possible, vrai sujet pour grands donneurs d'ordre. Risques : calendrier d'application incertain, crédibilité d'un étudiant, concurrence en croissance.

## Sources (consultées 2026-12-19, via moteur de recherche)
- clubic.com/actualite-644665-loi-nis-2-adoptee-incident-anssi-24-heures-amendes.html
- lemondeinformatique.fr/it-direction/nis-2-la-france-adopte-enfin-son-projet-de-loi-sur-la-cybersecurite
- it-connect.fr/nis-2-loi-resilience-adoptee/ ; banquedesterritoires.fr (adoption ; pré-enregistrement MonEspaceNIS2 24/11/2025) ; senat.fr/rap/l24-393/l24-393-syn.pdf ; journaldunet.com/cybersecurite/1557881 ; siecledigital.fr 2026-12-16 ; dhnet.be 2026-12-15
- fiche ANSSI DIAG CYBER (prefectures-regions.gouv.fr) ; messervices.cyber.gouv.fr/documents-ressources/2026-03-27-NIS2.pdf ; entreprises.cci-paris-idf.fr (PME concernées sans le savoir)
- ayinedjimi-consultants.fr (tarifs RSSI, source commerciale : Faible)
