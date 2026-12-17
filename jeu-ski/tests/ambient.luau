-- AmbientKit et vie ambiante : dameuses (aller-retour continu), canons (cycle, emplacements hors piste), contrats du client.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local AmbientKit = require("../src/ReplicatedStorage/Shared/AmbientKit")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local DecorLoad = require("../src/ReplicatedStorage/Shared/DecorLoad")
local Registry = require("../tools/lib/track_registry")

local A = WorldLife.Ambient
local byId = {}
for _, t in ipairs(Registry.all()) do
	byId[t.id] = t
end
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local client = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Ambient/AmbientClient.client.luau")

H.test("dameuse : position continue, bornée, aller-retour avec demi-tours aux extrémités", function()
	local def = { speed = 7, dwell = 18, phase = 0.3 }
	local L = 700
	local cycle = 2 * (L / def.speed + def.dwell)
	local prev
	local sawUp, sawDown, sawBottomStop, sawTopStop = false, false, false, false
	for k = 0, 4000 do
		local t = k * cycle / 2000
		local st = AmbientKit.groomer(def, L, t)
		H.ok(st.s >= -1e-6 and st.s <= L + 1e-6, "s hors piste : " .. st.s)
		H.ok(st.turn >= 0 and st.turn <= 2 * math.pi + 1e-9, "lacet hors plage")
		if prev then
			H.ok(math.abs(st.s - prev.s) <= def.speed * cycle / 2000 * 1.01 + 1e-6, "saut de position")
			H.ok(math.abs(st.turn - prev.turn) < 0.3 or math.abs(math.abs(st.turn - prev.turn) - 2 * math.pi) < 0.3, "saut de lacet")
		end
		if st.dir > 0 and st.working then
			sawDown = true
		end
		if st.dir < 0 and not st.working and st.turn == math.pi then
			sawUp = true
		end
		if st.s == L and not st.working then
			sawBottomStop = true
		end
		if st.s == 0 and st.dir < 0 then
			sawTopStop = true
		end
		prev = st
	end
	H.ok(sawDown and sawUp and sawBottomStop and sawTopStop, "cycle complet")
end)

H.test("dameuse : périodique et identique pour tous (déterminisme)", function()
	local def = { speed = 8, dwell = 25, phase = 0.7 }
	local L = 1124
	local cycle = 2 * (L / def.speed + def.dwell)
	for _, t in ipairs({ 0, 17.5, 333.3, 12345.6 }) do
		local a, b, c = AmbientKit.groomer(def, L, t), AmbientKit.groomer(def, L, t), AmbientKit.groomer(def, L, t + cycle)
		H.ok(a.s == b.s and a.dir == b.dir and a.turn == b.turn, "déterministe")
		H.ok(math.abs(a.s - c.s) < 1e-6 and a.dir == c.dir, "périodique")
	end
end)

