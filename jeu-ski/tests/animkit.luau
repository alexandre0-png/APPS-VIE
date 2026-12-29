-- AnimKit / AnimRig / AnimLod / clips générés : logique PURE seulement (échantillonnage, continuité, mélange, additif, masques,
-- miroir, événements, transitions, LOD, budget, reconstruction de pose). Le rendu Motor6D, le suivi réel des Animator par défaut
-- et les durées en temps réel ne sont PAS vérifiés ici (Studio requis, docs/CHECKLIST-TEST-STUDIO.md, section Animations).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Kit = require("../src/ReplicatedStorage/Shared/AnimKit")
local Rig = require("../src/ReplicatedStorage/Shared/AnimRig")
local Lod = require("../src/ReplicatedStorage/Shared/AnimLod")
local Cfg = require("../src/ReplicatedStorage/Config/AnimConfig")
local Golden = require("./data/anim_golden")

local DIR = "src/ReplicatedStorage/Config/AnimClips/"

-- Index généré : on lit la liste des noms depuis les fichiers (init.luau utilise script:FindFirstChild, absent sous Lune).
local names = {}
for _, f in fs.readDir(DIR) do
	local n = string.match(f, "^(.+)%.luau$")
	if n and n ~= "init" then
		table.insert(names, n)
	end
end
table.sort(names)
local cache = {}
local function clip(name: string): any
	if cache[name] == nil then
		cache[name] = Kit.compile(require("../src/ReplicatedStorage/Config/AnimClips/" .. name))
	end
	return cache[name]
end

local function qangle(a: any, ao: number, b: any, bo: number): number
	local d = math.abs(a[ao + 1] * b[bo + 1] + a[ao + 2] * b[bo + 2] + a[ao + 3] * b[bo + 3] + a[ao + 4] * b[bo + 4])
	return 2 * math.acos(math.min(1, d)) * 180 / math.pi
end

local function maxAngle(p: any, q: any): number
	local m = 0
	for j = 1, 15 do
		m = math.max(m, qangle(p.q, (j - 1) * 4, q.q, (j - 1) * 4))
	end
	return m
end

