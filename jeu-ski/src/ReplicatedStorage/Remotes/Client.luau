-- Remotes/Client : accès client aux remotes créées par le serveur. Usage : Client.get(Names.WalletChanged).
local Definitions = require(script.Parent.Definitions)

local Client = {}
Client.Names = Definitions.Names

-- Attend l'instance (le serveur la crée au démarrage) ; erreur si le nom n'est pas déclaré.
function Client.get(name: string): Instance
	assert(Definitions.Definitions[name], "Remote non déclarée : " .. tostring(name))
	local inst = script.Parent:WaitForChild(name, 30)
	assert(inst, "Remote introuvable après 30 s : " .. name)
	return inst
end

return Client
