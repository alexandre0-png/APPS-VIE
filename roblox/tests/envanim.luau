--!nocheck
-- Lot 25 (ENV) : environnement vivant (ReplicatedStorage/EnvAnim pur, StarterPlayerScripts/EnvAnim.client.lua). P3-6 eau vivante, P3-8 animations d'environnement.
-- Rien n'est visible sans Studio : propriétés mesurables seulement (plafonds desktop / mobile, remise EXACTE en place hors rayon, en pause et à l'arrêt
-- en pleine animation, détection de l'eau par la vraie carte avec ponts et pontons ignorés, sens du courant, heure -> pollen / lucioles, drapeau coupé
-- = aucune connexion, carte sans repères sans erreur, script client exécuté dans le runtime factice).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime? }. Style : pas de `+=`, pas de `continue`, Park-Miller pour le hasard.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local T = {}
	local color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end }
	local function loadConfig()
		return luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = color3 } })()
	end
	local Config = loadConfig()
	local EA = luau.load(fs.readFile("roblox/src/ReplicatedStorage/EnvAnim.lua"), { debugName = "EnvAnim" })()
	local MapGeo = luau.load(fs.readFile("roblox/src/ReplicatedStorage/MapGeo.lua"), { debugName = "MapGeo" })()
	local G = MapGeo.new(Config)
	local seed = 2525
	local function rnd()
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end

	---------------------------------------------------------------- 1. Réglages et plafonds
	suite("Lot 25 ENV : réglages, plafonds desktop / mobile, sortes d'objets")
	local cfg = EA.cfg(Config)
	T.cd, T.cl = EA.caps(Config, false), EA.caps(Config, true)
	check("Config.ENV_ANIM présent et activé", type(Config.ENV_ANIM) == "table" and cfg.enabled == true)
	check("desktop : 20 Hz, 90 studs, 60 objets, 5 émetteurs, 6 anneaux", T.cd.hz == 20 and T.cd.radius == 90 and T.cd.maxObjects == 60 and T.cd.maxEmitters == 5 and T.cd.maxRings == 6)
	check("mobile / qualité basse : 10 Hz, 55 studs, 22 objets, <= 5 émetteurs, <= 6 anneaux", T.cl.hz == 10 and T.cl.radius == 55 and T.cl.maxObjects == 22 and T.cl.maxEmitters <= 5 and T.cl.maxRings <= 6 and T.cl.dt > T.cd.dt)
	check("sans Config.ENV_ANIM : désactivé (aucune valeur par défaut ne l'allume)", EA.cfg({}).enabled == false and EA.cfg(nil).enabled == false)
	local Hot = loadConfig()
	Hot.ENV_ANIM.hz, Hot.ENV_ANIM.maxEmitters, Hot.ENV_ANIM.maxRings = 60, 40, 40
	T.ch = EA.caps(Hot, false)
	check("garde-fous : même si Config demande plus, <= 20 Hz, <= 5 émetteurs, <= 6 anneaux", T.ch.hz == 20 and T.ch.maxEmitters == 5 and T.ch.maxRings == 6)
	local V = function(x, y, z)
		return { X = x, Y = y, Z = z }
	end
	check("sortes : touffe = herbe, tête de fleur = fleur, feuillage, drapeau du donjon, auvent ; nom inconnu ou objet trop grand : non animé",
		EA.classify(cfg, "GfxTuft", V(1, 0.6, 1)) == "grass" and EA.classify(cfg, "FlowerHead", V(0.7, 0.7, 0.7)) == "flower" and EA.classify(cfg, "Leaves", V(10, 10, 10)) == "leaves"
			and EA.classify(cfg, "KeepFlag", V(0.3, 4, 6)) == "flag" and EA.classify(cfg, "StallAwning", V(11, 0.4, 8.6)) == "cloth" and EA.classify(cfg, "Keep", V(24, 22, 24)) == nil
			and EA.classify(cfg, "Leaves", V(80, 80, 80)) == nil and EA.classify(cfg, nil, nil) == nil)

	---------------------------------------------------------------- 2. Mouvement
	suite("Lot 25 ENV : mouvement (borné, vivant, cohérent)")
	T.bound, T.vary, T.axisOk, T.flagOk = true, true, true, true
	for kind, k in pairs(cfg.kinds) do
		local lo, hi = math.huge, -math.huge
		for i = 0, 400 do
			local m = EA.motion(cfg, { kind = kind, x = 12, y = 3, z = -40, h = 2 }, i * 0.05)
			lo, hi = math.min(lo, m.angle), math.max(hi, m.angle)
			if math.abs(m.angle) > k.amp + 1e-9 then
				T.bound = false
			end
			local a = m.axis
			if math.abs(a.x * a.x + a.y * a.y + a.z * a.z - 1) > 1e-6 then
				T.axisOk = false
			end
			if kind == "flag" and not (a.y == 1 and a.x == 0 and a.z == 0) then
				T.flagOk = false
			end
			if kind ~= "flag" and a.y ~= 0 then
				T.axisOk = false
			end
		end
		if hi - lo < k.amp * 0.5 then
			T.vary = false
		end
	end
	check("angle toujours <= amplitude de la sorte (herbe 0,10 rad, feuillage 0,022 rad, drapeau 0,16 rad)", T.bound)
	check("ça bouge vraiment : amplitude parcourue >= moitié de l'amplitude sur 20 s, pour chaque sorte", T.vary)
	check("axes unitaires ; drapeau = axe vertical (il bat), autres = axe horizontal (ils ploient)", T.axisOk and T.flagOk)
	T.m1 = EA.motion(cfg, { kind = "flower", x = 5, y = 0.45, z = 7, h = 0.9 }, 3.3)
	T.m2 = EA.motion(cfg, { kind = "flower", x = 5, y = 1, z = 7, h = 0.7, drop = 0.65 }, 3.3)
	check("tige et tête d'une même fleur : même angle et même pivot au pied (y = 0)", math.abs(T.m1.angle - T.m2.angle) < 1e-12 and math.abs(T.m1.pivot.y) < 1e-9 and math.abs(T.m2.pivot.y) < 1e-9)
	check("deux touffes éloignées ne bougent pas en bloc (phases différentes)", EA.phase(0, 0) ~= EA.phase(30, -17))

	---------------------------------------------------------------- 3. Eau (vraie carte)
	suite("Lot 25 ENV : eau par la vraie carte (MapGeo), ponts et pontons ignorés, sens du courant")
	local function wet(x, z, foot)
		return (EA.waterAt(cfg, G, x, z, foot or 0))
	end
	-- REFONTE V3 : points dérivés de la carte (rivière droite du Nord, lac du Moulin, ponts, ponton) ; plus de fontaine sur la place ; le ponton
	-- atteint presque le centre du lac (rayon 16) : le point « dans le lac » est pris du côté opposé au ponton
	local RV, LK, DK = Config.Map2.rivers[1], Config.Map2.lakes[1], Config.Map2.docks[1]
	local rz = RV.pts[1][2]
	local BN, BC = Config.Map2.bridges[2], Config.Map2.bridges[1]
	check("rivière du Nord, lac du Moulin, bassin de la cascade (PASSE 2 MONDE : plus de douve) : dans l'eau ; plus de fontaine sur la place",
		wet(-100, rz) and wet(LK.x + (LK.x - DK.x) / math.sqrt((LK.x - DK.x) ^ 2 + (LK.z - DK.z) ^ 2) * (LK.r - 4), LK.z + (LK.z - DK.z) / math.sqrt((LK.x - DK.x) ^ 2 + (LK.z - DK.z) ^ 2) * (LK.r - 4)) and wet(Config.Map2.fallPool.x, Config.Map2.fallPool.z) and G.moat == nil and Config.Map2.fountain == nil)
	check("sur le pont du Nord : HORS de l'eau ; à côté du pont (+10) : dans l'eau", not wet(BN.x, rz) and wet(BN.x + 10, rz))
	check("sur le ponton du lac du Moulin : HORS de l'eau (le point est pourtant dans le lac)", not wet(DK.x, DK.z) and G.waterEdgeDist(DK.x, DK.z, false) < 0)
	check("sur le pont du château : hors de l'eau", not wet(BC.x, rz))
	check("pieds au-dessus de la surface + 1,4 (saut, plateforme) : hors de l'eau ; place (0, 0) : hors de l'eau", not wet(-100, rz, 3) and not wet(0, 0))
	check("carte sans eau (G nil, G vide) ou entrées invalides : jamais dans l'eau, sans erreur",
		EA.waterAt(cfg, nil, 0, 0, 0) == false and EA.waterAt(cfg, {}, 0, 0, 0) == false and EA.waterAt(cfg, G, 0 / 0, 1, 0) == false and EA.waterAt(cfg, G, "a", 1, 0) == false
			and EA.onBridge({}, 0, 0) == false)
	local fx, fz, sp = EA.flowAt(cfg, Config, "RiverNorth", -150, rz)
	check("courant de la rivière du Nord près de sa source : vers l'est (sens des points), vitesse 1,2 studs/s", fx > 0.9 and math.abs(fz) < 0.2 and sp == 1.2)
	local fx2, fz2 = EA.flowAt(cfg, Config, "RiverNorth", 100, rz)
	check("courant au pied du château : toujours vers l'est, unitaire", fx2 > 0.9 and math.abs(fx2 * fx2 + fz2 * fz2 - 1) < 1e-9)
	local Rev = loadConfig()
	Rev.ENV_ANIM.water.flowSign = -1
	check("Config.ENV_ANIM.water.flowSign = -1 inverse le sens (réglage si Studio montre un courant à l'envers)", EA.flowAt(EA.cfg(Rev), Rev, "RiverNorth", -150, rz) < -0.9)
	local _, _, s0 = EA.flowAt(cfg, Config, "Fountain", 0, 0)
	local _, _, sl = EA.flowAt(cfg, Config, "LakeMill", LK.x, LK.z)
	check("fontaine : pas de défilement ; lac : dérive lente (0,35) ; reflet : +-0,04 au plus", s0 == 0 and sl == 0.35 and math.abs(EA.reflect(cfg, 2.6, 0)) <= 0.04 + 1e-12)

	---------------------------------------------------------------- 4. Heure, poussière
	suite("Lot 25 ENV : pollen le jour, lucioles la nuit, poussière sous les pas")
	check("12 h pollen, 22 h et 3 h lucioles, 6 h 30 rien", EA.ambientMode(cfg, 12) == "pollen" and EA.ambientMode(cfg, 22) == "fireflies" and EA.ambientMode(cfg, 3) == "fireflies" and EA.ambientMode(cfg, 6.5) == nil)
	check("poussière : sable en courant oui ; à l'arrêt, sur du marbre, dans l'eau : non",
		EA.dusty(cfg, "Enum.Material.Sand", 16) and not EA.dusty(cfg, "Enum.Material.Sand", 2) and not EA.dusty(cfg, "Enum.Material.Marble", 16) and not EA.dusty(cfg, "Enum.Material.Sand", 16, true))

	---------------------------------------------------------------- 5. Directeur : plafonds, remise exacte, arrêt en pleine animation
	local function fakeHost(world)
		local H = { made = { em = 0, ring = 0 }, live = { em = 0, ring = 0 }, peak = { em = 0, ring = 0 }, cam = { x = 0, y = 6, z = 0 }, clockV = 12, ents = {}, me = nil, bursts = 0 }
		function H.camera()
			return H.cam
		end
		function H.clock()
			return H.clockV
		end
		function H.entities()
			return H.ents
		end
		function H.localState()
			return H.me
		end
		function H.alive(o)
			return not o.dead
		end
		function H.read(o)
			return o.cf -- la référence d'origine elle-même
		end
		function H.write(o, rest, m)
			o.cf = { x = rest.x, y = rest.y, z = rest.z, angle = m.angle, axis = m.axis }
			return o.cf
		end
		function H.restore(o, rest)
			o.cf = rest
		end
		function H.moved(o, written)
			return o.cf ~= written
		end
		function H.waterRead(w)
			return { refl = w.refl, u = w.u }
		end
		function H.waterWrite(w, rest, info, t, refl)
			w.refl, w.u = rest.refl + refl, rest.u + t
		end
		function H.waterRestore(w, rest)
			w.refl, w.u = rest.refl, rest.u
		end
		local function bump(k, d)
			H.live[k] = H.live[k] + d
			H.peak[k] = math.max(H.peak[k], H.live[k])
		end
		function H.emitterMake()
			H.made.em = H.made.em + 1
			bump("em", 1)
			return { on = false }
		end
		function H.emitterSet(e, kind)
			e.kind = kind
		end
		function H.emitterPlace(e, x, y, z, on)
			e.on = on
		end
		function H.emitterBurst()
			H.bursts = H.bursts + 1
		end
		function H.emitterDestroy(e)
			e.dead = true
			bump("em", -1)
		end
		function H.ringMake()
			H.made.ring = H.made.ring + 1
			bump("ring", 1)
			return {}
		end
		function H.ringSet(r, x, y, z, s, a)
			r.s, r.a = s, a
		end
		function H.ringHide(r)
			r.a = 1
		end
		function H.ringDestroy(r)
			r.dead = true
			bump("ring", -1)
		end
		H.world = world
		return H
	end
	local kinds = { "grass", "flower", "leaves", "flag", "cloth", "fine" }
	local function makeWorld(n, spread)
		local objs = {}
		for i = 1, n do
			local x, z = (rnd() - 0.5) * spread, (rnd() - 0.5) * spread
			objs[i] = { cf = { x = x, y = 1, z = z }, info = { kind = kinds[1 + (i % #kinds)], x = x, y = 1, z = z, h = 1 } }
			objs[i].orig = objs[i].cf
		end
		return objs
	end
	local function runCaps(low, label)
		local caps = EA.caps(Config, low)
		local world = makeWorld(500, 260)
		local H = fakeHost(world)
		local D = EA.newDirector(Config, H, low, G)
		for _, o in ipairs(world) do
			D.addCandidate(o, o.info)
		end
		local waters = {}
		for i = 1, 20 do
			waters[i] = { refl = 0.12, u = 0, x = -200 + (rnd() - 0.5) * 260, y = 0.9, z = -200 + (rnd() - 0.5) * 260 }
			D.addWater(waters[i], { name = "LakeMill", x = waters[i].x, y = 0.9, z = waters[i].z, r = 10 })
		end
		for i = 1, 12 do
			D.addSource("s" .. i, { kind = i % 2 == 0 and "smoke" or "mist", x = -200 + (rnd() - 0.5) * 120, y = 8, z = -190 + (rnd() - 0.5) * 120 })
		end
		local R = { capOk = true, exact = true, moving = false, maxA = 0, maxE = 0, maxR = 0, maxW = 0, splash = 0 }
		-- 16 nageurs qui entrent et sortent de la rivière du Nord en zigzag, et le joueur local qui court sur le sable
		for frame = 1, 600 do
			local t = frame * caps.dt
			H.cam = { x = -200 + math.sin(frame / 60) * 70, y = 8, z = -190 + math.cos(frame / 45) * 50 }
			for _, o in ipairs(world) do -- monde recentré autour de la caméra (beaucoup d'objets dans le rayon)
				o.info.x, o.info.z = o.orig.x - 200, o.orig.z - 200
			end
			local ents = {}
			for k = 1, 16 do
				local z = -212 + math.sin(frame / 9 + k) * 20 -- traverse le bord de la rivière (largeur 22)
				ents[k] = { key = "e" .. k, x = -230 + k * 4, z = z, footY = 0, speed = 14, dx = 0, dz = 1 }
			end
			H.ents = ents
			H.me = { x = H.cam.x, y = 3, z = H.cam.z + 30, footY = 0, speed = 16, floor = "Enum.Material.Sand" }
			H.clockV = (frame / 25) % 24
			D.step(t)
			local st = D.stats()
			R.maxA, R.maxE, R.maxR, R.maxW = math.max(R.maxA, st.animated), math.max(R.maxE, st.emitters), math.max(R.maxR, st.rings), math.max(R.maxW, st.water)
			if st.animated > caps.maxObjects or st.emitters > caps.maxEmitters or st.rings > caps.maxRings or st.water > caps.maxWater or H.live.em > caps.maxEmitters or H.live.ring > caps.maxRings then
				R.capOk = false
			end
			for _, o in ipairs(world) do
				if D.active[o] then
					if o.cf ~= o.orig then
						R.moving = true
					end
				elseif o.cf ~= o.orig then
					R.exact = false -- hors sélection : DOIT être exactement l'objet d'origine
				end
			end
			if frame == 300 then
				R.mid = st
			end
		end
		R.bursts = H.bursts
		R.H, R.D, R.world, R.waters = H, D, world, waters
		suite("Lot 25 ENV : directeur " .. label .. " (600 pas, 500 objets, 20 eaux, 12 sources, 16 nageurs)")
		check(label .. " : jamais plus de " .. caps.maxObjects .. " objets animés, " .. caps.maxEmitters .. " émetteurs, " .. caps.maxRings .. " anneaux, " .. caps.maxWater
			.. " eaux (pics " .. R.maxA .. " / " .. R.maxE .. " / " .. R.maxR .. " / " .. R.maxW .. ")", R.capOk)
		check(label .. " : plafonds atteints (la charge est réelle) : objets, émetteurs, anneaux, eaux = plafond", R.maxA == caps.maxObjects and R.maxE == caps.maxEmitters and R.maxR == caps.maxRings and R.maxW == caps.maxWater)
		check(label .. " : tout objet hors sélection garde EXACTEMENT sa CFrame d'origine (même valeur, à chaque pas)", R.exact and R.moving)
		check(label .. " : éclaboussures jouées aux entrées / sorties d'eau (" .. R.bursts .. ")", R.bursts > 20)
		-- arrêt en pleine animation
		local before = D.stats()
		D.stop()
		local allBack = true
		for _, o in ipairs(world) do
			if o.cf ~= o.orig then
				allBack = false
			end
		end
		local waterBack = true
		for _, w in ipairs(waters) do
			if w.refl ~= 0.12 or w.u ~= 0 then
				waterBack = false
			end
		end
		check(label .. " : arrêt en pleine animation (" .. before.animated .. " objets animés) : toutes les CFrame d'origine remises à l'identique, reflets et textures d'eau aussi", before.animated > 0 and allBack and waterBack)
		check(label .. " : arrêt : émetteurs et anneaux détruits (0 vivant ; créés " .. H.made.em .. " / " .. H.made.ring .. ")", H.live.em == 0 and H.live.ring == 0 and D.stats().emitters == 0 and D.stats().rings == 0 and H.made.em <= caps.maxEmitters and H.made.ring <= caps.maxRings)
		D.step(99)
		check(label .. " : après l'arrêt, un pas ne touche plus rien", D.stats().animated == 0 and H.live.em == 0)
		return R
	end
	T.rd = runCaps(false, "desktop")
	T.rl = runCaps(true, "mobile")

	suite("Lot 25 ENV : pause (attribut EnvAnimOff), objet déplacé par le serveur, carte sans repères")
	do
		local world = makeWorld(80, 40)
		local H = fakeHost(world)
		local D = EA.newDirector(Config, H, false, G)
		for _, o in ipairs(world) do
			D.addCandidate(o, o.info)
		end
		for f = 1, 20 do
			D.step(f * 0.05)
		end
		local n = D.stats().animated
		D.pause()
		local back = true
		for _, o in ipairs(world) do
			if o.cf ~= o.orig then
				back = false
			end
		end
		D.step(5)
		check("pause : " .. n .. " objets remis à l'identique, plus rien d'animé pendant la pause", n > 0 and back and D.stats().animated == 0)
		D.resume()
		D.step(6)
		D.step(6.05)
		check("reprise : l'animation repart", D.stats().animated > 0)
		-- un objet animé déplacé par quelqu'un d'autre : abandonné tel quel (pas de retour forcé à l'ancienne place)
		local victim = nil
		for o in pairs(D.active) do
			victim = victim or o
		end
		local moved = { x = 999, y = 9, z = 999 }
		victim.cf = moved
		D.step(6.1)
		D.stop()
		check("objet déplacé pendant l'animation (serveur) : laissé à sa nouvelle place, plus animé", victim.cf == moved and D.active[victim] == nil)
		-- objet détruit pendant l'animation : oublié sans erreur
		local H2 = fakeHost({})
		local D2 = EA.newDirector(Config, H2, false, G)
		local o = { cf = { x = 0, y = 1, z = 0 } }
		D2.addCandidate(o, { kind = "grass", x = 0, y = 1, z = 0, h = 1 })
		D2.step(0)
		o.dead = true
		local okDead = pcall(D2.step, 0.05)
		check("objet détruit en pleine animation : oublié sans erreur", okDead and D2.stats().animated == 0)
		-- carte sans repères : aucun candidat, aucune eau, aucune source, pas de MapGeo, pas de caméra puis caméra
		local H3 = fakeHost({})
		H3.cam = nil
		local D3 = EA.newDirector({ ENV_ANIM = {} }, H3, true, nil)
		local ok3 = pcall(function()
			for f = 1, 50 do
				if f == 10 then
					H3.cam = { x = 0, y = 0, z = 0 }
				end
				H3.ents = { { key = "p", x = 0, z = 0, footY = 0, speed = 20 } }
				H3.me = (f % 2 == 0) and { x = 0, y = 3, z = 0, footY = 0, speed = 0 } or nil
				D3.step(f * 0.1)
			end
			D3.stop()
		end)
		check("carte sans repères (Config.ENV_ANIM vide, pas de MapGeo, pas de caméra au début) : 50 pas puis arrêt sans erreur, rien d'animé", ok3 and D3.stats().animated == 0 and D3.stats().rings == 0)
	end

	---------------------------------------------------------------- 6. Textes : script client, place, Config
	suite("Lot 25 ENV : script client (une boucle, flag, aucune lumière, aucune Part de carte) et place")
	local cli = fs.readFile("roblox/src/StarterPlayerScripts/EnvAnim.client.lua")
	local mod = fs.readFile("roblox/src/ReplicatedStorage/EnvAnim.lua")
	local _, nConn = string.gsub(cli, ":Connect%(", "")
	local _, nBeat = string.gsub(cli, "Heartbeat:Connect", "")
	check("une seule boucle (Heartbeat limité à caps.dt) et une seule autre connexion (DescendantAdded) ; aucun RenderStepped, aucun while",
		nBeat == 1 and nConn == 2 and not has(cli, "RenderStepped") and not has(cli, "while ") and has(cli, "if acc < caps.dt then"))
	check("drapeau coupé : retour AVANT toute connexion", (cli:find("if not cfg.enabled then", 1, true) or 1e9) < (cli:find(":Connect(", 1, true) or 0))
	check("attribut EnvAnimOff sur workspace : pause (tout remis en place)", has(cli, 'workspace:GetAttribute("EnvAnimOff") == true') and has(cli, "director.pause()"))
	check("aucune lumière créée, aucune Part de carte : seules des Parts d'anneaux locales (EnvAnimRing) dans EnvAnimFx ; émetteurs sur Attachments du Terrain",
		not has(cli, "Light\")") and not has(mod, "Instance.new") and has(cli, "att.Parent = workspace.Terrain") and select(2, string.gsub(cli, 'Instance.new%("Part"%)', "")) == 1)
	check("erreur : boucle coupée, directeur arrêté (remise en place), dossier détruit", has(cli, "conn:Disconnect()") and has(cli, "pcall(director.stop)") and has(cli, "folder:Destroy()"))
	check("pas de += / continue / math.atan2 dans le module partagé", not has(mod, "+=") and not has(mod, "continue") and not has(mod, "atan2"))
	local bp = fs.readFile("roblox/tools/build_place.py")
	check("place : module et script client dans build_place.py", has(bp, '("EnvAnim", "EnvAnim.lua")') and has(bp, '"StarterPlayerScripts/EnvAnim.client.lua"'))
	local cfgSrc = fs.readFile("roblox/src/ReplicatedStorage/Config.lua")
	check("Config : bloc délimité « -- >>> ENV (lot 25) » ... « -- <<< ENV (lot 25) »", has(cfgSrc, "-- >>> ENV (lot 25)") and has(cfgSrc, "-- <<< ENV (lot 25)"))
	check("check.py vérifie les membres Roblox utilisés (Texture.OffsetStudsU, Attachment, Humanoid.FloorMaterial, ParticleEmitter.Emit)",
		has(fs.readFile("roblox/tools/check.py"), '"Texture": ["OffsetStudsU", "OffsetStudsV"') and has(fs.readFile("roblox/tools/check.py"), '"Humanoid": ["FloorMaterial"'))

	---------------------------------------------------------------- 7. Script client dans le runtime factice
	if type(env.newRuntime) ~= "function" then
		return
	end
	local function clientRun(enabled, label)
		local RT = env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
		if not RT then
			return nil
		end
		RT.buildTree("roblox/src", false)
		local shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
		local cfgRT = RT.require(shared:FindFirstChild("Config"))
		cfgRT.ENV_ANIM.enabled = enabled
		RT.env.CFrame.fromAxisAngle = RT.env.CFrame.fromAxisAngle or function()
			return RT.cf(0, 0, 0)
		end
		RT.workspace.CurrentCamera.CFrame = RT.cf(5, 6, 30) -- caméra créée avant les CFrame factices : position réelle posée ici
		local p = RT.addPlayer("Env" .. label, 25025, { from = "hub" })
		RT.setLocalPlayer(p)
		p:LoadCharacterAsync()
		local world = RT.instance("Folder", "World")
		world.Parent = RT.workspace
		local parts = {}
		local function mk(name, x, y, z, size, anchored)
			local part = RT.instance("Part", name)
			local c = RT.cf(x, y, z)
			rawset(c, "RightVector", RT.vec(1, 0, 0))
			rawset(c, "LookVector", RT.vec(0, 0, -1))
			part.CFrame, part.Position, part.Size, part.Anchored, part.Reflectance = c, RT.vec(x, y, z), size, anchored, 0.12
			part.Parent = world
			parts[#parts + 1] = part
			return part
		end
		for i = 1, 90 do
			mk(i % 3 == 0 and "FlowerHead" or "GfxTuft", (i % 10) * 3, 0.5, 30 + math.floor(i / 10) * 3, RT.vec(1, 0.6, 1), true)
		end
		mk("Leaves", 0, 10, 20, RT.vec(10, 10, 10), true)
		mk("KeepFlag", 5, 8, 20, RT.vec(0.3, 4, 6), true)
		mk("GfxTuft", 2, 0.5, 38, RT.vec(1, 0.6, 1), false) -- non ancrée : jamais animée
		local river = mk("RiverNorth", 0, 0.8, 40, RT.vec(22, 0.3, 40), true)
		local tex = RT.instance("Texture", "Texture")
		tex.OffsetStudsU, tex.OffsetStudsV, tex.StudsPerTileU, tex.StudsPerTileV = 0, 0, 10, 10
		tex.Parent = river
		mk("HouseChimney", 10, 6, 25, RT.vec(1.6, 3, 1.6), true)
		local orig = {}
		for _, part in ipairs(parts) do
			orig[part] = part.CFrame
		end
		local RS = RT.services.RunService
		local beats, adds = RT.signalCount(RS, "Heartbeat"), RT.signalCount(RT.workspace, "DescendantAdded")
		local client = RT.buildClient("roblox/src")
		RT.task.spawn(function()
			RT.runScript(client.EnvAnim)
		end)
		return { RT = RT, parts = parts, orig = orig, river = river, tex = tex, beats = beats, adds = adds, RS = RS }
	end

	suite("Lot 25 ENV : script client exécuté (runtime factice) : flag coupé, animation, pause = remise exacte, plafonds")
	local off = clientRun(false, "Off")
	if off then
		off.RT.step(1)
		check("ENV_ANIM.enabled = false : AUCUNE connexion (Heartbeat, DescendantAdded), aucun dossier EnvAnimFx, aucune erreur",
			off.RT.signalCount(off.RS, "Heartbeat") == off.beats and off.RT.signalCount(off.RT.workspace, "DescendantAdded") == off.adds and off.RT.workspace:FindFirstChild("EnvAnimFx") == nil and #off.RT.errors == 0)
	end
	local on = clientRun(true, "On")
	if on then
		local RT = on.RT
		RT.step(3)
		local animated, still = 0, true
		for _, part in ipairs(on.parts) do
			if part.CFrame ~= on.orig[part] then
				animated = animated + 1
				if part.Anchored ~= true or part.Name == "RiverNorth" or part.Name == "HouseChimney" then
					still = false
				end
			end
		end
		local fx = RT.workspace:FindFirstChild("EnvAnimFx")
		local atts = 0
		for _, c in ipairs(RT.workspace.Terrain:GetChildren()) do
			if c.Name == "EnvAnimEmitter" then
				atts = atts + 1
			end
		end
		check("activé : une connexion Heartbeat, objets proches animés (" .. animated .. " <= 60), ni Part non ancrée, ni eau, ni cheminée déplacées",
			RT.signalCount(on.RS, "Heartbeat") == on.beats + 1 and animated > 10 and animated <= 60 and still)
		check("eau : texture qui défile et reflet qui varie autour de 0,12 (+-0,04)", (on.tex.OffsetStudsU ~= 0 or on.tex.OffsetStudsV ~= 0) and math.abs(on.river.Reflectance - 0.12) <= 0.04 + 1e-9)
		check("émetteurs sur Attachments du Terrain (" .. atts .. " <= 5), anneaux locaux dans EnvAnimFx (<= 6)", atts >= 1 and atts <= 5 and fx ~= nil and #fx:GetChildren() <= 6)
		RT.workspace:SetAttribute("EnvAnimOff", true)
		RT.step(0.2)
		local exact = true
		for _, part in ipairs(on.parts) do
			if part.CFrame ~= on.orig[part] then
				exact = false
			end
		end
		check("attribut EnvAnimOff : toutes les CFrame d'origine remises à l'identique, texture et reflet d'eau aussi", exact and on.tex.OffsetStudsU == 0 and on.tex.OffsetStudsV == 0 and on.river.Reflectance == 0.12)
		RT.workspace:SetAttribute("EnvAnimOff", nil)
		RT.step(1)
		local again = 0
		for _, part in ipairs(on.parts) do
			if part.CFrame ~= on.orig[part] then
				again = again + 1
			end
		end
		check("attribut retiré : l'animation reprend (" .. again .. " objets)", again > 10)
		check("script client sans erreur (" .. (#RT.errors == 0 and "0" or tostring(RT.errors[1])) .. ") ni avertissement d'arrêt", #RT.errors == 0 and #RT.warns == 0)
	end
end
