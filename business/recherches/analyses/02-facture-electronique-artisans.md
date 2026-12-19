# 02 - Accompagnement facturation électronique pour artisans / TPE du bâtiment

Date de l'analyse : 2026-12-19. Confiance : Haute / Moyenne / Faible. "Hypothèse" = non sourcé, à tester.

## 0. Limites de la recherche (à lire d'abord)
- Domaines officiels NON accessibles dans cette session (403 / hôte non autorisé) : economie.gouv.fr, service-public.fr / service-public.gouv.fr / entreprendre.service-public.gouv.fr, impots.gouv.fr, legifrance.gouv.fr, indiehackers.com, capeb.fr (texte intégral), insee.fr. Seules les pages résumées par le moteur de recherche ont pu être lues. Aucun texte de loi lu à la source : les dates et montants ci-dessous viennent de sources secondaires qui citent les sources officielles. À re-vérifier sur impots.gouv.fr (FAQ + liste des plateformes agréées) avant tout engagement.
- Aucun test terrain n'a été fait. Tous les chiffres de conversion et de coût d'acquisition sont des hypothèses.

## 1. Client précis et douleur
Client : artisan du bâtiment (plombier, électricien, maçon, peintre...) de 0 à 10 salariés, facturant des particuliers ET des entreprises (B2B) ou en sous-traitance. Les factures pure B2C (particulier) ne sont pas dans le champ de la facture électronique (e-reporting seulement pour certaines opérations) : le segment pertinent est donc l'artisan qui facture des pros / sous-traite / achète à des négoces (Point P, etc.). [Moyenne : exclusion B2C citée par la réforme, non relue à la source]

Calendrier (sources secondaires concordantes, Moyenne-Haute) :
- 01/09/2026 : TOUTES les entreprises doivent pouvoir RECEVOIR des factures électroniques via une plateforme agréée (PA). Grandes entreprises et ETI émettent et font l'e-reporting. Source : résumé service-public via moteur de recherche (entreprendre.service-public.gouv.fr/actualites/A18953), réponse ministérielle QE 10484 (questions.assemblee-nationale.fr), propulsebyca.fr, legifiscal.fr, consultés 2026-12-19.
- 01/09/2027 : PME, TPE, micro-entreprises ÉMETTENT en format électronique + e-reporting. Même sources. La date de réception (09/2026) est donc PASSÉE : la demande "urgence" ne concerne plus que l'émission 09/2027 et les artisans qui n'ont pas encore de PA.
- Sanctions (loi de finances 2026, sources secondaires : Kohen Avocats 2026-09-09, meilleurtaux 2026-10, CAPEB 2026-03/05, Indy) : 50 EUR par facture non conforme (avant 15), plafond 15 000 EUR/an ; e-reporting 500 EUR par transmission manquante (avant 250), même plafond ; première infraction exonérée si régularisation sous 30 jours (Dougs, source unique : Faible) ; "phase d'accompagnement" DGFiP sans sanction automatique pour les entreprises de bonne foi (Kohen, durée inconnue : Faible). Les sites divergent (15 vs 50 EUR) : vérifier le Code général des impôts via Légifrance.
- Plateformes : 101 PA publiées le 16/01/2026 (economie.gouv.fr, Haute) ; 136 en juin 2026, 145+ à l'été 2026 (Abby, éditeur : Faible).

