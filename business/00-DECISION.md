# Décision : quoi vendre, à qui, sous quel statut

Date de l'analyse : 2026-12-20. Hypothèses : résident fiscal en France, personne physique, aucun capital, aucune audience existante, capacité de production élevée (web, PWA, Luau) grâce à Claude. Si une hypothèse est fausse, la conclusion peut changer (voir « Ce qui ferait changer la décision »).

## 1. Décision

**Service : site professionnel d'une page (+ prise de contact / demande de devis) pour artisans, commerces et indépendants locaux, au forfait.**

- Offre : 490 € HT à la livraison du site, option maintenance 29 €/mois. Page de vente prête : `business/site-vitrine-48h/index.html`.
- Cible : TPE locales sans site, ou avec un site illisible sur mobile.
- Livraison : site statique (HTML/CSS), hébergement gratuit en général, nom de domaine à la charge du client (environ 35 €/an selon e-monsite).

## 2. Pourquoi ce choix (raisonnement)

Le facteur limitant d'un lancement à zéro est la **distribution** (trouver des acheteurs), pas la production. Tout produit vendu en ligne sans audience convertit à ~0. Un service B2B local se vend par contact direct : le retour du marché arrive en quelques jours, sans audience préalable. Le coût de production d'un site d'une page est faible avec Claude, donc la marge reste haute même à prix bas.

| Famille | Prix de marché relevé | Verdict |
|---|---|---|
| **Site 1 page pour TPE** | 420 à 950 € (médianes, 6 sources) ; vitrine 3-6 pages 1 000 à 2 000 € ; maintenance 50 à 60 €/mois (Dibodev, relevé 1er nov. 2026) | **Retenu.** Vente directe, cash rapide, marge haute |
| Produits numériques (templates, ebooks) | Gumroad 10 % + 0,50 $ (30 % via Discover) ; Lemon Squeezy 5 % + 0,50 $ (+1,5 % hors US) ; Payhip 5 % | Rejeté en premier lancement : sans audience, 0 vente. Une fois 20 € net 17 à 19 €, il faut ~100 ventes/mois pour ~1 900 € |
| Creator Store Roblox (plugins/modèles en USD) | 100 % du net, hors taxes et frais de paiement ; compte vendeur Stripe, compte vérifié par ID ou contrôle d'âge | Complément possible, pas le cœur : même problème de découverte |
| Logiciel sur mesure PME | Outil simple 5 000 à 12 500 € ; application métier 13 500 à 50 000 € | Phase 2, une fois 2-3 références obtenues |
| Freelance TJM | Développeur médian 520 €/jour (tjmetre), marché « tendu » côté candidats (8 candidatures par offre, Freeland oct. 2026) | Plan de repli si les ventes locales ne démarrent pas ; suppose un CV et des références que je ne connais pas |
| Panier moyen plateformes | 243 € en « site et développement » sur ComeUp (T3 2026), WordPress 306 € | Confirme que 490 € pour un site soigné livré vite se situe dans la fourchette |

Concurrence : les constructeurs (e-monsite 5,50 €/mois, Webador 5,50 €/mois, SiteW 8 €/mois) tirent le prix bas. La différenciation tient à « zéro effort pour le client » : il fournit ses infos, le site est livré, sans abonnement obligatoire.

## 3. Économie unitaire (calcul, hors impôt sur le revenu)

