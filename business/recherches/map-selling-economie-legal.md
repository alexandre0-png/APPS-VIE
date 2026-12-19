# Map selling (France) : économie et cadre légal

Date de recherche : 2026-12-19. Auteur : sous-agent (partie 2).

## Limites de cette recherche (à lire d'abord)
- Les domaines officiels (cnil.fr, economie.gouv.fr, service-public.fr, entreprises.gouv.fr, afnic.fr) n'étaient PAS accessibles en lecture directe depuis cette session (erreur DNS : hôtes hors liste autorisée). Tout ce qui suit vient de résumés de moteur de recherche qui citent ces pages. Aucune page officielle n'a été lue en entier. Confiance plafonnée à "moyenne" sauf mention contraire. Les outils Firecrawl décrits n'étaient pas appelables ici ; seuls WebSearch/WebFetch l'étaient.
- Aucun chiffre ci-dessous ne vient d'une capture de revenus de réseaux sociaux. Les fourchettes de conversion sont des HYPOTHÈSES, pas des faits.

## 1. Demande : combien de commerces n'ont pas de site ?
| Fait | Source | Date | Confiance |
|---|---|---|---|
| Baromètre France Num 2026 : 64 % des TPE/PME (0-249 salariés, 9 655 entreprises) ont un site ; 83 % ont au moins une solution de visibilité en ligne. Donc environ 36 % sans site (déduit, pas écrit tel quel) | https://www.entreprises.gouv.fr/espace-presse/barometre-france-num-2026-quatre-tpe-pme-sur-dix-utilisent-desormais-lintelligence | 2026 | Moyenne (résumé de recherche) |
| Baromètre 2025 (cité par Locam/Afnic) : 70 % ont un site, 20 % n'en ont pas "préférant d'autres canaux" (sous-échantillon 1 642) | https://www.locam.fr/wp-content/uploads/2025/07/web-et-entreprises-2025.pdf ; https://www.afnic.fr/wp-media/uploads/2026/02/Etude-Afnic-Reussir-Avec-le-Web-2025.pdf | 2025-2026 | Faible à moyenne (définitions et échantillons différents, 64 % vs 70 %) |
| Baromètre 2022 : 15 % sans site et jugeant ne pas en avoir besoin (agriculture, finance) | https://www.entreprises.gouv.fr/fr/actualites/france-num-decouvrez-donnees-du-barometre-2022 | 2022 | Moyenne |

Lecture : environ 20-36 % des TPE/PME sans site selon l'enquête, mais l'échantillon inclut les PME, les agences, les professions libérales. Pour les commerces de proximité, un grand nombre n'ont qu'une fiche Google ou une page Facebook/Instagram : "pas de site" ne veut pas dire "veut un site". Part des sans-site qui seraient acheteurs : inconnue (à mesurer avec le test). Le nombre exact de commerces français sans site n'a pas été trouvé en source primaire ; ne pas inventer un total. Pour un calcul bottom-up, l'INSEE (Sirene, base de données ouverte) donne le nombre d'établissements par code NAF et par ville, à croiser avec Google Maps.

## 2. Prix et modèle économique
Prix du marché (sources commerciales, confiance faible à moyenne) :
- La Fabrique du Net : budget médian TPE environ 3 500-4 000 EUR, site vitrine 2 000-8 000 EUR (agences). https://www.lafabriquedunet.fr/blog/cout-site-web/
- Codeur : freelance 280-400 EUR/jour, site vitrine environ 1 000 EUR, WordPress sur mesure 1 500-4 000 EUR. https://www.codeur.com/pages/quel-prix-site-vitrine
- Low-cost : Hostinger indique moins de 100 EUR pour un site simple ; hébergement mutualisé 3-10 EUR/mois. https://www.hostinger.com/fr/tutoriels/combien-coute-la-creation-dun-site-internet
Conclusion : une offre à 250-600 EUR est sous le freelance, au-dessus du DIY Wix/Jimdo ; le client paie pour ne pas s'en occuper.

Coûts de l'utilisateur (estimation, à vérifier chez les prestataires) : domaine 8-15 EUR/an ; hébergement statique gratuit (Cloudflare Pages/Netlify) ou 3-10 EUR/mois ; outil IA 20-40 EUR/mois ; e-mail d'envoi (domaine dédié) 5-10 EUR/mois ; temps : 1-2 h par démo.

