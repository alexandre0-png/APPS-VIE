# Audit de friction — 2026-12-16 (lecture du code, claude/ski-integration @ 6df773d ; recoupé @ 4167f07)
> **Historique** : les points de cet audit ont été traités (contrat de repositionnement, OnLift, sons, client de bataille…). État courant : `docs/VERIFICATION.md`.
Rien n'est exécuté ni testé en Studio. Les sensations (réactivité, caméra, saccades, mobile/manette) ne se jugent que dans Studio.
Confirmé par grep : aucun son (`Instance.new("Sound")`, `SoundId`), aucun client de combat (`ThrowSnowball` jamais déclenché), `OnLift` absent du client, `notifyAction` jamais appelé hors UIController.

| Session | Points (n° du rapport) |
|---|---|
| Glisse | remontée écrasée par la glisse, CFrame réécrit à chaque frame (1) ; audio absent (2) ; chute dans le vide qui fige (3) ; refus de restart muets (4) ; chrono qui survit au respawn (5) ; skie dès l'apparition au village (6) ; pas de bouton tactile/manette pour déchausser (7) ; `findGates` toutes les 2 s (8) ; effets de neige locaux, qualité inutilisée (9) ; messages HUD écrasés (10) ; tutoriel turn/brake/jump jamais notifiés (16) |
| Interface | réglages et discipline sans effet (11) ; double HUD (12) ; boutons superposés (13) ; commandes actives menu ouvert (14) ; aucun retour de récompense/niveau (15) ; menus et toasts sans animation (17) ; reconstructions d'UI (18) ; textes non localisés (19) ; aides non adaptées au périphérique (20) ; boutons sans effet d'appui (21) ; messages d'erreur perdus (31) |
| Montagne | aucun retour d'embarquement ni annulation (22) ; prompt « Monter » non traduit (23) ; orientation perdue à la sortie (24) ; embarquement par téléportation, cadavre sur le câble (25) ; ordre de test LiftClient (26) ; position passager/cabine, à vérifier en Studio (27) |
| Compétitions | placement de départ écrasé par la glisse (28) ; compte à rebours sans immobilisation (29) ; aucun client de combat, Snow Battle injouable (30) |
| Technique | contrat de contrôle du personnage / PositionCorrected (32) ; repli des erreurs sans clé (31) |
| Économie | événement DescentResult (33) |
| Boutique | anti-rebond sans retour, état busy (34) |

Dispatch effectué le 2026-12-16 ; chaque session répond à la fin de son lot. Priorités : (1) contrôle du personnage unifié, (2) réglages/HUD/menu/tutoriel, (3) retours (audio, récompenses, remontée) puis client de combat.
