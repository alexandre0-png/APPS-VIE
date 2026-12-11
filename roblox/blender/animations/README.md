# Animations 3D (Blender v2)
- `PetAnim.lua` : animation procedurale par nom de piece (Idle, Walk, Happy, Sleep, Hatch + combat **Attack1, Attack2, Hurt, Faint**), 0 upload, sans rig. A mettre dans ReplicatedStorage **avec `PetAnimCurves.lua` et `PetAnimMap.lua` (memes dossier)** ; `PetAnim.new(petModel, especeOptionnelle)` (PrimaryPart requis, devant -Z). L'espece est lue dans l'argument, sinon l'attribut `Species`, sinon `model.Name` ; espece inconnue = famille `quad`.
- `PetAnimCurves.lua` : courbes **pures** (aucune dependance Roblox, testables avec Lune) : `Curves.part(famille, etat, variante, role, t, x, z, phase, idx)` et `Curves.root(famille, etat, variante, t)` renvoient `px,py,pz,rx,ry,rz` ; `Curves.duration(...)`.
- `PetAnimMotion.lua` : courbes **pures** des etats hors combat : variantes d'Idle, Defend, deplacements, Jump/Land, Getup. Meme signature que Curves, plus `stop` pour les boucles : `Motion.part(famille, etat, variante, role, t, x, z, phase, idx, stop)` / `Motion.root(famille, etat, variante, t, stop)` ; `Motion.bind(Curves)` requis pour Getup ; `Motion.profile(famille, nomEspece)` -> `{move, defend, tic}`.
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

Couverture du panel de 50 : les **23 clips d'attaque / combat** y sont regroupes (liste dans `Map.PLAN_CLIP`) ; les clips idle, deplacement et defense du panel sont dans PetAnimMotion (voir plus bas) sauf ink_cloud, spirit_vanish, scale_flash ; les VFX (onde, jet, souffle `TypeFx`) et l'echelle (`ScaleTo`) ne sont **pas** faits ici : le module n'anime que des Motor6D.

## Etats hors combat (PetAnimMotion)
```lua
a.AutoIdle = true                 -- gigue d'Idle (IdleBreath/IdleLook/IdleTic) toutes les 6 a 12 s ; sinon a:Play("IdleTic") a la main
a:Play("Defend")                  -- variante de l'espece ; a:Play("Defend", "dodge") force guard / dodge / shield
a:PlayMove(); a:Stop()            -- Run, Fly ou Swim selon l'espece ; Stop = fondu de sortie 0,25 s puis Idle
a:Play("Jump"); a:Play("Land")    -- one-shots ; a:Play("Fly") cible aussi possible partout (toutes familles supportent tous les etats)
a:Play("Idle")                    -- depuis Faint : passe par Getup (relevement progressif ~1 s) puis Idle ; a:Play("Walk") idem puis Walk
```
- **One-shots** (IdleBreath 2,4 s ; IdleLook 1,6 s ; IdleTic 0,6-1,0 s ; Defend 0,4-0,7 s ; Jump 0,6-0,8 s ; Land 0,4-0,6 s ; Getup 0,9-1,2 s) : duree bornee [0,3 ; 2,4], pose nulle des t >= D, retour automatique a Idle, `OnFinished(etat)`. **Boucles** Run / Fly / Swim : periode 0,3-1,6 s, fondu d'entree 0,2 s depuis le repos, fondu de sortie 0,25 s avec `stop`.
- **Getup** demarre exactement sur la pose finale de Faint (pas de retour sec) : tient un instant, se releve (roulis et affaissement decroissants), la tete et les pattes ont un leger tangage. Pendant Faint/Getup, `Play` refuse Attack1/Attack2/Hurt/Defend (`false`) ; tout autre etat est mis en file apres Getup.
- Memes noms de pieces et memes 10 roles que les combats (prefixe strict via `ROLE[prefixe]` de PetAnim) : aucune nouvelle piece.

| Famille | Idle tics (1er = defaut) | Defend (defaut) | Deplacement naturel |
|---|---|---|---|
| quad | shake, flick | guard | Run |
| bird | shake (ruffle), hop | shield (ailes) | Fly |
| serpent | flick, peek | dodge | Swim (Fly pour dragons / wyrm) |
| squid | flick, stretch | shield (tentacules) | Swim |
| bug | shake, tap | dodge | Fly |
| shell | peek, flick | shield (rentree) | Run (lent) |
| swim | flick, hop | dodge | Swim |
| frog | hop, peek | dodge | Run (+ Jump haut) |
| biped | stretch, shake | guard | Run |
| arachn | tap, flick | dodge | Run (trots rapides) |

IdleBreath (`breathe`, `slow`) et IdleLook (`glance` 25 degres, `scan` double balayage) existent pour toutes les familles ; Land a `soft` et `flutter` (defaut des oiseaux et insectes). Clips du panel couverts : `Motion.PLAN_CLIP` (idle_breathe, idle_look, idle_blink_hop, guard_brace, dodge_sidestep, o_wing_shield, o_swoop_dodge, o_hover, o_land_flutter, q_shake_off, q_tail_wag, r_slither, a_swim_wave, i_skitter, m_float_drift, relevement apres faint). Non faits (hors perimetre) : VFX, `ScaleTo` (l'echelle Y/X de breathe/guard est rendue par translation / rotation), victory_jump, spawn_pop, teintes/fondus.

## Tests
`lune run roblox/tests/petanim.luau` (depuis la racine) : durees, retour a zero, bornes, Faint tenu, 91 especes de `pets_v2/bestiary_spec*.txt` toutes mappees, 10 familles utilisees, puis pour PetAnimMotion : 10 familles x 10 etats, durees/periodes bornees, pose nulle a t=0 et t >= D (ou stop + fondu), periodicite des boucles, Getup continu avec la pose de Faint, profil valide pour les 91 especes. **Non verifie** : l'application aux Motor6D reels (Studio), le sens exact des rotations par modele (convention : rx > 0 = tete vers le bas), l'orientation devant = -Z de chaque FBX.
