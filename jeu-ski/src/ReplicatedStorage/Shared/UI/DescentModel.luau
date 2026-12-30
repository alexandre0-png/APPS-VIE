-- Shared/UI/DescentModel : résultat de fin de descente libre / découverte (remote DescentResult). Pur.
-- Toutes les valeurs viennent du serveur : ce module valide la forme et choisit les clés de texte, sans rien recalculer.

local DescentModel = {}

DescentModel.Reasons = { "cooldown", "too_short", "daily_cap", "error" } -- « invalid » : rien à afficher
DescentModel.MaxShown = 1e9

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function count(n: any): number
	return if isFinite(n) and n >= 0 then math.floor(math.min(n, DescentModel.MaxShown)) else 0
end

local REASON_OK = {}
for _, r in DescentModel.Reasons do
	REASON_OK[r] = true
end

-- Charge utile reçue (non fiable) -> vue ou nil. nameKey des découvertes : chaîne courte seulement.
function DescentModel.normalize(payload: any)
	if type(payload) ~= "table" or (payload.kind ~= "descent" and payload.kind ~= "poi") then
		return nil
	end
	local discoveries = {}
	if type(payload.discoveries) == "table" then
		for _, d in payload.discoveries do
			if type(d) == "table" and type(d.nameKey) == "string" and #d.nameKey <= 64 and #discoveries < 5 then
				table.insert(discoveries, { id = if type(d.id) == "string" then d.id else nil, nameKey = d.nameKey })
			end
		end
	end
	return {
		kind = payload.kind,
		rewarded = payload.rewarded == true,
		counted = payload.counted == true, -- valide mais non payée (délai) : comptée pour les missions
		reputation = count(payload.reputation),
		record = payload.record == true,
		cooldownSec = count(payload.cooldownSec),
		reason = if REASON_OK[payload.reason] then payload.reason else nil,
		discoveries = discoveries,
		hasRecap = type(payload.recap) == "table", -- la carte de récap remplace les toasts « terminé » et « record »
	}
end

-- Récap enrichi (Économie, docs/PROGRESSION-RESSENTIE.md) : tout vient du serveur, on valide et on borne. nil si absent.
local function idList(list: any, limit: number): { string }
	local out = {}
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "string" and #id <= 48 and #out < limit then
				table.insert(out, id)
			end
		end
	end
	return out
end

function DescentModel.recap(payload: any)
	if type(payload) ~= "table" or payload.kind ~= "descent" or type(payload.recap) ~= "table" then
		return nil
	end
	local r = payload.recap
	local progress = if type(payload.progress) == "table" then payload.progress else {}
	local into, intoBefore, toNext = count(progress.xpIntoLevel), count(progress.xpIntoLevelBefore), count(progress.xpToNext)
	local span = into + toNext
	local level = math.max(1, count(progress.level))
	local before = if isFinite(progress.levelBefore) then math.max(1, count(progress.levelBefore)) else level
	return {
		rewarded = payload.rewarded == true,
		record = payload.record == true,
		distance = count(r.distance), -- studs (converti en m à l'affichage)
		durationSec = count(r.durationSec),
		avgSpeed = count(r.avgSpeed),
		maxSpeed = count(r.maxSpeed),
		tricks = count(r.tricks),
		bonusFirstTime = count(r.bonusFirstTime),
		bonusRecord = count(r.bonusRecord),
		repeatMultiplier = if isFinite(r.repeatMultiplier) then math.clamp(r.repeatMultiplier, 0, 10) else 1,
		gains = { coins = count(payload.coins), xp = count(payload.xp), tokens = count(payload.tokens), reputation = count(payload.reputation) },
		level = level,
		levelBefore = math.min(before, level),
		-- barre d'XP : fraction avant et après (0..1), sur le niveau courant ; après un passage de niveau la barre part de 0
		xpFractionBefore = if before < level or span <= 0 then 0 else math.clamp(intoBefore / span, 0, 1),
		xpFractionAfter = if span <= 0 then 1 else math.clamp(into / span, 0, 1),
		levelsGained = math.max(0, level - before),
		ranksReached = idList(progress.ranksReached, 3),
		newLicenses = idList(progress.newLicenses, 3),
		reasonRepeat = isFinite(r.repeatMultiplier) and r.repeatMultiplier < 1,
	}
end

-- Lignes du récap : { labelKey, value (nombre), unit? ("m" | "kmh" | "s" | nil), icon } ; une ligne seulement si sa valeur compte.
function DescentModel.recapRows(view)
	local rows = {}
	local function add(labelKey: string, value: number, unit: string?, icon: string)
		if value > 0 then
			table.insert(rows, { labelKey = labelKey, value = value, unit = unit, icon = icon })
		end
	end
	add("ui.recap.distance.label", view.distance, "m", "icon_arrow")
	add("ui.recap.duration.label", view.durationSec, "s", "icon_clock")
	add("ui.recap.maxspeed.label", view.maxSpeed, "kmh", "icon_bolt")
	add("ui.recap.tricks.label", view.tricks, nil, "icon_star")
	add("ui.recap.bonus_first.label", view.bonusFirstTime, nil, "icon_coin")
	add("ui.recap.bonus_record.label", view.bonusRecord, nil, "icon_trophy")
	return rows
end

-- Lignes à afficher : liste de { key = clé de Locale, params? , sound? }. Les gains (pièces, XP) ne sont PAS repris ici : ils
-- s'affichent par WalletChanged (versement réel) ; on ne montre que record, réputation, refus et découvertes.
function DescentModel.messages(view)
	local out = {}
	if view.kind == "poi" then
		for _, d in view.discoveries do
			table.insert(out, { key = "descent.result.poi", nameKey = d.nameKey, sound = "cloche" })
		end
		if #view.discoveries == 0 and view.rewarded then
			table.insert(out, { key = "descent.result.poi_generic", sound = "cloche" })
		end
		return out
	end
	if view.rewarded and not view.hasRecap then
		table.insert(out, { key = if view.record then "descent.result.record" else "descent.result.done", sound = if view.record then "niveau" else nil })
		if view.reputation > 0 then
			table.insert(out, { key = "descent.result.reputation", params = { n = view.reputation } })
		end
	elseif view.reason == "cooldown" then
		-- délai entre deux primes : état normal, sans son ni couleur d'erreur
		table.insert(out, { key = if view.counted then "descent.result.counted" else "descent.result.cooldown", params = { s = view.cooldownSec } })
	elseif view.reason == "too_short" then
		table.insert(out, { key = "descent.result.too_short" }) -- information, pas une faute : ni son ni couleur d'erreur
	elseif view.reason then
		table.insert(out, { key = "descent.result." .. view.reason, sound = "ui_erreur" })
	end
	return out
end

return DescentModel
