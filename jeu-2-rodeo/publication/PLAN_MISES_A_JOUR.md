# Rodéo / WILD RUSH : plan de mises à jour après le lancement (6 semaines)

Principe : une mise à jour par semaine, petite et sûre, construite sur ce qui existe déjà dans le code (aucune refonte). Chaque semaine : tests Lune, `stylua`, `rojo build`, publication **privée**, test Studio par l'utilisateur, puis mise en ligne. Les animaux, îles et niveaux restent gratuits ; aucun achat aléatoire ; aucun nouveau prix sans accord de l'utilisateur.

## Données à relire chaque lundi (Creator Hub > Analytics)
- Rétention J1 / J7, durée moyenne de session, nombre de courses par session.
- Entonnoir : tutoriel terminé, première capture, niveau 1 validé, île 2 ouverte.
- Économie : pièces gagnées par course (caisses de pièces), pièces dépensées en habitats, seconde chance en pièces vs Revive en Robux.
- Achats : conversion par produit, remboursements, produits jamais achetés.
- Erreurs : console du serveur en direct (Developer Console), lignes rouges.

Outil d'équilibrage : `tools/economy_sim.py` (sections économie, rétention, `luasync`) recalcule les tableaux avant toute retouche de coûts ou de récompenses.

## Semaine 1 : stabilité et sons
- Corriger les retours du lancement (bugs, textes, mise en page mobile).
- Ajouter les sons manquants (`GameConfig.Sounds` : saut, lasso, capture, chute, caisse), sons originaux ou de la bibliothèque Roblox.
- Animal de la semaine : déjà automatique (choix déterministe par semaine UTC). Annoncer le premier dans la mise à jour.

## Semaine 2 : équilibrage selon les données
- Si moins de 60 % des joueurs finissent le niveau 1 de la Savane : baisser ses quotas (`ProgressionTables`) ou la difficulté de départ.
- Si la seconde chance en pièces est trop rare ou trop fréquente : ajuster les montants par île (1 000 à 20 000 pièces) après simulation.
- Ajuster la valeur des caisses de pièces et le revenu du zoo si l'écart entre îles est trop fort (multiplicateurs 1 / 1,4 / 1,9 / 2,5 / 3,2).

## Semaine 3 : nouvelles variantes
- 9 nouvelles variantes de couleur pour 1 ou 2 espèces populaires (données dans `Variants.lua`, recoloration déjà gérée par le jeu, aucun nouveau modèle).
- Mettre en avant une variante Légendaire dans une miniature (rendu avec `blender/v8_publication.py`).

## Semaine 4 : premier événement
- Événement d'une semaine sur la piste d'événements temporaires (§14.2 du doc économie, **pas encore codée** : c'est le gros morceau de la semaine). Récompenses en pièces et décor cosmétique, rien de payant.
- Calendrier de 30 jours : vérifier la fin du premier cycle (jour 30, Arche du grand rodéo) et le redémarrage.

## Semaine 5 : nouvelle île (contenu en sommeil)
- Réveiller une île déjà écrite et mise en sommeil (`Islands.Dormant` : Désert, Canyon violet, Montagnes enneigées) comme 6e île, avec 5 niveaux et ses espèces, après validation de l'utilisateur.
- Ouvrir sur le bateau une zone aujourd'hui marquée « bientôt » (Arctique ou Aquatique) si l'île le justifie.

## Semaine 6 : bilan et suite
- Relire toutes les données des semaines 1 à 5, décider avec l'utilisateur : nouvelle île, nouveaux boss, ou retour des fonctions masquées (`Launch` : construction du zoo, piste de saison) avec leurs produits (`Sale = true` seulement si l'effet est visible).
- Nouvelles miniatures et icône saisonnière si une fête tombe dans la période (personnalisation des miniatures de la page d'accueil).

## Ce que ce plan ne promet pas
- Aucune date publique : les dates dépendent des tests Studio de l'utilisateur.
- Aucun nouveau produit Robux sans décision explicite de l'utilisateur.
- Pas de contenu repris d'un autre jeu.
