# Progression qui se ressent — données d'affichage, équilibrage et premier quart d'heure (Économie)

Tout vient du serveur (aucun nombre décidé ou recalculé par le client). Non testé en Studio ; chiffres issus de `tools/simulate_economy.luau` (`docs/SIMULATION-ECONOMIE.txt`, graine fixe).

## 1. Données pour l'interface
| Besoin | Source serveur | Contenu |
|---|---|---|
| Récap de descente | `DescentResult` (s2c) | `recap { distance, durationSec, avgSpeed, maxSpeed, tricks, trickScore, bonusFirstTime, bonusRecord, repeatMultiplier }`, gains `coins/xp/tokens/reputation` (total versé), `record`, `cooldownSec`, `reason`, `progress { level, levelBefore, xp, xpIntoLevel, xpIntoLevelBefore, xpToNext, rank, levelsGained, ranksReached, newLicenses }` |
| Déblocages mis en avant | `progress.newLicenses`, `progress.ranksReached` | licences (donc pistes qui s'ouvrent via `Progression.canEnterTrack`) et rangs franchis |
| Mission terminée en jeu | `MissionReady` (s2c) | `{ id, kind, titleKey, reward }`, toast discret, jamais bloquant |
| Écran de réclamation | `ClaimMission(id)` (booléen) puis `MissionClaimed` | `MissionClaimed` (s2c) `{ id, ok, reason?, granted { coins, xp, tokens, reputation } }` (montants réels pour l'animation) |
| Missions du jour/semaine | `RequestMissions` / `MissionsUpdated` | missions, progression, `resets` |
| Série de connexion | `RequestStreak` / `ClaimStreak` | `{ count, claimedToday, nextCount, position, nextReward, rewards[7], resetAt }` ; réclamer : table `{ ok, reason, granted { coins } }` |
| Carnet de découvertes | `RequestDiscoveries` | `{ entries { id, nameKey, sector, category, discovered, reward }, found, total }` ; aucune position pour un point non découvert |
Notes : `maxSpeed`, `tricks` (= `tricksLanded`) et `trickScore` viennent du `summary` de la Glisse (figures validées en snowpark seulement, 0 ailleurs). Aucune récompense de série ni de découverte ne dépend d'un achat.

## 2. Équilibrage (simulation 90 jours x 2 h/jour)
- Premier équipement (500 pièces, plusieurs objets à ce prix dans la boutique : casque, accessoire, emotes) : médiane 11 min (débutant), 8 min (moyen), 7 min (expert) ; 16 min sur la graine de référence.
- Premier niveau : niveau 2 dès la première descente (14 XP) ; niveau 5 (licence bleue) à ~0,3 h ; niveau 10 à ~2 h (débutant).
- Série de connexion : 50 à 250 pièces par jour (moyenne 116), soit ~4 % du revenu ; missions : 21 à 28 % ; total < 35 % (seuil de révision 40 %).
- Farm : un joueur qui ne fait que des courses 6 h/jour plafonne à ~10 800 pièces/jour (plafond souple 10 000, dur 16 000) ; exploration unique par point (1 640 pièces au total) ; la répétition réduit pièces, jetons et réputation.
- Zéro pay-to-win : aucun champ de performance dans `Items`, `Prices`, `Products` (tests `config`, `shop`, `economy.test`) ; les passes ne font que multiplier pièces/XP de descente et d'exploration (confort de temps) ; la série, les missions et la saison ne se paient pas.

## 3. Premier quart d'heure d'un profil vierge : ce qui peut perdre le joueur
| # | Risque | Constat | Action proposée (propriétaire) |
|---|---|---|---|
| 1 | Tutoriel de 12 étapes avant tout gain | la prime de tutoriel exige « done » ET une action réelle ; le tutoriel peut finir sans avoir roulé | finir le tutoriel par une vraie descente guidée (Interface) |
| 2 | Aucun retour après une descente | corrigé : `DescentResult` (gains, record, délai, raison) | afficher le récap en 3 s, passable d'un tap (Interface) |
| 3 | Objectif suivant invisible | 500 pièces atteignables en ~3 descentes | afficher « prochain objectif » (barre vers le premier objet à 500) (Interface/Boutique) |
| 4 | Contre-la-montre solo : délai de 5 min par piste/mode sans gain | `SoloCooldownSeconds = 300` | message explicite dans `RaceResult` ; proposer une autre piste (Compétitions/Interface) |
| 5 | Pistes bleues à partir du niveau 5 | ~18 min de jeu : le joueur voit des remontées fermées | afficher le niveau requis (`LiftDeniedMinLevel`, `Progression.canEnterTrack`) et le temps estimé (Interface/Montagne) |
| 6 | Répétition de la même piste verte | 2e passage payé 80 %, 3e 60 % | le récap affiche `repeatMultiplier` ; suggérer une autre piste (Interface) |
| 7 | Premier point d'intérêt | `belvedere_prairie` (130 pièces) près du départ de la Prairie : bon hameçon | l'annoncer sur la carte et dans le carnet (Interface) |
| 8 | Récompense de série oubliée | réclamation manuelle, 50 pièces le premier jour | toast discret à la connexion (Interface) |
| 9 | Missions du jour sans lien avec le premier quart d'heure | `daily.descents_3` (3 descentes) atteignable en ~10 min | mettre la mission de descentes en tête (Interface) |
