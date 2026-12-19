---
name: handoff
description: Écrit l'état de la session dans business/JOURNAL.md pour qu'une nouvelle session reprenne sans perte. À lancer en fin de session ou avant une pause.
---
Ajoute en haut de `business/JOURNAL.md` une entrée datée (format `## AAAA-MM-JJ`) contenant, en 10 lignes maximum :
1. Fait : fichiers créés ou modifiés (chemins exacts), commits.
2. Décisions prises et pourquoi.
3. Hypothèses non vérifiées et niveau de confiance.
4. Blocages (accès, hôtes réseau, informations attendues de l'utilisateur).
5. Prochaine action unique, précise et exécutable.
Mettre à jour `business/PROJETS.md` si un statut change. Ne jamais écrire de clé, mot de passe ou donnée personnelle. Committer sur la branche de travail.
