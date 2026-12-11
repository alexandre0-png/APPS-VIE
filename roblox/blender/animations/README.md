# Animations 3D (Blender v2)
- `PetAnim.lua` : animation procedurale par nom de piece (Idle, Walk, Happy, Sleep, Hatch + combat **Attack1, Attack2, Hurt, Faint**), 0 upload, sans rig. A mettre dans ReplicatedStorage **avec `PetAnimCurves.lua` et `PetAnimMap.lua` (memes dossier)** ; `PetAnim.new(petModel, especeOptionnelle)` (PrimaryPart requis, devant -Z). L'espece est lue dans l'argument, sinon l'attribut `Species`, sinon `model.Name` ; espece inconnue = famille `quad`.
- `PetAnimCurves.lua` : courbes **pures** (aucune dependance Roblox, testables avec Lune) : `Curves.part(famille, etat, variante, role, t, x, z, phase, idx)` et `Curves.root(famille, etat, variante, t)` renvoient `px,py,pz,rx,ry,rz` ; `Curves.duration(...)`.
- `PetAnimMap.lua` : table de correspondance **91 especes -> famille -> (variante Attack1, variante Attack2)** (`Map.SPECIES`, `Map.lookup(nom)`), et `Map.PLAN_CLIP` (variante -> clip du panel de 50 de `roblox/publication/PLAN_MISES_A_JOUR.md` section 5, branche `claude/lucid-wozniak-o23lf0`).
- `hatch/` : fragments de coquille par rarete pour l'eclosion 3D (voir make_hatch.py) : `oeuf_rN_haut`, `oeuf_rN_bas`, 6 `Eclat`.
- Icones : `../icons/` (PNG 256 transparents, un par pet / oeuf / PNJ).

## Etats de combat
```lua
local a = PetAnim.new(model)            -- famille/variantes deduites de l'espece
a.OnFinished = function(etat) end       -- appele a la fin d'Attack1/Attack2/Hurt
a:Play("Attack1")                       -- melee ; a:Play("Attack2", "stomp") force une variante
a:Play("Hurt"); a:Play("Faint")         -- Faint tient la pose ; a:Play("Idle") reveille ; a:Reset() = repos immediat
```
- Attack1 / Attack2 / Hurt : **0,4 a 1,2 s** (a vitesse 1 ; `SetSpeed` divise la duree), puis retour automatique a `Idle`. Pose = identite des que t >= duree (garanti par `Curves.*` et teste). `Play("Hurt")` interrompt une attaque ; un pet en `Faint` refuse Attack1/Attack2/Hurt (`Play` renvoie `false`).
- Mouvement du modele entier (charge, saut, roulis) applique autour du PrimaryPart via `Transform = C0^-1 * G * C0 * L` sur chaque Motor6D : **le PrimaryPart lui-meme ne bouge pas** (le prendre invisible/petit, sinon il restera immobile pendant les charges).
- Aucune nouvelle piece dans les FBX : uniquement les roles deja reconnus (body, head, neck, tail, seg, wing, ear, leg, arm, tentacle). Sans piece reconnue, seul le mouvement global joue.

## Familles et variantes (Attack1 = melee, Attack2 = special)
| Famille | Attack1 | Attack2 | Especes (exemples) |
|---|---|---|---|
| quad | pounce, bite, claw, headbutt, stomp (charge) | howl, stomp | Chat, Chien, Lion, Loup, Cheval, Licorne, Cerbere |
| bird | peck (pique), wingslap (coup d'aile) | screech (cri), gust (rafale) | Poussin, Hibou, Aigle, Griffon, Phenix, Pegase |
| serpent | whip (fouet de queue), bite | breath (souffle), hiss | Dragon, Wyrm, Crocodile, Anguille, Hydre, Basilic |
| squid | lash (3 coups alternes), slam | jet, flare | Kraken, Calmar |
| bug | sting, ram | buzz | Abeille, Coccinelle |
| shell | ram, bite | spin, retreat | Escargot, Tortue |
| swim | bite, slam (queue/nageoire) | jet, spiral | Manchot, Phoque, Morse, Requin, Leviathan, Baleine |
| frog | tongue, hop | leap, croak | Grenouille, Cameleon |
| biped | punch, charge, stomp | roar, stare, drain | T-Rex, Alien, Golem, Yeti, Minotaure, Sphinx, Faucheur |
| arachn | pincer, sting, fang | web, drain | Araignee geante, Scorpion des abysses |

Couverture du panel de 50 : les **23 clips d'attaque / combat** y sont regroupes (liste dans `Map.PLAN_CLIP`) ; les clips idle, deplacement et defense du panel (guard, dodge, shell_retreat sauf variante `retreat`, ink_cloud, etc.), les VFX (onde, jet, souffle `TypeFx`) et l'echelle (`ScaleTo`) ne sont **pas** faits ici : le module n'anime que des Motor6D.

## Tests
`lune run roblox/tests/petanim.luau` (depuis la racine) : durees, retour a zero, bornes, Faint tenu, 91 especes de `pets_v2/bestiary_spec*.txt` toutes mappees, 10 familles utilisees. **Non verifie** : l'application aux Motor6D reels (Studio), le sens exact des rotations par modele (convention : rx > 0 = tete vers le bas), l'orientation devant = -Z de chaque FBX.
