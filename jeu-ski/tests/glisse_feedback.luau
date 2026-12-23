-- Retours sensoriels de la glisse (Modules/Glisse/GlisseFeedback, logique pure) et budget mobile (Config/PerfBudget.Glisse).
-- Règles : gerbe et sons continus et bornés, calés sur la vitesse et la carre ; budget décroissant avec la qualité ; appareil
-- tactile plafonné ; plafonds respectés sur les 18 pistes ; vibration bornée, éteinte sur demande, cadence d'ordres bornée.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local F = require("../src/ReplicatedStorage/Modules/Glisse/GlisseFeedback")
local LC = require("../src/ReplicatedStorage/Config/GlisseLink")
local PB = require("../src/ReplicatedStorage/Config/PerfBudget")
local Mix = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAudioMix")
local FB = require("../tools/lib/feel_bench")

local fc = LC.feedback
local cfg = FB.config("actuel")
local SKID = cfg.disciplines.ski.skidMaxAngle

H.test("budget : décroît avec la qualité, tactile plafonné, valeurs invalides ramenées au défaut", function()
	local keys = { "maxEmitters", "maxRate", "maxBurst", "maxLoops", "maxSounds", "hapticHz" }
	for q = 2, 4 do
		for _, k in keys do
			H.ok(PB.Glisse[q][k] >= PB.Glisse[q - 1][k], k .. " croissant avec la qualité " .. q)
		end
	end
	for q = 1, 4 do
		local b = PB.Glisse[q]
		H.ok(b.maxEmitters >= 2 and b.maxLoops >= 1 and b.maxSounds >= b.maxLoops and b.maxBurst <= 80, "bornes de la qualité " .. q)
	end
	for q = 1, 4 do
		local _, got = F.budget(PB, q, true)
		H.ok(got <= PB.GlisseMobileMax, "tactile plafonné")
		local _, pc = F.budget(PB, q, false)
		H.eq(pc, q)
	end
	-- budget mobile chiffré : au plus 140 particules/s soit 224 particules vivantes (durée de vie 1,6 s), 4 émetteurs, 5 sons
	local mobile = F.budget(PB, 4, true)
	H.ok(mobile.maxRate <= 140 and mobile.maxEmitters <= 4 and mobile.maxSounds <= 5 and mobile.maxBurst <= 45, "budget mobile")
	for _, bad in { "x", 0 / 0, -3, 99, false } do
		local b = F.budget(PB, bad, false)
		H.ok(type(b) == "table" and b.maxRate ~= nil, "qualité invalide")
	end
	H.eq(F.budget(PB, nil, false), PB.Glisse[PB.GlisseDefault])
end)

H.test("gerbe : nulle en l'air ou en chute, croît avec la vitesse, la carre et l'angle de dérapage, symétrique, bornée", function()
	local function st(t)
		t.grounded = if t.grounded == nil then true else t.grounded
		return t
	end
	H.eq(F.spray(fc, st({ speed = 60, edge = 1, grounded = false }), 1, SKID), 0)
	H.eq(F.spray(fc, st({ speed = 60, edge = 1, crashed = true }), 1, SKID), 0)
	H.eq(F.spray(fc, st({ speed = 60, edge = 1, grinding = true }), 1, SKID), 0)
	local prev = -1
	for v = 0, 120, 5 do
		local a = F.spray(fc, st({ speed = v, edge = 0.8 }), 1, SKID)
		H.ok(a >= prev - 1e-9 and a >= 0 and a <= 1, "monotone en vitesse")
		prev = a
	end
	prev = -1
	for e = 0, 1.5, 0.05 do
		local a = F.spray(fc, st({ speed = 40, edge = e }), 1, SKID)
		H.ok(a >= prev - 1e-9 and a <= 1, "monotone en carre")
		H.ok(math.abs(a - F.spray(fc, st({ speed = 40, edge = -e }), 1, SKID)) < 1e-12, "carre symétrique")
		prev = a
	end
	prev = -1
	for i = 0, 20 do
		local k = SKID * i / 20
		local a = F.spray(fc, st({ speed = 40, skid = k }), 1, SKID)
		H.ok(a >= prev - 1e-9, "monotone en dérapage")
		H.ok(math.abs(a - F.spray(fc, st({ speed = 40, skid = -k }), 1, SKID)) < 1e-12, "dérapage symétrique")
		prev = a
	end
	-- continuité : un petit changement d'état ne fait pas sauter la gerbe
	for e = 0, 0.99, 0.01 do
		local d = math.abs(F.spray(fc, st({ speed = 50, edge = e + 0.01 }), 1, SKID) - F.spray(fc, st({ speed = 50, edge = e }), 1, SKID))
		H.ok(d <= 0.011, "continu en carre")
	end
	for _, bad in { 0 / 0, math.huge, -math.huge, "x" } do
		local a = F.spray(fc, st({ speed = bad, edge = bad, skid = bad }), 1, SKID)
		H.ok(a == a and a >= 0 and a <= 1, "entrée invalide")
	end
end)