Modèle (hypothèses) :
- Offre : création 390 EUR une fois + 19 EUR/mois (hébergement, domaine, modifs mineures). Fourchette de prix testée : 290-590 EUR.
- Entilement : cold e-mail B2B local : réponse 1-3 %, de la réponse à la vente 15-30 %. Soit 0,2-0,9 % des messages = vente. Prise de contact par téléphone/visite : 2-5 % de ventes par commerce réellement joint (hypothèse, à tester).
- 3 clients : environ 330-1 500 e-mails (cas central : 600 avec 0,5 %). Par téléphone : 60-150 contacts joints.
- Revenu pour 3 clients : 1 170 EUR + 57 EUR/mois. Cotisations micro 21,2 % (si BIC services) : environ 250 EUR. Coûts directs : 50-150 EUR sur 2 mois. Marge nette 3 clients : environ 750-900 EUR.
- Rentabilité : le récurrent (19 EUR/mois, 3 clients) ne finance que ses coûts ; le revenu vient du volume du setup. Churn des TPE élevé et non mesuré.
- Risque de prix : l'offre repose sur la qualité perçue ; sites générés par IA sans personnalisation = faible valeur.

## 3. Légal France
### 3.1 E-mail B2B (CNIL)
- Principe : prospection électronique vers un professionnel possible si information préalable et droit d'opposition (pas de consentement préalable) ; consentement préalable pour les particuliers. https://www.cnil.fr/fr/la-prospection-commerciale ; https://www.cnil.fr/fr/communication-electronique-quelles-regles. Confiance : moyenne-haute (citation CNIL via recherche).
- Condition : le message doit concerner la profession du destinataire ; sinon les règles B2C s'appliquent (FAQ CNIL, https://cnil.fr/fr/cnil-direct/question/2002, extrait tronqué). Un site web pour un commerce est en rapport avec son activité : défendable.
- Entrepreneur individuel : résultats non concluants. À vérifier avec la CNIL : une adresse nominative d'un artisan, EI ou profession libérale est-elle B2B ? La CNIL traite en général l'adresse professionnelle comme B2B si elle est utilisée pour son activité ; adresse personnelle (gmail prénom.nom) = prudence maximale. Confiance : faible, à vérifier.
- Obligations pratiques : identité de l'expéditeur, lien de désinscription fonctionnel, base légale (intérêt légitime), information RGPD à la première prise de contact (source des données), liste d'opposition, durée de conservation limitée. Reconstitution d'adresses : possible sous conditions (https://www.cnil.fr/fr/reconstitution-adresses-professionnelles-quel-cadre).
### 3.2 Téléphone
- Loi n° 2025-594 du 30 juin 2025 : depuis le 11 août 2026, démarchage téléphonique de consommateurs interdit sans accord préalable (opt-in) ; Bloctel supprimé. Sources : https://www.economie.gouv.fr/entreprises/bloctel-professionnels-reglementation ; https://www.actu-juridique.fr/affaires/droit-economique/reforme-du-demarchage-telephonique-mise-en-pratique-depuis-le-11-aout-2026/. Confiance : moyenne-haute sur la date.
- B2B : la CNIL indiquerait un régime d'opposition pour les professionnels (https://cnil.fr/fr/prospection-commerciale-par-telephone-hors-automate-dappel-quelles-sont-les-regles) ; un cabinet (Kohen, 2026-08-24) rapporte que l'intérêt légitime peut fonder un appel B2B si l'offre est en rapport avec la profession. Mais une fiche Bercy (https://www.economie.gouv.fr/cedef/fiches-pratiques/demarchage-telephonique-quelles-regles-sappliquent-aux-professionnels, 2026-08-21) existe et n'a pas été lue. Je n'ai pas pu lire le décret n° 2026-662 du 23 juillet 2026 (cité par des sources). INCERTAIN : à lire avant tout appel. Faire valider par la CNIL/un juriste, en particulier pour les entrepreneurs individuels (qui peuvent être traités comme consommateurs sur un objet hors profession). Horaires et fréquence : règles de l'arrêté de 2022, à vérifier.
### 3.3 Mentions obligatoires d'un site
- Mentions légales (LCEN) obligatoires pour tout éditeur, y compris EI (peut masquer son adresse perso avec l'hébergeur). https://www.economie.gouv.fr/entreprises/site-internet-mentions-obligatoires ; https://www.justice.fr/fiche/mentions-obligatoires-site-internet. Confiance : haute sur le principe, base exacte (art. 6 LCEN ou 1-1 modifié par SREN 2024) à confirmer sur Légifrance.
- RGPD : politique de confidentialité (art. 13-14) si formulaire ou collecte ; cookies : consentement sauf strictement nécessaires (lignes directrices CNIL) ; plus de déclaration CNIL du site depuis 2018. Les mentions du client doivent être les siennes (SIRET, adresse) : le prestataire livre, mais le commerçant est l'éditeur ; le contrat doit le dire.
### 3.4 Démo non sollicitée : nom, image, avis
- Aucune source solide trouvée. Risques : atteinte à la marque/nom commercial si la démo laisse croire à une affiliation ou est publique (INPI/droit des marques, à confirmer) ; droit d'auteur sur photos et textes copiés du commerce ou des réseaux ; avis Google : n'appartiennent pas au commerce, et les reprendre hors Google est restreint par les conditions de Google ; droit à l'image des personnes visibles sur des photos ; données personnelles des auteurs d'avis (RGPD).
- Pratique prudente : démo en privé, URL non indexée (noindex, mot de passe), non liée, avec mention "maquette"; pas de copie d'avis ni de photos de tiers ; textes et visuels génériques ou fournis par le client ; suppression sur demande.
### 3.5 Données Google Maps
- Conditions de Google Maps Platform : interdiction d'exporter/extraire/scraper le contenu Maps hors services ; mise en cache limitée des données Places (place_id exempté). Sources : https://cloud.google.com/maps-platform/terms/maps-service-terms ; https://developers.google.com/maps/documentation/places/web-service/policies. Confiance : moyenne (texte courant non lu directement, versions archivées vues ; clients EEA = conditions séparées). Conclusion : scraping de Maps = violation contractuelle probable ; l'API Places ne permet pas de constituer une base de prospects stockée durablement. Méthode sûre : recherche manuelle sur Maps, notes à la main limitées à des informations publiques de contact professionnel ; ou sources ouvertes (Sirene INSEE, annuaires) avec respect du RGPD. Vérifier : conditions Google et avis d'un juriste ; le droit des bases de données (producteur de base) s'applique aussi.

## 4. Statut de l'utilisateur
| Point | Fait | Lien officiel | Confiance |
|---|---|---|---|
| Statut étudiant-entrepreneur (SNEE) | Bac requis, validé par le comité Pépite ; valable une année universitaire, renouvelable ; D2E recommandé pour un étudiant ; demande sur snee.enseignementsup-recherche.gouv.fr. Articulation avec la micro-entreprise : non confirmée ici | https://www.service-public.gouv.fr/particuliers/vosdroits/F32313 | Moyenne |
| Micro-entreprise : plafond 2026 | Services : 83 600 EUR de CA (77 700 EUR en 2025) | https://www.economie.gouv.fr/entreprises/comment-creer-une-micro-entreprise | Moyenne |
| Cotisations | 21,2 % du CA (prestations de services BIC) ; BNC (profession libérale) est plus élevé ; classement de la création de sites : à vérifier (code APE, guichet unique) | https://www.economie.gouv.fr/entreprises/gerer-sa-micro-entreprise/micro-entreprises-quel-est-le-montant-de-vos-cotisations-sociales | Moyenne ; classement BIC/BNC incertain |
| TVA | Franchise en base : 37 500 EUR (tolérance 41 250 EUR) pour les services ; mention "TVA non applicable, art. 293 B du CGI" sur les factures | https://entreprendre.service-public.gouv.fr (fiche TVA) | Moyenne ; seuils parfois annoncés en baisse, à revérifier |
| ACRE | Pour les créations depuis le 1er juillet 2026 : exonération réduite à 25 % (50 % avant), non automatique, demande à l'Urssaf (délai 45 ou 60 jours selon les sources, à confirmer) ; décret 2026-69 | https://entreprendre.service-public.gouv.fr/actualites/A18795 | Moyenne ; délai et durée contradictoires |
| Avant le premier euro | 1) Déclarer l'activité sur le guichet unique (https://formalites.entreprises.gouv.fr) ; 2) obtenir le SIRET ; 3) choisir/ouvrir un compte dédié (obligatoire si CA > 10 000 EUR deux ans de suite) ; 4) mentions de facture ; 5) assurance RC pro à envisager ; 6) pas de facture avant l'immatriculation ; 7) contrat/CGV avec clause de cession des droits | https://www.urssaf.fr ; https://entreprendre.service-public.gouv.fr | Moyenne ; à vérifier |

