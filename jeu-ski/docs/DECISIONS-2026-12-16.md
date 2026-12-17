# Décisions du 2026-12-16 (utilisateur : « prends les décisions », exécutées par la session de pilotage)
> **Historique, dépassé le 2026-12-17** : les 5 produits ont été créés puis mis EN VENTE (« publie en live »), et la version 4 est publiée en privé. État courant : `docs/VERIFICATION.md` et `A_FAIRE_UTILISATEUR.md`.

Toutes renversables par l'utilisateur. Rien n'est créé, publié ni mis en vente (à cette date).

1. **Prix : plus de limite (instruction explicite de l'utilisateur).** Le seuil de 300 R$ avec confirmation produit par produit est supprimé. Season Pass remis à **399 R$** (ma baisse à 299 est annulée). Les prix restent des propositions modifiables ; zéro pay-to-win inchangé (cosmétique, passes de confort plafonnées).
2. **Catalogue de 5 produits conservé** (Station VIP 299, Double progression 299, Season Pass 299, Pack Départ 99, Pack Montagne 249). Double progression reste limitée au roam, plafonnée, jamais sur course/bataille/freestyle. Création des produits dans le Creator Hub par l'utilisateur ; ids saisis ensuite dans `Config/Products`, `onSale` reste `false` jusqu'à « publie en live ».
3. **Modèles 3D : import manuel dans Studio**, sans clé Open Cloud. Copie dans `jeu-ski/assets/`. Guide : `docs/GUIDE-IMPORT-MODELES.md`.
4. **Test Studio : en deux temps.** Test 1 avec pièces de substitution dès que l'utilisateur ouvre Studio (ne dépend pas des modèles). Test 2 après import des modèles. Checklist : `docs/CHECKLIST-TEST-STUDIO.md`. Le test lui-même reste à l'initiative de l'utilisateur.