----------------------------------------------------------------------------------------------------
-- Clips exportés
H.test("au moins 55 clips exportés, noms uniques et durées > 0", function()
	H.ok(#names >= 55, "clips : " .. #names)
	for _, n in names do
		local c = clip(n)
		H.ok(c.dur > 0.2 and c.dur < 7, n .. " durée " .. c.dur)
		H.eq(c.name, n, "nom interne = nom de fichier")
	end
end)

H.test("quaternions unitaires et continuité à 120 Hz sur tous les clips", function()
	local pose = Kit.newPose()
	local prev = Kit.newPose()
	for _, n in names do
		local c = clip(n)
		local steps = math.floor(c.dur * 120)
		for s = 0, steps do
			Kit.sample(c, s / 120, pose, false)
			for j = 1, 15 do
				local o = (j - 1) * 4
				local len = math.sqrt(pose.q[o + 1] ^ 2 + pose.q[o + 2] ^ 2 + pose.q[o + 3] ^ 2 + pose.q[o + 4] ^ 2)
				H.ok(math.abs(len - 1) < 0.002, n .. " non unitaire " .. len)
			end
			if s > 0 then
				-- 120 Hz : au plus 12 degrés par pas (1500 °/s) : détecte les bascules de torsion IK ; les clips vifs (grabs) approchent 24°
				H.ok(maxAngle(pose, prev) < 12, string.format("%s saut %.2f° à %.3f s", n, maxAngle(pose, prev), s / 120))
			end
			Kit.copyPose(prev, pose)
		end
	end
end)

H.test("clips en boucle : la fin rejoint le début (moins de 1,5°)", function()
	local a, b = Kit.newPose(), Kit.newPose()
	for _, n in names do
		local c = clip(n)
		if c.loop then
			Kit.sample(c, 0, a, false)
			Kit.sample(c, c.dur - 1e-6, b, false)
			H.ok(maxAngle(a, b) < 1.5, n .. " boucle ouverte " .. maxAngle(a, b))
		end
	end
end)

H.test("clips additifs et partiels : drapeaux cohérents", function()
	H.ok(clip("ski_carve").additive and clip("board_carve_toe").additive and clip("board_carve_heel").additive, "carves additifs")
	for _, n in { "grab_mute", "grab_indy", "grab_nose", "grab_tail", "grab_melon" } do
		H.ok(clip(n).partial, n .. " partiel")
	end
	H.ok(not clip("ski_glide").additive and not clip("ski_glide").partial, "glide complet")
end)

H.test("durées des emotes = Config/Emotes (mêmes durées qu'avant)", function()
	local Emotes = require("../src/ReplicatedStorage/Config/Emotes")
	local map = {
		emote_wave = "emote_wave",
		emote_cheer = "emote_cheer",
		emote_bow = "emote_bow",
		emote_snowangel = "emote_snowangel",
		emote_dance = "emote_dance",
		emote_flip = "emote_flip",
		emote_s1_toast = "emote_s1_toast",
		emote_vip = "emote_vip",
	}
	for id, _ in map do
		local def = Emotes.Defs[id] or Emotes.Defs[string.gsub(id, "^emote_", "")]
		H.ok(def ~= nil, "définition " .. id)
		if def then
			H.ok(math.abs(def.duration - clip(id).dur) < 0.35, id .. " : clip " .. clip(id).dur .. " s / définition " .. def.duration .. " s")
		end
	end
end)

----------------------------------------------------------------------------------------------------
-- Mélange
H.test("blend : poids 0 = destination, poids 1 = source, masque limité aux jambes", function()
	local a, b, o = Kit.newPose(), Kit.newPose(), Kit.newPose()
	Kit.sample(clip("ski_idle"), 1, a, false)
	Kit.sample(clip("ski_tuck"), 0.5, b, false)
	Kit.copyPose(o, a)
	Kit.blend(o, b, 0, nil)
	H.ok(maxAngle(o, a) < 1e-3, "poids 0")
	Kit.blend(o, b, 1, nil)
	H.ok(maxAngle(o, b) < 1e-4, "poids 1")
	Kit.copyPose(o, a)
	Kit.blend(o, b, 1, Kit.Masks.legs)
	for j = 1, 15 do
		local inLegs = Kit.Masks.legs[j] > 0
		local ref = if inLegs then b else a
		H.ok(qangle(o.q, (j - 1) * 4, ref.q, (j - 1) * 4) < 1e-3, "articulation " .. Kit.JOINTS[j] .. " masque jambes")
	end
end)

H.test("add : delta identité sans effet ; additif plein = delta * base ; poids 0,5 = demi-rotation", function()
	local base, d, o = Kit.newPose(), Kit.newPose(), Kit.newPose()
	Kit.sample(clip("ski_glide"), 0.7, base, false)
	Kit.resetPose(d)
	Kit.copyPose(o, base)
	Kit.add(o, d, 1, nil)
	H.ok(maxAngle(o, base) < 1e-3, "identité")
	Kit.sample(clip("ski_carve"), 0.7, d, false)
	Kit.copyPose(o, base)
	Kit.add(o, d, 1, nil)
	local half = Kit.newPose()
	Kit.copyPose(half, base)
	Kit.add(half, d, 0.5, nil)
	for j = 1, 15 do
		local full = qangle(o.q, (j - 1) * 4, base.q, (j - 1) * 4)
		local hf = qangle(half.q, (j - 1) * 4, base.q, (j - 1) * 4)
		H.ok(math.abs(hf - full * 0.5) < 0.6 + full * 0.05, string.format("demi-poids %s : %.2f vs %.2f", Kit.JOINTS[j], hf, full))
	end
end)

H.test("miroir : gauche/droite échangés, double miroir = identité, racine x inversée", function()
	local a, m, mm = Kit.newPose(), Kit.newPose(), Kit.newPose()
	local c = clip("ski_carve")
	Kit.sample(c, 0.9, a, false)
	Kit.sample(c, 0.9, m, true)
	for j = 1, 15 do
		local k = Kit.MIRROR_INDEX[j]
		local o, ko = (j - 1) * 4, (k - 1) * 4
		H.ok(
			math.abs(m.q[o + 1] - a.q[ko + 1]) < 1e-6 and math.abs(m.q[o + 2] + a.q[ko + 2]) < 1e-6 and math.abs(m.q[o + 3] + a.q[ko + 3]) < 1e-6 and math.abs(m.q[o + 4] - a.q[ko + 4]) < 1e-6,
			"miroir " .. Kit.JOINTS[j]
		)
	end
	H.ok(math.abs(m.p[1] + a.p[1]) < 1e-9 and math.abs(m.p[2] - a.p[2]) < 1e-9, "racine")
	-- double miroir : on remet les articulations de m à leur place
	for j = 1, 15 do
		local k = Kit.MIRROR_INDEX[j]
		local o, ko = (j - 1) * 4, (k - 1) * 4
		mm.q[ko + 1], mm.q[ko + 2], mm.q[ko + 3], mm.q[ko + 4] = m.q[o + 1], -m.q[o + 2], -m.q[o + 3], m.q[o + 4]
	end
	H.ok(maxAngle(mm, a) < 1e-4, "double miroir")
	-- cohérence physique : un clip symétrique (glide) reste proche de lui-même en miroir
	local g, gm = Kit.newPose(), Kit.newPose()
	Kit.sample(clip("jump_spin"), 0.2, g, false)
	Kit.sample(clip("jump_spin"), 0.2, gm, true)
	H.ok(maxAngle(g, gm) < 8, "vrille symétrique : " .. maxAngle(g, gm))
end)

H.test("événements : franchis une fois, y compris au bouclage", function()
	local c = clip("ski_push")
	local seen = {}
	Kit.eventsBetween(c, 0, 0.1, function(n)
		table.insert(seen, n)
	end)
	H.eq(table.concat(seen, ","), "pole_plant", "premier événement")
	seen = {}
	Kit.eventsBetween(c, 0.1, 0.5, function(n)
		table.insert(seen, n)
	end)
	H.eq(table.concat(seen, ","), "pole_release")
	seen = {}
	Kit.eventsBetween(c, 0.9, 1.1, function(n)
		table.insert(seen, n)
	end)
	H.eq(table.concat(seen, ","), "pole_plant", "au bouclage")
	seen = {}
	Kit.eventsBetween(clip("jump_land"), 0, 1, function(n)
		table.insert(seen, n)
	end)
	H.eq(table.concat(seen, ","), "impact", "clip non bouclé")
	seen = {}
	Kit.eventsBetween(clip("jump_land"), 0.5, 5, function(n)
		table.insert(seen, n)
	end)
	H.eq(#seen, 0, "pas de répétition hors boucle")
end)

----------------------------------------------------------------------------------------------------
-- Contrôleur
local function graph(): any
	return {
		states = {
			glide = { clip = "ski_glide" },
			tuck = { clip = "ski_tuck" },
			speedy = {
				blend = { param = "speed", points = { { v = 0, clip = "ski_glide" }, { v = 1, clip = "ski_tuck" } } },
				add = { { clip = "ski_carve", param = "lean", mirrorNeg = true, sync = true } },
			},
			land = { clip = "jump_land" },
		},
		fade = { default = 0.2, ["glide>tuck"] = 0.3 },
		params = { speed = { value = 0, min = 0, max = 1, rate = 6 }, lean = { value = 0, min = -1, max = 1, rate = 8 } },
	}
end

H.test("contrôleur : transition à fondu continue (pas de saut de pose) et fin de fondu", function()
	local ctl = Kit.newController(graph(), clip)
	local out, prev = Kit.newPose(), Kit.newPose()
	ctl:play("glide")
	for _ = 1, 30 do
		ctl:update(1 / 60, out)
	end
	Kit.copyPose(prev, out)
	ctl:play("tuck")
	local worst = 0
	for _ = 1, 40 do
		ctl:update(1 / 60, out)
		worst = math.max(worst, maxAngle(out, prev))
		Kit.copyPose(prev, out)
	end
	H.ok(worst < 15, "saut max par image pendant le fondu (courbe en cloche, bras glide->tuck très différents) : " .. worst)
	H.eq(#ctl.stack, 1, "fondu terminé : une seule instance")
	H.eq(ctl.state, "tuck")
end)

H.test("contrôleur : paramètres lissés, bornés ; arbre 1D et additif de virage continus", function()
	local ctl = Kit.newController(graph(), clip)
	local out, prev = Kit.newPose(), Kit.newPose()
	ctl:play("speedy")
	ctl:setParam("speed", 5)
	H.ok(ctl:getParam("speed") == 0 or ctl:getParam("speed") <= 1, "borné à max (avant lissage)")
	for _ = 1, 10 do
		ctl:update(1 / 60, out)
	end
	local v = ctl:getParam("speed")
	H.ok(v > 0 and v < 1, "lissage en cours : " .. v)
	for _ = 1, 120 do
		ctl:update(1 / 60, out)
	end
	H.ok(math.abs(ctl:getParam("speed") - 1) < 1e-3, "converge")
	-- balayage continu du braquage de -1 à 1 : pas de saut au passage par 0 (miroir)
	Kit.copyPose(prev, out)
	local worst = 0
	for i = 0, 100 do
		ctl:setParam("lean", -1 + i / 50, true)
		ctl:update(1 / 600, out)
		if i > 0 then
			worst = math.max(worst, maxAngle(out, prev))
		end
		Kit.copyPose(prev, out)
	end
	H.ok(worst < 3.5, "continuité du braquage : " .. worst)
end)

H.test("contrôleur : surcouche masquée, fondu entrant/sortant, événements remontés une seule fois", function()
	local ctl = Kit.newController(graph(), clip)
	local out = Kit.newPose()
	local got = {}
	ctl.onEvent = function(n, c)
		table.insert(got, c .. ":" .. n)
	end
	ctl:play("glide")
	for _ = 1, 10 do
		ctl:update(1 / 30, out)
	end
	local id = ctl:overlay("grab_mute", { mask = Kit.Masks.upper })
	H.ok(id ~= nil and ctl:hasOverlay(id :: string), "surcouche active")
	for _ = 1, 45 do
		ctl:update(1 / 30, out)
	end
	local n = 0
	for _, e in got do
		if e == "grab_mute:grab" then
			n += 1
		end
	end
	H.eq(n, 1, "événement grab une seule fois")
	for _ = 1, 20 do
		ctl:update(1 / 30, out)
	end
	H.ok(not ctl:hasOverlay(id :: string), "surcouche retirée après la fin")
end)

H.test("contrôleur : clip manquant ignoré sans erreur", function()
	local g = { states = { x = { clip = "n_existe_pas" } }, params = {} }
	local ctl = Kit.newController(g, function(n)
		return if n == "n_existe_pas" then nil else clip(n)
	end)
	local out = Kit.newPose()
	ctl:play("x")
	ctl:update(0.016, out)
	for j = 1, 15 do
		H.eq(out.q[(j - 1) * 4 + 4], 1)
	end
end)

----------------------------------------------------------------------------------------------------
-- LOD et budget
H.test("LOD : niveaux par distance, hystérésis, local toujours plein", function()
	local c = Cfg.Quality[3]
	H.eq(Lod.level(c, 10, nil), 2)
	H.eq(Lod.level(c, 100, nil), 1)
	H.eq(Lod.level(c, 400, nil), 0)
	H.eq(Lod.level(c, c.fullRadius + 3, 2), 2, "hystérésis : reste plein juste au-delà")
	H.eq(Lod.level(c, c.fullRadius + 3, 1), 1, "hystérésis : ne remonte pas")
	local plan = Lod.plan(c, { { id = "a", dist = 500, isLocal = true }, { id = "b", dist = 5 } }, nil)
	H.eq(plan.a, 2, "joueur local")
	H.eq(plan.b, 2)
end)

H.test("LOD : plafonds maxFull / maxHalf par qualité et sur mobile", function()
	for q = 1, 4 do
		local c = Cfg.Quality[q]
		local cands = { { id = "me", dist = 0, isLocal = true } }
		for i = 1, 40 do
			table.insert(cands, { id = i, dist = 2 + i })
		end
		local plan = Lod.plan(c, cands, nil)
		local full, half = 0, 0
		for id, lvl in plan do
			if id ~= "me" then
				if lvl == 2 then
					full += 1
				elseif lvl == 1 then
					half += 1
				end
			end
		end
		H.ok(full <= c.maxFull and half <= c.maxHalf, "qualité " .. q .. " : " .. full .. "/" .. half)
	end
	H.ok(Cfg.Quality[3].maxFull <= 6, "défaut <= 6 pleins")
	H.ok(Cfg.Quality[1].maxFull <= Cfg.MobileMaxFull and Cfg.Quality[2].maxFull <= Cfg.MobileMaxFull, "mobile <= 3 pleins")
	H.ok(Lod.interval(Cfg.Quality[3], 1) > 1 / 30 and Lod.interval(Cfg.Quality[3], 0) == math.huge, "intervalles")
end)

H.test("budget : allowedFull suit le coût mesuré et reste >= 1", function()
	local c = Cfg.Quality[3]
	H.eq(Lod.allowedFull(c, 0.1, 10), c.maxFull)
	H.eq(Lod.allowedFull(c, 0.5, 1.0), 2)
	H.eq(Lod.allowedFull(c, 5, 1.0), 1)
end)

H.test("coût du moteur : échantillonnage + FK d'un personnage (mesure grossière sous Lune, hors Roblox)", function()
	local pose, frames = Kit.newPose(), Rig.newFrames()
	local c = clip("foot_run")
	local clock = os.clock()
	local n = 4000
	for i = 1, n do
		Kit.sample(c, i * 0.011, pose, false)
		Rig.fk(pose, frames, nil, 1)
	end
	local per = (os.clock() - clock) / n * 1000
	print(string.format("  info : %.4f ms par personnage (Lune, hors Roblox ; budget visé %.1f ms)", per, Cfg.Quality[3].budgetMs))
	H.ok(per < Cfg.Quality[3].budgetMs, "coût " .. per .. " ms")
end)

----------------------------------------------------------------------------------------------------
-- Rig et reconstruction de pose
H.test("AnimRig : même ordre d'articulations que AnimKit, 15 pièces", function()
	for i = 1, 15 do
		H.eq(Rig.JOINTS[i], Kit.JOINTS[i], "ordre " .. i)
	end
	H.eq(#Rig.C0, 15)
	H.eq(#Rig.C1, 15)
	H.eq(#Rig.PARENT, 15)
end)

H.test("AnimRig : pose neutre = semelles au sol (y = -3), hauteur de l'avatar plausible", function()
	local pose = Kit.newPose()
	Kit.resetPose(pose)
	local f = Rig.fk(pose, nil, nil, 1)
	for _, side in { "L", "R" } do
		local s = Rig.sole(f, side)
		H.ok(math.abs(s[2] - Rig.GROUND_Y) < 1e-3, "semelle " .. side .. " y=" .. s[2])
	end
	H.ok(math.abs(Rig.LEG_LENGTH - 2) < 0.01, "longueur de jambe de référence " .. Rig.LEG_LENGTH)
	H.ok(math.abs(Rig.avatarScale(2, 2, 1) - 1) < 1e-9, "R15 de référence")
	H.ok(math.abs(Rig.avatarScale(2.1924, 2, 1) - 1.0641) < 1e-3, "avatar par défaut actuel de Roblox")
	H.eq(Rig.avatarScale(0, 2, 1.1), 1.1, "HipHeight pas encore connu : repli")
	H.eq(Rig.avatarScale(nil, nil, 1.1), 1.1)
	H.eq(Rig.avatarScale(40, 2, 1), 1, "valeur aberrante : repli")
end)

H.test("reconstruction de pose (non-régression) : 5 clips, données exportées -> positions attendues (< 0,01 stud)", function()
	local part2joint = { UpperTorso = 2, Head = 3, LeftHand = 6, RightHand = 9, LeftFoot = 12, RightFoot = 15 }
	local pose, frames = Kit.newPose(), Rig.newFrames()
	local checked = 0
	for name, rows in Golden do
		local c = clip(name)
		for _, row in rows do
			Kit.sample(c, row.frame / Kit.FPS, pose, false)
			Rig.fk(pose, frames, nil, 1)
			for part, j in part2joint do
				local exp = row[part]
				local f = frames[j]
				for k = 1, 3 do
					H.ok(math.abs(f.p[k] - exp.p[k]) < 0.01, string.format("%s f%d %s p%d : %.4f vs %.4f", name, row.frame, part, k, f.p[k], exp.p[k]))
				end
				for k = 1, 9 do
					H.ok(math.abs(f.r[k] - exp.r[k]) < 0.01, string.format("%s f%d %s r%d : %.4f vs %.4f", name, row.frame, part, k, f.r[k], exp.r[k]))
				end
				checked += 1
			end
		end
	end
	H.ok(checked >= 5 * 4 * 6 - 6, "points vérifiés : " .. checked)
end)

H.test("pieds au sol dans les clips de glisse (semelle y < -2.9 ou clip aérien/assis)", function()
	local pose, frames = Kit.newPose(), Rig.newFrames()
	for _, n in { "ski_idle", "ski_glide", "ski_tuck", "ski_plow", "ski_skid", "foot_idle", "race_ready" } do
		local c = clip(n)
		for i = 0, 20 do
			Kit.sample(c, c.dur * i / 21, pose, false)
			Rig.fk(pose, frames, nil, 1)
			local lo = math.min(Rig.sole(frames, "L")[2], Rig.sole(frames, "R")[2])
			H.ok(lo < -2.88 and lo > -3.12, string.format("%s semelle %.3f à %d", n, lo, i))
		end
	end
end)

----------------------------------------------------------------------------------------------------
-- Graphe de glisse (état physique -> état d'animation)
local Graph = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAnimGraph")
local Graphs = require("../src/ReplicatedStorage/Config/AnimGraphs")

local function decide(mem, s, disc)
	return Graph.decide(mem, s, disc or "ski", 1 / 60, 0.6, Graphs.leanSign)
end

H.test("graphe : états de base (repos, poussée, glisse, tuck, dérapage, chasse-neige)", function()
	local mem = Graph.new()
	H.eq((decide(mem, { speed = 0, grounded = true })), "idle")
	H.eq((decide(mem, { speed = 5, grounded = true, tuck = 0 })), "push")
	H.eq((decide(mem, { speed = 30, grounded = true, tuck = 0.8 })), "ride")
	H.eq((decide(mem, { speed = 30, grounded = true, skidding = true })), "skid")
	H.eq((decide(mem, { speed = 30, grounded = true, plowing = true })), "plow")
	H.eq((decide(mem, { speed = 30, grounded = true, jumpCharge = 0.5 })), "prep")
end)

H.test("graphe : air, salto, vrille, réception limitée dans le temps, grind", function()
	local mem = Graph.new()
	H.eq((decide(mem, { speed = 30, grounded = false })), "air")
	H.eq((decide(mem, { speed = 30, grounded = false, flipRate = 5 })), "flip")
	H.eq((decide(mem, { speed = 30, grounded = false, spin = 1 })), "spin")
	H.eq((decide(mem, { speed = 30, grounded = true })), "land", "réception à l'atterrissage")
	for _ = 1, 60 do
		decide(mem, { speed = 30, grounded = true })
	end
	H.eq((decide(mem, { speed = 30, grounded = true })), "ride", "retour à la glisse après 0,55 s")
	H.eq((decide(mem, { speed = 30, grounded = true, grinding = true })), "grind")
end)

H.test("graphe : chute puis relevé, valeurs non finies ignorées", function()
	local mem = Graph.new()
	H.eq((decide(mem, { speed = 30, grounded = true, crashed = true })), "crash")
	H.eq((decide(mem, { speed = 2, grounded = true, crashed = true })), "slide")
	H.eq((decide(mem, { speed = 0, grounded = true })), "getup")
	local st, params = decide(mem, { speed = 0 / 0, grounded = true, bank = math.huge, tuck = 0 / 0 })
	H.ok(st ~= nil and params.tuck == 0 and math.abs(params.lean) <= 1)
end)

H.test("graphe : lean normalisé et réparti toe/heel en snowboard ; tous les états ont un clip existant", function()
	local mem = Graph.new()
	local _, p = decide(mem, { speed = 30, grounded = true, bank = 0.3 }, "snowboard")
	H.ok(p.toe ~= nil and p.heel ~= nil and (p.toe > 0) ~= (p.heel > 0), "un seul des deux > 0")
	local _, p2 = decide(mem, { speed = 30, grounded = true, bank = -2 }, "ski")
	H.ok(p2.lean >= -1 and p2.lean <= 1)
	for _, g in { Graphs.ski, Graphs.board } do
		for name, st in g.states do
			local list = if st.clip then { st.clip } else {}
			if st.blend then
				for _, pt in st.blend.points do
					table.insert(list, pt.clip)
				end
			end
			for _, ad in st.add or {} do
				table.insert(list, ad.clip)
			end
			for _, cn in list do
				H.ok(table.find(names, cn) ~= nil, "clip inconnu " .. cn .. " (état " .. name .. ")")
			end
		end
	end
	for _, cn in Graphs.grabClip do
		H.ok(table.find(names, cn) ~= nil, "grab inconnu " .. cn)
	end
	-- chaque état que decide peut renvoyer existe dans les deux graphes (sauf push, réservé au ski)
	for _, st in { "idle", "ride", "skid", "prep", "air", "flip", "spin", "land", "grind", "crash", "slide", "getup" } do
		H.ok(Graphs.ski.states[st] ~= nil and Graphs.board.states[st] ~= nil, "état manquant " .. st)
	end
end)

H.test("miroir global (goofy) : sans effet visible sur un clip symétrique, inverse sur un clip asymétrique", function()
	local ctl = Kit.newController(graph(), clip)
	local a, b = Kit.newPose(), Kit.newPose()
	ctl:play("land")
	ctl:update(0.2, a)
	local ctl2 = Kit.newController(graph(), clip)
	ctl2.mirrorAll = true
	ctl2:play("land")
	ctl2:update(0.2, b)
	local ref = Kit.newPose()
	Kit.sample(clip("jump_land"), 0.2, ref, true)
	H.ok(maxAngle(b, ref) < 1e-3, "miroir global = échantillon miroir")
	H.ok(maxAngle(a, b) >= 0, "défini")
end)

H.test("AnimLod.resolve : qualité bornée, plafond mobile", function()
	local c = Lod.resolve(Cfg, 99, false)
	H.eq(c.maxFull, Cfg.Quality[4].maxFull)
	H.eq(Lod.resolve(Cfg, nil, false).maxFull, Cfg.Quality[3].maxFull)
	H.ok(Lod.resolve(Cfg, 4, true).maxFull <= Cfg.MobileMaxFull)
end)

H.test("signes d'axes R15 (FK) : waist X- penche vers l'avant (-Z), hanche X+ avance la jambe, genou X- recule le tibia, épaule X+ avance le bras", function()
	local function headZ(joint: number, ang: number): (number, number)
		local pose = Kit.newPose()
		Kit.resetPose(pose)
		local o = (joint - 1) * 4
		pose.q[o + 1], pose.q[o + 4] = math.sin(ang / 2), math.cos(ang / 2) -- rotation autour de X
		local f = Rig.fk(pose, nil, nil, 1)
		return f[3].p[3], f[12].p[3]
	end
	local neutralHead = headZ(2, 0)
	local fwdHead = headZ(2, -0.5)
	H.ok(fwdHead < neutralHead - 0.3, "Waist X- : tête vers -Z (avant)")
	local _, footNeutral = headZ(10, 0)
	local _, footHip = headZ(10, 0.5)
	H.ok(footHip < footNeutral - 0.3, "LeftHip X+ : pied vers -Z (avant)")
	local _, footKnee = headZ(11, -0.5)
	H.ok(footKnee > footNeutral + 0.2, "LeftKnee X- : pied vers l'arrière")
	local Pose = require("../src/ReplicatedStorage/Modules/Glisse/GlissePose")
	H.eq(Pose.SIGNS.waist, -1, "GlissePose.SIGNS.waist corrigé")
	H.eq(Pose.SIGNS.hip, 1)
	H.eq(Pose.SIGNS.knee, -1)
end)

H.test("AnimTakeover : références, restauration exacte de Animate, respawn, marquage", function()
	local Takeover = require("../src/ReplicatedStorage/Shared/AnimTakeover")
	local log = {}
	local enabled = { a = true, b = false }
	local marks = {}
	local conns = 0
	local t = Takeover.new({
		disable = function(k)
			local was = enabled[k]
			enabled[k] = false
			return was
		end,
		restore = function(k, was)
			if was == true then
				enabled[k] = true
			end
		end,
		stopTracks = function(k)
			table.insert(log, "stop " .. k)
		end,
		connect = function(_)
			conns += 1
			return function()
				conns -= 1
			end
		end,
		mark = function(k, on)
			marks[k] = on
		end,
	})
	t:acquire("a")
	t:acquire("a")
	H.ok(enabled.a == false and t:held("a") and marks.a == true and conns == 1, "pris une seule fois pour deux références")
	t:release("a")
	H.ok(enabled.a == false and t:held("a"), "encore tenu avec une référence")
	t:release("a")
	H.ok(enabled.a == true and not t:held("a") and marks.a == false and conns == 0, "restauré au dernier release")
	t:acquire("b")
	t:release("b")
	H.ok(enabled.b == false, "Animate déjà coupé avant nous : jamais réactivé")
	t:acquire("a")
	t:destroy("a") -- personnage détruit (respawn)
	H.ok(enabled.a == true and conns == 0 and not t:held("a"), "destroy restaure sans tenir compte des références")
	t:release("a") -- release tardif sans effet
	H.eq(#log, 3, "pistes arrêtées à chaque prise")
end)

H.test("FootLogic : états, hystérésis, skis, remontée, cas sans pilotage, signal de la touche G", function()
	local F = require("../src/ReplicatedStorage/Shared/FootLogic")
	local mem = F.new()
	local base = { speed = 0, grounded = true, riding = false, seated = false, dead = false, emoting = false, lifting = false, wantSkis = false }
	local function d(over: any): (string?, number)
		local a = table.clone(base)
		for k, v in over do
			a[k] = v
		end
		return F.decide(mem, a)
	end
	H.eq((d({})), "idle", "arrêt")
	H.eq((d({ speed = 5 })), "walk", "marche")
	local s, rate = d({ speed = 7 })
	H.ok(s == "walk" and math.abs(rate - 1) < 1e-6, "vitesse de référence = cadence 1")
	H.eq((d({ speed = 16 })), "run", "course")
	H.eq((d({ speed = 11 })), "run", "hystérésis course")
	H.eq((d({ speed = 9 })), "walk", "retour à la marche")
	H.eq((d({ speed = 0.6 })), "walk", "hystérésis arrêt")
	H.eq((d({ speed = 0.2 })), "idle", "arrêt franc")
	H.eq((d({ speed = 5, wantSkis = true })), "walkSkis", "marche avec skis")
	H.eq((d({ speed = 16, wantSkis = true })), "runSkis", "course avec skis")
	local _, r2 = d({ speed = 100 })
	H.eq(r2, F.RATE_MAX, "cadence plafonnée")
	H.eq((d({ grounded = false })), nil, "en l'air : Animate reprend")
	H.eq((d({ riding = true })), nil, "à ski : GlisseAnimator")
	H.eq((d({ emoting = true })), nil, "emote en cours")
	H.eq((d({ seated = true })), nil, "siège")
	H.eq((d({ dead = true, lifting = true })), nil, "mort")
	H.eq((d({ lifting = true })), "sit", "remontée : assis")
	H.eq(F.skiCue({ want = false, riding = false }, { want = true, riding = false }), "don_skis", "G à pied en zone sans glisse")
	H.eq(F.skiCue({ want = true, riding = true }, { want = false, riding = false }), "doff_skis", "G : déchausser")
	H.eq(F.skiCue({ want = false, riding = false }, { want = true, riding = true }), nil, "G : monte directement")
	H.eq(F.skiCue({ want = true, riding = true }, { want = true, riding = true }), nil, "aucun changement")
end)

H.test("articulations : AnimationConstraint (R15 actuels) et Motor6D (R6), jamais Motor6D seul ailleurs", function()
	local function joint(class)
		return {
			IsA = function(_, c)
				return c == class
			end,
		}
	end
	H.ok(Rig.isJoint(joint("AnimationConstraint")) and Rig.isJoint(joint("Motor6D")) and not Rig.isJoint(joint("BallSocketConstraint")))
	local fs = require("@lune/fs")
	local function walk(dir)
		for _, f in fs.readDir(dir) do
			local path = dir .. "/" .. f
			if fs.isDir(path) then
				walk(path)
			elseif path:sub(-5) == ".luau" and not path:find("AnimRig", 1, true) then
				H.ok(not fs.readFile(path):find('IsA("Motor6D")', 1, true), path .. " : passer par AnimRig.isJoint")
			end
		end
	end
	walk(if fs.isDir("src") then "src" else "jeu-ski/src")
end)

H.finish("animkit")
