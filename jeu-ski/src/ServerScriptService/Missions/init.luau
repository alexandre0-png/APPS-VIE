-- Missions (service serveur) : missions quotidiennes, hebdomadaires, carrière et sponsors pilotées par Config.Missions.
-- Logique dans MissionsCore (pure, testée sous Lune) ; ce fichier relie PlayerData (section "progression"),
-- Economy.grant et les remotes. Le client ne peut qu'appeler ClaimMission(id) et RequestMissions().
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Config
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local MissionsConfig = require(Config.Missions)
local Economy = require(Config.Economy)
local ProgressionConfig = require(Config.Progression)

local MissionsCore = require(script.MissionsCore)

local Missions = {}

local core = MissionsCore.new({ Missions = MissionsConfig, Economy = Economy, Progression = ProgressionConfig })
local deps: any = {}

-- Contexte d'accès bâti depuis des données serveur : niveau (XP du wallet), licences, réputation.
local function contextFor(player: Player, _section)
	local wallet = deps.economy.getBalance(player)
	local xp = wallet and wallet.xp or 0
	local level = ProgressionConfig.levelFromXp(xp)
	local licenses = {}
	for id in ProgressionConfig.Licenses do
		if ProgressionConfig.licenseUnlocked(id, level) then
			table.insert(licenses, id)
		end
	end
	return core:context(level, licenses, wallet and wallet.reputation or 0)
end

local function push(player: Player)
	local section = deps.playerData.get(player, "progression")
	if section and section.missions and deps.router and player.Parent then
		deps.router.fire(Names.MissionsUpdated, player, { missions = core:view(section.missions), resets = core:resetTimes(os.time()) })
	end
end

-- Événement serveur de gameplay ("race_finished", { place = 2, difficulty = "red" }...).
-- À appeler uniquement depuis du code serveur, jamais depuis un gestionnaire de remote avec des données client.
function Missions.report(player: Player, event: string, payload)
	if not deps.playerData.isLoaded(player) then
		return {}
	end
	-- Événements en direct (défi quotidien, course hebdomadaire) : même principe, jamais bloquant.
	if deps.live then
		task.spawn(function()
			local okL, errL = pcall(deps.live.report, player, event, payload)
			if not okL then
				warn("[Missions] événements en direct : " .. tostring(errL))
			end
		end)
	end
	-- Succès (cosmétiques) : mêmes événements serveur ; une erreur des succès n'affecte jamais les missions.
	if deps.achievements then
		task.spawn(function()
			local okA, errA = pcall(deps.achievements.report, player, event, payload)
			if not okA then
				warn("[Missions] succès : " .. tostring(errA))
			end
		end)
	end
	local completed = {}
	local ok = deps.playerData.update(player, "progression", function(section)
		section.missions = section.missions or core:newState()
		core:refresh(section.missions, os.time(), contextFor(player, section))
		completed = core:onEvent(section.missions, event, payload or {})
	end)
	if ok then
		push(player)
		-- Toast discret « mission terminée » : identifiant, clé de titre et récompense lus dans la config (serveur).
		for _, id in completed do
			local def = core.byId[id]
			if def and deps.router and player.Parent then
				deps.router.fire(Names.MissionReady, player, {
					id = id,
					kind = def.kind,
					titleKey = def.titleKey,
					reward = table.clone(def.reward),
				})
			end
		end
	end
	return completed
end

-- Remise des objets des déblocages (missions, maîtrise). Jamais bloquant : un échec est rattrapé au prochain chargement.
function Missions.deliverUnlocks(player: Player)
	if deps.achievements and deps.achievements.deliverUnlocks then
		local ok, err = pcall(deps.achievements.deliverUnlocks, player)
		if not ok then
			warn("[Missions] déblocages : " .. tostring(err))
		end
	end
end

-- Renouvelle les missions du jour (connexion, minuit UTC) et renvoie { missions, resets } pour l'interface.
function Missions.view(player: Player)
	if not deps.playerData.isLoaded(player) then
		return { missions = {}, resets = core:resetTimes(os.time()) }
	end
	deps.playerData.update(player, "progression", function(section)
		section.missions = section.missions or core:newState()
		core:refresh(section.missions, os.time(), contextFor(player, section))
	end)
	local section = deps.playerData.get(player, "progression")
	return { missions = core:view(section.missions), resets = core:resetTimes(os.time()) }
end

-- Réclamation : marque la mission réclamée dans une écriture atomique, puis verse via Economy.grant (txId idempotent).
-- En cas d'échec du versement, la mission redevient réclamable.
function Missions.claim(player: Player, missionId: any): (boolean, string?, { [string]: number }?)
	if not deps.playerData.isLoaded(player) then
		return false, "not_loaded"
	end
	local amounts
	local result, why = nil, nil
	local ok = deps.playerData.update(player, "progression", function(section)
		section.missions = section.missions or core:newState()
		result, why = core:claim(section.missions, missionId, function(_reason, a)
			amounts = a
			return true
		end)
	end)
	if not ok then
		return false, "write_failed"
	end
	if not result then
		return false, why
	end
	local def = core.byId[missionId]
	local txId = string.format("mission:%s:%d:%d", missionId, math.floor(os.time() / 86400), player.UserId)
	local before = deps.economy.getBalance(player) or { xp = 0, reputation = 0 }
	-- reason = "mission:<id>" : ReasonTable.lookup retrouve la règle "mission" (hors plafonds journaliers)
	local granted = deps.economy.grant(player, "mission:" .. missionId, amounts, { txId = string.sub(txId, 1, 64) })
	if not granted.ok then
		deps.playerData.update(player, "progression", function(section)
			section.missions.claimed[missionId] = nil
			section.missions.ready[missionId] = true
		end)
		return false, "grant_failed"
	end
	if def and def.reward.unlock then
		deps.playerData.update(player, "progression", function(section)
			section.unlocks = section.unlocks or {}
			section.unlocks[def.reward.unlock] = true
		end)
		Missions.deliverUnlocks(player)
	end
	deps.progression.afterExternalGrant(player, before)
	if def and not granted.duplicate and (def.kind == "daily" or def.kind == "weekly") then
		deps.progression.seasonPoints(player, "mission_" .. def.kind)
	end
	push(player)
	-- Montants réellement versés (pour l'animation de réclamation) : copie bornée de la réponse d'Economy.
	local got = {}
	for _, key in { "coins", "tokens", "xp", "reputation" } do
		local n = granted.granted and granted.granted[key]
		if type(n) == "number" and n == n and n > 0 then
			got[key] = math.floor(math.min(n, 1e7))
		end
	end
	return true, nil, got
end

function Missions.init(init)
	deps = init
	assert(deps.playerData and deps.economy and deps.router and deps.progression, "Missions : playerData, economy, router et progression requis")
	deps.router.onInvoke(Names.ClaimMission, function(player, id)
		-- Retour booléen conservé (écran Missions existant) ; une RemoteFunction ne renvoie que la 1re valeur d'un handler,
		-- donc les montants réellement versés partent dans l'événement MissionClaimed (animation de réclamation).
		local ok, why, got = Missions.claim(player, id)
		if deps.router and player.Parent then
			deps.router.fire(Names.MissionClaimed, player, {
				id = if type(id) == "string" then string.sub(id, 1, 64) else "",
				ok = ok == true,
				reason = why,
				granted = got or {},
			})
		end
		return ok
	end)
	deps.router.onInvoke(Names.RequestMissions, function(player)
		return Missions.view(player)
	end)
	deps.playerData.Loaded:connect(function(player)
		Missions.view(player)
		push(player)
	end)
end

return Missions
