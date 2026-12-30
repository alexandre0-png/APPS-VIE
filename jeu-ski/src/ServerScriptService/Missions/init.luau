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

-- Identifiant de versement d'une mission : fondé sur la période où elle a été gagnée (jour ou semaine du tirage), identique pour une
-- réclamation et pour le versement automatique de fin de période. Missions uniques (carrière, sponsors) : jour de la réclamation.
local function txIdFor(player: Player, missionId: string, period: number?): string
	return string.sub(string.format("mission:%s:%d:%d", missionId, period or math.floor(os.time() / 86400), player.UserId), 1, 64)
end

-- Entiers bornés d'une réponse d'Economy.grant, ajoutés à `into` (affichage).
local function addGranted(into: { [string]: number }, granted: any)
	for _, key in { "coins", "tokens", "xp", "reputation" } do
		local n = granted and granted[key]
		if type(n) == "number" and n == n and n > 0 then
			into[key] = (into[key] or 0) + math.floor(math.min(n, 1e7))
		end
	end
	return into
end

-- Déblocage et points de saison d'une mission versée (réclamation ou versement automatique : mêmes règles). `fresh` : faux si le
-- versement avait déjà eu lieu (txId rejoué) ; les points de saison ne sont alors pas redonnés.
local function afterPaid(player: Player, def, fresh: boolean)
	if def.reward.unlock then
		deps.playerData.update(player, "progression", function(section)
			section.unlocks = section.unlocks or {}
			section.unlocks[def.reward.unlock] = true
		end)
		Missions.deliverUnlocks(player)
	end
	if fresh and (def.kind == "daily" or def.kind == "weekly") then
		deps.progression.seasonPoints(player, "mission_" .. def.kind)
	end
end

-- Verse les missions terminées mais non réclamées d'une période écoulée. Même raison, mêmes plafonds et aucun multiplicateur, comme une
-- réclamation. Une entrée n'est retirée qu'après un versement réussi (ou déjà fait : txId) et sans attente entre les deux : le profil
-- sauvegardé contient soit la mission due, soit les pièces, jamais les deux ni aucune des deux. Échec : retenté à la prochaine lecture.
local settling: { [Player]: boolean } = {}
local function settleOwed(player: Player)
	local section = deps.playerData.get(player, "progression")
	local owed = section and section.missions and core:owedList(section.missions) or {}
	if #owed == 0 or settling[player] then
		return
	end
	settling[player] = true
	local ok, err = pcall(function()
		local before = deps.economy.getBalance(player) or { xp = 0, reputation = 0 }
		local got: { [string]: number } = {}
		local paid = {}
		for _, e in owed do
			-- « mission:late.<id> » : même règle « mission » ; l'interface montre un seul message (MissionsSettled) au lieu d'un gain par mission
			local r = deps.economy.grant(player, "mission:late." .. e.id, e.amounts, { txId = txIdFor(player, e.id, e.period) })
			if r.ok then
				deps.playerData.update(player, "progression", function(sec)
					sec.missions.owed[e.key] = nil
				end)
				if not r.duplicate then
					addGranted(got, r.granted)
					table.insert(paid, e)
				end
			end
		end
		if #paid == 0 then
			return
		end
		if deps.router and player.Parent then
			deps.router.fire(Names.MissionsSettled, player, { when = core:owedWhen(paid, os.time()), count = #paid, granted = got })
		end
		for _, e in paid do
			afterPaid(player, core.byId[e.id], true)
		end
		deps.progression.afterExternalGrant(player, before)
	end)
	settling[player] = nil
	if not ok then
		warn("[Missions] versement des missions non réclamées : " .. tostring(err))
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
		settleOwed(player) -- minuit passé en jeu : missions d'hier terminées mais non réclamées
		push(player)
		local state = (deps.playerData.get(player, "progression") or {}).missions
		-- Toast discret « mission terminée » : identifiant, clé de titre et récompense lus dans la config (serveur).
		for _, id in completed do
			local def = core.byId[id]
			if def and deps.router and player.Parent then
				deps.router.fire(Names.MissionReady, player, {
					id = id,
					kind = def.kind,
					titleKey = def.titleKey,
					target = state and core:targetFor(state, id) or nil, -- cible de CE joueur (texte « Parcourir N km »)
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
	settleOwed(player)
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
	local period: number? = nil
	local result, why = nil, nil
	local ok = deps.playerData.update(player, "progression", function(section)
		section.missions = section.missions or core:newState()
		period = if type(missionId) == "string" then core:periodOf(section.missions, missionId) else nil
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
	local before = deps.economy.getBalance(player) or { xp = 0, reputation = 0 }
	-- reason = "mission:<id>" : ReasonTable.lookup retrouve la règle "mission" (hors plafonds journaliers)
	local granted = deps.economy.grant(player, "mission:" .. missionId, amounts, { txId = txIdFor(player, missionId, period) })
	if not granted.ok then
		deps.playerData.update(player, "progression", function(section)
			section.missions.claimed[missionId] = nil
			section.missions.ready[missionId] = true
		end)
		return false, "grant_failed"
	end
	deps.progression.afterExternalGrant(player, before)
	if def then
		afterPaid(player, def, not granted.duplicate)
	end
	push(player)
	-- Montants réellement versés (pour l'animation de réclamation) : copie bornée de la réponse d'Economy.
	local got = addGranted({}, granted.granted)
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
