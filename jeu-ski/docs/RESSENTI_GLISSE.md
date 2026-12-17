# Ressenti de glisse : auto-revue (2026-12-17)

Mesuré sous Lune (bancs et tests), relu ; rien n'a été joué dans Studio. Les réglages cités sont dans `GlisseConfig`.

| Moment | Ce qui est en place | Mesure / garde-fou | À juger dans Studio |
|---|---|---|---|
| Démarrage | Glisse installée à l'apparition (hors village : à pied d'emblée), poussée des bâtons jusqu'à 24 studs/s (ski) / 12 (planche) | test de démarrage réel | la poussée au départ est-elle assez vive ? |
| Arrêt | frein = chasse-neige (ski, 22 studs/s²) ou dérapage (planche, 62) ; menu ouvert : freinage doux, jamais de chute | glisse_client (pentes 8-35°) | distance d'arrêt confortable, sensation de dérapage planche |
| Chute | réception dure / de travers / salto à l'envers ; combo perdu affiché (snowpark) ; caméra sans tourbillon | glisse_sensations | lisibilité de la cause de chute (message court) |
| Relevé | nouvel appui (saut ou n'importe quelle direction) dès 0,45 s, auto en 1,4 s ; garde la moitié de la vitesse | glisse_sensations, edges | le relevé en mouvement n'enchaîne-t-il pas une 2e chute ? (grâce 1,5 s) |
| Réception | gerbe selon impact et vitesse, flexion d'amorti, secousse caméra, son « réception » | banc_freestyle | dosage de la secousse, son assez sourd |
| Caméra | FOV + recul selon la vitesse, suit la trajectoire en l'air (pas le salto), vibration légère au-delà de 55 % de la vitesse max ; mode confort = rien de tout cela | glisse_sensations (vibration) | mal des transports, collision caméra dans les forêts |
| Sons | vent léger / fort en fondu, glisse, carre, dérapage, décollage, réception, chute, portes, pas, combo validé / perdu (`Config/Sounds`) | glisse_client (rôles résolus) | volumes relatifs (`vol` dans Config/Sounds), sons approuvés par la modération |
| Figures | vrilles, grabs, backflip / frontflip, combos ×1,25 par figure (max ×3), chiffres flottants en snowpark | banc : 36/36 sauts, 12/12 saltos | un salto en ~0,85 s est-il lisible et faisable au tactile ? |
| HUD | message sous y 150, panneau sous `Ski_TopRightInset`, score centré, boutons tactiles sans chevauchement | glisse_hud_layout (4 tailles) | taille des boutons tactiles réels, lisibilité des chiffres |

## Ce que seul Studio peut juger
1. Vitesse ressentie (FOV, vent, vibration) à 60, 90 et 125 studs/s ; envie d'aller vite sans perte de contrôle.
2. Salto au tactile : Figure + glisser vers le bas du joystick pendant ~0,85 s, sans lâcher par erreur.
3. Animation procédurale R15 (signes des articulations : `GlissePose.SIGNS`) ; salto vu par un autre joueur (pivot, pose groupée non répliquée).
4. Volumes et timbre des 15 sons de glisse (synthétiques, qualité prototype).
5. Collision caméra et lisibilité en forêt / nuit ; mal des transports avec et sans mode confort.
6. Placement réel des boutons Recommencer / À pied sous les boutons Menu / Quitter d'Interface sur téléphone.
