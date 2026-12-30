-- UIController/RewardFeed : retours de gains (« +120 Pièces · +60 XP »), niveau et rang gagnés.
-- Affichage seulement : les montants viennent du serveur (WalletChanged, ProgressionChanged) ; rien n'est calculé ici.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RewardModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RewardModel"))

local RewardFeed = {}

local LABEL = { coins = "ui.profile.coins.label", tokens = "ui.profile.tokens.label", xp = "ui.profile.xp.label" }
local COALESCE_SECONDS = 0.8
local COUNT_SECONDS = 0.6

-- deps : { show(text, opts?) (opts.onShow(label) à l'affichage), t(key, params?), known(key), reduceMotion(), openedSeconds }
function RewardFeed.new(deps)
	local pending = {} -- gains pas encore affichés (fenêtre de regroupement, ou message encore en file)
	local scheduled = false
	local openedAt = -1e9 -- dernière annonce de licence ouverte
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
		if next(totals) == nil then
			return
		end
		local function release()
			if pending == totals then
				pending = {}
			end
		end
		deps.show(format(totals, 1), {
			key = "gains",
			onDrop = release,
			onShow = function(label: TextLabel)
				release()
				if deps.reduceMotion() then
					return
				end
				label.Text = format(totals, 0)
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
			end,
		})
	end
	function feed.gainsText(totals: { [string]: number }): string
		return format(totals, 1)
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

	-- ProgressionChanged : { level, rank, levelsGained = { … }, ranksReached = { … }, newLicenses = { … } }. Un seul message pour le niveau
	-- et ce qu'il ouvre (« Niveau 3 !  Snowpark ouvert ! ») ; une licence sans texte (aucun contenu) n'est pas annoncée.
	function feed.pushProgression(summary: any)
		local p = RewardModel.progression(summary)
		local parts = {}
		if p.level then
			table.insert(parts, deps.t("ui.progress.level.label", { n = p.level }))
		end
		for _, id in p.licenses or {} do
			local key = "ui.progress.open_" .. id .. ".label"
			if deps.known(key) then
				openedAt = os.clock()
				table.insert(parts, deps.t(key))
			end
		end
		if #parts > 0 then
			deps.show(table.concat(parts, "  "))
		end
		if p.rankId then
			deps.show(deps.t("ui.progress.rank.label", { rank = deps.t("rank." .. p.rankId) }))
		end
	end

	-- Vrai juste après une ouverture : l'objectif suivant (« Encore N XP ») attendra.
	function feed.openedRecently(): boolean
		return os.clock() - openedAt < deps.openedSeconds
	end

	return feed
end

return RewardFeed