Autres points à vérifier : cumul avec la bourse, la sécurité sociale étudiante et le statut fiscal (rattachement au foyer des parents), CFE (exonération la première année).

## 5. Conclusion et ce qui changerait la conclusion
- Faisable à capital faible (moins de 150 EUR) ; premier euro possible en 2-4 semaines après immatriculation ; risque principal : conformité de la prospection (téléphone, EI) et de la démo (marque, avis), puis la conversion réelle.
- Changeraient la conclusion : la lecture du décret 2026-662 et de la fiche Bercy sur le B2B téléphonique ; une conversion inférieure à 0,2 % ; une position de la CNIL sur les EI ; le classement BIC/BNC (cotisations).

## 6. Test à moins de 500 EUR ou 2 semaines
1. Jour 1-2 : lire les pages CNIL/Bercy (cnil.fr, economie.gouv.fr) et poser la question à la CNIL ou à une consultation gratuite (CCI, point d'accès au droit).
2. Jour 3-5 : immatriculer la micro-entreprise ; demander ACRE si pertinent.
3. Jour 5-14 : 100 commerces choisis à la main (Sirene + Maps), 100 e-mails en B2B à adresses professionnelles, démo privée en noindex pour 20 d'entre eux. Seuil de succès : au moins 2 réponses positives et 1 vente. Coût : domaine et outils 40-80 EUR.
