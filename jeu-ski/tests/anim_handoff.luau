-- Fondus entre systèmes d'animation (lot 3 du ressenti), logique PURE : Shared/AnimHandoff. Un seul écrivain par image et par
-- personnage ; au changement de système, la pose part de la dernière pose écrite. Le rendu Motor6D n'est pas vérifié ici.
local H = require("./lib/harness")
local Kit = require("../src/ReplicatedStorage/Shared/AnimKit")
local Handoff = require("../src/ReplicatedStorage/Shared/AnimHandoff")
local LC = require("../src/ReplicatedStorage/Config/GlisseLink")

local DT = 1 / 60
-- pose de test : toutes les articulations tournées de `a` rad autour de X, racine à hauteur y
local function pose(a: number, y: number): any
	local p = Kit.newPose()
	Kit.resetPose(p)
	for j = 0, 14 do
		p.q[j * 4 + 1], p.q[j * 4 + 4] = math.sin(a / 2), math.cos(a / 2)
	end
	p.p[2] = y
	return p
end
local function angle(p: any): number
	return 2 * math.atan2(p.q[1], p.q[4])
end

H.test("durées : paire exacte, puis *>b, puis a>*, puis défaut", function()
	local c = LC.handoff
	H.eq(Handoff.duration(c, "foot", "glisse"), c.pairs["foot>glisse"], "paire")
	H.eq(Handoff.duration(c, "scene", "emote"), c.pairs["*>emote"], "vers emote")
	H.eq(Handoff.duration(c, "emote", "foot"), c.pairs["emote>*"], "depuis emote")
	H.eq(Handoff.duration(c, "scene", "foot"), c.default, "défaut")
	for _, d in c.pairs do
		H.ok(d >= 0.1 and d <= 0.5, "fondu court : " .. d)
	end
end)

H.test("arbitrage : priorité fixe emote > scène > glisse > à pied, quel que soit l'ordre d'écriture dans l'image", function()
	local h = Handoff.new(LC.handoff)
	local key = {}
	H.ok(Handoff.write(h, key, "glisse", 10, 1.0, pose(0.2, 0), DT), "premier écrivain")
	-- le plus prioritaire écrit APRÈS dans la même image : il prend la main
	H.ok(Handoff.write(h, key, "emote", 10, 1.0, pose(1, 0), DT), "emote après glisse, même image : accepté")
	H.eq(Handoff.owner(h, key), "emote", "propriétaire")
	-- le moins prioritaire écrit après dans la même image : refusé, pose intacte
	local p = pose(0.2, 0)
	H.eq(Handoff.write(h, key, "glisse", 10, 1.0, p, DT), false, "glisse après emote, même image : refusé")
	H.ok(math.abs(angle(p) - 0.2) < 1e-12, "pose refusée intacte")
	H.eq(Handoff.write(h, key, "foot", 10, 1.0, pose(0, 0), DT), false, "à pied refusé aussi")
	H.ok(Handoff.write(h, {}, "foot", 10, 1.0, pose(1, 0), DT), "autre personnage : indépendant")
	-- images suivantes, le moins prioritaire écrit AVANT : écriture provisoire collée à la pose de l'emote, propriétaire inchangé
	local lastE = 0.2
	for f = 11, 40 do
		local now = 1.0 + (f - 10) * DT
		local g = pose(0.2, 0)
		H.ok(Handoff.write(h, key, "glisse", f, now, g, DT), "écriture provisoire acceptée")
		H.ok(math.abs(angle(g) - lastE) < 0.05, "provisoire : collée à la dernière pose de l'emote (" .. angle(g) .. " / " .. lastE .. ")")
		H.eq(Handoff.owner(h, key), "emote", "le propriétaire ne change pas")
		local e = pose(1, 0)
		H.ok(Handoff.write(h, key, "emote", f, now, e, DT), "emote")
		H.ok(angle(e) >= lastE - 1e-9, "le fondu de l'emote avance, jamais relancé")
		lastE = angle(e)
		H.ok(math.abs(lastE - 1) < 1e-9 or f < 30, "fondu de l'emote terminé")
	end
	-- l'emote cesse : la glisse reprend, fondu continu depuis la pose de l'emote, sans image refusée
	local prev = 1
	for f = 41, 80 do
		local g = pose(0.2, 0)
		H.ok(Handoff.write(h, key, "glisse", f, 1.0 + (f - 10) * DT, g, DT), "reprise acceptée dès la première image")
		H.ok(angle(g) <= prev + 1e-9 and prev - angle(g) < 0.12, "fondu continu : " .. prev .. " -> " .. angle(g))
		prev = angle(g)
	end
	H.eq(Handoff.owner(h, key), "glisse", "la glisse a repris la main")
	H.ok(math.abs(prev - 0.2) < 1e-9, "arrivée sur la pose de glisse")
	-- priorités égales ou inconnues : le premier écrivain de l'image garde la main
	local h2, k2 = Handoff.new(LC.handoff), {}
	H.ok(Handoff.write(h2, k2, "a", 1, 0, pose(0, 0), DT), "premier")
	H.eq(Handoff.write(h2, k2, "b", 1, 0, pose(1, 0), DT), false, "second refusé la même image")
	H.ok(Handoff.write(h2, k2, "b", 2, DT, pose(1, 0), DT), "image suivante : accepté")
	-- ordre de priorité complet
	local pr = LC.handoff.priority
	H.ok(pr.emote > pr.scene and pr.scene > pr.glisse and pr.glisse > pr.foot, "emote > scène > glisse > à pied")
end)

