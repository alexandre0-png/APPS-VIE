# Jeu 2 Rodéo : enquête « LE REVIVE NE MARCHE PAS » (retour v116)

Retour de l'utilisateur après la v116 en **mode test Studio** (profil temporaire, 2 619 pièces) : « LE REVIVE NE MARCHE PAS », sans dire quel bouton ni quel symptôme. Le flux complet a été rejoué sur le faux runtime (vrai script serveur, `tests/lib/fakeserver.luau`) dans tous les modes : `tests/revivecomplet.luau` (111 vérifications).

## Ce qui marchait déjà (vérifié, pas modifié)

- Seconde chance en **pièces** : profil normal ET profil temporaire Studio, après un choc obstacle, un choc animal, un « Missed » : offre reçue, 1 000 pièces débitées une seule fois en Savane, réapparition ≥ 40 m en arrière, 3 s de protection.
- Tutoriel : remis en selle gratuitement, jamais d'offre payante.
- Limite de 3 revives par course, seconde chance en pièces 1 par course.
- Boutons du panneau : noms d'instances, `Active`, ButtonGuard (réinitialisé à chaque nouvelle offre), voile `Active=false` pendant le fondu ; aucun calque plein écran `Active` au-dessus pendant une course (RunReveal `Active=false`, retour au zoo caché).

## Causes trouvées et corrigées

1. **REPRENDRE (Robux) ne faisait rien en mode test Studio** (cause la plus probable du retour). Le reçu d'un profil temporaire était toujours refusé (`canCredit` faux, et la sauvegarde refuse un profil jamais écrit) → `NotProcessedYet`, aucune réapparition, aucun message. Correction : en profil temporaire (n'existe que si `RunService:IsStudio()`), le reçu du produit Revive est un achat de test : crédit en mémoire seulement (jamais sauvegardé), une fois par reçu, réapparition si l'offre est ouverte, message « Mode test Studio : achat de test, rien n'est sauvegardé. ». Les autres produits restent refusés en Studio. Aucun produit ni prix modifié.
2. **L'offre de 10 s expirait pendant la fenêtre d'achat Roblox** (hors Studio aussi) : course finie, crédit rangé pour la chute suivante → « ne marche pas ». Correction : le clic sur REPRENDRE envoie `Run "ReviveBuy"` ; le serveur prolonge l'offre de 30 s (une fois, `Revive.PROMPT_SECONDS`) et le panneau affiche « Achat en cours… » et le nouveau compte à rebours (`ReviveWait`). Fenêtre fermée sans achat (`PromptProductPurchaseFinished`) : l'offre revient à 5 s au plus, « Achat annulé. », REPRENDRE recliquable.
3. **Silences** : clic pièces après expiration, profil absent, reçu mis en attente, reçu arrivé après la fin de course, pas d'offre car limite atteinte : aucun message. Correction : « Offre expirée. », « Profil non chargé, réessaie. », « Sauvegarde indisponible : achat livré plus tard. » (une fois par reçu), « Seconde chance gardée : elle servira à ta prochaine chute. », « Limite de secondes chances atteinte (3 par course). ». « Une seule seconde chance en pièces par course. » remplace « Seconde chance déjà utilisée. ».
4. **Bouton pièces gris sans explication** (2e défaite de la course avec 1 619 pièces : le joueur croit pouvoir payer, clique, refus) : l'offre porte `CoinReason` et le bouton affiche PAS ASSEZ / 1 PAR COURSE / LIMITE ATTEINTE avant tout clic. Manette : A vise le bouton achetable (avant : le bouton pièces même grisé).
5. **Mort à l'instant où la protection finit** : au-delà de ~500 m, le cavalier parcourt 75 à 210 studs pendant les 3 s (rampe 35 % → 100 %), bien plus que les 60 m dégagés ; un obstacle ou un animal collé devant lui à la dernière image tuait sans temps de réaction. Correction : à la fin de la protection d'un revive, seul ce qui serait touché dans les 0,6 s suivantes **dans son couloir** est écarté (`Revive.EXIT_SECONDS`, `reviveExitClear`) ; le reste de la piste reste en place (un animal à 140 m n'est pas retiré : pas plus facile).
6. Un achat d'un **autre produit** pendant l'offre pouvait déclencher la réapparition (stock de revives) : seul un reçu Revive fait réapparaître.
7. Toast « C'EST REPARTI ! (n restantes) » : n = revives encore possibles dans la course (avant : crédits Robux, « 0 restante » après une seconde chance en pièces).

## Diagnostic `[Revive]` (Output, drapeau DIAGNOSTICS)

Serveur : `offre cause=… ile=… cout=… pieces=… achetable=oui|raison robux=…`, `pas_d_offre`, `clic_pieces`, `clic_robux`, `refus <raison>`, `refus_joueur`, `offre_expiree`, `recu_robux revive|stored`, `recu_en_attente`, `recu_studio_ignore`, `fenetre_achat_fermee achete=…`, `reapparition cause=… z=… vitesse=…`, `fin_protection … ecartes=n`. Client : `offre affichee`, `clic REPRENDRE`, `clic SECONDE CHANCE`.

## Tests

- `tests/revivecomplet.luau` (nouveau) : règles pures, couts 1 000 → 20 000, profil normal/Studio, obstacle/animal/Missed, assez/pas assez de pièces, séquence 1/2/3 puis limite, Robux (reçu pendant offre prolongée, fenêtre fermée, reçu tardif, reçu en attente), fin de protection (animal, obstacle), tutoriel, diagnostics. Avant correction : 13 à 25 échecs selon la partie retirée (vérifié en remettant l'ancien serveur, puis en coupant chaque correction).
- `tests/runtime.luau` (client sur mocks) : REPRENDRE envoie `ReviveBuy` puis ouvre la fenêtre d'achat ; `ReviveWait` affiche 30 et « Achat en cours… » ; légende PAS ASSEZ. Le service MarketplaceService simulé n'existe que le temps du clic (sinon le test du zoo « boutique fermée » change de chemin). Aucun test affaibli.
- `tests/lib/fakeserver.luau` : `print` du serveur conservé (`world.prints`) et signal `PromptProductPurchaseFinished`.

## Incertain sans Studio (questions à poser à l'utilisateur)

1. Quel bouton : SECONDE CHANCE (pièces) ou REPRENDRE (45 R$) ? Si c'était REPRENDRE en Studio, la cause 1 l'explique ; reteste et regarde les lignes `[Revive]`.
2. La fenêtre d'achat Roblox s'est-elle ouverte ? Un message « article pas en vente » viendrait du produit côté Creator Hub (non modifié ici).
3. Le panneau « Continuer ? » est-il apparu ? Sur quelle île (2 619 pièces < 3 000 en Jungle : bouton PAS ASSEZ) ?
4. Après la réapparition, mort tout de suite (cause 5) ou rien ne se passe ?
5. Copier les lignes `[Revive]` de l'Output au prochain test.
