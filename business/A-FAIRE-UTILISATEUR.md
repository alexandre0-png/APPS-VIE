# À faire par l'utilisateur (ce que l'agent ne peut pas faire)

Mis à jour le 2026-12-19. Cocher au fur et à mesure.

## Slot A : pré-audit d'accessibilité (priorité 1)
- [ ] Sur votre ordinateur : `cd business/projets/audit-accessibilite && npm install && npx playwright install chromium && ./test.sh` (attendu : TESTS OK).
- [ ] Vérifier `urls.txt` (27 URL non vérifiées) : le site vend en ligne ? la société a plus de 10 salariés ou plus de 2 M€ de CA ? (mentions légales + Pappers). Retirer les autres.
- [ ] Lancer `node scan.js urls.txt`, relire chaque rapport, vérifier à la main les 3 défauts avant d'écrire.
- [ ] Choisir un statut : micro-entreprise (déclaration avant le premier euro), contacter votre PEPITE pour le statut étudiant-entrepreneur.
- [ ] Devis RC pro (obligatoire avant la première vente) ; faire relire les conditions de vente par un juriste.
- [ ] Compléter dans `messages/email-1.md` : SIRET, adresse postale, e-mail d'expéditeur, lien de désinscription. Poser les questions [INCERTAIN] de `messages/conformite.md` à la CNIL.
- [ ] Envoyer vous-même les messages (60 en 2 semaines). Je ne les envoie jamais.
- Critère d'arrêt : moins de 2 rendez-vous et 1 devis accepté après 60 messages.

## Slot B : hub cyber (newsletter + job board)
- [ ] Choisir le nom (favori : Le Pont-Levis) et vérifier INPI + nom de domaine + comptes LinkedIn.
- [ ] Choisir l'outil d'envoi hébergé en UE et brancher le formulaire (`ACTION_FORMULAIRE_A_CONFIGURER`).
- [ ] Compléter mentions légales et notice RGPD dans `projets/cyber-hub/site/index.html`.
- [ ] Revérifier les 15 offres de `offres-seed.md` et demander l'accord des employeurs avant de les afficher.
- [ ] Faire relire `juridique.md` (numéros d'articles de mémoire) par un juriste.
- Critère d'arrêt : moins de 100 inscrits et 2 recruteurs prêts à payer à la semaine 6-8.

## Transversal
- [ ] Vérifier à la source (Légifrance) : montants d'amende EAA, promulgation de la loi NIS2/Résilience.
