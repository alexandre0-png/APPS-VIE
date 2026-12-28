--!strict
-- MarkPlan : traces de ski sur les pistes damées (lot 1 photoréalisme). Module PUR (testé sous Lune), déterministe (graine de la piste).
-- Chaque trace = deux lignes parallèles (écart de carres) qui ondulent doucement sur 80-140 studs, jamais sur un saut, une bosse
-- ni une zone de neige profonde, toujours dans le ruban damé. Budget borné par piste.
-- Les traces sont posées LOCALEMENT autour de la caméra par StarterPlayerScripts/World/MarkClient (aucune pièce serveur).
local MarkPlan = {}

MarkPlan.STEP = 12 -- pas des points d'une ligne (studs)
MarkPlan.MAX_PARTS = 220 -- plafond de pièces par piste

local function rng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

-- Retourne { { points = { {s, lateral}, ... } , gap = number }, ... } : une entrée par LIGNE (deux lignes par trace).
function MarkPlan.lines(prep: any): { { points: { { number } } } }
	local track = prep.track
	local b = track.bounds
	local rand = rng(track.seed * 31 + 7)
	local out = {}
	local traces = math.floor(prep.length / 150)
	local keepOut: { { number } } = {}
	for _, f in ipairs(track.features) do
		local lo, hi
		if f.kind == "bump" then
			lo, hi = f.s - f.length / 2, f.s + f.length / 2
		else
			lo, hi = f.s, f.s + f.rampLength + f.tableLength + f.landingLength
		end
		table.insert(keepOut, { lo - 14, hi + 14 })
	end
	for _, z in ipairs(track.zones) do
		table.insert(keepOut, { z.s0 - 10, z.s1 + 10 })
	end
	for _ = 1, traces do
		local length = 80 + rand() * 60
		local s0 = 20 + rand() * math.max(prep.length - length - 40, 1)
		local lateral = (rand() * 2 - 1) * (b.pisteHalfWidth - 6)
		local wander = 0.6 + rand() * 1.4
		local phase = rand() * math.pi * 2
		local blocked = false
		for _, k in ipairs(keepOut) do
			if s0 < k[2] and s0 + length > k[1] then
				blocked = true
			end
		end
		if not blocked then
			for _, gap in ipairs({ -0.55, 0.55 }) do
				local pts = {}
				local s = s0
				while s <= s0 + length do
					local l = lateral + gap + math.sin((s - s0) / 35 + phase) * wander
					table.insert(pts, { s, l })
					s += MarkPlan.STEP
				end
				table.insert(out, { points = pts })
			end
		end
	end
	-- plafond de pièces (un segment = une pièce)
	local parts = 0
	local capped = {}
	for _, line in ipairs(out) do
		local segs = #line.points - 1
		if parts + segs > MarkPlan.MAX_PARTS then
			break
		end
		parts += segs
		table.insert(capped, line)
	end
	return capped
end

return MarkPlan