H.test("fondu : part de la dernière pose écrite, courbe douce, arrive à la pose du nouveau système en la durée prévue", function()
	local h = Handoff.new(LC.handoff)
	local key = {}
	local frame, now = 0, 0
	for _ = 1, 30 do
		frame += 1
		now += DT
		Handoff.write(h, key, "foot", frame, now, pose(0, 0), DT)
	end
	local dur = Handoff.duration(LC.handoff, "foot", "glisse")
	local prev, maxStep, steps = 0, 0, 0
	local prevY = 0
	for i = 1, 60 do
		frame += 1
		now += DT
		local p = pose(1, -1)
		H.ok(Handoff.write(h, key, "glisse", frame, now, p, DT), "écriture acceptée")
		local a = angle(p)
		if i == 1 then
			H.ok(a < 0.03, "première image : encore sur la pose de départ (" .. a .. ")")
		end
		H.ok(a >= prev - 1e-9 and a <= 1 + 1e-9, "progression monotone entre les deux poses")
		H.ok(p.p[2] <= prevY + 1e-9 and p.p[2] >= -1 - 1e-9, "translation de la racine fondue")
		maxStep = math.max(maxStep, a - prev)
		if a < 1 - 1e-6 then
			steps += 1
		end
		prev, prevY = a, p.p[2]
	end
	H.ok(math.abs(prev - 1) < 1e-9, "arrivée exacte")
	H.ok(math.abs(steps * DT - dur) <= 2 * DT, "durée du fondu " .. steps * DT .. " s pour " .. dur)
	-- courbe en S : le plus grand pas vaut 1,5 fois le pas moyen, jamais un saut
	H.ok(maxStep <= 1.6 * DT / dur, "plus grand pas " .. maxStep)
	local _, left = Handoff.owner(h, key)
	H.eq(left, 0, "fondu terminé")
end)

H.test("fondu interrompu : repart de la pose affichée, sans saut", function()
	local h = Handoff.new(LC.handoff)
	local key = {}
	local frame, now = 0, 0
	local function step(system: string, a: number): number
		frame += 1
		now += DT
		local p = pose(a, 0)
		Handoff.write(h, key, system, frame, now, p, DT)
		return angle(p)
	end
	for _ = 1, 10 do
		step("glisse", 0)
	end
	local a = 0
	for _ = 1, 6 do
		a = step("scene", 1) -- fondu en cours (0,25 s), interrompu à mi-chemin
	end
	H.ok(a > 0.05 and a < 0.9, "à mi-fondu : " .. a)
	local b = step("emote", -1)
	H.ok(math.abs(b - a) < 0.05, "aucun saut à l'interruption : " .. a .. " -> " .. b)
	local prev = b
	for _ = 1, 40 do
		local c = step("emote", -1)
		H.ok(c <= prev + 1e-9, "descente monotone vers la nouvelle pose")
		prev = c
	end
	H.ok(math.abs(prev + 1) < 1e-9, "arrivée")
end)

H.test("pose périmée (Animate a repris entre-temps) : pas de fondu depuis une vieille pose", function()
	local h = Handoff.new(LC.handoff)
	local key = {}
	Handoff.write(h, key, "glisse", 1, 0, pose(0, 0), DT)
	local p = pose(1, 0)
	Handoff.write(h, key, "foot", 100, LC.handoff.staleAfter + 0.1, p, DT)
	H.ok(math.abs(angle(p) - 1) < 1e-12, "pose écrite telle quelle")
	-- même système après une interruption longue : pas de fondu non plus
	local q = pose(0.5, 0)
	Handoff.write(h, key, "foot", 500, 10, q, DT)
	H.ok(math.abs(angle(q) - 0.5) < 1e-12, "reprise sans fondu")
end)

H.test("pose partielle : seules les articulations écrites sont fondues et mémorisées", function()
	local h = Handoff.new(LC.handoff)
	local key = {}
	Handoff.write(h, key, "glisse", 1, 0, pose(0, 0), DT)
	local p = pose(1, 0)
	for j = 4, 15 do
		p.has[j] = false
	end
	p.hasP = false
	Handoff.write(h, key, "emote", 2, DT, p, DT)
	H.ok(p.q[1] < 0.05, "articulation écrite : fondue")
	H.ok(math.abs(p.q[13] - math.sin(0.5)) < 1e-12, "articulation non écrite : intacte")
	H.eq(p.p[2], 0, "racine non écrite : intacte")
end)

H.test("clés faibles : un personnage détruit ne reste pas en mémoire ; forget", function()
	local h = Handoff.new(LC.handoff)
	H.eq(getmetatable(h.entries).__mode, "k", "table à clés faibles")
	local key = {}
	Handoff.write(h, key, "glisse", 1, 0, pose(0, 0), DT)
	Handoff.forget(h, key)
	H.eq(Handoff.owner(h, key), nil, "oublié")
end)

H.finish("anim_handoff")
