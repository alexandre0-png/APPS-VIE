# G. Monde : sécurité de la base, arène, tapis, salon du Château (2026-12-11)

Branche `claude/jeu1-monde` (depuis d691d33). **Rien n'a été joué dans Roblox Studio** : analyse statique + tests purs + tests de bout en bout dans le runtime factice (`tests/securite.luau`, `python3 roblox/tests/run_securite.py`).

## Fait
| Sujet | Résultat | Où |
|---|---|---|
| Sécurité = modules optionnels | 5 modules achetés en PIÈCES (jamais en Robux) sur des postes devant la maison : Alarme 1 500, Caméra 25 000, Lasers 400 000, Garde 8 000 000, Clôture électrique 60 000 000 ; niveaux de maison 1/2/3/4/5. Effets sur un visiteur non ami uniquement, jamais d'œuf ni de pet perdu ; l'hôte n'est jamais touché ; le corbeau chipeur n'est pas concerné (règle du lot 7b : aucune protection payante). | `Security.lua` (pur), `Config.SECURITY`, `Builder.security`, `Main` (`Lot7.secBuy`, `onIntrusion`), `Data` (champ `sec`, sans changement de version) |
| Maisons sans sécurité intégrée | alarme (niv. 3), chien de garde (niv. 5), bonus de bouclier (niv. 8) et `Config.INTRUDER` (dogMul...) supprimés | `Config.BASE_LEVELS2`, `Main.shieldTime` |
| SlotPet dans les maisons | déjà en place (pads = SlotPet du modèle, testés dans `modeles.luau`) | `HouseLayout.lua` |
| Château -> salon | déjà en place (mission précédente) ; ajout : une pièce `Teleport` du modèle devient le point d'arrivée si elle est dans la boîte | `CastleHall.layout`, `Main` |
| Arène comblée | couronne de gradins du milieu (plus de vide 33,5 -> 38,5), fentes entre segments corrigées, dalle de pierre dans le passage d'entrée | `Scenery.arena` |
| Porte d'arène lisible | arche agrandie 24 x 18 (au lieu de 16 x 12), deux piliers de pierre à lueur néon avec étiquette « ⚔️ ARÈNE » visible à 450 studs | `DecorData.arena_gate`, `Scenery.arena` |
| Tapis | « Tapis rond » des maisons supprimé (23 meubles). Tapis roulant central, tapis privé/doré, piste d'entraînement, pastilles de voyage : **conservés**, décision à confirmer (voir `A_FAIRE_UTILISATEUR.md` §0sexies) | `HouseDecorData.lua`, tests `housedecor.luau` |
| Minimap | aucun repère ajouté | — |

## Limites honnêtes
- Les prix des modules n'ont fait l'objet d'aucune simulation d'économie.
- Rendu des postes, des faisceaux, de la clôture, des piliers et de l'arche agrandie jamais vu ; le recul de la clôture (vitesse imposée au personnage) et la reconduite par le garde (téléportation) ne sont testés que dans le runtime factice, sans physique.
- L'amitié (`IsFriendsWith`) est un appel réseau mis en cache 5 min ; un échec est traité comme « ami » (aucun effet).