- 1 site : 490 € HT. Cotisations micro : 21,2 % (BIC services) ou 25,6 % (BNC), soit 365 à 386 € nets de cotisations. La catégorie exacte est fixée à l'immatriculation selon le code APE (confiance moyenne sur le classement d'un développeur web ; le guichet unique tranche).
- 4 sites/mois = 1 960 € de CA/mois, 23 520 €/an : sous le plafond micro services (83 600 €) et sous le seuil de franchise de TVA services (37 500 € ; 41 250 € la 2e année de dépassement toléré).
- Objectif réaliste de lancement : 1 vente par semaine. Hypothèse de conversion en prospection à froid : 1 à 3 % (confiance basse, c'est une estimation, aucune donnée mesurée ici). À 2 %, 4 ventes demandent ~200 contacts qualifiés.
- Ce qui invalide le modèle : 0 réponse sur 100 contacts bien ciblés. Alors changer de cible ou d'accroche avant d'ajouter des contacts.

## 4. Statut juridique (comparaison)

Chiffres 2026 vérifiés sur impots.gouv.fr, service-public.fr, Bpifrance Création, Urssaf.

| Statut | Quand | Lecture |
|---|---|---|
| **Micro-entrepreneur** | Démarrage, CA < 83 600 € (services) | **Retenu.** Immatriculation gratuite au guichet unique, cotisations seulement si CA > 0, déclaration mensuelle ou trimestrielle sur autoentrepreneur.urssaf.fr |
| EI au réel | Charges importantes à déduire | Inutile ici : charges quasi nulles |
| EURL / SASU | CA régulier > ~50 k€, besoin d'une structure, associés | Plus tard. Coûts de comptable et formalités dès le jour 1 |
| Portage salarial | Pas de souhait de créer une entreprise | Frais de gestion élevés, pas pensé pour un produit récurrent |
| Aucun statut | Vente occasionnelle | Impossible pour une activité régulière, elle doit être déclarée |

Taux micro 2026 : vente 12,30 % ; services BIC 21,20 % ; BNC 25,60 %. Versement libératoire de l'impôt : 13,3 % / 22,9 % / 27,8 % si éligible. ACRE : depuis le 1er janvier 2026, plus attribuée automatiquement, réservée à certains profils ; pour les micro, taux minoré à 75 % du taux normal à partir du 1er juillet 2026 (BNC 19,2 %, BIC services 15,9 %). Ne pas compter dessus avant d'avoir vérifié son éligibilité.

Obligations à prévoir (confiance haute sauf mention) :
1. Facture avec SIRET, date, détail, mention « TVA non applicable, art. 293 B du CGI » tant que sous le seuil.
2. Conditions générales de vente et devis signé avant travail (B2B). Délai de paiement par défaut 30 jours, pénalités de retard et indemnité forfaitaire de 40 € à mentionner.
3. Prospection par email en B2B : autorisée vers des adresses professionnelles si le message concerne l'activité du destinataire, avec identité claire et lien de désinscription (position CNIL, non revérifiée dans cette session, confiance moyenne).
4. Formulaire de contact : mention RGPD (finalité, durée, contact).
5. Compte bancaire dédié obligatoire au-delà de 10 000 € de CA deux années de suite (confiance moyenne, non revérifié) ; en ouvrir un dès le départ.
6. Assurance RC Pro : non obligatoire pour ce métier à ma connaissance, recommandée.

## 5. Ce que je ne peux pas faire, et qui bloque la mise en vente

| Étape | Qui | Détail |
|---|---|---|
| Créer l'activité | **Toi** | formalites.entreprises.gouv.fr, pièce d'identité, déclaration d'activité « création de sites internet ». Gratuit. SIRET sous quelques jours |
| Compte bancaire | **Toi** | Dédié à l'activité |
| Remplir la page de vente | **Toi** | Nom, SIRET, email, téléphone (balises `{{...}}` dans le HTML) |
| Choisir la ville / zone de prospection | **Toi** | Je génère ensuite la liste de prospects sans site (données de lieux publiques) |
| Envoyer les premiers messages | **Toi, après validation** | Je rédige, tu valides, aucun envoi automatique de ma part |
| Encaisser | **Toi** | Virement ou lien de paiement après devis signé |

## 6. Plan d'exécution et critères de réussite

1. **J0** : immatriculation (toi). Critère : SIRET reçu.
2. **J1** : remplir `{{...}}` dans `business/site-vitrine-48h/index.html`, héberger la page (hébergement statique gratuit). Critère : page en ligne, lisible sur mobile, formulaire/lien de contact qui aboutit.
3. **J2** : me donner une ville et 2 métiers cibles. Je produis 50 prospects sans site avec téléphone, plus 1 démo de site pour un métier. Critère : 50 lignes vérifiées.
4. **J3-J7** : 50 contacts (appel ou email validé). Critère : au moins 5 réponses ; sinon changer l'accroche.
5. **S2** : 1 premier client, devis signé, acompte 50 %. Critère : premier euro encaissé et site livré dans le délai promis.
6. **S4** : bilan. Continuer si ≥ 2 ventes sur 100 contacts ; sinon basculer vers freelance TJM ou changer de cible.

## 7. Ce qui ferait changer la décision

- Tu as déjà une audience (réseaux, communauté Roblox) : le produit numérique ou le Creator Store passent devant.
- Tu es salarié avec clause d'exclusivité, étudiant boursier ou sous un régime particulier : vérifier la compatibilité avant d'immatriculer.
- Tu refuses tout contact direct avec des prospects : le service local perd son avantage.
- Les marchés étrangers non vérifiés ici (hors France) : cette analyse ne couvre que la France.

Limites : « tous les marchés » n'est pas faisable exhaustivement ; 5 familles ont été comparées sur données publiques datées de fin 2026. Aucune valeur de demande locale (nombre d'artisans sans site dans ta zone) n'a été mesurée : c'est l'étape 3.
