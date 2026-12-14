-- Outil de conception : mesure longueur, dénivelé, pente max et rayon de courbure des pistes (aide à régler length/drop/features).
-- Usage : lune run tools/measure_tracks.luau [id]
local process = require("@lune/process")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("./lib/track_registry")

local only = process.args[1]
for _, t in ipairs(Registry.all()) do
	if not only or only == t.id then
		local p = TrackKit.prepare(t, 2)
		local worst, minR, minRs = 0, math.huge, 0
		local straight = {}
		for s = 0, p.length - 24, 4 do
			local a, c = TrackKit.pointAt(p, s), TrackKit.pointAt(p, s + 12)
			local run = math.sqrt((c.x - a.x) ^ 2 + (c.z - a.z) ^ 2)
			if run > 0 then
				worst = math.max(worst, (a.y - c.y) / run)
			end
			local d = TrackKit.pointAt(p, s + 24)
			local ang = math.abs(math.asin(math.clamp(c.tx * d.tz - c.tz * d.tx, -1, 1)))
			local r = if ang < 1e-6 then math.huge else 24 / ang
			if r < minR then
				minR, minRs = r, s
			end
			if r > 350 then
				table.insert(straight, s)
			end
		end
		-- tronçons quasi rectilignes (r > 350) fusionnés
		local runs, startS, prev = {}, nil, nil
		for _, s in ipairs(straight) do
			if startS == nil then
				startS = s
			elseif s - (prev :: number) > 8 then
				table.insert(runs, ("%d-%d"):format(startS, prev :: number))
				startS = s
			end
			prev = s
		end
		if startS then
			table.insert(runs, ("%d-%d"):format(startS, prev :: number))
		end
		print(("%s : length=%.0f drop=%.0f maxSlope=%.3f minR=%.0f@s%.0f"):format(t.id, p.length, p.drop, worst, minR, minRs))
		print("  droits : " .. table.concat(runs, " "))
	end
end
