-- Revue de la carte (pistes ouvertes) : noms traduits, difficulté/licence/secteur, départs et arrivées sur des plateaux reliés aux remontées,
-- aucun chevauchement de rubans. La forêt n'empiète pas sur les pistes : voir tests/forest.luau (« 0 arbre sur piste jouable »).
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("../tools/lib/track_registry")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local World = require("../src/ReplicatedStorage/Config/World")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleWorld"))

local tracks = {}
for _, t in ipairs(Registry.all()) do
	if not t.devOnly then
		table.insert(tracks, t)
	end
end
local preps = {}
for _, t in ipairs(tracks) do
	preps[t.id] = TrackKit.prepare(t, 4)
end
local function dist(ax, az, bx, bz)
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

H.test("18 pistes ouvertes : noms traduits dans les 6 langues, uniques par langue", function()
	H.eq(#tracks, 18)
	for _, l in ipairs(Locale.Languages) do
		local seen = {}
		for _, t in ipairs(tracks) do
			local entry = Locale.Strings[t.nameKey]
			H.ok(entry ~= nil and type(entry[l]) == "string" and entry[l] ~= "", t.id .. " " .. l)
			if entry then
				H.ok(not seen[entry[l]], t.id .. " : nom dupliqué en " .. l)
				seen[entry[l]] = true
			end
		end
	end
end)

H.test("difficulté cohérente avec licence et secteur : licence existante, niveaux croissants", function()
	local order = { "green", "blue", "red", "black", "freeride" }
	local last = 0
	for _, d in ipairs(order) do
		local lic = Progression.Licenses[Progression.TrackLicense[d]]
		H.ok(lic ~= nil, d)
		H.ok(lic.minLevel > last, d .. " : niveau de licence croissant")
		last = lic.minLevel
	end
	for _, t in ipairs(tracks) do
		H.ok(Progression.TrackLicense[t.difficulty] ~= nil, t.id)
		if t.sector and Progression.Sectors[t.sector] then
			-- le secteur n'exige jamais plus que la licence de la couleur la plus dure qu'il contient
			H.ok(
				Progression.Sectors[t.sector].minLevel <= Progression.Licenses[Progression.TrackLicense[t.difficulty]].minLevel or t.difficulty == "snowpark",
				t.id .. " : secteur plus exigeant que la licence"
			)
		end
		local p = preps[t.id]
		local a, f = TrackKit.pointAt(p, 0), TrackKit.pointAt(p, p.length)
		H.ok(a.y > f.y + 5, t.id .. " : doit descendre")
	end
end)

H.test("départs et arrivées : sur un plateau (ou le village) à leur altitude, remontée ouverte du secteur à portée de marche", function()
	local function onPlain(x, z, y)
		for _, pl in ipairs(World.plains) do
			if math.abs(x - pl.cx) <= pl.halfX + 45 and math.abs(z - pl.cz) <= pl.halfZ + 45 and math.abs(y - pl.y) <= 6 then
				return true
			end
		end
		local v = Village
		return math.abs(x - v.center.x) <= v.halfSize.x and math.abs(z - v.center.z) <= v.halfSize.z and math.abs(y - v.center.y) <= 6
	end
	local worstWalk = 0
	for _, t in ipairs(tracks) do
		local p = preps[t.id]
		local a, f = TrackKit.pointAt(p, 0), TrackKit.pointAt(p, p.length)
		H.ok(onPlain(a.x, a.z, a.y), t.id .. " : départ hors plateau")
		H.ok(onPlain(f.x, f.z, f.y), t.id .. " : arrivée hors plateau")
		-- la remontée ouverte la plus proche de l'arrivée (pour remonter) et du départ (pour arriver)
		local bestEnd, bestStart = math.huge, math.huge
		for _, l in ipairs(Lifts.list(false)) do
			if l.enabled then
				bestEnd = math.min(bestEnd, dist(f.x, f.z, l.bottom.x, l.bottom.z))
				bestStart = math.min(bestStart, dist(a.x, a.z, l.top.x, l.top.z))
			end
		end
		worstWalk = math.max(worstWalk, bestEnd, bestStart)
		H.ok(bestEnd <= 900 and bestStart <= 900, ("%s : remontée trop loin (arrivée %.0f, départ %.0f)"):format(t.id, bestEnd, bestStart))
	end
	print(("  marche maximale sur plateau jusqu'à une remontée ouverte : %.0f studs"):format(worstWalk))
end)

H.test("aucun chevauchement de rubans de piste (hors 40 studs de chaque extrémité)", function()
	for i = 1, #tracks do
		for j = i + 1, #tracks do
			local A, B = preps[tracks[i].id], preps[tracks[j].id]
			local minGap = math.huge
			for k = 1, #A.samples, 3 do
				local sa = A.samples[k]
				if sa.s > 40 and sa.s < A.length - 40 then
					for m = 1, #B.samples, 3 do
						local sb = B.samples[m]
						if sb.s > 40 and sb.s < B.length - 40 then
							minGap = math.min(minGap, dist(sa.x, sa.z, sb.x, sb.z) - tracks[i].bounds.pisteHalfWidth - tracks[j].bounds.pisteHalfWidth)
						end
					end
				end
			end
			H.ok(minGap >= 4, ("%s / %s : rubans à %.1f studs"):format(tracks[i].id, tracks[j].id, minGap))
		end
	end
end)

H.finish("world_review")
