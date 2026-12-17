-- EmoteBootstrap : démarre le contrôleur d'emotes (animations des joueurs proches). L'interface (UIController/EmoteView)
-- utilise le même module pour envoyer les demandes.
local EmoteController = require(script.Parent:WaitForChild("EmoteController"))
EmoteController.start()
