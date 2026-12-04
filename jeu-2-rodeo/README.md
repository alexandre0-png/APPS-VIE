# Jeu 2 : Rodéo / WILD RUSH

Cahier condensé : `obsidian-studio/Jeux/Jeu-2-Rodeo-WildRush.md`.

Structure cible (miroir de Roblox) :
- `src/ReplicatedStorage/WildRush/AnimalConfig.lua` : paramètres des 8 espèces (prototype de départ).
- `src/ServerScriptService/WildRushServer.server.lua` : logique serveur (prototype de départ, à découper en services).
- `src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua` : interface et commandes (prototype de départ).

Statut : V1 gameplay écrite et vérifiée par tests purs (voir `PROJECT_STATUS.md`) ; non testée dans Studio. Univers cible non confirmé (voir le cahier).

Outils : `tools/run_tests.sh` (Lune), `rojo build default.project.json`.
Modules : `Rules`, `Segments`, `GameConfig`, `AnimalConfig`, `Profile`, `SaveRetry`, `SaveMerge` (purs) ; `Services/{Track,ModelFactory,DataService}` (Roblox).
