# Audit P3-5 : yeux et orientation des pets (lecture seule, 2026-12-12)

Demande (G_SUIVI_DEMANDES P3-5, #98 §8, #105) : pets avec de bons yeux, droits, qui regardent le joueur, ni au sol ni volants, pas trop gros.
**Lecture du code seulement : rien n'a été modifié, rien n'a été vu dans Studio.** Les constats « STUDIO » ne peuvent être tranchés que par un playtest.

## Ce qui est en place (code lu)

| Point | Où | État |
|---|---|---|
| Orientation des modèles Blender | `Builder.lua` `customPet` (l.~445-466) | Repère du pivot = axes du monde (modèle supposé livré face -Z, debout) ; correction par espèce `Config.petOrient[idx] = { yaw, pitch, roll }` via `Assets.petOrientation`. Appliqué aussi à l'éclosion 3D (`Hatch3D.lua` l.370, `Client.client.lua` l.687). |
| Contact au sol (pas de pet volant) | `customPet` : pivot au BAS de la boîte englobante (`PivotOffset` vers `bottom`, attribut `PivotBase`), levage 0 ; suiveurs : `Builder.FOLLOW_LIFT = 0,8` et client à racine - 2,2 | Corrige le défaut A4-08 (pivot supposé au centre). |
| Taille | `Config.petTargetHeight` + `PET_HEIGHT_CAP` (plafond `petHard` 3,4 studs = 68 % d'un joueur), `Assets.fitHeight` (contrôle +-10 %, sinon pet procédural) | Conforme à « pas trop gros ». |
| Yeux des pets procéduraux | `Builder.lua` l.594-595 (`EyeL`, `EyeR` sur la face -Z), tag `PetFace` (l.713) ; `Animations.client.lua` l.361+ : clignement, regard, bouche | Animés (au plus `MAX_FACES`, rayon `FACE_RANGE`). |
| Pièces protégées des teintes de mutation | `Assets.MUT_KEEP` (Yeux, Oeil, Pupilles, Nez, Bec, Bouche...) | Les yeux gardent leur couleur sur un pet doré / néon. |

## Écarts constatés

1. **`Config.petOrient` est vide** (Config l.2505). Toute espèce Blender livrée avec un museau ailleurs que vers -Z ou couchée reste mal orientée tant qu'on ne renseigne pas sa ligne. Aucune détection automatique (ni test de l'axe haut, ni du devant) : on dépend du contrôle Studio (`A_FAIRE_UTILISATEUR.md` « Pets Blender » (2)). [STUDIO puis 1 ligne de Config par espèce]
2. **Les pets ne « regardent » pas le joueur.**
   - Pets posés dans la base (tag `Bob`) : orientés selon la CFrame du pad (`Main.server.lua`, `PivotTo(pad.part.CFrame ...)`), donc vers l'avant de la base, quelle que soit la position du joueur. La respiration `Bob` (`Client.client.lua` l.3101-3124) ajoute un léger lacet (`Easing.petPose` « idle ») mais aucun suivi du regard.
   - Suiveurs (`Client.client.lua` l.3258-3290) : à l'arrêt, ils prennent la rotation du propriétaire (ils regardent dans la même direction que lui, donc son dos s'ils sont derrière) ; en marche, la direction de marche. Jamais tournés vers le joueur ou la caméra.
   - Correction possible (non faite ici, hors périmètre « environnement ») : dans la boucle `Bob`, lacet vers la caméra du joueur local quand elle est à moins de ~25 studs (lerp lent, borne +-60 degrés autour de l'orientation du pad), client seulement.
3. **Yeux des modèles Blender statiques** : `PetFace` n'est posé que sur les pets procéduraux ; `PetAnimWorld.client.lua` anime les pièces (respiration, regard « AutoIdle » de la tête) mais pas les yeux eux-mêmes (pas de clignement). Si un modèle n'a pas de pièces `Yeux` / `Oeil` distinctes, rien n'est possible côté code. [STUDIO : quelles espèces ont des yeux séparés]
4. **Base de la respiration capturée une seule fois** (`bobBase[m] = m:GetPivot()` à la première image, table faible) : si le serveur repose un pet existant sans le recréer, la respiration le ramène à l'ancienne place (risque faible : les pads recréent le modèle, `clearPad` le détruit). Le tangage d'une capacité (`petPose` « ability ») s'ajoute à cette base.
5. **Variantes dorée / néon** : teinte des pièces du corps faite (`Builder.mutateModel`, CHANGELOG), mais pas d'identité visuelle propre (reflets, matériau Metal, étincelles) sur les modèles Blender, déjà noté dans P3-5 (conception `B:183`).
6. **Interaction avec le lot 25 (environnement)** : `EnvAnim.client.lua` ne déplace AUCUN pet (filtre par nom, dossier `Followers` exclu) ; il lit seulement la position et le bas de la boîte des suiveurs pour l'éclaboussure / le sillage dans l'eau. Aucun conflit avec `Bob`, le suivi ou `PetAnimWorld`.

## À vérifier en Studio (aucun de ces points n'a été vu)

- Pour chaque espèce Blender : museau vers l'avant du pad, ni couchée, ni à l'envers ; noter l'indice et le sens pour `Config.petOrient`.
- Contact au sol des pets posés et des suiveurs (ni flottants, ni enfoncés), y compris à l'échelle 0,45 des suiveurs et aux formes évoluées.
- Yeux visibles et non recouverts par une teinte de mutation.