Douleur réelle : ne pas comprendre quelle PA choisir, migrer devis/factures, paramétrer les mentions (SIREN client, adresse de livraison, catégorie d'opération, autoliquidation TVA en sous-traitance), gérer la réception des factures fournisseurs. Qui paie déjà : l'artisan paie un logiciel de devis-facture (0 à ~30-60 EUR/mois, hypothèse) et son comptable (honoraires). Aucune donnée vérifiée de "disposition à payer pour de l'accompagnement" : c'est LE point à tester.

## 2. Taille de marché bottom-up
- Entreprises du bâtiment de 1 à 10 salariés : ~500 000 (96 % des entreprises du bâtiment), source CAPEB, communiqué PLF 2026 et chiffres clés 2026 (capeb.fr, recherche 2026-12-19). [Moyenne-Haute]. Nombre d'entreprises SANS salarié du bâtiment : non trouvé (INSEE/Sirene à interroger via data.gouv.fr). [inconnu]
- Hypothèse de filtrage : 60 % facturent des pros/sous-traitance donc concernés = 300 000. 50 % ont déjà un logiciel avec PA incluse (Sage Batigest, Costructor partenaires CAPEB, Indy gratuit...) = 150 000 restants. 5 % achèteraient une aide payante = 7 500 clients. x 199 EUR = ~1,5 MEUR de chiffre d'affaires ponctuel TOTAL (SAM) sur 2027. Tout est hypothèse (Faible). Part atteignable par un étudiant seul : 0,5 à 1 % du SAM = 40 à 75 clients = 8 à 15 kEUR.
- Autres métiers (coiffeurs, restaurateurs, etc.) : B2C majoritaire, donc exclus ; garder le bâtiment, les transports, services aux entreprises.
Conclusion : marché ponctuel (événement unique 2027), pas récurrent, plafond bas.

## 3. Offre, prix, unit economics
Solutions réelles concurrentes (gratuites ou incluses) :
- CAPEB x Costructor : facturation électronique intégrée, illimitée, gratuite (page partenaire capeb.fr) ; CAPEB x Sage Batigest : PA incluse dans l'abonnement (jusqu'à 12 000 factures/an citées, à confirmer) [Moyenne].
- Indy : "simple et gratuit" (indy.fr, Faible-Moyenne), Abby gratuit micro-entreprise, Tiime 0 à ~10 EUR HT/mois (comparatifs d'éditeurs : Faible).
- CAPEB/FFB/CMA : webinaires et fiches gratuites ; l'expert-comptable de l'artisan.
Offre possible : "Mise en service facture électronique BTP en 2 h" : choix de la PA, migration du modèle de devis/factures, test d'envoi/réception réel, fiche de procédure plastifiée. Prix test : 149 EUR ponctuel (cible 199), option 9 EUR/mois "veille et dépannage". 
Unit economics (hypothèses) : temps livraison 2 h visio ; coût direct ~0 ; CAC cible < 60 EUR (Google Ads CPC supposé 1,5-3 EUR, conversion 3 % = 50-100 EUR : marginal). Marge brute ~140 EUR par client hors acquisition ; rentable seulement si acquisition via partenaires (comptables, négoces, CAPEB locales) à CAC < 30 EUR. [Faible]

## 4. Concurrence
Éditeurs de logiciels BTP (Sage, Costructor, Obat, Batappli, etc. : prix non vérifiés), généralistes (Indy, Tiime, Abby, Pennylane, Dext), 100+ PA, experts-comptables (intègrent la prestation), CAPEB/FFB. Faiblesse exploitable : l'éditeur ne fait pas la migration ni l'accompagnement humain "au téléphone, chez l'artisan". Faiblesse du service : tout le monde le donne gratuitement pour vendre autre chose.

## 5. Acquisition
Canaux : groupes Facebook/Reddit d'artisans, YouTube commentaires, Google Ads "facture électronique artisan plombier", partenariats comptables de petite taille, CAPEB départementales (formation payante possible), négoces de matériaux, plateformes d'artisans (Habitatpresto, etc.).
10 cibles/annuaires où trouver : (1) annuaire-entreprises.data.gouv.fr, NAF 43.21A/43.22A/43.32A/43.91B... (filtrage Sirene) ; (2) Pages Jaunes par métier et ville ; (3) CAPEB départementales (~100 unions) ; (4) FFB unions locales ; (5) CMA régionales (répertoire des métiers) ; (6) groupes Facebook "Artisans du bâtiment" ; (7) cabinets d'experts-comptables de 1-5 personnes (Ordre, annuaire) ; (8) agences de formation BTP ; (9) négoces de matériaux indépendants ; (10) coopératives d'artisans / groupements (Cobaty, Batiplus : non vérifié). Aucune cible nominative vérifiée dans cette session.

## 6. Cadre légal et responsabilité
- Ne pas donner de conseil fiscal/juridique : rester sur "assistance technique et paramétrage". Risque d'exercice illégal de la consultation juridique ou de l'expertise comptable : à valider avec un avocat/ordre (hypothèse, non vérifiée à la source).
- Accès aux données de facturation : contrat de sous-traitance RGPD (art. 28), minimiser l'accès, jamais de mots de passe conservés. Vérifier cnil.fr (accessible).
- Statut : micro-entreprise (étudiant, ACRE possible, à vérifier). Assurance RC pro : devis à demander (ordre de grandeur 150-400 EUR/an, hypothèse). CGV limitant la responsabilité, pas d'engagement de résultat.

## 7. Trajectoire 3 ans (hypothèses, Faible)
- 6 mois (06/2027) : 15-40 clients, 2-6 kEUR CA cumulé.
- 12 mois (12/2027, après la date d'émission) : 40-120 clients, 6-20 kEUR. Pic de demande en T2-T3 2027.
- 36 mois : la demande ponctuelle disparaît après 2028. Seul scénario durable : transformer la base en (a) service récurrent de gestion des factures/relances (9-19 EUR/mois, churn élevé) ou (b) outil pour comptables (white label). CA 36 mois réaliste : 15-40 kEUR cumulé hors pivot. Pas de produit défendable aujourd'hui.

## 8. Barrière à l'entrée et saturation
Aucune barrière (savoir-faire copiable, contenu gratuit abondant). Saturation : déjà forte (CAPEB, éditeurs, comptables, 100+ PA, blogs). Fenêtre : jusqu'à ~T4 2027, puis demande résiduelle.

## 9. Plan 90 jours (budget 400 EUR max)
- S1 : relire sources officielles (impots.gouv.fr FAQ, liste PA), rédiger fiche BTP 2 pages ; 0 EUR.
- S2 : landing page + formulaire (domaine ~12 EUR) ; 12 EUR.
- S3-S4 : 15 entretiens téléphoniques d'artisans (groupes FB, CAPEB locales) : question "qu'avez-vous fait / combien paieriez-vous" ; 0 EUR.
- S5-S6 : Google Ads test 150 EUR ; 3 posts dans groupes ; objectif 30 leads.
- S7-S8 : vendre 10 mises en service à 149 EUR (prévente) ; devis RC pro ; création micro-entreprise ; ~0-100 EUR.
- S9-S10 : livrer, chronométrer, récolter témoignages ; contacter 10 comptables pour partenariat 20 % de commission.
- S11-S12 : décision. Budget total ~300 EUR.

## 10. Critères d'arrêt chiffrés
- < 10 entretiens sur 15 reconnaissent le problème, ou < 3 sur 15 acceptent de payer ≥ 99 EUR : arrêt.
- CPL Google Ads > 40 EUR ou < 5 % de conversion lead -> vente : arrêt du canal.
- < 5 ventes à 149 EUR en 8 semaines : abandon.
- Temps de livraison > 4 h par client : abandon.

## 11. Ce qui doit être vrai et test rapide
1. Les artisans sans logiciel avec PA incluse sont nombreux en 2027 (test : 15 appels). 2. Ils paient ≥ 99 EUR plutôt que de demander au comptable (test : prévente). 3. Pas de report du calendrier 2027 (vérifier impots.gouv.fr mensuellement ; un report ferait glisser la demande). 4. Pas de gratuité qui écrase l'offre (CAPEB/Costructor déjà gratuits : risque principal).
Test < 500 EUR / 2 semaines : landing + 150 EUR d'annonces + 15 appels ; succès = 5 pré-inscriptions payantes ou 20 leads qualifiés.

## Verdict
TESTER PETIT, sans investissement : revenu ponctuel plafonné (~1,5 MEUR SAM hypothétique), concurrence gratuite forte. Intéressant seulement comme service-test rapide et comme porte d'entrée vers des comptables partenaires. Ne pas construire de produit.

## Sources (consultées 2026-12-19, via moteur de recherche ; pages officielles non lisibles)
- economie.gouv.fr/actualites/facturation-electronique-entre-entreprises-coup-denvoi-de-la-reforme (résumé)
- entreprendre.service-public.gouv.fr/actualites/A18953 (résumé)
- economie.gouv.fr/actualites/facturation-electronique-la-liste-des-101-premieres-plateformes-agreees
- questions.assemblee-nationale.fr/dyn/17/questions/QANR5L17QE10484.pdf
- capeb.fr (partenaires Costructor, Sage ; sanctions 2026-03-16 et 2026-05-18 ; chiffres clés 2026)
- kohenavocats.fr/2026/09/09/... ; banque.meilleurtaux.com (2026-10) ; indy.fr ; propulsebyca.fr ; legifiscal.fr
