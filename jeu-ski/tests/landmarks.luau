-- Lot 3 : refuge d'altitude, jardin des neiges (portes de slalom, bonshommes de neige), balisage freeride, filets, cohérence avec le monde.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local World = require("../src/ReplicatedStorage/Config/World")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Registry = require("../tools/lib/track_registry")
local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local byId, preps = {}, {}
for _, t in ipairs(Registry.all()) do
	byId[t.id] = t
	preps[t.id] = TrackKit.prepare(t, 4)
end
local sizes = {}
for _, m in ipairs(DecorModels.Models) do
	sizes[m.name] = m.size
end

H.test("refuge du sommet : sur le plateau, taille du catalogue, loin des pistes et des remontées", function()
	local plain
	for _, p in ipairs(World.plains) do
		if p.id == "melezes_sommet" then
			plain = p
		end
	end
	for _, d in ipairs(WorldLife.Landmarks) do
		local sz = sizes[d.model]
		H.ok(sz ~= nil and sz[1] == d.size[1] and sz[2] == d.size[2] and sz[3] == d.size[3], d.id .. " : taille du catalogue")
		H.eq(d.y, plain.y, "altitude du plateau")
		local r = math.rad(d.yaw)
		local hx = (d.size[1] * math.abs(math.cos(r)) + d.size[3] * math.abs(math.sin(r))) / 2
		local hz = (d.size[1] * math.abs(math.sin(r)) + d.size[3] * math.abs(math.cos(r))) / 2
		H.ok(d.x - hx >= plain.cx - plain.halfX + 5 and d.x + hx <= plain.cx + plain.halfX - 5, "hors du plateau en X")
		H.ok(d.z - hz >= plain.cz - plain.halfZ - 5 and d.z + hz <= plain.cz + plain.halfZ + 5, "hors du plateau en Z")
		for id, prep in pairs(preps) do
			local t = byId[id]
			if not t.devOnly then
				-- le coin le plus proche du rectangle du refuge doit rester hors de la zone jouable (+ 8 studs)
				local minD = math.huge
				for _, sx in ipairs({ -1, 0, 1 }) do
					for _, sz2 in ipairs({ -1, 0, 1 }) do
						local pr = TrackKit.project(prep, d.x + sx * hx, d.z + sz2 * hz)
						minD = math.min(minD, pr.dist)
					end
				end
				H.ok(minD > t.bounds.playableHalfWidth + 8, ("%s trop près de %s (%.0f)"):format(d.id, id, minD))
			end
		end
		for _, l in ipairs(Lifts.list(false)) do
			if l.enabled then
				H.ok(math.sqrt((l.top.x - d.x) ^ 2 + (l.top.z - d.z) ^ 2) > 100, d.id .. " sur une gare")
			end
		end
	end
end)

