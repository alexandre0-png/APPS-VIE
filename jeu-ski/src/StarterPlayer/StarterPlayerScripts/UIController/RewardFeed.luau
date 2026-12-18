-- UIController/RewardFeed : retours de gains (« +120 Pièces · +60 XP »), niveau et rang gagnés.
-- Affichage seulement : les montants viennent du serveur (WalletChanged, ProgressionChanged) ; rien n'est calculé ici.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RewardModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RewardModel"))

local RewardFeed = {}

local LABEL = { coins = "ui.profile.coins.label", tokens = "ui.profile.tokens.label", xp = "ui.profile.xp.label" }
local COALESCE_SECONDS = 0.8
local COUNT_SECONDS = 0.6

-- deps : { show(text) -> TextLabel, t(key, params?), reduceMotion() }
function RewardFeed.new(deps)
	local pending = {}
	local scheduled = false
	local feed = {}

	local function format(totals: { [string]: number }, k: number): string
		local parts = {}
		for _, currency in RewardModel.Currencies do
			if totals[currency] then
				table.insert(parts, string.format("+%d %s", math.floor(totals[currency] * k + 0.5), deps.t(LABEL[currency])))
			end
		end
		return table.concat(parts, "  ·  ")
	end

	local function flush()
		scheduled = false
		local totals = pending
		pending = {}
		if next(totals) == nil then
			return
		end
		local label = deps.show(format(totals, if deps.reduceMotion() then 1 else 0))
		if not label or deps.reduceMotion() then
			return -- interface pas encore construite, ou sans animation
		end
		task.spawn(function()
			local elapsed = 0
			while elapsed < COUNT_SECONDS and label.Parent do
				elapsed += RunService.Heartbeat:Wait()
				label.Text = format(totals, math.min(1, elapsed / COUNT_SECONDS))
			end
			if label.Parent then
				label.Text = format(totals, 1)
			end
		end)
	end

	-- Gains regroupés sur une courte fenêtre : un seul toast même si plusieurs versements se suivent.
	function feed.pushWallet(delta: any, reason: any)
		for currency, n in RewardModel.gains(delta, reason) do
			pending[currency] = (pending[currency] or 0) + n
		end
		if not scheduled and next(pending) ~= nil then
			scheduled = true
			task.delay(COALESCE_SECONDS, flush)
		end
	end

	-- ProgressionChanged : { level, rank, levelsGained = { … }, ranksReached = { … } }.
	function feed.pushProgression(summary: any)
		local p = RewardModel.progression(summary)
		if p.level then
			deps.show(deps.t("ui.progress.level.label", { n = p.level }))
		end
		if p.rankId then
			deps.show(deps.t("ui.progress.rank.label", { rank = deps.t("rank." .. p.rankId) }))
		end
	end

	return feed
end

return RewardFeed
