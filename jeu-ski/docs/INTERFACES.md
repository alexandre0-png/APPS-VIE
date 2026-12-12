# Interfaces entre systèmes (à compléter par les sessions responsables)

Chaque session remplit sa section dès qu'un système est exposé : nom, objectif, fonctions/événements, paramètres, retours, dépendances, permissions, état des tests, problèmes connus.

## PlayerData (Technique)        — à définir
## Economy (Économie) — Phase A livrée (valeurs), service en Phase B
Config (lecture seule, ReplicatedStorage/Config) : `Rewards` (activités, `payout`, `placeFactor`), `Economy` (anti-farm, plafonds, budgets de missions, onboarding, XPRatio), `Progression` (`xpToNext`, `levelFromXp`, `totalXpForLevel`, `rankForLevel`, licences, maîtrise, réputation), `Prices` (`priceOf(tier, slot)`, `kitCost`), `Missions` (données, `pickDaily`, `pickWeekly`).
Service (Phase B, serveur uniquement) : `Economy.grant(player, reason: string, amounts: {coins?, tokens?, xp?, reputation?}) -> (ok: boolean, granted: table)`. Applique anti-farm et plafonds, journalise la transaction, refuse toute valeur venue d'un Remote. Appelants : Compétitions (résultat de course serveur), Missions, Boutique (jamais de prix en pièces codé en dur).
Dépend de : PlayerData (solde, XP, réputation, historique anti-farm). Permissions : aucun Remote ne transporte de montant.
Services Phase B (logique pure, config et grant injectés) : `Progression.new(cfg)` (`addXp`, `addReputation`, `addMasteryXp`, `applyActivityResult`, `licenses`, `canAccess`, `rank`), `Missions.new(cfg)` (`refresh`, `onEvent`, `claim(state, id, grant)`, `view`). Remote client unique prévu : `ClaimMission(id: string)`, aucune autre donnée ; le serveur ne lit aucun montant du client.
Tests : `lune run tests/economy.test` (353 réussis), `lune run tests/services.test` (40 réussis). Problèmes connus : voir docs/ECONOMIE.md §6.
## Physique/Contrôles (Gameplay)  — à définir
## Tracks/Records (Environnement + Compétitions) — à définir
