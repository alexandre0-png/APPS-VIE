# Jeu 2 : Rodéo / WILD RUSH — journal des décisions

Décisions de développement prises sans demander (modifiables dans `GameConfig`).

- 2026-12-04 Saut-lasso : commande unique « maintien » (appui en selle = saut, maintien en l'air = lasso). Raté = chute et fin de partie.
- 2026-12-04 Boss : colère suspendue pendant le combat ; boss uniquement via la mission boss (6 variantes de buffle sur 9) à 500 m.
- 2026-12-04 Variantes : 9 par espèce, poids = rareté × (1 + gain × progression) ; progression = (distance + 25 % du record) / 6000 ; variantes possédées ×2.
- 2026-12-04 Départ au canon : tir à 46 studs/s, animal de départ garanti, premier lasso automatique (`CannonAutoHold`).
- Sons : aucun asset existant pour le Rodéo ; les emplacements `GameConfig.Sounds` restent vides (pas de téléversement sans accord de l'utilisateur).
- Publication : `tools/publish.sh --confirmed` (tests, build, version privée en un appel). Versions publiées : 8 (beb7b84), 9 (53e5554). Version 10 (canon, a8e2059) publiée sur autorisation durable de l'utilisateur (publication privée autonome, versions vérifiées uniquement).
- 2026-12-04 Sensation du saut : délai de grace de 0,2 s après la fin de l'arc (le cavalier glisse, le lasso reste possible) ; le maintien redescend 2x plus vite qu'il ne monte au lieu de se remettre à zéro.
- 2026-12-04 Lasso raté : chute visible de 0,9 s (roulade, décélération) avant l'écran de fin, raison `Missed`.
- 2026-12-04 Boss lisible : bandeau de 6 cases en haut de l'écran (rouge clignotant = couloir visé, blanc pendant la charge, vert = sûr).
- 2026-12-04 Pose procédurale : bras droit levé pendant le vol (R15, épaule `RightShoulder.C0`), remis à la normale à l'atterrissage, à la chute et en fin de course. Sens de rotation non vérifié (à voir dans Studio).
- Version 11 (c569bac : grace, chute visible, bandeau boss, pose) publiée en privé.