H.test("jardin des neiges : ≥ 5 portes de slalom valides, bonshommes hors ruban dans la zone jouable, loin des portes", function()
	local t = byId[WorldLife.Garden.track]
	H.ok(t ~= nil and #(t.gates or {}) >= 5, "au moins 5 portes")
	local prep = preps[t.id]
	for _, g in ipairs(t.gates) do
		H.ok(math.abs(g.offset or 0) + g.halfWidth <= t.bounds.pisteHalfWidth, g.id .. " : porte hors piste")
	end
	for i, sm in ipairs(WorldLife.Garden.snowmen) do
		H.ok(math.abs(sm.lateral) > t.bounds.pisteHalfWidth and math.abs(sm.lateral) < t.bounds.playableHalfWidth, "bonhomme " .. i .. " hors ruban / dans la zone")
		H.ok(sm.s > 10 and sm.s < prep.length - 10, "bonhomme " .. i .. " sur la piste chronométrée")
	end
	H.ok(#WorldLife.Garden.snowmen >= 4, "assez de bonshommes")
end)

H.test("lot 3 : 3 rouges, 2 noires, 2 freeride sur le secteur des Mélèzes ; pentes croissantes ; largeurs ; gating", function()
	local by = { red = {}, black = {}, freeride = {} }
	local maxOf = {}
	for _, t in ipairs(Registry.all()) do
		if by[t.difficulty] then
			table.insert(by[t.difficulty], t)
		end
		local worst = 0
		local prep = preps[t.id]
		for s = 0, prep.length - 12, 6 do
			local a, c = TrackKit.pointAt(prep, s), TrackKit.pointAt(prep, s + 12)
			local run = math.sqrt((c.x - a.x) ^ 2 + (c.z - a.z) ^ 2)
			if run > 0 then
				worst = math.max(worst, (a.y - c.y) / run)
			end
		end
		maxOf[t.id] = worst
	end
	H.ok(#by.red >= 3 and #by.black >= 2 and #by.freeride >= 2, "nombre de pistes")
	local function avg(list)
		local sum = 0
		for _, t in ipairs(list) do
			sum += maxOf[t.id]
		end
		return sum / #list
	end
	H.ok(avg(by.black) > avg(by.red) + 0.08, "les noires doivent être plus raides que les rouges")
	for _, t in ipairs(by.red) do
		H.ok(t.bounds.pisteHalfWidth * 2 >= 60 and t.bounds.pisteHalfWidth * 2 <= 90, t.id .. " : largeur rouge 60-90")
		H.ok(maxOf[t.id] > 0.24, t.id .. " : plus raide qu'une bleue")
		H.eq(t.groomed, nil)
	end
	local narrow = false
	local moguls = false
	for _, t in ipairs(by.black) do
		H.ok(t.bounds.pisteHalfWidth * 2 >= 28 and t.bounds.pisteHalfWidth * 2 <= 60, t.id .. " : largeur noire")
		H.eq(t.groomed, false, t.id .. " : neige non damée")
		narrow = narrow or t.bounds.pisteHalfWidth <= 16
		for _, z in ipairs(t.zones) do
			moguls = moguls or z.kind == "moguls"
		end
	end
	H.ok(narrow and moguls, "un couloir étroit et un champ de bosses")
	for _, t in ipairs(by.freeride) do
		H.eq(t.unmarked, true, t.id .. " : non balisée")
		H.eq(t.groomed, false)
		local hasRocks = false
		for _, z in ipairs(t.zones) do
			hasRocks = hasRocks or z.kind == "rocks"
		end
		H.ok(hasRocks or #t.zones >= 1, t.id .. " : zones")
		-- signalisation : avertissement d'entrée et sortie de secours
		local signs = SignPlan.forTrack(preps[t.id], TrackKit)
		local entry, exit = false, false
		for _, sgn in ipairs(signs) do
			entry = entry or sgn.id == "entry_warning"
			exit = exit or sgn.id == "exit_sign"
		end
		H.ok(entry and exit, t.id .. " : entrée et sortie de secours signalées")
	end
	H.ok(avg(by.freeride) > avg(by.red), "freeride plus raide que les rouges")
	-- accès : licence/ niveau cohérents (Progression gère par difficulté et secteur)
	local Progression = require("../src/ReplicatedStorage/Config/Progression")
	for _, t in ipairs(Registry.all()) do
		if t.sector and not t.devOnly then
			H.ok(Progression.TrackLicense[t.difficulty] ~= nil, t.id .. " : licence")
			H.ok(Progression.Sectors[t.sector] ~= nil, t.id .. " : secteur " .. tostring(t.sector))
		end
	end
end)

H.test("balisage : pas de piquets de bord sur les freeride, filets sur les rochers, bosses signalées", function()
	local tb = fs.readFile(ROOT .. "/ServerScriptService/Tracks/TrackBuilder.luau")
	local sb = fs.readFile(ROOT .. "/ServerScriptService/Tracks/SignBuilder.luau")
	local boot = fs.readFile(ROOT .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")
	H.ok(tb:find("track.unmarked", 1, true) ~= nil and tb:find("EntryL", 1, true) ~= nil, "porte d'entrée freeride")
	H.ok(sb:find("buildNets", 1, true) ~= nil and sb:find('"Net_Fence_8"', 1, true) ~= nil, "filets de protection")
	H.ok(boot:find("LandmarkBuilder", 1, true) ~= nil and boot:find("pcall(function()", 1, true) ~= nil, "repères construits sous pcall")
	local bosses = byId.noire_bosses
	local sp = SignPlan.forTrack(preps.noire_bosses, TrackKit)
	local found = false
	for _, sgn in ipairs(sp) do
		found = found or sgn.labelKey == "sign.moguls"
	end
	H.ok(bosses ~= nil and found, "panneau « Bosses »")
end)

H.finish("landmarks")
