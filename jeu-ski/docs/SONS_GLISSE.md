# Sons de glisse

Réglages : `GlisseConfig.audio` (`src/ReplicatedStorage/Modules/Glisse/GlisseConfig.luau`). Lecture : `GlisseAudio` (client), dans le SoundGroup `Effects` (volume « Effets » du menu). Un identifiant vide coupe le son sans erreur.

## Sons intégrés au moteur Roblox (présence à vérifier dans Studio)

| Son | Fichier | Usage |
|---|---|---|
| `wind` | `rbxasset://sounds/action_falling.mp3` | vent en boucle, volume et hauteur selon la vitesse |
| `takeoff` | `rbxasset://sounds/action_jump.mp3` | décollage |
| `land` | `rbxasset://sounds/action_jump_land.mp3` | réception (volume selon l'impact) |
| `crash` | `rbxasset://sounds/action_jump_land.mp3` (hauteur 0,7) | chute |
| `gateStart` | `rbxasset://sounds/electronicpingshort.wav` | porte de départ |
| `gateFinish` | `rbxasset://sounds/electronicpingshort.wav` (hauteur 1,25) | porte d'arrivée |

## Sons manquants (à fournir par l'utilisateur)

Aucun identifiant de son dans `obsidian-studio/Assets/IDs-catalogue.md`. À téléverser (Creator Hub > Sons) ou choisir dans la boîte à outils, puis copier l'identifiant sous la forme `rbxassetid://123…` dans `GlisseConfig.audio.sounds` :

| Son | Description | Boucle |
|---|---|---|
| `carve` | crissement net de carre sur neige damée (1 à 3 s, sans attaque) | oui |
| `skid` | frottement de dérapage, neige qui gicle (1 à 3 s) | oui |

Conseillé aussi (remplacements de meilleure qualité) : `wind` (souffle d'air continu), `land` (réception sourde dans la neige), `crash` (chute dans la neige), `gateStart` / `gateFinish` (bip de portillon).
