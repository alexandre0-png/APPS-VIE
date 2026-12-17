-- Avalanche de signalisation : plan issu des zones deepSnow freeride, cycle borné, visuelle seulement (aucun contrat de gameplay).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local AvalancheKit = require("../src/ReplicatedStorage/Shared/AvalancheKit")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local Sounds = require("../src/ReplicatedStorage/Config/Sounds")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("../tools/lib/track_registry")
Locale.merge(LocaleWorld)

local cfg = WorldLife.Avalanche
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local tracks, byId = {}, {}
for _, t in ipairs(Registry.all()) do
	if not t.devOnly then
		table.insert(tracks, t)
		byId[t.id] = t
	end
end
local slots = AvalancheKit.plan(tracks, cfg)

H.test("plan : une coulée par zone deepSnow freeride, hors du ruban, dans la longueur de la piste", function()
	H.ok(#slots >= 2, "coulées : " .. #slots)
	for _, s in ipairs(slots) do
		local t = byId[s.trackId]
		H.ok(t.difficulty == "freeride" and t.unmarked, s.id)
		H.ok(math.abs(s.lateral) > t.bounds.playableHalfWidth, s.id .. " : sur la zone jouable")
		H.ok(s.s0 >= 0 and s.s1 <= t.length and s.s1 > s.s0 and s.s1 - s.s0 <= cfg.length, s.id .. " : parcours")
		H.ok(s.phase >= 0 and s.phase < 1, "phase")
		local zoneOk = false
		for _, z in ipairs(t.zones) do
			zoneOk = zoneOk or (z.id == s.zoneId and z.kind == "deepSnow" and s.s0 == z.s0)
		end
		H.ok(zoneOk, s.id .. " : zone")
	end
	local again = AvalancheKit.plan(tracks, cfg)
	H.eq(#again, #slots)
end)

H.test("cycle : idle → warn → run → settle, jamais d'avertissement manqué, intensité 0..1", function()
	for _, s in ipairs(slots) do
		local order, last = {}, nil
		for k = 0, cfg.period * 4 do
			local st = AvalancheKit.state(s, cfg, k * 0.5)
			H.ok(st.intensity >= 0 and st.intensity <= 1.0001, "intensité " .. st.intensity)
			H.ok(st.progress >= 0 and st.progress <= 1, "progression")
			H.ok(st.phase ~= "run" or last == "warn" or last == "run", s.id .. " : coulée sans avertissement (" .. tostring(last) .. ")")
			H.ok(st.phase ~= "warn" or st.warn >= 0 and st.warn < 1, "warn")
			if st.phase ~= last then
				table.insert(order, st.phase)
				last = st.phase
			end
		end
		H.ok(#order >= 8, s.id .. " : phases vues " .. table.concat(order, ","))
	end
	H.ok(cfg.warnSeconds >= 5, "avertissement ≥ 5 s")
	H.ok(cfg.warnSeconds + cfg.runSeconds + cfg.settleSeconds < cfg.period, "cycle")
end)

H.test("sons : clés existantes dans Config/Sounds ; panneau d'avertissement traduit", function()
	for _, key in pairs(cfg.sounds) do
		H.ok(Sounds[key] ~= nil and Sounds[key].id ~= 0, "son " .. key)
	end
	for _, l in ipairs(Locale.Languages) do
		H.ok(type(Locale.Strings["sign.avalanche"][l]) == "string", "sign.avalanche " .. l)
	end
	local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")
	for _, s in ipairs(slots) do
		local prep = TrackKit.prepare(byId[s.trackId], 4)
		local found = false
		for _, sg in ipairs(SignPlan.forTrack(prep, TrackKit)) do
			found = found or sg.id == "av_" .. s.zoneId
		end
		H.ok(found, s.id .. " : panneau d'avertissement")
	end
end)

H.test("visuel seulement : aucun Remote, aucune force, aucune lecture par Glisse", function()
	local c = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/AvalancheClient.client.luau")
	for _, bad in ipairs({ "FireServer", "RemoteEvent", "AssemblyLinearVelocity", "ApplyImpulse", "TakeDamage", "Humanoid", "Health" }) do
		H.ok(not c:find(bad, 1, true), "interdit : " .. bad)
	end
	H.ok(c:find("CanCollide = false", 1, true) and c:find("CanTouch = false", 1, true), "sans collision")
	local found = {}
	for _, dir in ipairs({ "ReplicatedStorage/Modules/Glisse", "ServerScriptService/Glisse", "StarterPlayer/StarterPlayerScripts/Glisse" }) do
		for _, f in ipairs(fs.readDir(ROOT .. "/" .. dir)) do
			local body = fs.readFile(ROOT .. "/" .. dir .. "/" .. f)
			if body:find("AvalancheKit", 1, true) or body:find("AvalancheLocal", 1, true) then
				table.insert(found, f)
			end
		end
	end
	H.eq(#found, 0, "Glisse ne lit pas l'avalanche : " .. table.concat(found, ","))
end)

H.finish("avalanche")
