-- UIController/Net : appels de RemoteFunction côté client, sans jamais lever d'erreur (serveur absent, remote non déclarée…).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))

local Net = {}

-- Retourne (ok: boolean, résultat). ok = faux si la remote n'existe pas ou si l'appel échoue.
function Net.invoke(name: string, ...: any): (boolean, any)
	if not Remotes.Names[name] then
		return false, nil
	end
	local okGet, remote = pcall(Remotes.get, Remotes.Names[name])
	if not okGet then
		return false, nil
	end
	local args = table.pack(...)
	local okCall, result = pcall(function()
		return (remote :: RemoteFunction):InvokeServer(table.unpack(args, 1, args.n))
	end)
	return okCall, result
end

-- Abonnement à un RemoteEvent s2c ; retourne une fonction de désabonnement (no-op si la remote est absente).
function Net.listen(name: string, handler: (...any) -> ()): () -> ()
	local connection = nil
	local cancelled = false
	task.spawn(function()
		if not Remotes.Names[name] then
			return
		end
		local ok, remote = pcall(Remotes.get, Remotes.Names[name])
		if ok and not cancelled then
			connection = (remote :: RemoteEvent).OnClientEvent:Connect(handler)
		end
	end)
	return function()
		cancelled = true
		if connection then
			connection:Disconnect()
		end
	end
end

return Net
