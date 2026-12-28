-- Achievements (service serveur) : succès à récompense cosmétique. Logique dans AchievementsCore (pure).
-- Alimenté par Missions.report (mêmes événements serveur, jamais de donnée client). Remise de l'objet : Inventory.grant
-- (idempotent) ; un échec laisse le succès « pending » et la remise est reprise au chargement du profil ou à l'événement suivant.
-- Remotes : RequestAchievements (Function, lecture seule) ; AchievementUnlocked (s2c, toast).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Config
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local AchievementsConfig = require(Config.Achievements)
local Items = require(Config.Items)
local Tracks = require(Config.Tracks) :: any

local AchievementsCore = require(script.AchievementsCore)
local MissionsCore = require(script.Parent.Missions.MissionsCore) :: any

local Achievements = {}

local deps: any = {}

local trackCounts = {}
for _, def in Tracks.list(false) do
	trackCounts[def.difficulty] = (trackCounts[def.difficulty] or 0) + 1
end

local core = AchievementsCore.new({
	List = AchievementsConfig.List,
	conditionsMatch = MissionsCore.conditionsMatch,
	trackCounts = trackCounts,
})

local function stateOf(section)
	section.ach = core:normalize(section.ach or core:newState())
	return section.ach
end

-- Remet les objets des succès obtenus dont la récompense est en attente. Retour : ids remis.
local function payPending(player: Player): { string }
	local section = deps.playerData.get(player, "progression")
	if not section or not section.ach or not deps.inventory then
		return {}
	end
	local paid = {}
	local ids = {}
	for id in section.ach.pending or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local def = core.byId[id]
		if def then
			local ok = deps.inventory.grant(player, AchievementsConfig.itemId(def))
			if ok then
				deps.playerData.update(player, "progression", function(sec)
					stateOf(sec).pending[id] = nil
				end)
				table.insert(paid, id)
			end
		end
	end
	return paid
end

-- Remet les objets des déblocages enregistrés (missions, jalons de maîtrise : progression.unlocks). Idempotent (un objet
-- déjà possédé est ignoré) : appelé après chaque déblocage et au chargement du profil (rattrapage).
function Achievements.deliverUnlocks(player: Player)
	if not deps.inventory or not deps.playerData.isLoaded(player) then
		return
	end
	local section = deps.playerData.get(player, "progression")
	local ids = {}
	for key, owned in (section and section.unlocks) or {} do
		local id = Items.UnlockItems[key]
		if owned and id then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	for _, id in ids do
		deps.inventory.grant(player, id) -- « owned » : sans effet ; un échec est repris au prochain chargement
	end
end

-- Événement serveur de gameplay (mêmes noms que Config.Missions.Events). Retour : succès nouvellement obtenus.
function Achievements.report(player: Player, event: string, payload: any): { string }
	if not deps.playerData or not deps.playerData.isLoaded(player) then
		return {}
	end
	local completed = {}
	local ok = deps.playerData.update(player, "progression", function(section)
		completed = core:onEvent(stateOf(section), event, payload)
	end)
	if not ok then
		return {}
	end
	local paid = payPending(player)
	for _, id in completed do
		local def = core.byId[id]
		if def and deps.router and player.Parent then
			deps.router.fire(Names.AchievementUnlocked, player, {
				id = id,
				titleKey = def.titleKey,
				descKey = def.descKey,
				item = AchievementsConfig.itemId(def),
				delivered = table.find(paid, id) ~= nil,
			})
		end
	end
	return completed
end

function Achievements.view(player: Player)
	local section = deps.playerData.get(player, "progression") or {}
	local state = core:normalize(section.ach and table.clone(section.ach) or core:newState())
	return { list = core:view(state, AchievementsConfig.itemId) }
end

function Achievements.init(init)
	deps = init
	assert(deps.playerData, "Achievements : playerData requis")
	if deps.router then
		deps.router.onInvoke(Names.RequestAchievements, function(player)
			return Achievements.view(player)
		end)
	end
	if deps.playerData.Loaded then
		deps.playerData.Loaded:connect(function(player)
			payPending(player)
			Achievements.deliverUnlocks(player)
		end)
	end
end

return Achievements
