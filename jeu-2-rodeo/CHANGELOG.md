# Jeu 2 : Rodéo / WILD RUSH — journal des décisions

Décisions de développement prises sans demander (modifiables dans `GameConfig`).

- 2026-12-04 Saut-lasso : commande unique « maintien » (appui en selle = saut, maintien en l'air = lasso). Raté = chute et fin de partie.
- 2026-12-04 Boss : colère suspendue pendant le combat ; boss uniquement via la mission boss (6 variantes de buffle sur 9) à 500 m.
- 2026-12-04 Variantes : 9 par espèce, poids = rareté × (1 + gain × progression) ; progression = (distance + 25 % du record) / 6000 ; variantes possédées ×2.
- 2026-12-04 Départ au canon : tir à 46 studs/s, animal de départ garanti, premier lasso automatique (`CannonAutoHold`).
- Sons : aucun asset existant pour le Rodéo ; les emplacements `GameConfig.Sounds` restent vides (pas de téléversement sans accord de l'utilisateur).
- Publication : `tools/publish.sh --confirmed` (tests, build, version privée en un appel). Versions publiées : 8 (beb7b84), 9 (53e5554). Version 10 (canon, a8e2059) publiée sur autorisation durable de l'utilisateur (publication privée autonome, versions vérifiées uniquement).
