-- Shared/UI/MissionsModel : vue des missions côté interface. Pur. Le serveur est l'autorité : ce module ne calcule AUCUN
-- montant ni progression ; il valide la forme reçue, groupe, trie et formate pour l'affichage.

local MissionsModel = {}

MissionsModel.Kinds = { "daily", "weekly", "career", "sponsor" }

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local KIND_OK = { daily = true, weekly = true, career = true, sponsor = true }
local STATUS_OK = { active = true, ready = true }

-- view : { missions = { ... }, resets = { daily, weekly } } reçue du serveur (non fiable : forme vérifiée).
function MissionsModel.normalize(view: any)
	local out = { groups = { daily = {}, weekly = {}, career = {}, sponsor = {} }, resets = {}, count = 0 }
	if type(view) ~= "table" then
		return out
	end
	if type(view.resets) == "table" then
		for _, key in { "daily", "weekly" } do
			if isFinite(view.resets[key]) then
				out.resets[key] = view.resets[key]
			end
		end
	end
	if type(view.missions) ~= "table" then
		return out
	end
	for _, m in view.missions do
		if
			type(m) == "table"
			and type(m.id) == "string"
			and #m.id <= 64
			and KIND_OK[m.kind]
			and STATUS_OK[m.status]
			and type(m.titleKey) == "string"
			and #m.titleKey <= 96
			and string.match(m.titleKey, "^mission%.[%w_%.]+%.title$") ~= nil
		then
			local target = if isFinite(m.target) and m.target > 0 then m.target else 1
			local progress = if isFinite(m.progress) then math.clamp(m.progress, 0, target) else 0
			local reward = {}
			if type(m.reward) == "table" then
				for _, k in { "coins", "tokens", "xp", "reputation" } do
					if isFinite(m.reward[k]) and m.reward[k] > 0 then
						reward[k] = math.floor(m.reward[k])
					end
				end
				if type(m.reward.unlock) == "string" then
					reward.unlock = true
				end
			end
			table.insert(out.groups[m.kind], {
				id = m.id,
				kind = m.kind,
				titleKey = m.titleKey,
				ready = m.status == "ready",
				step = if isFinite(m.step) then math.floor(m.step) else 1,
				steps = if isFinite(m.steps) then math.max(1, math.floor(m.steps)) else 1,
				progress = progress,
				target = target,
				fraction = progress / target,
				reward = reward,
			})
			out.count += 1
		end
	end
	for _, list in out.groups do
		table.sort(list, function(a, b)
			if a.ready ~= b.ready then
				return a.ready -- à réclamer en premier
			end
			return a.id < b.id
		end)
	end
	return out
end

-- Paramètres d'un titre de mission : { distance = "2,2 km" }. La cible (studs, serveur) est convertie avec la MÊME échelle que le compteur
-- et le récapitulatif (UI.Hud.StudToMeter), arrondie au dixième de km ; sous 1 km, en mètres. Les titres sans {distance} l'ignorent.
function MissionsModel.titleParams(target: any, studToMeter: number, lang: string): { [string]: string }
	local meters = if isFinite(target) and target > 0 then target * studToMeter else 0
	if meters < 1000 then
		return { distance = string.format("%d m", math.floor(meters + 0.5)) }
	end
	local tenths = math.floor(meters / 100 + 0.5)
	local text = if tenths % 10 == 0 then string.format("%d", tenths // 10) else string.format("%d%s%d", tenths // 10, if lang == "en" then "." else ",", tenths % 10)
	return { distance = text .. " km" }
end

-- Nombre de missions prêtes à réclamer (pastille du menu) d'une vue serveur ; 0 si illisible.
function MissionsModel.readyCount(view: any): number
	local n = 0
	for _, list in MissionsModel.normalize(view).groups do
		for _, m in list do
			n += if m.ready then 1 else 0
		end
	end
	return n
end

-- Événement MissionsSettled -> { when, granted } (granted : table brute, validée par RewardModel.gains) ou nil.
function MissionsModel.normalizeSettled(payload: any)
	if type(payload) ~= "table" or type(payload.granted) ~= "table" then
		return nil
	end
	local when = if payload.when == "yesterday" or payload.when == "week" then payload.when else "past"
	return { when = when, granted = payload.granted }
end

-- Récompenses affichables, dans un ordre fixe : { { key = "coins", amount = 120 }, ..., { key = "unlock" } }.
function MissionsModel.rewardParts(reward)
	local parts = {}
	for _, k in { "coins", "tokens", "xp", "reputation" } do
		if reward[k] then
			table.insert(parts, { key = k, amount = reward[k] })
		end
	end
	if reward.unlock then
		table.insert(parts, { key = "unlock" })
	end
	return parts
end

-- « 3h 05m » à partir d'un instant de réinitialisation (secondes Unix UTC) et de l'heure courante ; nil si inconnu/passé.
function MissionsModel.countdown(resetAt: any, now: number): string?
	if not isFinite(resetAt) then
		return nil
	end
	local remaining = math.max(0, math.floor(resetAt - now))
	local hours = remaining // 3600
	local minutes = (remaining % 3600) // 60
	return string.format("%dh %02dm", hours, minutes)
end

return MissionsModel