H.test("particules : débit total sous le plafond, proportions gardées, gerbe ponctuelle bornée, voisins les plus proches", function()
	for q = 1, 4 do
		local b = PB.Glisse[q]
		for _, pair in { { 0, 0 }, { 30, 20 }, { 500, 100 }, { 0, 900 }, { 1e9, 1e9 }, { 0 / 0, 50 } } do
			local s, p = F.rates(b, pair[1], pair[2])
			H.ok(s >= 0 and p >= 0 and s + p <= b.maxRate + 1e-6, "plafond de débit")
		end
		local s, p = F.rates(b, 600, 200)
		H.ok(math.abs(s / p - 3) < 1e-9, "proportions")
		H.eq(F.burst(b, 1e6), b.maxBurst)
		H.eq(F.burst(b, -5), 0)
		H.eq(F.burst(b, 0 / 0), 0)
		local cands = {}
		for i = 1, 20 do
			table.insert(cands, { id = i, dist = (i * 37) % 23 })
		end
		local keep = F.others(b, cands)
		local n, far = 0, 0
		for id in keep do
			n += 1
			far = math.max(far, (id * 37) % 23)
		end
		H.eq(n, b.maxEmitters - 2)
		for i = 1, 20 do
			H.ok(keep[i] or (i * 37) % 23 >= far, "les plus proches d'abord")
		end
	end
end)

H.test("sons : dérapage selon l'angle des deux côtés, carre plus aiguë, plafond de boucles et de sons", function()
	local function loops(t)
		t.grounded = true
		local l = Mix.loops(cfg, t)
		F.audio(fc, t, l, SKID)
		return l
	end
	local left = loops({ speed = 50, skidding = true, skid = -SKID * 0.8 })
	local right = loops({ speed = 50, skidding = true, skid = SKID * 0.8 })
	H.ok(left.skid.volume > 0.3 and math.abs(left.skid.volume - right.skid.volume) < 1e-12, "dérapage gauche = droite")
	local prev = -1
	for i = 0, 10 do
		local l = loops({ speed = 50, skidding = true, skid = SKID * i / 10 })
		H.ok(l.skid.volume >= prev - 1e-9 and l.skid.volume <= 1, "volume croissant avec l'angle")
		prev = l.skid.volume
	end
	local soft = loops({ speed = 70, carving = true, edge = 0.2 })
	local hard = loops({ speed = 70, carving = true, edge = 1 })
	H.ok(hard.carve.pitch > soft.carve.pitch and hard.carve.pitch < soft.carve.pitch + 0.16, "carre plus aiguë, bornée")
	H.eq(loops({ speed = 50 }).skid.volume, 0) -- pas de dérapage : pas de son ajouté
	for q = 1, 4 do
		local b = PB.Glisse[q]
		local l = loops({ speed = 90, carving = true, edge = 1, skidding = true, skid = SKID })
		F.limitLoops(b, l, Mix.LOOPS)
		local n = 0
		for _, name in Mix.LOOPS do
			n += if l[name].volume > 0 then 1 else 0
		end
		H.ok(n <= b.maxLoops, "plafond de boucles")
		H.ok(not F.allowOneShot(b, b.maxSounds, "takeoff") and F.allowOneShot(b, b.maxSounds - 1, "takeoff"), "plafond de sons")
		H.ok(F.allowOneShot(b, 99, "crash") and F.allowOneShot(b, 99, "land") and F.allowOneShot(b, 99, "gateFinish"), "chocs et portes prioritaires")
	end
end)

