-- Règles partagées entre le générateur de la carte et son test : remontées affichées, type d'icône, arrondi.
local Rules = {}
local TYPE = { drag = "tbar", gondola = "gondola", chair = "chairlift", carpet = "carpet" }
function Rules.liftType(t: string): string
	return TYPE[t]
end
function Rules.round(v: number): number
	return math.floor(v * 10000 + 0.5) / 10000
end
-- Remontées visibles sur la carte : ouvertes et hors développement, triées par id.
function Rules.openLifts(Lifts: any): { any }
	local out = {}
	for _, l in ipairs(Lifts.list(false)) do
		if l.enabled then
			table.insert(out, l)
		end
	end
	return out
end
return Rules
