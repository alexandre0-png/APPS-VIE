# Rodéo : tutoriel de démarrage

Ce tuto décrit ce que le joueur voit en lançant le jeu. Les commandes et l'animal de départ viennent du code (version 60). Ce qui n'a pas encore été testé en Studio est signalé.

## 1. Le départ

- Tu arrives sur le **zoo-bateau**, ton point de départ (le hub).
- Tu possèdes déjà **le Buffle africain**, ton animal de départ, et **la Savane** est la seule zone ouverte.
- Ta sauvegarde commence avec 0 pièce, 1 espèce découverte (le Buffle) et 0 skin.

## 2. Commandes

| Action | Clavier | Manette |
|---|---|---|
| Tourner à gauche | A ou flèche gauche | |
| Tourner à droite | D ou flèche droite | |
| Sauter | Espace | Bouton A |
| Lasso (maintenir pour attraper) | E | X ou R2 |

Sur mobile, les boutons « SAUT » et « SAUT / LASSO » sont à l'écran.

## 3. Lancer une course

- Depuis le hub, tu démarres une course : l'animal court seul, tu le diriges.
- Tu gagnes des pièces en explorant, et des points de distance.
- Une course se termine si ton animal s'arrête (colère, obstacle).

## 4. Attraper un animal (lasso)

- Maintiens le lasso (E) près d'un animal sauvage : une barre « capture » se remplit.
- Une fois la barre pleine, l'animal rejoint ta collection et le Dex.
- Plus la capture est difficile (capture 1 à 5 dans le catalogue), plus la barre est longue.

## 5. Progression

- Chaque niveau de la savane demande des objectifs (découvertes, captures, distances).
- Les niveaux se débloquent à mesure que tu les termines.
- Après le **niveau 5** de la savane, le boss **Lion ancestral** est accessible. Il faut le vaincre pour ouvrir la Jungle.
- D'autres boss (Buffle alpha, Éléphant ancestral) sont au niveau 3 et 4 de la savane.

## 6. Le zoo

- Le zoo-bateau accueille les animaux que tu as capturés. Ils rapportent des pièces au fil du temps.
- Tu peux renommer ton zoo et le personnaliser (style, thème) avec des crédits de renommage.

## 7. Boutique

- La boutique propose des Game Passes (VIP, Double XP, Double zoo, Monture supplémentaire, Pass saisonnier) et des packs de pièces.
- Une rotation affiche chaque jour 3 offres.
- Les produits que tu possèdes sont marqués « POSSÉDÉ ».

## À vérifier en Studio (pas encore testé)

- Le lasso et la barre de capture, en partie réelle.
- L'affichage des modèles v4 (les cinq savane) : aujourd'hui, les espèces restent en forme procédurale tant qu'elles ne sont pas câblées.
- Le boss Lion ancestral et la monture de renfort.
- Un achat réel, avec le traitement du reçu.
- Le mode test (`GameConfig.TestUnlockAll = true`) ouvre tout au lancement : désactiver avant de tester la progression normale.
