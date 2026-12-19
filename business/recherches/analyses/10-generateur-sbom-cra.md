# 10 - Générateur de SBOM / dossier technique pour le Cyber Resilience Act (CRA)

Rédigé le 2026-12-19. Verdict : ABANDONNER en tant que SaaS SBOM ; option de veille : micro-service "dossier technique" pour PME, à ne tenter qu'après un test de demande.

## Limites de la recherche
- digital-strategy.ec.europa.eu, eur-lex (non testé), legifrance, economie.gouv.fr bloqués dans cette session. Texte du règlement (UE) 2024/2847 NON lu à la source : tout vient d'extraits de cabinets (CMS, Goodwin, Freshfields, Mend, FOSSA, Anchore) et d'agrégateurs de prix. Dates et seuils à revérifier sur EUR-Lex.
- Pas de chiffre trouvé pour le nombre de fabricants concernés en France ni pour l'étude d'impact de la Commission.
- Prix concurrents : majoritairement "sur devis", donc non comparables.

## 1. Client précis et douleur
Qui est obligé : le "fabricant" (au sens du règlement) de tout produit comportant des éléments numériques mis sur le marché UE : matériel connecté, objets IoT, logiciels installés, applis mobiles, firmwares. Importateurs et distributeurs ont leurs propres devoirs. SaaS pur : généralement hors champ sauf "traitement de données à distance" intégré à un produit (connaissance générale, NON vérifiée ici, confiance moyenne). Logiciel libre non commercial : hors champ ; "steward" open source avec obligations allégées (reporting au 11 déc. 2027 selon la Commission/ENISA citée par anwalt.de ; sources secondaires).
Dates (sources secondaires concordantes, confiance moyenne-haute) : règlement en vigueur depuis le 10 déc. 2024 ; obligations de notification des vulnérabilités activement exploitées et incidents graves via la plateforme unique ENISA depuis le 11 sept. 2026 (24 h) ; application complète (marquage CE, dossier technique, évaluation de conformité, SBOM) à partir du 11 déc. 2027.
SBOM : l'annexe I partie II exige un SBOM lisible par machine couvrant AU MINIMUM les dépendances de premier niveau ; "top-level" non défini ; BSI TR-03183-2 plus strict (sources : Sonar, FOSSA, Medium, via recherche). Pas d'obligation de le publier.
Exemption microentreprises : aucune exemption générale ; des facilités existent pour micro/petites entreprises (documentation simplifiée) selon ma connaissance, non vérifiée ici.
Sanctions : jusqu'à 15 M EUR ou 2,5 % du CA mondial pour manquements aux exigences essentielles et aux art. 13-14 ; 10 M EUR/2 % ; 5 M EUR/1 % pour informations trompeuses (Freshfields, confiance moyenne).
Client cible réaliste : PME françaises de matériel connecté ou d'édition embarquée (10-250 salariés) sans RSSI, sous-traitants de grands groupes qui exigent le SBOM. Douleur : "200 points de contrôle" selon un cabinet (GP Partners/Chambers 2026), difficulté pour les PME, goulot d'organismes notifiés pour classes importantes.
Qui paie déjà : plateformes d'analyse de composition logicielle (SCA) FOSSA (20 USD/projet/mois ou 230 USD/mois selon sources contradictoires), Snyk (Team à partir de 25 USD/mois/dév), Anchore, Mend, Cybeats, Manifest (tous sur devis), cabinets de conseil CRA en France (ordre de 1 000-1 500 EUR/jour : estimation sans source, confiance faible).