H.test("vibration : bornée, proportionnelle à l'impact, s'éteint, coupée sur demande, cadence d'ordres bornée", function()
	local mem = F.newHaptic()
	F.hapticEvent(mem, fc, { type = "land", impact = fc.haptic.landMin - 1 })
	H.eq(mem.large, 0)
	local prev = -1
	for impact = 0, 120, 4 do
		local m = F.newHaptic()
		F.hapticEvent(m, fc, { type = "land", impact = impact })
		H.ok(m.large >= prev and m.large <= 1, "réception proportionnelle et bornée")
		prev = m.large
	end
	F.hapticEvent(mem, fc, { type = "crash" })
	H.eq(mem.large, fc.haptic.crashLevel)
	F.hapticEvent(mem, fc, "x")
	F.hapticEvent(mem, fc, { type = "land", impact = 0 / 0 })
	local st = { grounded = true, speed = 80, edge = 1, skid = SKID }
	local t, large, small = 0, 1, 0
	while t < 1 do
		large, small = F.haptic(mem, fc, st, SKID, 1 / 60, true)
		H.ok(large >= 0 and large <= 1 and small >= 0 and small <= fc.haptic.smallMax + 1e-9, "bornes")
		t += 1 / 60
	end
	H.eq(large, 0) -- choc éteint en moins d'une seconde
	H.ok(small > 0.2, "texture de carre et de dérapage à vitesse élevée")
	-- sous la vitesse minimale, en l'air ou en chute : la texture retombe à zéro
	for _, quiet in { { grounded = true, speed = 2, edge = 1 }, { grounded = false, speed = 80, edge = 1 }, { grounded = true, crashed = true, speed = 80 } } do
		local m = F.newHaptic()
		m.small = 0.5
		for _ = 1, 120 do
			_, small = F.haptic(m, fc, quiet, SKID, 1 / 60, true)
		end
		H.eq(small, 0)
	end
	F.hapticEvent(mem, fc, { type = "crash" })
	large, small = F.haptic(mem, fc, st, SKID, 1 / 60, false)
	H.eq(large, 0)
	H.eq(small, 0)
	-- cadence : au plus hapticHz ordres par seconde, et le retour à zéro est toujours envoyé
	for q = 1, 4 do
		local b = PB.Glisse[q]
		local m, sent, lastL, lastS = F.newHaptic(), 0, 0, 0
		for i = 1, 240 do
			if i == 30 then
				F.hapticEvent(m, fc, { type = "land", impact = 60 })
			end
			local l, s = F.haptic(m, fc, if i < 120 then st else nil, SKID, 1 / 60, true)
			if F.hapticDue(m, b, l, s, 1 / 60) then
				sent += 1
				lastL, lastS = l, s
			end
		end
		H.ok(sent <= b.hapticHz * 4 + 1, "cadence bornée")
		H.ok(sent > 0 and lastL == 0 and lastS == 0, "moteurs remis à zéro")
	end
end)

H.test("18 pistes : gerbe et vibration finies et bornées, débit sous le budget mobile à chaque image", function()
	local tracks = FB.openTracks()
	local mobile = F.budget(PB, 4, true)
	local ec = cfg.effects
	local frames, peak = 0, 0
	for i, track in tracks do
		local disc = if i % 2 == 0 then "snowboard" else "ski"
		local skidMax = cfg.disciplines[disc].skidMaxAngle
		local mem = F.newHaptic()
		FB.runTrack(cfg, track, disc, "expert", 1, {
			trace = function(_, _, s)
				frames += 1
				local snow = cfg.snowTypes[s.snow] or cfg.snowTypes[cfg.defaultSnow]
				local a = F.spray(fc, s, snow.spray, skidMax)
				H.ok(a == a and a >= 0 and a <= 1, "gerbe bornée")
				local powderK = (ec.powder[s.snow] or 0) + (if s.carving then ec.carvePowder else 0)
				local sp, pw = F.rates(mobile, a * ec.sprayRate, powderK * ec.powderRate * math.clamp(s.speed / ec.powderRefSpeed, 0, 1.5))
				peak = math.max(peak, sp + pw)
				H.ok(sp + pw <= mobile.maxRate + 1e-6, "débit sous le budget mobile")
				local l, sm = F.haptic(mem, fc, s, skidMax, FB.DT, true)
				H.ok(l == l and sm == sm and l >= 0 and l <= 1 and sm >= 0 and sm <= fc.haptic.smallMax + 1e-9, "vibration bornée")
			end,
		})
	end
	H.ok(frames > 10000, "images simulées : " .. frames)
	print(string.format("  info : %d images, débit maximal %.0f particules/s (plafond mobile %d)", frames, peak, mobile.maxRate))
end)

H.test("câblage : effets, sons et vibration passent par GlisseFeedback et le budget", function()
	local dir = "src/StarterPlayer/StarterPlayerScripts/Glisse/"
	local c = fs.readFile(dir .. "GlisseClient.client.luau")
	for _, needle in
		{
			"Feedback.budget(PerfBudget",
			"Feedback.spray(LinkConfig.feedback",
			"session.effects:setBudget(budget.maxRate, budget.maxBurst)",
			"othersFx:setBudget(budget.maxEmitters - 2)",
			"Feedback.limitLoops(budget, loops, AudioMix.LOOPS)",
			"Feedback.allowOneShot(budget, playing, role)",
			"Feedback.hapticEvent(hapticMem",
			"Feedback.hapticDue(hapticMem, budget",
			"stopHaptics()",
		}
	do
		H.ok(string.find(c, needle, 1, true) ~= nil, "client : " .. needle)
	end
	local e = fs.readFile(dir .. "GlisseEffects.luau")
	H.ok(
		string.find(e, "Feedback.rates(self.budget", 1, true) ~= nil and string.find(e, "Feedback.burst(self.budget", 1, true) ~= nil and string.find(e, "Feedback.others(self.budget", 1, true) ~= nil,
		"plafonds dans GlisseEffects"
	)
	local a = fs.readFile(dir .. "GlisseAudio.luau")
	H.ok(string.find(a, "self.shape(st, target)", 1, true) ~= nil and string.find(a, "self.allow(role", 1, true) ~= nil, "plafonds dans GlisseAudio")
end)

H.finish("glisse_feedback")
