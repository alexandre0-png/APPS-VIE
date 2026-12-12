# Vague 1 « gameplay » : lignes à intégrer dans les fichiers d'un autre agent

Je n'ai touché ni Builder.lua, ni Scenery.lua, ni Assets.lua, ni Decor*.lua, ni Spawn*.lua, ni MapGeo.lua, ni BattleUi/BattleScene, ni UiStyle.
Aucune correction de la vague 1 n'EXIGE de ligne dans ces fichiers (tout fonctionne sans). Améliorations proposées, à intégrer par l'agent concerné :

1. **Builder.lua, tapis central (A2-A3, P3)** : faire défiler les `BeltMark` côté client pour montrer que le tapis roule. Le plus simple : taguer chaque BeltMark
   `CollectionService:AddTag(mark, "BeltScroll")` et lui poser `mark:SetAttribute("BeltX0", Config.Map2.belt.x0)` / `("BeltX1", Config.Map2.belt.x1)` ;
   je peux ensuite ajouter le défilement dans `Animations.client.lua` (x = x0 + ((x_init - x0 + 3 * t) mod (x1 - x0)), vitesse `Config.BELT.speed`).
2. **Builder.lua, piste d'entraînement (A2-A4)** : flèches « ◀ » au sol orientées dans le sens de la poussée (-Z) et panneau à deux faces, pour qu'elle ne soit pas
   prise pour le tapis du marché. La poussée (-14 studs/s) n'est pas modifiée.
3. **Builder.lua, `Builder.privateBelt`** : rien à changer : il lit déjà `Config.BELT.private.x` (nouvelle valeur -17, z = -19). Si un décor de base est ajouté
   dans le coin avant-gauche (x de -22 à -12, z de -20,5 à -17,5 en repère de base), le décaler ou me prévenir.
4. **Builder.lua, `Builder.guard`** (A2-F6, P4) : pour un cycle de marche, nommer les pattes `LegFL`, `LegFR`, `LegBL`, `LegBR` ; le serveur pose déjà
   l'état (`g.sub` : walk / idle / investigate) que je peux exposer en attribut `Sub` sur le modèle si un script client anime les pattes.
5. **MapGeo / Decor** : aucune donnée de position modifiée par la vague 1.
