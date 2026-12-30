--!strict
-- RockPlan : rochers des zones `rocks` des itinéraires freeride (module PUR). Panneaux de danger et filets existaient, pas les rochers.
-- Disposés en quinconce, assez espacés pour slalomer entre eux ; jamais hors de la zone, donc l'axe de la descente reste libre.
local RockPlan = {}

-- Emprise des modèles Blender (Config/DecorSizes) ; `solid` : part de l'emprise qui arrête vraiment le skieur (la pierre est arrondie).
RockPlan.MODELS = {
	Rocher_A = { 15.9, 6.1, 12.4 },
	Rocher_C = { 9, 3.8, 8 },
} :: { [string]: { number } }
RockPlan.SOLID = 0.72
RockPlan.SINK = 0.3 -- part de la hauteur enfouie : à 0,9 stud fixe, un gros rocher en bord de rupture laissait un jour de 1 stud
RockPlan.STEP = 19 -- studs entre deux rochers le long de la descente

export type Rock = { model: string, s: number, lateral: number, yaw: number }

function RockPlan.plan(track: any): { Rock }
	local out: { Rock } = {}
	for zi, z in ipairs(track.zones) do
		if z.kind == "rocks" then
			local seed = (track.seed + zi * 7919) % 2147483648
			local function rand(): number
				seed = (seed * 1103515245 + 12345) % 2147483648
				return seed / 2147483648
			end
			local n = math.floor((z.s1 - z.s0 - 16) / RockPlan.STEP) + 1
			for i = 1, n do
				local model = if i % 3 == 2 then "Rocher_A" else "Rocher_C"
				local r = RockPlan.MODELS[model][1] / 2
				local lo, hi = z.lat0 + r + 1, z.lat1 - r
				local side = if i % 2 == 0 then 0.12 else 0.88
				table.insert(out, {
					model = model,
					s = z.s0 + 8 + (i - 1) * RockPlan.STEP + (rand() - 0.5) * 4,
					lateral = lo + (hi - lo) * math.clamp(side + (rand() - 0.5) * 0.3, 0, 1),
					yaw = rand() * 360,
				})
			end
		end
	end
	return out
end

return RockPlan
