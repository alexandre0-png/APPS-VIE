-- UIController/MissionNotices : ce qui signale au joueur une récompense à prendre ou déjà versée.
--   * pastille « Missions » du menu : série du jour à prendre OU au moins une mission prête (calculée ici, à un seul endroit) ;
--   * « Mission terminée : … », regroupées (« 2 missions terminées : à récupérer ») quand elles arrivent ensemble ;
--   * « Récompenses d'hier : … » : missions terminées non réclamées, versées par le serveur au changement de période.
-- Affichage seulement : états et montants viennent du serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelRoot = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI")
local MissionsModel = require(ModelRoot:WaitForChild("MissionsModel"))
local RewardModel = require(ModelRoot:WaitForChild("RewardModel"))
local StreakModel = require(ModelRoot:WaitForChild("StreakModel"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local Net = require(script.Parent:WaitForChild("Net"))

local MissionNotices = {}

local GROUP_SECONDS = 0.8 -- missions terminées dans cette fenêtre : un seul message

-- deps : { show(text, isError?, opts?), t(key, params?), known(key) -> boolean, lang(), gains(totals) -> string,
--          onBadge(visible), openMissions(), afterProfile(fn) (langue du joueur connue) }
function MissionNotices.new(deps)
	local notices = {}
	local streakReady = false
	local ready = 0
	local lastReset: number? = nil
	local unshown: { any } = {} -- missions terminées pas encore annoncées (fenêtre de regroupement ou file des messages)
	local scheduled = false

	local function refreshBadge()
		deps.onBadge(streakReady or ready > 0)
	end

	-- Série du jour (RequestStreak) : met la pastille à jour et renvoie la vue, ou nil si le serveur ne répond pas.
	function notices.fetchStreak()
		local ok, payload = Net.invoke("RequestStreak")
		local streak = if ok then StreakModel.normalize(payload) else nil
		if streak then
			streakReady = StreakModel.canClaim(streak)
			refreshBadge()
		end
		return streak
	end

	function notices.streakClaimed()
		streakReady = false
		refreshBadge()
	end

	local function onView(view: any)
		ready = MissionsModel.readyCount(view)
		refreshBadge()
		local reset = MissionsModel.normalize(view).resets.daily
		if reset and lastReset and reset > lastReset then
			task.spawn(notices.fetchStreak) -- minuit UTC passé en jeu : une nouvelle récompense du jour est à prendre
		end
		lastReset = reset or lastReset
	end

	local function clearUnshown()
		unshown = {}
	end

	local function flush()
		scheduled = false
		local n = #unshown
		if n == 0 then
			return
		end
		local message
		if n == 1 then
			local params = MissionsModel.titleParams(unshown[1].target, UI.Hud.StudToMeter, deps.lang())
			message = deps.t("ui.missions.ready.label", { title = deps.t(unshown[1].titleKey, params) })
		else
			message = deps.t("ui.missions.ready_many.body", { n = n })
		end
		deps.show(message, false, { key = "missions_ready", onShow = clearUnshown, onDrop = clearUnshown, onClick = deps.openMissions })
	end

	local function onReady(raw: any)
		local mission = StreakModel.normalizeReady(raw)
		if not mission or not deps.known(mission.titleKey) then
			return -- charge illisible ou clé de titre inconnue : rien à afficher
		end
		for _, m in unshown do
			if m.id == mission.id then
				return
			end
		end
		table.insert(unshown, mission)
		if not scheduled then
			scheduled = true
			task.delay(GROUP_SECONDS, function()
				deps.afterProfile(flush)
			end)
		end
	end

	local function onSettled(raw: any)
		local settled = MissionsModel.normalizeSettled(raw)
		local gains = settled and RewardModel.gains(settled.granted, nil)
		if settled and gains and next(gains) ~= nil then
			deps.afterProfile(function()
				deps.show(deps.t("ui.missions.late_" .. settled.when .. ".body", { gains = deps.gains(gains) }))
			end)
		end
	end

	function notices.bind()
		Net.listen("MissionsUpdated", onView)
		Net.listen("MissionReady", onReady)
		Net.listen("MissionsSettled", onSettled)
	end

	return notices
end

return MissionNotices
