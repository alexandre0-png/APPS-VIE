# Scanner d'accessibilité (slot A)

Pré-diagnostic automatique d'une liste d'URL : défauts WCAG 2.x détectés par axe-core, rapport en français par site (3 défauts principaux, exemples de code, référence WCAG, critère RGAA indicatif) et `resume.csv` pour trier les prospects.

## Installation (sur VOTRE ordinateur)
```
cd business/projets/audit-accessibilite
npm install
npx playwright install chromium
./test.sh            # doit afficher TESTS OK
```

## Utilisation
1. Mettre une URL par ligne dans `urls.txt` (pages d'accueil de sociétés de plus de 10 salariés ; voir `cibles.md`).
2. `node scan.js urls.txt --out rapports --delay 3000`
3. Ouvrir `rapports/resume.csv`, trier par `critiques` puis `serieux`, relire chaque `rapports/<site>.md` avant d'écrire à quelqu'un.

## Limites à connaître
- Le scan couvre une partie seulement des critères RGAA : jamais écrire « non conforme » ou « conforme ». Écrire « nous avons constaté 3 défauts sur la page X ».
- Un seul passage sur la page indiquée, 3 secondes entre sites. Ne pas surcharger les serveurs des tiers.
- La correspondance RGAA est indicative. Vérifier à la main avant d'envoyer.
- Cet environnement cloud n'a pas accès aux sites tiers (réseau limité) : le scan de vrais sites se fait chez vous. Le code est testé ici uniquement sur des pages locales (`fixtures/`).
- Prospection : sociétés uniquement (pas d'entrepreneurs individuels), identité de l'expéditeur, lien de désinscription, offre liée à leur activité.
