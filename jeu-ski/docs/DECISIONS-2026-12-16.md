# Décisions du 2026-12-16 (utilisateur : « prends les décisions », exécutées par la session de pilotage)
Toutes renversables par l'utilisateur. Rien n'est créé, publié ni mis en vente.

1. **Season Pass : 399 → 299 R$.** Raison : rester sous le seuil de 300 R$ qui exige une confirmation produit par produit, prix unique cohérent avec VIP et Double progression, aucune valeur gameplay modifiée. Piste cosmétique uniquement, aucun palier achetable. Si l'utilisateur veut 399, il le dit et `Config/Products.luau` repasse à 399 avec confirmation explicite.
2. **Catalogue de 5 produits conservé** (Station VIP 299, Double progression 299, Season Pass 299, Pack Départ 99, Pack Montagne 249). Double progression reste limitée au roam, plafonnée, jamais sur course/bataille/freestyle. Création des produits dans le Creator Hub par l'utilisateur ; ids saisis ensuite dans `Config/Products`, `onSale` reste `false` jusqu'à « publie en live ».
3. **Modèles 3D : import manuel dans Studio**, sans clé Open Cloud. Copie dans `jeu-ski/assets/`. Guide : `docs/GUIDE-IMPORT-MODELES.md`.
4. **Test Studio : en deux temps.** Test 1 avec pièces de substitution dès que l'utilisateur ouvre Studio (ne dépend pas des modèles). Test 2 après import des modèles. Checklist : `docs/CHECKLIST-TEST-STUDIO.md`. Le test lui-même reste à l'initiative de l'utilisateur.
