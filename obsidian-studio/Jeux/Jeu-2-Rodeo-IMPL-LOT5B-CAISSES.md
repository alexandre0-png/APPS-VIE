# Rodéo : lot 5B, caisses d'argent (D11)

Branche `claude/jeu2-caisses`. Les gains de course viennent uniquement de caisses posées sur le parcours.

## Fait
- `Economy` : `crateFactor`, `crateValue`, `crateGain` (garde-fou), `CAPTURE_COINS = 0`. Supprimés : `runReward`, `captureReward`, `pickupValue`, 0,08 pièce/m.
- Génération (`Segments`, `TutorialCourse`) : `seg.Crates` remplace `seg.Coins` ; 6 caisses par 1 000 m. `GameConfig` : `CratesPerKm`, `CrateRadius`, `CrateY`, `CrateEdgeMargin` remplacent les réglages `Coin*` (hunks isolés).
- Serveur : contact par proximité dans le Heartbeat, caisse consommée (`Track:TakeCrate`), crédit immédiat, événement `CrateHit{Pos, Amount, Total, Coins}`. Captures à 0 pièce. `RunEnded.Breakdown` : `Crates`, `CrateCoins`, `MissionCoins`, `PerkCoins`, `Total` (plus de distance ni captures).
- Client : `FlightFX:CrateHit` (pièces qui jaillissent, compteur « +N »), écran de fin « CAISSES : n +X PIÈCES ».
- Tutoriel : 4 caisses ; textes des étapes 3, 5 et 9. Mission quotidienne « Récolter 400 pièces » (était 100).
- Doc économie §5 et §6, `tools/economy_sim.py` (modèle caisses, référence `legacy_income`).

## Valeurs
Base 30, facteur 1 → 2,5 sur 1 500 m, mult. d'île 1 / 1,4 / 1,9 / 2,5 / 3,2, 6 caisses/km, ramassage supposé 60 %, garde-fou 2 000 × île.

## Vérifié seulement par les mocks (rien testé en Studio)
Tests Lune : valeurs, bornes, garde-fou, densité générée, revenu moyen contre le doc, caisse non bloquante et consommée une fois (faux runtime serveur), captures à 0, client sans erreur. Non vérifié : rendu et placement visuel des caisses, animation, ressenti de la densité, rayon de contact réel.

## Risques
Taux de ramassage identique pour tous les profils (hypothèse) ; Débutant sur îles tardives -10 à -17 % ; « Collecteur » ramené à 10 % de la caisse pour garder son poids ; VIP/capacité multiplient désormais tout le revenu de course ; densité mesurée 5,4 à 6,7 selon l'île ; le temps virtuel du test client décale un contrôle « chute » (ignoré, non en échec).
