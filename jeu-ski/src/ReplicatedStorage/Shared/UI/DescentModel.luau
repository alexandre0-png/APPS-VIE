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
		reputation = count(payload.reputation),
		record = payload.record == true,
		cooldownSec = count(payload.cooldownSec),
		reason = if REASON_OK[payload.reason] then payload.reason else nil,
		discoveries = discoveries,
	}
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
	if view.rewarded then
		table.insert(out, { key = if view.record then "descent.result.record" else "descent.result.done", sound = if view.record then "niveau" else nil })
		if view.reputation > 0 then
			table.insert(out, { key = "descent.result.reputation", params = { n = view.reputation } })
		end
	elseif view.reason == "cooldown" then
		table.insert(out, { key = "descent.result.cooldown", params = { s = view.cooldownSec }, sound = "ui_erreur" })
	elseif view.reason then
		table.insert(out, { key = "descent.result." .. view.reason, sound = "ui_erreur" })
	end
	return out
end

return DescentModel
