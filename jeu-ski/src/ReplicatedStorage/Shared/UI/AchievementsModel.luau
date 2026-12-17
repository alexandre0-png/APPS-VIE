-- Shared/UI/AchievementsModel : liste des succès (RequestAchievements) et toast AchievementUnlocked. Pur.
-- Le serveur est l'autorité (progression, objectif, récompense cosmétique) : ce module valide la forme reçue
-- (non fiable : types, bornes, longueurs, motifs de clés) et ne calcule AUCUNE récompense.

local AchievementsModel = {}

AchievementsModel.MaxEntries = 60
AchievementsModel.MaxValue = 1e9
AchievementsModel.CacheSeconds = 20 -- limite serveur 5 appels / 10 s : cache client

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function validId(id: any): boolean
	return type(id) == "string" and #id >= 1 and #id <= 48 and string.match(id, "^[%w_]+$") ~= nil
end

local function validItem(item: any): string?
	if type(item) == "string" and #item >= 1 and #item <= 64 then
		return item
	end
	return nil
end

-- Clés de texte : motifs stricts (aucune clé arbitraire envoyée par un serveur compromis ne passe).
function AchievementsModel.validTitleKey(key: any): boolean
	return type(key) == "string" and #key <= 96 and string.match(key, "^ach%.[%w_]+%.title$") ~= nil
end

function AchievementsModel.validDescKey(key: any): boolean
	return type(key) == "string" and #key <= 96 and string.match(key, "^ach%.[%w_]+%.desc$") ~= nil
end

-- Réponse de RequestAchievements -> { list, doneCount, total } ou nil (état erreur). Entrées invalides ignorées.
function AchievementsModel.normalize(payload: any)
	if type(payload) ~= "table" or type(payload.list) ~= "table" then
		return nil
	end
	local list, seen = {}, {}
	for _, e in payload.list do
		if #list >= AchievementsModel.MaxEntries then
			break
		end
		if
			type(e) == "table"
			and validId(e.id)
			and not seen[e.id]
			and AchievementsModel.validTitleKey(e.titleKey)
			and AchievementsModel.validDescKey(e.descKey)
			and isFinite(e.target)
			and e.target >= 1
		then
			seen[e.id] = true
			local target = math.floor(math.min(e.target, AchievementsModel.MaxValue))
			local progress = if isFinite(e.progress) then math.floor(math.clamp(e.progress, 0, target)) else 0
			local done = e.done == true
			table.insert(list, {
				id = e.id,
				titleKey = e.titleKey,
				descKey = e.descKey,
				progress = if done then target else progress,
				target = target,
				done = done,
				item = validItem(e.item),
			})
		end
	end
	local doneCount = 0
	for _, e in list do
		if e.done then
			doneCount += 1
		end
	end
	return { list = list, doneCount = doneCount, total = #list }
end

-- Fraction de barre 0..1 (pleine si terminé).
function AchievementsModel.fraction(entry): number
	if entry.done then
		return 1
	end
	return math.clamp(entry.progress / entry.target, 0, 1)
end

-- Événement AchievementUnlocked -> { id, titleKey, descKey, item, delivered } ou nil. L'existence des clés dans Locale
-- est vérifiée par l'appelant, qui connaît Locale.
function AchievementsModel.normalizeUnlocked(payload: any)
	if type(payload) ~= "table" or not validId(payload.id) then
		return nil
	end
	if not AchievementsModel.validTitleKey(payload.titleKey) then
		return nil
	end
	return {
		id = payload.id,
		titleKey = payload.titleKey,
		descKey = if AchievementsModel.validDescKey(payload.descKey) then payload.descKey else nil,
		item = validItem(payload.item),
		delivered = payload.delivered == true,
	}
end

return AchievementsModel
