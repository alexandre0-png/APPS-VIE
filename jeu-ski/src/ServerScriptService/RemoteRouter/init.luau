-- RemoteRouter (serveur) : crée les remotes déclarées dans ReplicatedStorage.Remotes.Definitions et filtre chaque appel
-- client : limitation de fréquence (seau à jetons par joueur et par remote), validation stricte des arguments,
-- isolation des erreurs des gestionnaires. Les infractions sont signalées à AntiExploit via onViolation.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemotesFolder = ReplicatedStorage.Remotes
local Defs = require(RemotesFolder.Definitions)
local RateLimiter = require(script.RateLimiter)
local Validator = require(script.Validator)

local RemoteRouter = {}

local instances = {} -- [name] = RemoteEvent | RemoteFunction
local handlers = {} -- [name] = fn(player, ...)
local limiter = RateLimiter.new(os.clock)
local onViolation = function(_player, _kind, _detail) end
local stats = { accepted = 0, rateLimited = 0, invalid = 0, handlerErrors = 0 }

local function def(name: string)
	local d = Defs.Definitions[name]
	assert(d, "Remote non déclarée : " .. tostring(name))
	return d
end

-- Filtre commun. Retour : true si l'appel peut être traité.
local function admit(player: Player, name: string, d, n: number, args): boolean
	if player.Parent == nil then
		return false -- joueur parti : ne pas recréer de seau (fuite)
	end
	if not limiter:allow(player.UserId .. ":" .. name, d.rate) then
		stats.rateLimited += 1
		onViolation(player, "rateLimited", name)
		return false
	end
	local ok, why = Validator.checkArgs(d.args, args, n)
	if not ok then
		stats.invalid += 1
		onViolation(player, "invalidArgs", name .. " : " .. tostring(why))
		return false
	end
	stats.accepted += 1
	return true
end

local function create(name: string, d)
	local inst = RemotesFolder:FindFirstChild(name)
	if not inst then
		inst = Instance.new(if d.kind == "Function" then "RemoteFunction" else "RemoteEvent")
		inst.Name = name
		inst.Parent = RemotesFolder
	end
	instances[name] = inst
	if d.direction ~= "c2s" then
		if d.kind == "Event" then
			-- Un client ne doit pas pouvoir remplir la file d'une remote s2c : on la vide et on signale.
			inst.OnServerEvent:Connect(function(player)
				onViolation(player, "invalidArgs", name .. " : remote serveur->client appelée par le client")
			end)
		else
			inst.OnServerInvoke = function(player)
				onViolation(player, "invalidArgs", name .. " : remote serveur->client invoquée par le client")
				return nil
			end
		end
		return
	end
	if d.kind == "Event" then
		inst.OnServerEvent:Connect(function(player, ...)
			local n = select("#", ...)
			local args = { ... }
			if not admit(player, name, d, n, args) then
				return
			end
			local h = handlers[name]
			if h then
				local ok, err = pcall(h, player, table.unpack(args, 1, n))
				if not ok then
					stats.handlerErrors += 1
					warn(string.format("[RemoteRouter] %s : gestionnaire en erreur : %s", name, tostring(err)))
				end
			end
		end)
	else
		inst.OnServerInvoke = function(player, ...)
			local n = select("#", ...)
			local args = { ... }
			if not admit(player, name, d, n, args) then
				return nil
			end
			local h = handlers[name]
			if not h then
				return nil
			end
			local ok, result = pcall(h, player, table.unpack(args, 1, n))
			if not ok then
				stats.handlerErrors += 1
				warn(string.format("[RemoteRouter] %s : gestionnaire en erreur : %s", name, tostring(result)))
				return nil
			end
			return result
		end
	end
end

-- Gestionnaire d'une RemoteEvent client->serveur. Un seul gestionnaire par remote.
function RemoteRouter.on(name: string, handler)
	local d = def(name)
	assert(d.kind == "Event" and d.direction == "c2s", name .. " n'est pas une RemoteEvent c2s")
	assert(handlers[name] == nil, "gestionnaire déjà défini pour " .. name)
	handlers[name] = handler
end

-- Gestionnaire d'une RemoteFunction client->serveur.
function RemoteRouter.onInvoke(name: string, handler)
	local d = def(name)
	assert(d.kind == "Function" and d.direction == "c2s", name .. " n'est pas une RemoteFunction c2s")
	assert(handlers[name] == nil, "gestionnaire déjà défini pour " .. name)
	handlers[name] = handler
end

-- Envoi serveur->client.
function RemoteRouter.fire(name: string, player: Player, ...)
	local d = def(name)
	assert(d.kind == "Event" and d.direction == "s2c", name .. " n'est pas une RemoteEvent s2c")
	local inst = instances[name]
	if not inst then
		-- appelé avant RemoteRouter.init (service .server.lua démarré en parallèle de Main) : on ignore plutôt que d'échouer
		warn("[RemoteRouter] " .. name .. " envoyé avant l'initialisation : ignoré")
		return
	end
	inst:FireClient(player, ...)
end

function RemoteRouter.fireAll(name: string, ...)
	local d = def(name)
	assert(d.kind == "Event" and d.direction == "s2c", name .. " n'est pas une RemoteEvent s2c")
	local inst = instances[name]
	if not inst then
		warn("[RemoteRouter] " .. name .. " envoyé avant l'initialisation : ignoré")
		return
	end
	inst:FireAllClients(...)
end

function RemoteRouter.stats()
	return table.clone(stats)
end

function RemoteRouter.init(deps)
	if deps and deps.onViolation then
		onViolation = deps.onViolation
	end
	local ok, errors = Validator.checkDefinitions(Defs.Definitions)
	if not ok then
		-- On crée quand même les remotes valides : un démarrage partiel vaut mieux qu'un client bloqué sur WaitForChild.
		warn("[RemoteRouter] définitions invalides :\n" .. table.concat(errors, "\n"))
	end
	for name, d in Defs.Definitions do
		local created, err = pcall(create, name, d)
		if not created then
			warn("[RemoteRouter] création " .. name .. " : " .. tostring(err))
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forgetPrefix(player.UserId .. ":")
	end)
end

-- Permet à AntiExploit d'être branché après coup (ordre d'initialisation).
function RemoteRouter.setViolationHandler(fn)
	onViolation = fn
end

return RemoteRouter