## 2. Taille de marché bottom-up
- Donnée directe : introuvable. Hypothèse de départ : 8 000-20 000 fabricants/éditeurs français de produits à éléments numériques (confiance très faible ; basée sur le nombre d'entreprises industrielles et logicielles ; à fonder sur INSEE NAF 26.xx, 62.01Z).
- Part qui a besoin d'aide externe et achète un outil/prestation avant fin 2027 : 10-20 % = 800-4 000 entreprises.
- Panier : 2 000-8 000 EUR (dossier technique + processus de gestion des vulnérabilités) en service, ou 600-3 000 EUR/an en SaaS. Marché théorique France : 2-30 M EUR, trop large pour être fiable.
- Atteignable solo en 3 ans : 20-80 clients en service (60-300 k EUR CA cumulé), en SaaS 30-150 comptes à 1 000 EUR/an. Confiance faible.
Le marché est borné par la méfiance B2B (compétence cyber, sérieux d'un étudiant) plus que par le nombre d'entreprises.

## 3. Offre et prix
Option A, générateur SBOM SaaS : valeur technique faible, car Syft (Anchore), cdxgen, Trivy, CycloneDX tooling et OWASP Dependency-Track produisent un SBOM gratuitement. Un SaaS payant doit donc vendre autre chose : l'assemblage du dossier technique (annexe VII), l'évaluation de risques, le processus de vulnérabilités, la déclaration UE de conformité, le VEX, la durée de support, la rédaction en français.
Option B, service "dossier technique CRA pour PME" : audit de produit, modèles remplis, SBOM, registre de vulnérabilités, plan de traitement : 1 500-4 500 EUR. Sans qualification (expérience en cyber, ISO 27001/IEC 62443), crédibilité douteuse.
Unit economics : coût logiciel quasi nul (outils open source) ; temps humain 10-30 h par dossier avec IA ; marge brute 60-80 % mais volume faible et cycle de vente long (3-9 mois, estimation).
Prix concurrents : voir §1. Plateformes sur devis ; Dependency-Track gratuit ; Snyk/FOSSA/Mend orientées développeurs, souvent 25-250 USD/mois/projet. Un SaaS à 49-99 EUR/mois serait sous le marché mais indistinguable d'outils gratuits.

## 4. Concurrence
- Gratuits : Syft/Grype, cdxgen, Trivy, Dependency-Track, CycloneDX CLI, SPDX tools, OpenSSF Scorecard, guide du CRA par Linux Foundation / OpenSSF. Aucun ne produit le dossier complet, mais la documentation communautaire existe.
- Payants : FOSSA, Anchore Enterprise, Mend, Snyk, Cybeats, Manifest, Sonatype, Black Duck, Revenera (checklist CRA), Patchstack (reporting CRA pour mainteneurs open source, lancement 2026), plus cabinets (TÜV, Bureau Veritas, Thales/Orange Cyberdefense pour grands comptes).
- Faiblesse exploitable : documentation française et formats pour PME ; mais les cabinets d'audit ont déjà ce créneau avec crédibilité. Confiance moyenne.

## 5. Acquisition
Canaux : LinkedIn (RSSI, directeurs R&D), clusters (Systematic, Minalogic, Cap Digital), salons embarqués (Embedded France), associations (Cigref, Hexatrust), ANSSI et ses relais, partenaires intégrateurs. Cycle long. E-mail B2B : mêmes règles que pour 01. Coût d'acquisition élevé et temps élevé.
10 cibles à qualifier (non vérifiées : effectif, statut fabricant) : Withings, Netatmo, Parrot, Ledger, Somfy, Sagemcom, Lacroix Group, Archos, Eolane, Legrand (division objets connectés). Ces noms sont plutôt grands ou équipés ; les vraies cibles sont leurs sous-traitants et PME IoT de 10-100 salariés (annuaires French IoT, French Tech).

## 6. Cadre légal et responsabilité
- Un dossier erroné peut faire courir au client une amende de millions d'euros ; le prestataire s'expose à une responsabilité professionnelle. Ne jamais promettre "conformité CRA". Pour les produits "importants" classe I/II et "critiques", une évaluation par un tiers ou une norme harmonisée est nécessaire ; une PME qui se trompe de classe est exposée. Les normes harmonisées CEN/CENELEC sont en cours (état à vérifier).
- Assurance RC pro cyber/conseil : 500-1 500 EUR/an (estimation, à devis). CGV : obligation de moyens, plafond de responsabilité, exclusions.
- Statut micro-entreprise faisable, mais clients grands comptes exigent souvent assurance et références.

## 7. Trajectoire 3 ans
- 6 mois : 0-2 clients, CA 0-6 k EUR (probable 0-3 k).
- 12 mois : 2-8 clients, CA cumulé 6-30 k EUR.
- 36 mois : si SaaS de dossier + SBOM : 30-150 comptes, MRR 2-12 k EUR ; risque que la plupart des clients utilisent des outils gratuits et que le marché soit capté par FOSSA/Anchore/Mend/consultants. Confiance faible.
Pic de demande probable : 2027 jusqu'au 11 déc. 2027, puis tassement : un marché de rattrapage réglementaire à durée limitée plus que récurrent (hors mises à jour de vulnérabilités).

## 8. Barrière à l'entrée et saturation
- Barrière : technique faible ; crédibilité forte. Aucun avantage défendable évident pour un étudiant sans références cyber. Données propriétaires inexistantes.
- Saturation : déjà en cours côté vendeurs de SCA (pages CRA chez FOSSA, Anchore, Mend, Snyk, Sonar, Socket, Revenera). Délai estimé de saturation du créneau "SBOM CRA" : déjà atteint pour l'anglais ; le créneau français PME reste ouvert 12-18 mois (confiance faible).

## 9. Plan 90 jours (budget < 300 EUR)
S1-2 : lire le règlement (EUR-Lex), les annexes I, II, VII, VIII, le guide de la Commission (et ENISA SRP factsheet) ; Syft/cdxgen en pratique. S3-4 : produire un dossier type exemple sur un projet open source. S5-6 : 20 entretiens d'écoute (gratuits) avec PME IoT, via LinkedIn/clusters, pour mesurer l'urgence et le budget. S7-8 : si 3 PME confirment budget >= 1 500 EUR, proposer un pilote payant à prix réduit (500-900 EUR). S9-12 : livrer 1-2 pilotes, recueillir témoignages, décider. Budget : 50-150 EUR (domaine, outils, éventuelle formation courte), assurance différée.

## 10. Critères d'arrêt chiffrés
- À S6 : moins de 5 entretiens obtenus sur 60 sollicitations -> arrêt.
- À S8 : moins de 3 PME avec budget déclaré >= 1 500 EUR -> arrêt.
- À S12 : 0 pilote payé -> arrêt définitif.
- Si les normes harmonisées ou le "digital omnibus" repoussent à nouveau les échéances (à surveiller sur EUR-Lex) -> pause 6 mois.

## 11. Ce qui doit être vrai et test rapide
Conditions : (a) des PME françaises concernées avant 2027 cherchent un prestataire ; (b) elles accordent confiance à un jeune sans références ; (c) le dossier peut être produit en moins de 15 h ; (d) les outils gratuits n'y suffisent pas à leurs yeux.
Test 2 semaines, 0 EUR : 20 messages LinkedIn à des responsables produit/R&D de PME IoT ("avez-vous un plan CRA ? Je prépare un modèle de dossier, 20 minutes ?") et publication d'un modèle gratuit de dossier technique pour mesurer le téléchargement. Succès : >= 5 réponses et >= 2 demandes de devis. Ce qui ferait changer la conclusion : un client qui accepte de payer 1 000 EUR+ avant livraison ; un donneur d'ordre qui impose le dossier à ses sous-traitants ; ou à l'inverse un report/allègement du CRA.

## Sources (consultées via moteur de recherche ; extraits, non lus en intégralité)
- CMS, régime de notification : https://cms.law/en/esp/legal-updates/ready-respond-report-the-cyber-resilience-act-s-reporting-regime-is-here
- ENISA, SRP factsheet : https://www.enisa.europa.eu/sites/default/files/2026-07/ENISA_CRA_SRP_Factsheet_v1.0_0.pdf
- Commission, page reporting : https://digital-strategy.ec.europa.eu/en/policies/cra-reporting (bloqué ; vu via extraits)
- Goodwin : https://www.goodwinlaw.com/en/insights/publications/2026/09/alerts-lifesciences-technology-preparing-for-eu-cyber-resilience-act
- Freshfields (amendes) : https://www.freshfields.com/en/our-thinking/blogs/technology-quotient/decoding-the-cyber-resilience-act-part-3-managing-cra-risk-in-practice-102mpaz
- Mend (dates et classes) : https://www.mend.io/blog/eu-cyber-resilience-act-compliance-guide/
- SBOM : https://www.sonarsource.com/resources/library/what-does-the-cra-require-for-sbom/ ; https://fossa.com/sbom-requirements-cra-cyber-resilience-act/
- Open source stewards : https://www.anwalt.de/rechtstipps/cyber-resilience-act-reporting-for-open-source-software-stewards-11-september-2026-or-11-december-2027-282162.html
- Prix outils : https://www.g2.com/products/dependency-track/pricing ; https://gbhackers.com/?p=203398
- PME / 200 contrôles : https://chambers.com/articles/the-eu-cyber-resilience-act-over-200-compliance-checkpoints-can-smes-really-cope-no-they-can-t
