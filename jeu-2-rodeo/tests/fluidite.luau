--!nocheck
-- Tests Lune du lot FLUIDITE (retours v114 : « rends le jeu plus fluide », « trop d'especes a cote », « enleve les
-- troupeaux noirs pas domptables »). Logique PURE et lecture des sources ; rien n'est verifie dans Studio.
--   A. aucun animal non domptable en course (faune d'ambiance, vautour perche) ; repli procedural jamais noir.
--   B. densite : au plus 2 animaux par tranche de ~60 m (Spawner.CONFIG.Window), groupes differents a >= 13 studs et >= 16 m en profondeur, une
--      seule espece nouvelle visible a la fois, budget 30 modeles (piste reelle, 200 graines).
--   C. fluidite : animaux sauvages avances par le client (WildSync / WildView) au lieu d'un PivotTo serveur a 60 Hz ;
--      couts par seconde de course mesures sur le VRAI serveur (faux runtime, compteurs de tests/lib/fakeserver.luau) ;
--      AnimLod, boucles d'image, herbes, oiseaux, fantome de monture, ligne [Perf].
local fs = require("@lune/fs")
local process = require("@lune/process")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local WildSync = require("../src/ReplicatedStorage/WildRush/WildSync")
local WildMotion = require("../src/ReplicatedStorage/WildRush/WildMotion")
local AnimLod = require("../src/ReplicatedStorage/WildRush/AnimLod")
local PerfStats = require("../src/ReplicatedStorage/WildRush/PerfStats")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function src(path: string): string
	return fs.readFile("src/" .. path)
end

-- A. TROUPEAUX NOIRS ------------------------------------------------------------------------------------------------------
do
	check("A : FaunaPlan supprime", not fs.isFile("src/ReplicatedStorage/WildRush/FaunaPlan.lua"))
	check("A : AmbientFauna supprime", not fs.isFile("src/StarterPlayer/StarterPlayerScripts/AmbientFauna.lua"))
	local client = src("StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check("A : client sans faune d'ambiance", client:find("AmbientFauna", 1, true) == nil)
	check(
		"A : serveur ne copie plus l'oiseau perche",
		src("ServerScriptService/WildRushServer.server.lua"):find("decorIds.AmbientBird", 1, true) == nil
	)
	-- aucun decor de course ne represente un animal (nom de piece ou de recette)
	local animalWords = { "Vulture", "Buffalo", "Bird", "Herd", "Deer", "Zebra" }
	local bad = {}
	for kind, k in pairs(Scenery.Kinds or {}) do
		for _, w in ipairs(animalWords) do
			if kind:find(w, 1, true) then
				table.insert(bad, kind)
			end
		end
		for _, part in ipairs(k.Parts or {}) do
			for _, w in ipairs(animalWords) do
				if type(part.C) == "string" and part.C:find(w, 1, true) then
					table.insert(bad, kind .. "." .. part.C)
				end
			end
		end
	end
	check("A : aucune recette de decor animal (" .. table.concat(bad, ", ") .. ")", #bad == 0)
	local scenery = src("ReplicatedStorage/WildRush/Scenery.lua")
	check("A : plus de VultureMound dans les plans d'ile", scenery:find('"VultureMound"', 1, true) == nil)
	-- les seuls modeles d'animaux poses en course viennent de Track (Spawner, scriptes, renforts) et de la monture
	check(
		"A : Track ne pose plus d'attribut Perch",
		src("ServerScriptService/Services/Track.lua"):find('"Perch"', 1, true) == nil
	)
	-- repli procedural : jamais une silhouette noire
	local dark, fixed, worst = 0, 0, 255
	for _, v in pairs(Variants.ById) do
		local m = v.Colors.Main
		local l = 0.2126 * m[1] + 0.7152 * m[2] + 0.0722 * m[3]
		local r = Variants.readable(v)
		local rm = r.Colors.Main
		local rl = 0.2126 * rm[1] + 0.7152 * rm[2] + 0.0722 * rm[3]
		worst = math.min(worst, rl)
		if l < Variants.ReadableMin then
			dark += 1
			if r ~= v and rl >= Variants.ReadableMin - 2 and v.Colors.Main[1] == m[1] then
				fixed += 1 -- copie eclaircie, variante d'origine intacte
			end
		elseif r ~= v then
			fixed = -1000 -- une variante lisible ne doit pas etre modifiee
		end
	end
	print(
		string.format(
			"  A : %d variantes sombres eclaircies pour le repli procedural (pire luminance %.0f)",
			dark,
			worst
		)
	)
	check(
		"A : repli procedural lisible (luminance >= ReadableMin - 2) pour toutes les variantes",
		dark > 0 and fixed == dark
	)
	check(
		"A : Track colore le repli avec Variants.readable",
		src("ServerScriptService/Services/Track.lua"):find("Variants.readable(variant)", 1, true) ~= nil
	)
	check("A : readable tolere une entree invalide", Variants.readable(nil) == nil and Variants.readable({}) ~= nil)
end

-- B. DENSITE ----------------------------------------------------------------------------------------------------------------
do
	local C = Spawner.CONFIG
	check("B : budget MaxPerSegment x anneau = 30 (avant 40)", C.MaxPerSegment * Segments.ringSize(GameConfig) == 30)
	check("B : densite -25 % (4,5 -> 5,5 au lieu de 6 -> 7,5)", C.DensityStart == 4.5 and C.DensityEnd == 5.5)
	check("B : plus de trio ni de groupe de 4", C.HerdMax == 2 and #C.GroupMix == 2)
	local maxAhead = 0
	for _, sc in ipairs({ { 360, 640 }, { 390, 844 }, { 844, 390 }, { 1920, 1080 } }) do
		maxAhead = math.max(maxAhead, CameraRig.rig(sc[1], sc[2]).SeeAhead)
	end
	check("B : NewSpacing > sol visible devant (" .. math.floor(maxAhead) .. ")", C.NewSpacing > maxAhead)
	local known = { Buffalo = true, Zebra = true }
	local animals, segs, windowBad, interBad, frontBad, newBad, newSeen, maxWin = 0, 0, 0, 0, 0, 0, 0, 0
	for seed = 1, 200 do
		local cfg = setmetatable({ ExploreLevels = { Savanna = 5 } }, { __index = GameConfig })
		local gen = Segments.newGenerator(seed * 7919 + 13, AnimalConfig.Animals, cfg, nil, { Known = known })
		local all = {}
		for _ = 1, 20 do
			local seg = gen:Next()
			segs += 1
			for _, a in ipairs(seg.Animals) do
				table.insert(
					all,
					{ Z = -a.Z, X = a.X, G = seg.Index * 100 + (a.Group or 0), Name = a.Name, Zone = seg.Zone }
				)
			end
		end
		animals += #all
		table.sort(all, function(p, q)
			return p.Z < q.Z
		end)
		for i = 1, #all do
			local n = 0
			for j = i, #all do
				if all[j].Z - all[i].Z < C.Window - 0.25 then
					n += 1
				end
			end
			maxWin = math.max(maxWin, n)
			if n > 2 then
				windowBad += 1
			end
			for j = i + 1, #all do
				local a, b = all[i], all[j]
				if a.G ~= b.G then
					local d = math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
					if d < C.InterSpacing - 0.2 then
						interBad += 1
					end
					if math.abs(a.Z - b.Z) < C.LongMin - 0.2 then
						frontBad += 1
					end
				end
			end
			if not known[all[i].Name] then
				newSeen += 1
				for j = i + 1, #all do
					-- (raccord de deux iles : la premiere espece de la nouvelle ile peut cotoyer la derniere de l'ancienne)
					if
						not known[all[j].Name]
						and all[j].Name ~= all[i].Name
						and all[j].Zone == all[i].Zone
						and all[j].Z - all[i].Z < maxAhead
					then
						newBad += 1 -- deux especes nouvelles DIFFERENTES dans le meme champ de vue
					end
				end
			end
		end
	end
	print(
		string.format(
			"  B : %.2f animaux / 150 m (avant 6,19 au niveau 5), au plus %d par %d m (avant 8 par 60 m)",
			animals / segs,
			maxWin,
			C.Window
		)
	)
	check("B : au plus 2 animaux par tranche de Window (~60) m (200 graines, 3 000 m)", windowBad == 0 and maxWin <= 2)
	check("B : groupes differents a >= InterSpacing (13 studs)", interBad == 0)
	check("B : jamais deux groupes de front (ecart en profondeur >= LongMin)", frontBad == 0)
	check("B : especes nouvelles presentes (" .. newSeen .. ")", newSeen > 50)
	check(
		"B : une seule espece nouvelle visible a la fois (" .. newBad .. " paires d'especes nouvelles dans le champ)",
		newBad == 0
	)
	check("B : densite reduite d'au moins 20 %", animals / segs <= 0.8 * 6.19)
	-- sans table d'especes connues : aucun filtrage (outils, tests, tutoriel)
	local g1 = Segments.newGenerator(77, AnimalConfig.Animals, GameConfig)
	local g2 = Segments.newGenerator(77, AnimalConfig.Animals, GameConfig, nil, nil)
	local same = true
	for _ = 1, 5 do
		local a, b = g1:Next(), g2:Next()
		same = same and #a.Animals == #b.Animals
	end
	check("B : generateur sans Known identique (deterministe)", same)
	check(
		"B : Track passe les especes capturees au generateur",
		src("ServerScriptService/Services/Track.lua"):find("{ Known = self.Known }", 1, true) ~= nil
	)
end

-- C. FLUIDITE --------------------------------------------------------------------------------------------------------------
-- C1. Lissage client des sauvages (pur) : serveur a 60 Hz (WildMotion, obstacles compris), instantanes WildSync, reseau de
-- 80 +- 25 ms ; client a 60 i/s. Ancien affichage : la derniere pose repliquee a 20 Hz, sans interpolation.
do
	local DT = 1 / 60
	local worstNew, worstOld, worstLag, snaps, frames = 0, 0, 0, 0, 0
	for seed = 1, 40 do
		local st = WildMotion.newState(seed * 97, (seed % 7) * 5 - 15, -100, { Species = "Buffalo" })
		local obstacles = { { X = st.x + 1, Z = -160, W = 4, D = 4, H = 4, Jumpable = false } } -- contournement force
		local view = WildSync.newView()
		local last, inflight = nil, {}
		local oldZ, oldX, nextRep = st.z, st.x, 0
		local prevNew, prevOld = nil, nil
		local history = {}
		local rngState = seed
		local function jitter()
			rngState = (rngState * 48271) % 2147483647
			return (rngState / 2147483647 - 0.5) * 0.05
		end
		for f = 1, 60 * 8 do
			local t = f * DT
			local bx, bz = st.x, st.z
			WildMotion.step(st, DT, 60, obstacles, nil, 1)
			local vx, vz = (st.x - bx) / DT, (st.z - bz) / DT
			history[f] = { st.x, st.z }
			if WildSync.due(last, t, vx, 0, vz) then
				last = WildSync.sent(last, t, vx, 0, vz)
				table.insert(inflight, { At = t + 0.08 + jitter(), X = st.x, Z = st.z, Vx = vx, Vz = vz })
				snaps += 1
			end
			if t >= nextRep then -- ancienne replication : pose brute a 20 Hz, meme latence
				nextRep += 1 / 20
				oldX, oldZ = st.x, st.z
			end
			for i = #inflight, 1, -1 do
				local m = inflight[i]
				if m.At <= t then
					WildSync.observe(view, m.X, 0, m.Z, m.Vx, 0, m.Vz, t)
					table.remove(inflight, i)
				end
			end
			if view.Has then
				local x, _, z = WildSync.sample(view, t, DT)
				if prevNew and f > 60 then
					frames += 1
					-- regularite : pas affiche par image compare au pas reel (vitesse de l'animal)
					local real = math.sqrt(vx * vx + vz * vz) * DT
					local shown = math.sqrt((x - prevNew[1]) ^ 2 + (z - prevNew[2]) ^ 2)
					worstNew = math.max(worstNew, math.abs(shown - real))
					local shownOld = math.sqrt((oldX - prevOld[1]) ^ 2 + (oldZ - prevOld[2]) ^ 2)
					worstOld = math.max(worstOld, math.abs(shownOld - real))
					-- fidelite : ecart a la vraie position d'il y a 80 ms (latence) au plus
					local h = history[math.max(1, f - 5)]
					worstLag = math.max(worstLag, math.sqrt((x - h[1]) ^ 2 + (z - h[2]) ^ 2))
				end
				prevNew, prevOld = { x, z }, { oldX, oldZ }
			end
		end
	end
	print(
		string.format(
			"  C1 : pas par image irregulier : %.2f studs (avant %.2f) ; ecart a la pose reelle <= %.2f studs ; %.1f instantanes / s",
			worstNew,
			worstOld,
			worstLag,
			snaps / (40 * 8)
		)
	)
	check("C1 : avant, la pose repliquee sautait (> 0,5 stud d'irregularite par image)", worstOld > 0.5)
	check(
		"C1 : apres, pas par image regulier (ecart < 0,25 stud, >= 3 fois moins)",
		worstNew < 0.25 and worstNew * 3 <= worstOld
	)
	check("C1 : position affichee fidele (<= 2 studs de la pose serveur)", worstLag <= 2)
	check("C1 : <= 12 instantanes par seconde et par animal", snaps / (40 * 8) <= 12)
	-- reapparition : saut net, pas de glissement de 50 studs
	local v = WildSync.newView()
	WildSync.observe(v, 0, 0, 0, 0, 0, -10, 0)
	WildSync.sample(v, 0.016, 0.016)
	WildSync.observe(v, 0, 0, -80, 0, 0, -10, 0.1)
	local _, _, z = WildSync.sample(v, 0.116, 0.016)
	check("C1 : reapparition lointaine = saut net", math.abs(z + 80) < 1)
	local v2 = WildSync.newView()
	WildSync.observe(v2, 0, 0, 0, 0, 0, -10, 0)
	local zEnd = 0
	for k = 1, 120 do
		_, _, zEnd = WildSync.sample(v2, k / 60, 1 / 60)
	end
	check("C1 : sans instantane, l'animal s'arrete (extrapolation bornee)", zEnd > -(10 * WildSync.MaxExtrap) - 1)
	check(
		"C1 : tangage d'oiseau borne",
		math.abs(WildSync.pitchFromVy(99, WildMotion.CONFIG)) <= WildMotion.CONFIG.FlyPitch + 1e-9
	)
	check("C1 : WildSync.due respecte MaxRate", not WildSync.due(WildSync.sent(nil, 1, 0, 0, 0), 1.01, 50, 0, 0))
end

-- C2. Couts par seconde de course sur le VRAI serveur (faux runtime : ecritures cote serveur, pas d'octets reels).
-- Avant (meme banc, commit du volet B) : 1 210 PivotTo d'animaux sauvages / s (20 modeles x 60 Hz), 11,5 creations
-- d'instances / s (6 modeles clones en 20 s), 0 destruction.
do
	local w = FakeServer.new()
	local Rules = w.module("WildRush/Rules")
	Rules.obstacleHit = function()
		return false
	end
	w.GameConfig.Hitbox.AnimalHalfWidth = -1e6
	w.GameConfig.Difficulty.SpeedModel.ExpScale = 0
	local p = w.join(8101, "Fluide")
	w.advance(1.5)
	w.fire(w.Remotes.Run, p)
	w.advance(40) -- montee en regime (segments poses, caches d'animaux remplis)
	local c = w.counters
	local a =
		{ New = c.New, Destroy = c.Destroy, PivotWild = c.PivotWild, WS = c.AttrBy.WS or 0, WV = c.AttrBy.WV or 0 }
	local hud0 = #w.events(p, "Hud")
	local t0 = w.now()
	w.advance(20)
	local dt = w.now() - t0
	local wild = 0
	for _, d in ipairs(w.workspace:GetDescendants()) do
		local at = rawget(d, "_attrs")
		if d.ClassName == "Model" and at.AnimalName and at.WRMount ~= true and d.Parent then
			wild += 1
		end
	end
	local function rate(k, now)
		return (now - a[k]) / dt
	end
	local pivots, snaps = rate("PivotWild", c.PivotWild), rate("WS", c.AttrBy.WS or 0) + rate("WV", c.AttrBy.WV or 0)
	local news, destroys = rate("New", c.New), rate("Destroy", c.Destroy)
	local before = 1210 * WildSync.BytesCFrame
	local after = pivots * WildSync.BytesCFrame + snaps * WildSync.BytesAttr
	local hudRate = (#w.events(p, "Hud") - hud0) / dt
	print(
		string.format(
			"  C2 : %d sauvages ; PivotTo sauvages %.0f / s (avant 1 210) ; instantanes %.0f attributs / s ; ~%.1f Ko/s (avant ~%.1f) ; creations %.1f / s (avant 11,5) ; destructions %.1f / s ; Hud %.1f / s",
			wild,
			pivots,
			snaps,
			after / 1000,
			before / 1000,
			news,
			destroys,
			hudRate
		)
	)
	check("C2 : course en cours pendant la mesure", #w.events(p, "RunEnded") == 0 and wild > 5)
	check("C2 : plus aucun PivotTo serveur d'animal sauvage en regime etabli", pivots == 0)
	check("C2 : instantanes <= 2 attributs x 12 Hz par animal", snaps <= wild * 2 * 12)
	check("C2 : replication estimee des sauvages divisee par >= 3", after * 3 <= before)
	-- reste : les modeles d'especes / variantes qui apparaissent pour la premiere fois avec la distance (clones neufs)
	check("C2 : moins de creations d'instances qu'avant (cache par rang de variante)", news < 11.5 * 0.6)
	check("C2 : aucune destruction d'instance en pleine course", destroys == 0)
	check("C2 : Hud <= 10 paquets / s", hudRate <= 10.5)
	local hud = w.events(p, "Hud")
	local fields = 0
	for _ in pairs(hud[#hud][3]) do
		fields += 1
	end
	check("C2 : paquet Hud <= 5 champs", fields <= 5)
end

-- C3. Budgets client (AnimLod, boucles d'image, decor, effets) et sources.
do
	check(
		"C3 : rigs animes <= 20 PC / 10 mobile, 60 Hz <= 14 / 6",
		AnimLod.maxActive(false) <= 20
			and AnimLod.maxActive(true) <= 10
			and AnimLod.maxFull(false) <= 14
			and AnimLod.maxFull(true) <= 6
	)
	check("C3 : aucun rig anime au-dela de 120 studs", AnimLod.FAR <= 120 and AnimLod.plan({ 121 })[1].Interval == nil)
	local dists = {}
	for i = 1, 30 do
		dists[i] = i * 3
	end
	local plan, n = AnimLod.plan(dists, AnimLod.maxFull(false), AnimLod.maxActive(false)), 0
	local prev = 0
	local decreasing = true
	for i, e in ipairs(plan) do
		if e.Interval then
			n += 1
			decreasing = decreasing and e.Interval >= prev
			prev = e.Interval
		end
	end
	check(
		"C3 : 30 animaux proches => " .. n .. " rigs animes (<= 20), cadence decroissante avec la distance",
		n <= 20 and decreasing
	)
	check(
		"C3 : budget de modele attendu du lot detail : <= 80 pieces, <= 3 500 triangles",
		AnimLod.ModelParts == 80 and AnimLod.ModelTris == 3500
	)
	-- boucles d'image du client
	local loops = 0
	for _, f in ipairs(fs.readDir("src/StarterPlayer/StarterPlayerScripts")) do
		local text = fs.readFile("src/StarterPlayer/StarterPlayerScripts/" .. f)
		for _ in text:gmatch("RenderStepped[%s%)]*:Connect") do
			loops += 1
		end
		for _ in text:gmatch("RenderStepped or RunService.Heartbeat%):Connect") do
			loops += 1
		end
		for _ in text:gmatch(":BindToRenderStep%(") do
			loops += 1
		end
	end
	print("  C3 : " .. loops .. " boucles d'image (RenderStepped / BindToRenderStep) cote client")
	check("C3 : boucles d'image <= 6 (WildView reutilise celle d'AnimalAnimator)", loops <= 6)
	local animator = src("StarterPlayer/StarterPlayerScripts/AnimalAnimator.lua")
	local view = src("StarterPlayer/StarterPlayerScripts/WildView.lua")
	check(
		"C3 : WildView sans connexion propre",
		view:find(":Connect(function", 1, true) == nil or view:find("RenderStepped", 1, true) == nil
	)
	check(
		"C3 : AnimalAnimator avance WildView et compte les images",
		animator:find("WildView.step", 1, true) ~= nil and animator:find("PerfStats.frame", 1, true) ~= nil
	)
	check("C3 : rigs hors champ figes (projection camera)", animator:find("WorldToViewportPoint", 1, true) ~= nil)
	local track = src("ServerScriptService/Services/Track.lua")
	check(
		"C3 : Track publie des instantanes WildSync (plus de PivotTo par image)",
		track:find("WildSync.due", 1, true) ~= nil
			and track:find("a.Model:PivotTo(CFrame.new(self.Origin + Vector3.new(a.X, y, a.Z))", 1, true) == nil
	)
	check(
		"C3 : modeles d'animaux recycles par rang de variante",
		track:find('variant.Id .. ":" .. rank', 1, true) ~= nil
	)
	local server = src("ServerScriptService/WildRushServer.server.lua")
	check(
		"C3 : fantome de monture repris (plus de Clone / Destroy a chaque saut)",
		server:find("run.Ghosts[run.Mount]", 1, true) ~= nil and server:find("runaway.Model:Destroy()", 1, true) == nil
	)
	-- decor : herbes dans le champ seulement, oiseaux sans ecriture de couleur par image, budgets inchanges
	check(
		"C3 : herbes <= 30 touffes a <= 12 Hz, hors champ ignorees",
		Scenery.Sway.Limit <= 30 and Scenery.Sway.Hz <= 12 and Scenery.Sway.Behind <= 72
	)
	local scen = src("StarterPlayer/StarterPlayerScripts/SceneryClient.lua")
	check(
		"C3 : oiseaux recolores au changement de zone seulement",
		scen:find("local recolor = birds.Zone ~= zone", 1, true) ~= nil
	)
	check(
		"C3 : budgets de decor 600 / 180 tenus",
		Scenery.Budgets.High.Parts <= 600 and Scenery.Budgets.Low.Parts <= 180
	)
	-- ligne [Perf]
	local ps = PerfStats.new()
	for k = 1, 300 do
		PerfStats.frame(ps, k == 150 and 1 / 20 or 1 / 60, k / 60)
	end
	local sum = PerfStats.summary(ps, 5)
	local line = PerfStats.format(sum, { Wild = 12, Rigs = 9, RigsFull = 6, Parts = 410, Particles = 30 })
	print("  C3 : " .. line)
	check("C3 : [Perf] moyenne et minimum sur 5 s", math.abs(sum.MinFps - 20) < 0.01 and sum.Fps > 50 and sum.Fps < 60)
	check(
		"C3 : [Perf] ligne lisible",
		line:find("[Perf] fps", 1, true) == 1 and line:find("sauvages 12", 1, true) ~= nil
	)
	check(
		"C3 : RenderDiag imprime [Perf] pendant toute la course",
		src("StarterPlayer/StarterPlayerScripts/RenderDiag.lua"):find("perfLine", 1, true) ~= nil
	)
	check("C3 : tampon [Perf] borne (circulaire)", ps.N <= PerfStats.MaxFrames)
end

print(string.format("fluidite : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