H.test("configuration : pistes connues, dameuses et canons bornés", function()
	H.ok(#A.groomers >= 2 and #A.groomers <= 8)
	for _, g in ipairs(A.groomers) do
		H.ok(byId[g.track] ~= nil, "piste inconnue " .. g.track)
		H.ok(g.speed > 0 and g.speed <= 12 and g.dwell >= 5 and g.phase >= 0 and g.phase < 1)
	end
	for _, id in ipairs(A.cannons.tracks) do
		H.ok(byId[id] ~= nil, "piste inconnue " .. id)
	end
	H.ok(A.cannons.onTime < A.cannons.period and A.cannons.ramp * 2 < A.cannons.onTime)
end)

H.test("canons : hors piste, dans la zone jouable, en quinconce, bornés", function()
	local total = 0
	for _, id in ipairs(A.cannons.tracks) do
		local track = byId[id]
		local prep = TrackKit.prepare(track, 4)
		local list = AmbientKit.planCannons(track, A.cannons)
		H.ok(#list >= 1 and #list <= A.cannons.maxPerTrack, id .. " : nombre de canons " .. #list)
		total += #list
		local ids = {}
		for i, c in ipairs(list) do
			H.ok(not ids[c.id], "id dupliqué")
			ids[c.id] = true
			H.ok(c.s >= A.cannons.margin and c.s <= track.length - A.cannons.margin, "extrémité")
			H.ok(math.abs(c.lateral) > track.bounds.pisteHalfWidth, "sur la piste")
			H.ok(math.abs(c.lateral) < track.bounds.playableHalfWidth, "hors zone jouable")
			if i > 1 then
				H.ok(c.lateral * list[i - 1].lateral < 0, "pas en quinconce")
			end
			-- le point projeté retombe bien au bon abscisse/latéral
			local w = TrackKit.worldPoint(prep, c.s, c.lateral)
			local pr = TrackKit.project(prep, w.x, w.z)
			H.ok(math.abs(pr.dist - math.abs(c.lateral)) < 2, "écart latéral " .. pr.dist)
		end
	end
	H.ok(total >= 12, "peu de canons : " .. total)
end)

H.test("canon : cycle marche/arrêt, jet doux, déphasé selon le canon", function()
	local cfg = A.cannons
	local c1, c2 = { phase = 0.1 }, { phase = 0.6 }
	local onTime, samples, maxP = 0, 0, 0
	local differ = false
	for k = 0, 2199 do
		local t = k * 0.1
		local on1, p1 = AmbientKit.cannon(c1, cfg, t)
		local on2 = AmbientKit.cannon(c2, cfg, t)
		H.ok(p1 >= 0 and p1 <= 1)
		maxP = math.max(maxP, p1)
		samples += 1
		if on1 then
			onTime += 0.1
		end
		if on1 ~= on2 then
			differ = true
		end
	end
	H.ok(differ, "tous les canons en phase")
	H.ok(maxP > 0.99, "jet jamais à pleine puissance")
	local ratio = onTime / (samples * 0.1)
	H.ok(math.abs(ratio - cfg.onTime / cfg.period) < 0.1, "rapport cyclique " .. ratio)
	local _, p = AmbientKit.cannon({ phase = 0 }, cfg, 0)
	H.ok(p == 0, "démarrage progressif")
end)

H.test("client : heure serveur, éléments proches seulement, aucun Remote, modèles conformes", function()
	H.ok(client:find("GetServerTimeNow", 1, true) ~= nil, "heure serveur")
	H.ok(client:find("activeDistance", 1, true) ~= nil and client:find("maxActiveCannons", 1, true) ~= nil, "culling")
	H.ok(client:find("Destroy()", 1, true) ~= nil, "nettoyage hors de portée")
	H.ok(client:find("RemoteEvent", 1, true) == nil and client:find("FireServer", 1, true) == nil and client:find("InvokeServer", 1, true) == nil, "aucun Remote")
	H.ok(client:find("DecorFit.fit", 1, true) ~= nil, "contrôle de taille des modèles")
	H.ok(client:find("ParticleEmitter", 1, true) ~= nil, "particules")
end)

H.test("chargeur : Dameuse et CanonNeige copiés côté client", function()
	H.ok(DecorLoad.needsClient("prop", "Dameuse") and DecorLoad.needsClient("prop", "CanonNeige"))
	H.ok(DecorLoad.needsClient("lift", "Chair_3"))
	H.ok(not DecorLoad.needsClient("prop", "Banc"))
end)

H.test("échelle des effets : qualité, réduction, particules (jamais cumulées), client la respecte", function()
	H.eq(AmbientKit.effectScale(4, false, nil), 1)
	H.eq(AmbientKit.effectScale(1, false, nil), 0.2)
	H.eq(AmbientKit.effectScale(nil, false, nil), 1)
	H.eq(AmbientKit.effectScale(4, true, nil), 0.3)
	H.eq(AmbientKit.effectScale(4, false, 0.5), 0.5)
	H.eq(AmbientKit.effectScale(4, false, 0), 0)
	H.eq(AmbientKit.effectScale(2, true, 0.9), 0.3)
	H.eq(AmbientKit.effectScale(0 / 0, false, 0 / 0), 1)
	H.ok(AmbientKit.effectScale(9, false, 5) <= 1 and AmbientKit.effectScale(-3, false, -1) >= 0)
	-- budget de particules mobile (qualité 1) : canons actifs × débit × durée de vie ≤ 500
	local fx = AmbientKit.effectScale(1, false, nil)
	local cannons = math.floor(A.maxActiveCannons * fx + 0.5)
	H.ok(cannons * math.floor(90 * fx) * 2.6 + 4 * math.floor(22 * fx) * 1.4 <= 500, "budget mobile dépassé")
	H.ok(client:find("Ski_Quality", 1, true) == nil or client:find("effectScale", 1, true) ~= nil)
	H.ok(client:find("AmbientKit.effectScale", 1, true) ~= nil and client:find("HYSTERESIS", 1, true) ~= nil, "échelle d'effets et hystérésis")
end)

H.finish("ambient")
