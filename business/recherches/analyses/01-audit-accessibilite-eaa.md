# 01 - Audit d'accessibilité automatisé en français (EAA / RGAA) pour e-commerçants et PME

Rédigé le 2026-12-19. Verdict : TESTER PETIT (pas "investir" tant que 3 ventes payées n'existent pas).

## Limites de la recherche (à lire d'abord)
- Domaines bloqués dans cette session (échec de résolution DNS) : economie.gouv.fr, service-public.fr, legifrance.gouv.fr, digital-strategy.ec.europa.eu, kohenavocats.fr, sk-web.fr, heuking.de. Je n'ai donc PAS lu les textes à la source. Tout vient d'extraits de recherche (pages officielles citées par le moteur + cabinets). Les montants d'amende sont NON CONFIRMÉS et contradictoires entre sources.
- Les prix concurrents viennent de pages commerciales (biais : ce sont des pages de vente).
- Les fourchettes de revenus sont mes hypothèses, pas des faits.

## 1. Client précis et douleur
Qui est obligé : exploitants de services de commerce électronique (sites et applis mobiles de vente à des consommateurs) depuis le 28 juin 2025 (directive UE 2019/882, transposée en France ; base citée : art. L.412-13 du Code de la consommation ; normes via arrêté du 9 octobre 2023). Contrôleur principal pour le e-commerce : DGCCRF (avec Arcom, Arcep pour d'autres secteurs).
Exemption : microentreprises (moins de 10 salariés ET CA ou bilan annuel <= 2 M EUR) exclues pour les services. Exemption aussi possible en cas de "modification fondamentale" ou "charge disproportionnée", mais elle doit être déclarée et documentée (téléprocédure DGCCRF sur Démarches simplifiées). Les microentreprises sont "encouragées" à se conformer.
Client cible réaliste : e-commerçant de 10 à 250 salariés, CA > 2 M EUR, sur Shopify/PrestaShop/WooCommerce/Magento, sans responsable accessibilité, ayant reçu ou craignant un contrôle. Décideur : dirigeant, responsable e-commerce, ou agence web.
Douleur et pression réelle (confiance moyenne) :
- DGCCRF : premier bilan de contrôles e-commerce publié le 4 sept. 2026 ; suites correctives ou répressives envisagées pour environ la moitié des sites examinés (rapporté par Kohen Avocats via moteur de recherche, non lu à la source).
- Justice : TJ Caen, 4 juin 2026, Carrefour, référé : site et appli à rendre accessibles sous 6 mois sous astreinte (500 EUR/jour selon info.fr), provision 10 000 EUR ; un taux de conformité de 71 % jugé insuffisant (handicap.fr). Contre-exemple : TJ Lille mai 2026, action rejetée contre Auchan E-Commerce (seuil 250 M EUR de la loi de 2005). Jurisprudence non stabilisée.
- Associations (apiDV, Droit Pluriel) agissent par référé : risque civil même sans DGCCRF.
Qui paie déjà : audits RGAA manuels à 2 500-9 900 EUR HT pour un e-commerce (sources : pages d'agences, voir §3), widgets accessiBe à environ 59 USD HT/mois, Deque (axe DevTools, abonnements), grands comptes chez Temesis, Eqla, Access42, Atalan (confiance faible sur les noms/prix de ces derniers : pas de prix publics trouvés).

## 2. Taille de marché bottom-up
- Sites marchands actifs en France : environ 158 000 en 2025 (+7 %), Fevad, assemblée générale du 1er juillet 2026 (via ecommerce-nation.fr). Confiance moyenne-haute.
- Part hors microentreprises : DONNÉE NON TROUVÉE. Hypothèse : 20-30 % des sites ont >= 10 salariés ou > 2 M EUR de CA, soit 30 000-48 000 sites. Confiance faible. À vérifier avec INSEE/Fevad (CA par tranche) et Pappers.
- Exclusion des gros déjà équipés (> 250 salariés, environ 1-2 % des cibles) et des sites en marketplace pure : cible adressable estimée 25 000-40 000.
- Prix moyen visé 900 EUR (rapport + déclaration + plan) : marché théorique 22-36 M EUR (one-shot) ; récurrent à 30 EUR/mois de monitoring : environ 9-14 M EUR/an.
- Taux atteignable en 3 ans en solo (hypothèse) : 0,5-1,5 % des cibles = 125-600 clients. Soit 110 k-540 k EUR de CA cumulé en one-shot. C'est un petit marché pour un indépendant, pas un unicorn.
Le prix d'accès au marché est donc bas : le plafond est le nombre de clients que l'on peut convaincre, pas le marché.

## 3. Offre et prix
Offre proposée (honnête) : "pré-audit automatisé + revue manuelle ciblée des parcours critiques (accueil, fiche produit, panier, paiement, compte) + brouillon de déclaration d'accessibilité + plan de correction priorisé", en français, référencé RGAA/EN 301 549.
Limite technique majeure (confiance moyenne, connaissance générale, non revérifiée ici) : les outils automatiques ne détectent qu'une partie des critères (ordre de 30-50 % des problèmes WCAG selon les études). Un score automatique ne prouve pas la conformité. La DGCCRF cite le rapport d'audit RGAA comme preuve attendue. Donc ne jamais vendre "conformité garantie".
Grille proposée : Diagnostic automatisé 5 pages : 190 EUR. Pré-audit 15-20 pages avec revue manuelle : 790-1 400 EUR. Monitoring mensuel : 29-79 EUR. Option audit RGAA complet sous-traité à un auditeur indépendant : revente avec marge de 15-25 % (confiance faible sur la marge).
Concurrents (prix constatés dans les résultats, 2026) :
- Audit RGAA manuel e-commerce : 2 500-6 000 EUR HT (agence), 4 500-9 900 EUR (autre guide), 6 500-9 750 EUR HT (20-30 pages). Site vitrine dès 2 100 EUR. Freelances ComeUp : prix bas, non relevés.
- accessiBe : Micro 59 USD/mois (490 USD/an), paliers 179 et 479 USD/mois (Shopify App Store et avis FR, 2026). Les overlays sont contestés par les experts et ne valent pas conformité (confiance moyenne).
Unit economics : coût variable par diagnostic automatisé environ 1-3 EUR (hébergement, navigateur headless, API Claude pour rédiger les explications) ; temps humain pour revue manuelle de 15 pages : 2-4 h. À 1 000 EUR par pré-audit et 3 h, soit environ 300 EUR/h brut avant frais d'acquisition. Frais d'acquisition estimés 100-300 EUR par client signé (hypothèse). Marge brute avant impôts : 70-85 %. Charges micro-entreprise (cotisations environ 21-23 % pour prestations de services BNC/BIC, à vérifier URSSAF).

## 4. Concurrence
- Gratuits : axe-core (Deque, MPL 2.0), Lighthouse, WAVE, Pa11y, Tanaguru Contrast-Finder, Ara (outil officiel DINUM pour la déclaration/audit RGAA, gratuit, gouv). Ils couvrent la détection brute ; le vide = interprétation en français pour un dirigeant non technique, parcours e-commerce, déclaration rédigée, suivi.
- Payants : Deque, accessiBe (overlay), AccessiWay, EqualWeb, Temesis, Eqla, Access42, Atalan, Koena (confiance faible sur la liste, noms issus de ma connaissance). Plateformes internationales type Silktide (blog sur les décisions EAA) montrent que le marché attire des outils anglo-saxons, mais peu en français natif orienté DGCCRF.
- Faiblesse exploitable : écart de prix de 5 à 10 entre audit manuel complet (3-10 k EUR) et widget (500-2 000 EUR/an) ; PME de 10-50 salariés sans budget ni DSI. Aussi la langue/format "déclaration d'accessibilité + réponse à injonction DGCCRF".
- Risque : les agences d'audit baissent leurs prix avec l'IA ("ce que l'IA change" dans des articles 2026) ; les plateformes Shopify peuvent intégrer des vérifications natives.

## 5. Acquisition
Canaux (coûts estimés) :
- E-mail B2B à froid : légal en France pour des adresses professionnelles génériques/nominatives pro avec lien d'opposition, information claire sur l'origine (règles CNIL, prospection B2B sur intérêt légitime pour offre en rapport avec la fonction ; confiance moyenne, non relue sur cnil.fr, domaine non testé). Coût : outil d'envoi 20-40 EUR/mois, base 0-100 EUR.
- LinkedIn organique + Sales Navigator (environ 90 EUR/mois, confiance moyenne), posts sur "votre site a-t-il reçu un contrôle DGCCRF".
- Partenariats : agences Shopify/PrestaShop, experts-comptables, CCI, associations de e-commerçants (Fevad adhérents), annuaires d'agences, apps sur Shopify App Store.
- SEO : pages "audit accessibilité e-commerce [CMS]" et un diagnostic gratuit (lead magnet) : coût 0 mais délai 4-8 mois.
10 cibles exemples réelles à qualifier (je n'ai PAS vérifié effectif/CA ni conformité ; vérifier sur Pappers, puis passer le site à axe-core) : Le Slip Français, Typology, Jimmy Fairly, Faguo, Cocooncenter, Alltricks, Oscaro, Lunettes Pour Tous, Rue du Commerce, Papier Tigre. Remarque : plusieurs sont déjà au-dessus de 250 salariés ou équipés ; la vraie cible est la même catégorie avec 10-100 salariés. Prévoir de bâtir une liste de 500 via Fevad/Shopify (builtwith) puis tri.

## 6. Cadre légal et responsabilité
- Sanctions : montant NON CONFIRMÉ. Sources contradictoires : "jusqu'à 7 500 EUR par infraction" (handicap.gouv.fr, contravention de 5e classe), "50 000 EUR par service non conforme + 25 000 EUR pour défauts documentaires" (guide pratique), "75 000 EUR ou 1 % du CA" (rapport sur l'ordonnance, grandes entreprises). Ne JAMAIS citer un montant précis à un client avant lecture Légifrance. Décret 2026-883 du 23 septembre 2026 (en vigueur le 25 sept. 2026) : définit les opérateurs, ne change pas les seuils ni les sanctions (selon un cabinet ; non relu).
- Ce qu'on peut promettre : "diagnostic technique, plan de correction, aide à la déclaration". Ne pas promettre : "conformité garantie", "protection contre les sanctions", "mise en conformité".
- Statut : micro-entreprise permis (prestations de services). Assurance RC professionnelle conseillée avant les premiers contrats (environ 200-500 EUR/an, estimation à confirmer par devis). CGV : obligation de moyens, plafond de responsabilité au montant facturé, mention explicite que l'automatisme n'est pas un audit RGAA complet, clause de sous-traitance.
- Concurrence déloyale : prudence sur mentions "audit certifié RGAA" (pas de certification officielle).
- Attention : un étudiant doit vérifier sa couverture sociale/statut (étudiant-entrepreneur, PEPITE) ; hors périmètre de cette recherche.

## 7. Trajectoire 3 ans
Hypothèses : 1 client/semaine max en solo, prix moyen 900 EUR, 30 % convertis en monitoring à 40 EUR/mois, taux d'attrition 30 %/an.
- 6 mois : 3-12 clients ; CA cumulé 2 700-10 000 EUR (probable 3-5 k EUR).
- 12 mois : 15-45 clients ; CA cumulé 14-40 k EUR ; MRR 200-600 EUR.
- 36 mois : service + produit (tableau de bord monitoring, SaaS léger, apps Shopify) ; CA annuel 40-150 k EUR ; MRR 1-4 k EUR si le produit existe. Fourchette large : confiance faible. Les revenus déclarés sur Indie Hackers/TrustMRR sont soumis au biais du survivant ; je n'ai pas pu vérifier ces sites ici.
Passage service vers SaaS : crawler multi-pages, rapports PDF, suivi des régressions, extension Shopify. Le monitoring est le vrai actif récurrent.

## 8. Barrière à l'entrée et saturation
- Barrière : faible techniquement (axe-core gratuit), moyenne en savoir-faire RGAA et en crédibilité. Avantage défendable à 12-24 mois : base de rapports annotés en français, templates de déclaration validés par un auditeur, partenariats agences, réputation. Pas de moat de donnée fort.
- Saturation : forte rapidité probable (12-24 mois) vu la pression EAA et l'IA ; des outils de scan gratuits français apparaissent. Confiance faible. Marché soutenu tant que la DGCCRF et les référés continuent : signal positif.

## 9. Plan 90 jours (budget total visé 250-450 EUR)
- S1 : lire les textes (Légifrance, DGCCRF, RGAA 4.1.2), cadrer l'offre ; créer le statut micro-entreprise (gratuit). Budget 0.
- S2 : script de scan (axe-core + Playwright) sur 5 pages types ; rapport PDF en français ; 20 sites test. Budget 0-20 EUR.
- S3 : faire relire le rapport par un auditeur RGAA indépendant (100-300 EUR de prestation) ; domaine + landing page 20 EUR.
- S4 : liste de 300 cibles qualifiées ; scan gratuit de leurs pages d'accueil ; envoi des 50 premiers e-mails (outil 30 EUR).
- S5-6 : 150 e-mails/semaine ; 10 posts LinkedIn ; contacter 20 agences Shopify/PrestaShop. 
- S7 : appels de découverte ; objectif 10 entretiens ; premiers devis.
- S8 : 1er audit payant (même à prix réduit 390 EUR), recueillir témoignage.
- S9-10 : itérer livrables ; assurance RC si contrat > 1 000 EUR (devis, 200-500 EUR).
- S11-12 : offre monitoring ; partenariat agence ; point d'arrêt.
Budget : outils 100-150, auditeur relecteur 150-300, assurance 0-250 selon moment ; total 250-700, à maintenir sous 500 en différant l'assurance.

## 10. Critères d'arrêt chiffrés
- Après 300 e-mails/messages ciblés : < 10 réponses positives (3 %) -> revoir message/cible ; sinon stop de ce canal.
- Après 45 jours : 0 devis envoyé -> arrêt.
- Après 90 jours : < 2 ventes payées (>= 390 EUR) -> arrêt ou pivot vers revente en marque blanche aux agences.
- Si l'élément légal change (Légifrance : sanction < 1 000 EUR par infraction et aucun contrôle actif) -> arrêt.
- Si dépenses > 500 EUR sans premier encaissement -> pause.

## 11. Ce qui doit être vrai et test rapide
Conditions : (a) des PME hors micro, qu'on trouve, sentent la menace ; (b) un scan + revue valent 800-1 400 EUR à leurs yeux ; (c) la DGCCRF continue ses contrôles ; (d) on peut livrer sans engager de responsabilité excessive.
Test en 2 semaines, moins de 150 EUR : construire le scan, auditer gratuitement 30 pages d'accueil de PME ciblées, envoyer 60 messages personnalisés avec 3 défauts concrets trouvés par site, proposer un pré-audit à 390 EUR. Réussite : >= 2 rendez-vous et >= 1 devis accepté. Ce qui ferait changer la conclusion : lecture de Légifrance montrant des sanctions faibles/irréalistes (abandon) ; réponse massive "on a déjà une agence" (pivot vers marque blanche) ; si les microentreprises de fait représentent plus de 90 % des cibles joignables (marché trop étroit).

## Sources (consultées via moteur de recherche, pas lues directement sauf indication)
- DGCCRF, fiches EAA : https://www.economie.gouv.fr/dgccrf/les-fiches-pratiques/professionnels-vos-produits-et-services-doivent-etre-conformes-la-directive-accessibilite (extraits 2026-12-19) - confiance haute pour exemptions/téléprocédure.
- DGCCRF FAQ : https://www.economie.gouv.fr/dgccrf/les-fiches-pratiques-et-les-faq/professionnels-vos-produits-et-services-doivent-etre
- handicap.gouv.fr fiche conso : https://handicap.gouv.fr/sites/handicap/files/2025-07/Fiche-conso-DGCCRF.pdf (7 500 EUR, confiance faible).
- Fevad / ecommerce-nation : https://www.ecommerce-nation.fr/chiffres-cles-ecommerce-france-2026-fevad/ (158 000 sites, confiance moyenne-haute).
- Carrefour Caen : https://informations.handicap.fr/a-accessibilite-web-carrefour-condamne-par-la-justice-39309.php ; https://silktide.com/blog/second-eaa-ruling-4-june-2026/ ; https://www.deque.com/fr/blog/frances-major-court-decision-supporting-digital-accessibility-under-the-eaa/
- DGCCRF contrôles et injonctions : https://kohenavocats.fr/2026/09/08/controle-dgccrf-accessibilite-site-ecommerce-repondre-injonction-astreinte-2026/ (non lu).
- Décret 2026-883 : https://www.victorisavocat.com/blog/accessibilite-produits-services-decret-2026-883-e-commerce
- Prix audit RGAA : https://kolonell.com/fr/blog/mise-en-conformite-accessibilite-rgaa-site-entreprise-prix-2026 ; https://sk-web.fr/article/prix-audit-rgaa-2026 (non lus).
- accessiBe : https://testparty.ai/blog/accessibe-pricing ; https://apps.shopify.com/accesswidget?locale=fr
- RGAA/Ara (DINUM) : https://accessibilite.numerique.gouv.fr
