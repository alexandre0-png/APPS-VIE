--!strict
-- ParkPlan : placement des rails et boîtes de grind d'un snowpark (contrat Glisse « Mécanismes de glisse variés », docs/INTERFACES.md).
-- Module PUR (testé sous Lune). Une pièce = { id, kind = "rail" | "box", s, lateral, length, width, topHeight } : posée À PLAT (suit la pente,
-- UpVector.Y ≥ 0,7), longueur ≥ 6, dessus à `topHeight` ∈ [0,9 ; 1,3] studs de la neige (atteignable par un ollie), dans l'axe de la pente,
-- entre les sauts et bien espacée (≥ 20 studs de centre à centre). Les emplacements sont des données de la piste (`track.park.grind`).
local ParkPlan = {}

ParkPlan.MIN_LENGTH = 6
ParkPlan.TOP_MIN, ParkPlan.TOP_MAX = 0.9, 1.3
ParkPlan.MIN_SPACING = 20

-- Intervalle occupé par une feature (saut, bosse) le long de la piste.
local function span(f: any): (number, number)
	if f.kind == "bump" then
		return f.s - f.length / 2, f.s + f.length / 2
	end
	return f.s, f.s + f.rampLength + f.tableLength + f.landingLength
end

-- Pièces du park (données de la piste) : liste vide si la piste n'en déclare pas.
function ParkPlan.pieces(track: any): { any }
	local out = {}
	for _, g in ipairs(if track.park then track.park.grind or {} else {}) do
		table.insert(out, g)
	end
	return out
end

-- Erreurs de validation (chaînes) d'une liste de pièces pour une piste.
function ParkPlan.validate(track: any): { string }
	local errs = {}
	local b = track.bounds
	local pieces = ParkPlan.pieces(track)
	local ids = {}
	for i, p in ipairs(pieces) do
		if ids[p.id] then
			table.insert(errs, "id dupliqué " .. tostring(p.id))
		end
		ids[p.id] = true
		if p.kind ~= "rail" and p.kind ~= "box" then
			table.insert(errs, p.id .. " : Kind inconnu")
		end
		if not (p.length >= ParkPlan.MIN_LENGTH) then
			table.insert(errs, p.id .. " : longueur < 6")
		end
		if not (p.topHeight >= ParkPlan.TOP_MIN and p.topHeight <= ParkPlan.TOP_MAX) then
			table.insert(errs, p.id .. " : dessus hors de 0,9-1,3 studs")
		end
		if math.abs(p.lateral) + p.width / 2 > b.pisteHalfWidth - 2 then
			table.insert(errs, p.id .. " : trop près du bord de piste")
		end
		if p.s - p.length / 2 < 20 or p.s + p.length / 2 > track.length - 20 then
			table.insert(errs, p.id .. " : trop près du départ/arrivée")
		end
		for _, f in ipairs(track.features) do
			local lo, hi = span(f)
			if p.s - p.length / 2 < hi + 6 and p.s + p.length / 2 > lo - 6 then
				table.insert(errs, p.id .. " : empiète sur " .. f.id)
			end
		end
		for j = i + 1, #pieces do
			local q = pieces[j]
			local d = math.sqrt((p.s - q.s) ^ 2 + (p.lateral - q.lateral) ^ 2)
			if d < ParkPlan.MIN_SPACING then
				table.insert(errs, p.id .. " / " .. q.id .. " : espacement < 20")
			end
		end
	end
	return errs
end

return ParkPlan
