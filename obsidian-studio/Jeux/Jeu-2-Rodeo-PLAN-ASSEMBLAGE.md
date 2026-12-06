# Rodéo : plan d'assemblage (2026-12-06)

Règle : une seule session intègre la branche principale, claude/jolly-cannon-w2wx5h (session Jeu 2). Les autres sessions ne fusionnent jamais dans la principale.

| Session | Branche | Rôle | Ne touche pas à |
|---|---|---|---|
| Jeu 2 (intégrateur) | claude/jolly-cannon-w2wx5h | fusions, câblage des modèles savane, tests, revue, publication privée | — |
| Zoo-visiteurs | claude/rodeo-zoo-visiteurs | adapter au crédit ZooNameCredit, pousser | la principale |
| Blender | claude/rodeo-modeles-savane | pousser la note Assets-crees.md (section Rodéo modèles v3) | le code |
| Boss | claude/rodeo-boss-lion | niveau 5 de la savane, après câblage des modèles sur la principale | AnimalConfig, Dex, ZooData |
| Achats | claude/rodeo-achats-skins | fini ; corrections seulement si la revue remonte un bug | — |
| Personnalisation | claude/rodeo-zoo-personnalisation | fini ; corrections seulement si la revue remonte un bug | — |

## Ordre
1. Zoo-visiteurs pousse la version adaptée au crédit ZooNameCredit, tests verts.
2. Blender pousse la note. Les identifiants sont déjà connus.
3. Jeu 2 fusionne zoo-visiteurs, puis modeles-savane, dans la principale. Il câble les 5 modèles dans AnimalConfig, Dex et ZooData.
4. Jeu 2 lance la suite complète, puis la revue QA et la revue sécurité (produits, DataStore, Remotes) sur la principale fusionnée.
5. Jeu 2 corrige les défauts critiques ou élevés, puis publie en privé.
6. Boss rebase sur la principale, branche le niveau 5 avec les 5 modèles, publie en privé.

## Décisions
- Produit 3740428310 : mécanisme ZooNameCredit, nom par défaut « Mon zoo ».
- Aucun produit en vente sans « publie en live ».
