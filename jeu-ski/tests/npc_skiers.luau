-- Skieurs PNJ (cosmétiques, locaux) : plan, état, sélection bornée, plafonds par échelle d'effets, contrats du client.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local NpcSkierKit = require("../src/ReplicatedStorage/Shared/NpcSkierKit")
local AmbientKit = require("../src/ReplicatedStorage/Shared/AmbientKit")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("../tools/lib/track_registry")

local cfg = WorldLife.NpcSkiers
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local tracks = {}
for _, t in ipairs(Registry.all()) do
	if not t.devOnly then
		table.insert(tracks, t)
	end
end
local defs = NpcSkierKit.plan(tracks, cfg)
local byTrack = {}
for _, t in ipairs(tracks) do
	byTrack[t.id] = t
end

H.test("plan : seulement vertes, bleues et rouges balisées, ids uniques, déterministe, ≤ 30 définitions", function()
	H.ok(#defs > 0 and #defs <= 30, "définitions : " .. #defs)
	local seen = {}
	for _, d in ipairs(defs) do
		H.ok(not seen[d.id], "id dupliqué " .. d.id)
		seen[d.id] = true
		local t = byTrack[d.trackId]
		H.ok(t.difficulty == "green" or t.difficulty == "blue" or t.difficulty == "red", d.trackId .. " : difficulté " .. t.difficulty)
		H.ok(not t.unmarked and not t.park and t.loadAtStart, d.trackId)
		H.ok(d.amplitude <= t.bounds.pisteHalfWidth * 0.5, d.id .. " : amplitude hors ruban")
		H.ok(d.speed > 5 and d.speed < 30, d.id .. " : vitesse")
	end
	local again = NpcSkierKit.plan(tracks, cfg)
	for i, d in ipairs(defs) do
		H.eq(again[i].id, d.id)
		H.eq(again[i].speed, d.speed)
	end
end)

H.test("état : descente bornée, restent dans le ruban, fondu aux extrémités, pause hors de vue", function()
	for _, d in ipairs(defs) do
		local t = byTrack[d.trackId]
		local prep = TrackKit.prepare(t, 4)
		local run = prep.length / d.speed
		local cycle = run + cfg.restSeconds
		local activeSteps, inactiveSteps = 0, 0
		for k = 0, 400 do
			local st = NpcSkierKit.state(d, prep.length, cfg, k * cycle / 400)
			if st.active then
				activeSteps += 1
				H.ok(st.s >= 0 and st.s <= prep.length + 1e-6, d.id .. " : s")
				H.ok(math.abs(st.lateral) <= t.bounds.pisteHalfWidth * 0.5, d.id .. " : latéral " .. st.lateral)
				H.ok(st.fade >= 0 and st.fade <= 1, "fondu")
				if st.s < 2 or st.s > prep.length - 2 then
					H.ok(st.fade < 0.2, d.id .. " : visible aux extrémités")
				end
			else
				inactiveSteps += 1
			end
		end
		H.ok(activeSteps > 0 and inactiveSteps > 0, d.id .. " : cycle")
	end
end)

H.test("sélection : plafond respecté, plus proches d'abord, hystérésis, rayon", function()
	local cands = {}
	for i = 1, 40 do
		table.insert(cands, { id = "c" .. i, dist = i * 10 })
	end
	local sel = NpcSkierKit.select(cands, 12, 420, {}, 1.2)
	local n = 0
	for id in pairs(sel) do
		n += 1
		H.ok(tonumber(string.sub(id, 2)) <= 12, "pas les plus proches : " .. id)
	end
	H.eq(n, 12)
	local far = NpcSkierKit.select({ { id = "x", dist = 430 } }, 12, 420, {}, 1.2)
	H.ok(far.x == nil, "hors rayon")
	local kept = NpcSkierKit.select({ { id = "x", dist = 430 } }, 12, 420, { x = true }, 1.2)
	H.ok(kept.x == true, "hystérésis")
	H.eq(next(NpcSkierKit.select(cands, 0, 420, {}, 1.2)), nil)
end)

H.test("plafonds par qualité : 12 à pleine qualité, 6 mobile, 2 au minimum, 0 si désactivé", function()
	H.eq(NpcSkierKit.maxActive(cfg, AmbientKit.effectScale(4, false, 1)), 12)
	H.eq(NpcSkierKit.maxActive(cfg, AmbientKit.effectScale(2, false, nil)), 6)
	H.eq(NpcSkierKit.maxActive(cfg, AmbientKit.effectScale(1, false, nil)), 2)
	H.eq(NpcSkierKit.maxActive(cfg, AmbientKit.effectScale(4, true, nil)), 4) -- réduction d'effets : 0,3
	H.eq(NpcSkierKit.maxActive({ enabled = false, maxActive = 12 }, 1), 0)
	H.ok(cfg.maxActive <= 12, "plafond PC")
end)

H.test("client : local, sans serveur ni collision, traces coupées en basse qualité, riders de remontées", function()
	local c = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Ambient/NpcSkiers.client.luau")
	H.ok(c:find("CanCollide = false", 1, true) and c:find("CanQuery = false", 1, true), "aucune collision")
	H.ok(not c:find("FireServer", 1, true) and not c:find("RemoteEvent", 1, true) and not c:find("ServerScriptService", 1, true), "aucun lien serveur")
	H.ok(c:find("trailMinScale", 1, true) and c:find("NpcSkierKit.maxActive", 1, true), "plafond et traces par qualité")
	H.ok(c:find("GetServerTimeNow", 1, true), "heure serveur")
	local v = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftVisuals.client.luau")
	H.ok(v:find("Passager", 1, true) and v:find("WorldLife.Riders", 1, true), "passagers de remontées")
	H.ok(WorldLife.Riders.occupancy.gondola <= 1 and WorldLife.Riders.occupancy.chair <= 1, "occupation ≤ 1")
end)

H.finish("npc_skiers")
