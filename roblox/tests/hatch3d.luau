--!nocheck
-- Éclosion 3D + animations des pets : tests hors Roblox (Lune : `lune run tests/hatch3d.luau` depuis roblox/ ; sans Lune : python3 roblox/tests/run_hatch3d.py).
--   1. PetAnim (partie pure) : rôles des pièces, poses bornées et finies, Hatch qui revient au repos, état des pets du monde.
--   2. Hatch3DPlan (pur) : chronologie, durées par rareté et par mode de file, éclats, coquilles, sortie du pet, cadrage, passage, file.
--   3. Hatch3D (contrôleur) dans un faux Roblox minimal (translations seules, pas de rendu) : rappels onReveal / onDone uniques, passage, « Tout passer »,
--      débordement de file, erreur -> repli 2D, pièces Coquille_haut / Coquille_bas / Eclat animées.
--   4. Données : identifiants Config.Assets.models.hatch = roblox/blender/uploaded_ids_icons_eclosion.json (eclosion).
-- Ne remplace PAS un playtest Studio (rendu, éclairage du ViewportFrame, orientation réelle des modèles). Style : pas de `+=`, pas de `continue` (lupa).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local PREFIX = "roblox/"
do
	local ok = pcall(function()
		return fs.readFile("src/ReplicatedStorage/PetAnim.lua")
	end)
	if ok then
		PREFIX = ""
	end
end
local function read(path)
	return fs.readFile(PREFIX .. path)
end
local function load(path, env)
	local opts = { debugName = path }
	if env then
		opts.environment = env
	end
	return luau.load(read(path), opts)()
end

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed = passed + 1
	else
		failed = failed + 1
		print("  ✗ " .. name)
	end
end
local function suite(name)
	print("▶ " .. name)
end
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function near(a, b, eps)
	return math.abs(a - b) <= (eps or 1e-6)
end

---------------------------------------------------------------- 1. PetAnim (pur)
local PetAnim = load("src/ReplicatedStorage/PetAnim.lua")
suite("PetAnim : rôles des pièces d'après leur nom")
local roles = {
	{ "Patte_AV__FF0000", "leg" },
	{ "Queue.001", "tail" },
	{ "Seg3", "seg" },
	{ "PatteL", "leg" },
	{ "Aile2", "wing" },
	{ "QueueBout", "tail" },
	{ "Corps__AA8844__fourrure", "body" },
	{ "Tete", "head" },
	{ "Oreilles", "ear" },
	{ "Tentaculo4", "tentacle" },
	{ "Cuello", "neck" },
	{ "FootL", "leg" },
	{ "Oeil", nil },
	{ "Nez__000000", nil },
	{ "Earth", nil },
	{ "Legende", nil },
	{ "", nil },
}
for _, c in ipairs(roles) do
	check("role(" .. c[1] .. ") = " .. tostring(c[2]), PetAnim.role(c[1]) == c[2])
end
check("role(nil) = nil (jamais d'erreur)", PetAnim.role(nil) == nil)
check("prefix(« Queue.001 ») = Queue", PetAnim.prefix("Queue.001") == "Queue")

suite("PetAnim : poses finies, bornées, neutres hors rôle")
local ROLES = { "body", "head", "neck", "tail", "seg", "ear", "wing", "tentacle", "leg", "arm" }
local STATES = { "Idle", "Walk", "Happy", "Sleep", "Hatch" }
local allFinite, maxRot, maxPos = true, 0, 0
for _, st in ipairs(STATES) do
	for _, role in ipairs(ROLES) do
		for i = 0, 120 do
			local t = i * 0.037
			local px, py, pz, rx, ry, rz = PetAnim.pose(st, role, t, { x = (i % 2 == 0) and 0.4 or -0.4, idx = i % 4, phase = i * 0.3 })
			for _, v in ipairs({ px, py, pz, rx, ry, rz }) do
				if not finite(v) then
					allFinite = false
				end
			end
			maxRot = math.max(maxRot, math.abs(rx), math.abs(ry), math.abs(rz))
			maxPos = math.max(maxPos, math.abs(px), math.abs(py), math.abs(pz))
		end
	end
end
check("toutes les poses sont des nombres finis", allFinite)
check("rotations <= 0,65 rad (" .. string.format("%.2f", maxRot) .. ")", maxRot <= 0.65)
check("déplacements <= 0,15 (" .. string.format("%.3f", maxPos) .. ")", maxPos <= 0.15)
do
	local a = { PetAnim.pose("Danse", "leg", 1.3, {}) }
	local b = { PetAnim.pose("Walk", "oeil", 1.3, {}) }
	local c = { PetAnim.pose("Idle", "head", 0 / 0, nil) }
	local zero = true
	for _, v in ipairs({ a[1], a[2], a[3], a[4], a[5], a[6], b[1], b[2], b[3], b[4], b[5], b[6] }) do
		if v ~= 0 then
			zero = false
		end
	end
	check("état ou rôle inconnu : pose neutre", zero)
	check("temps NaN : pose finie", finite(c[4]) and finite(c[5]))
end
do
	local _, py, _, rx = PetAnim.pose("Hatch", "body", PetAnim.HATCH_SECONDS + 0.01, {})
	local _, _, _, hx = PetAnim.pose("Hatch", "head", 5, {})
	local _, _, _, h0 = PetAnim.pose("Hatch", "head", 0, {})
	check("Hatch : retour exact au repos après " .. PetAnim.HATCH_SECONDS .. " s", near(py, 0) and near(rx, 0) and near(hx, 0))
	check("Hatch : tête relevée au départ (sortie d'œuf)", h0 < -0.5)
	local _, _, _, sx = PetAnim.pose("Sleep", "head", 3, {})
	check("Sleep : tête baissée", near(sx, 0.35))
	local _, _, _, l1 = PetAnim.pose("Walk", "leg", 0.1, { phase = PetAnim.phase(0.5, 0.5, 0) })
	local _, _, _, l2 = PetAnim.pose("Walk", "leg", 0.1, { phase = PetAnim.phase(-0.5, 0.5, 0) })
	check("Walk : pattes gauche / droite en opposition", l1 * l2 < 0)
	local hopMax = 0
	for i = 0, 100 do
		hopMax = math.max(hopMax, PetAnim.rootHop("Happy", i * 0.03))
	end
	check("Happy : rebond de la racine entre 0 et 0,12", hopMax > 0.05 and hopMax <= 0.12 + 1e-9 and PetAnim.rootHop("Idle", 1) == 0)
end

suite("PetAnim : état des pets du monde")
check("éclos il y a 0,3 s -> Hatch", PetAnim.worldState({ bornAgo = 0.3 }) == "Hatch")
check("éclos il y a 1,5 s -> Happy", PetAnim.worldState({ bornAgo = 1.5 }) == "Happy")
check("éclos il y a 1,5 s, en mouvement -> Happy d'abord", PetAnim.worldState({ bornAgo = 1.5, speed = 9 }) == "Happy")
check("se déplace -> Walk", PetAnim.worldState({ bornAgo = 30, speed = 3 }) == "Walk")
check("la nuit, immobile -> Sleep", PetAnim.worldState({ speed = 0.2, night = true }) == "Sleep")
check("la nuit, en mouvement -> Walk", PetAnim.worldState({ speed = 4, night = true }) == "Walk")
check("par défaut -> Idle", PetAnim.worldState({}) == "Idle" and PetAnim.worldState(nil) == "Idle")
check("respiration Bob (< 1 studs/s) ne compte pas comme marche", PetAnim.worldState({ speed = 0.9 }) == "Idle")
check("nuit : 22 h et 3 h oui, 12 h non", PetAnim.isNight(22) and PetAnim.isNight(3) and not PetAnim.isNight(12) and not PetAnim.isNight(nil))

---------------------------------------------------------------- 2. Hatch3DPlan (pur)
local Plan = load("src/ReplicatedStorage/Hatch3DPlan.lua")
suite("Hatch3DPlan : chronologie et durées")
local okOrder, okTotal, okDet, okShards = true, true, true, true
local MODES = { "normal", "fast", "burst" }
local totals = {}
for _, mode in ipairs(MODES) do
	totals[mode] = {}
	for r = 1, 10 do
		local p = Plan.plan(r, { mode = mode, seed = 42 })
		local t = p.t
		if not (t.appear <= t.shake and t.shake < t.crack and t.crack < t.split and t.split < t.reveal and t.reveal < t.card and t.reveal < t.happy) then
			okOrder = false
		end
		if p.total > Plan.MAX_TOTAL or p.total ~= t.close or t.close < t.card or t.card > Plan.MAX_TOTAL then
			okTotal = false
		end
		local q = Plan.plan(r, { mode = mode, seed = 42 })
		if q.top.side ~= p.top.side or q.shards[3].dx ~= p.shards[3].dx then
			okDet = false
		end
		if #p.shards ~= 6 then
			okShards = false
		end
		for _, s in ipairs(p.shards) do
			if not near(s.dx * s.dx + s.dz * s.dz, 1, 1e-9) or s.up <= 0 or s.dist <= 0 then
				okShards = false
			end
		end
		totals[mode][r] = p.total
	end
end
check("ordre appear <= shake < crack < split < reveal < card, toutes raretés et modes", okOrder)
check("carte puis fermeture au plus tard à " .. Plan.MAX_TOTAL .. " s (durée totale = fermeture)", okTotal)
check("déterministe (même graine -> même plan)", okDet)
check("6 éclats, directions unitaires, montée et portée positives", okShards)
do
	local inc, fastLess, burstLess = true, true, true
	for r = 1, 10 do
		if r > 1 and totals.normal[r] < totals.normal[r - 1] then
			inc = false
		end
		if totals.fast[r] >= totals.normal[r] then
			fastLess = false
		end
		if totals.burst[r] >= totals.fast[r] then
			burstLess = false
		end
	end
	check("suspense croissant avec la rareté (durée non décroissante)", inc)
	check("Divin nettement plus long que Commun (" .. string.format("%.2f / %.2f", totals.normal[10], totals.normal[1]) .. ")", totals.normal[10] > totals.normal[1] + 1)
	check("version courte plus brève que la normale, version éclair plus brève que la courte", fastLess and burstLess)
	check("version éclair : carte en moins de 1,5 s", Plan.plan(10, { mode = "burst" }).t.card < 1.5)
	-- retour Studio du 2026-12-13 : durées totales cibles (Rare ≈ 4 s, Épique 5 s, au-delà 5 à 6 s max), tremblement <= 1,5 s
	local p3, p4, p10 = Plan.plan(3), Plan.plan(4), Plan.plan(10)
	check("durée totale : Rare " .. p3.total .. " s (≈ 4), Épique " .. p4.total .. " s (≈ 5), Divin " .. p10.total .. " s (<= 6)", near(p3.total, 4, 0.01) and near(p4.total, 5, 0.01) and p10.total <= 6 and p10.total >= 5)
	local shakeOk = true
	for r = 1, 10 do
		shakeOk = shakeOk and Plan.plan(r).d.shake <= 1.5
	end
	check("tremblement de l'œuf <= 1,5 s à toutes les raretés", shakeOk)
	check("pet mis en avant : caméra stable (aucun balancement, aucun « punch »), cadrage serré, aucun effet livré au sol", p10.camera.orbit == 0 and p10.camera.punch == 0 and p10.camera.petMargin < 1.6 and p10.fx == false)
	check("halo discret seulement dès Épique ; rotation douce du pet après sa sortie", not p3.halo and p4.halo and Plan.petSpinAt(p3, p3.t.reveal) == 0 and Plan.petSpinAt(p3, p3.t.close) > 0 and Plan.petSpinAt(p3, p3.t.close) < 2 * math.pi)
	check("rareté hors bornes ramenée à 1..10", Plan.plan(0).r == 1 and Plan.plan(99).r == 10 and Plan.plan(0 / 0).r == 1)
end
do
	local okSparks = true
	for r = 1, 10 do
		okSparks = okSparks and Plan.plan(r).sparks == 0 and Plan.plan(r, { mode = "fast" }).sparks == 0
	end
	check("aucune étincelle d'interface (retour Studio : le pet seul)", okSparks)
end

suite("Hatch3DPlan : mouvements")
do
	local p = Plan.plan(7, { seed = 3 })
	local maxShake, outside = 0, true
	for i = 0, 400 do
		local t = i * 0.02
		local rx, rz, hop = Plan.shakeAt(p, t)
		if t < p.t.shake or t >= p.t.crack then
			if rx ~= 0 or rz ~= 0 or hop ~= 0 then
				outside = false
			end
		end
		maxShake = math.max(maxShake, math.abs(rx), math.abs(rz) / 1.2)
	end
	check("tremblement nul hors de sa phase", outside)
	check("tremblement borné par l'amplitude du plan", maxShake <= p.shake.amp + 1e-9 and maxShake > p.shake.amp * 0.3)
	local a1 = math.abs(select(1, Plan.shakeAt(p, p.t.shake + 0.05)))
	local early, late = 0, 0
	for i = 0, 20 do
		early = math.max(early, math.abs(select(1, Plan.shakeAt(p, p.t.shake + i * 0.01))))
		late = math.max(late, math.abs(select(1, Plan.shakeAt(p, p.t.crack - 0.21 + i * 0.01))))
	end
	check("tremblement croissant (fin > début)", late > early and a1 >= 0)
	check("apparition : œuf en l'air au départ, posé ensuite", Plan.appearY(p, 0) > 1 and Plan.appearY(p, p.d.appear) == 0 and Plan.appearY(p, 5) == 0)
	local before = { Plan.shardAt(p, 1, p.t.split - 0.01) }
	check("éclats immobiles avant la séparation", before[1] == 0 and before[2] == 0 and before[4] == 0)
	local x, y, z, a = Plan.shardAt(p, 2, p.t.split + 5)
	local s = p.shards[2]
	check("éclat : trajet complet, à la bonne distance, retombé sous son départ", a == 1 and near(math.sqrt(x * x + z * z), s.dist, 1e-6) and y < 0)
	local _, ymid = Plan.shardAt(p, 2, p.t.split + s.delay + (p.d.split + 0.35) * 0.38)
	check("éclat : monte d'abord (arc)", ymid > 0)
	local _, topY0 = Plan.topAt(p, p.t.split + 0.15)
	local _, _, _, topTr = Plan.topAt(p, p.t.split + 3)
	check("coquille du haut : s'envole puis s'efface", topY0 > 0 and topTr == 1)
	local bdy0, btr0 = Plan.bottomAt(p, p.t.reveal)
	local bdy1, btr1 = Plan.bottomAt(p, p.t.card + 3)
	check("coquille du bas : reste pendant la sortie, puis s'enfonce et s'efface", bdy0 == 0 and btr0 == 0 and bdy1 < 0 and btr1 == 1)
	local _, _, vis0 = Plan.petAt(p, p.t.reveal - 0.01)
	local dyEnd, rotEnd, vis1 = Plan.petAt(p, p.t.reveal + p.d.rise)
	check("pet : caché avant la révélation, posé et de face à la fin de la sortie", vis0 == false and vis1 == true and near(dyEnd, 0, 1e-6) and near(rotEnd, 0, 1e-6))
	check("état du pet : rien, Hatch, puis Happy", Plan.petState(p, p.t.reveal - 0.01) == nil and Plan.petState(p, p.t.reveal + 0.1) == "Hatch" and Plan.petState(p, p.t.happy + 0.01) == "Happy")
end

suite("Hatch3DPlan : cadrage, passage, file, pièces")
do
	local d3 = Plan.frameDistance(3, 40, 1.6)
	check("cadrage : distance positive, proportionnelle à la hauteur", d3 > 0 and near(Plan.frameDistance(6, 40, 1.6), 2 * d3, 1e-9))
	check("cadrage : champ plus large -> caméra plus proche", Plan.frameDistance(3, 70, 1.6) < d3)
	check("cadrage : valeurs absurdes -> défauts finis", finite(Plan.frameDistance(-1, 0 / 0, nil)))
	local p = Plan.plan(5)
	check("passer : verrou des " .. Plan.SKIP_LOCK .. " premières secondes", Plan.skipTo(p, 0.05) == 0.05)
	check("passer avant la révélation -> révélation", Plan.skipTo(p, 0.5) == p.t.reveal)
	check("passer pendant la sortie -> carte", Plan.skipTo(p, p.t.reveal + 0.05) == p.t.card)
	check("passer sur la carte -> fermer", Plan.skipTo(p, p.t.card) == "close")
	local t, n = 0.3, 0
	while t ~= "close" and n < 10 do
		t = Plan.skipTo(p, t)
		n = n + 1
	end
	check("trois passages au plus ferment l'éclosion", t == "close" and n <= 3)
	check(
		"mode de file : 0-1 normal, 2-5 courte, 6+ éclair",
		Plan.queueMode(0) == "normal"
			and Plan.queueMode(1) == "normal"
			and Plan.queueMode(2) == "fast"
			and Plan.queueMode(5) == "fast"
			and Plan.queueMode(6) == "burst"
			and Plan.queueMode(nil) == "normal"
	)
	local q = {}
	local dropped = {}
	for i = 1, 30 do
		local d = Plan.push(q, i, 24)
		for _, v in ipairs(d) do
			dropped[#dropped + 1] = v
		end
	end
	check("file plafonnée : 24 gardés, les 6 plus anciens rendus dans l'ordre", #q == 24 and #dropped == 6 and dropped[1] == 1 and dropped[6] == 6 and q[1] == 7)
	check("bouton : Continuer / Suivant (N)", Plan.continueLabel(0) == "Continuer" and Plan.continueLabel(3) == "Suivant (3)")
	local kinds = {
		{ "Coquille_haut__FFFFFF__oeuf_r3", "top" },
		{ "Coquille_bas__FFFFFF__oeuf_r3", "bottom" },
		{ "Eclat__FFFFFF__oeuf_r3.004", "shard" },
		{ "Eclat", "shard" },
		{ "Coquille__FFFFFF__oeuf_r3", "other" },
		{ "COQUILLE_HAUT", "top" },
		{ nil, "other" },
	}
	for _, k in ipairs(kinds) do
		check("partKind(" .. tostring(k[1]) .. ") = " .. k[2], Plan.partKind(k[1]) == k[2])
	end
	-- dix éclosions d'affilée (éclosion instantanée de toute la base) : temps total borné avec l'enchaînement automatique
	local total = 0
	for i = 1, 10 do
		local pending = 10 - i
		local pl = Plan.plan(5, { mode = Plan.queueMode(pending) })
		total = total + pl.total -- total = fermeture (enchaînement automatique compris)
	end
	check("10 éclosions d'affilée sans toucher : moins de 30 s (" .. string.format("%.1f", total) .. " s)", total < 30)
end

---------------------------------------------------------------- 2bis. Plancher d'animation (HatchFloor, pur, validé côté serveur)
local HF = load("src/ReplicatedStorage/HatchFloor.lua")
suite("Plancher d'animation : règle, montée, validation serveur")
check("plancher fixe : Rare (3) au départ ET au maximum (retour Studio : scène complète réservée à Rare et plus)", HF.START == 3 and HF.MAX == 3)
check("profil sans champ ou invalide -> Rare ; ancien profil à Épique (4) -> Rare", HF.sanitize(nil) == 3 and HF.sanitize("x") == 3 and HF.sanitize(0 / 0) == 3 and HF.sanitize(1) == 3 and HF.sanitize(4) == 3 and HF.sanitize(9) == 3)
check("Commun et Peu commun rapides, Rare et plus TOUJOURS en scène complète (même ancien plancher 4)", not HF.full(3, 1) and not HF.full(3, 2) and HF.full(3, 3) and HF.full(3, 10) and HF.full(4, 3))
check("plus de montée : Rare vue -> reste Rare ; rien n'est suivi par le serveur", HF.afterSeen(3, 3) == 3 and HF.afterSeen(4, 4) == 3 and HF.track({}, 1, 3, 3, 0) == false and not HF.eligible(3, 3))
-- Mécanisme générique (validation serveur conservée) : vérifié avec l'ancienne règle (MAX relevé à 4 le temps du bloc, puis remis)
local HF_MAX = HF.MAX
HF.MAX = 4
check(
	"(MAX = 4) montée : Rare vue -> Épique ; Épique vue -> reste Épique (max) ; autre rareté -> rien",
	HF.afterSeen(3, 3) == 4 and HF.afterSeen(4, 4) == 4 and HF.afterSeen(3, 5) == 3 and HF.afterSeen(3, 1) == 3
)
do
	local mw = function()
		return 1
	end
	local pend = {}
	check("envoi Commun non suivi (ne peut rien débloquer)", HF.track(pend, 1, 1, 3, 0) == false and pend[1] == nil)
	check("envoi Légendaire non suivi (pas la rareté du plancher)", HF.track(pend, 2, 5, 3, 0) == false)
	check("envoi Rare suivi avec plancher Rare", HF.track(pend, 3, 3, 3, 10) == true and pend[3] ~= nil)
	local okF, fF = HF.consume(pend, 77, 3, 20, mw)
	check("« vu » avec un hid inventé : refusé, plancher inchangé", okF == false and fF == 3)
	HF.track(pend, 4, 3, 3, 10)
	local okE, fE = HF.consume(pend, 4, 3, 10.5, mw)
	check("« vu » trop rapide (scène impossible à voir en entier) : refusé", okE == false and fE == 3)
	local okR2 = HF.consume(pend, 4, 3, 30, mw)
	check("« vu » refusé une fois : le hid est consommé (pas de nouvel essai)", okR2 == false)
	local okV, fV = HF.consume(pend, 3, 3, 12, mw)
	check("« vu » valide : plancher Rare -> Épique", okV == true and fV == 4)
	local okRe, fRe = HF.consume(pend, 3, 4, 40, mw)
	check("rejeu du même hid : refusé", okRe == false and fRe == 4)
	local p2 = {}
	HF.track(p2, 10, 3, 3, 0)
	HF.track(p2, 11, 3, 3, 0)
	HF.track(p2, 12, 3, 3, 0)
	local okA, floor = HF.consume(p2, 11, 3, 5, mw)
	local okB, fB = HF.consume(p2, 10, floor, 5, mw)
	local okC, fC = HF.consume(p2, 12, floor, 5, mw)
	check("3 Rares de suite : une seule montée (Rare -> Épique), les autres refusées", okA and floor == 4 and not okB and fB == 4 and not okC and fC == 4)
	check("plancher au maximum : plus rien n'est suivi", HF.track(p2, 13, 4, 4, 0) == false)
	local p3 = {}
	for i = 1, 20 do
		HF.track(p3, i, 3, 3, i)
	end
	local n = 0
	for _ in pairs(p3) do
		n = n + 1
	end
	check("attente plafonnée à " .. HF.PENDING_MAX .. " envois (les plus anciens oubliés)", n == HF.PENDING_MAX and p3[1] == nil and p3[20] ~= nil)
	check("entrées absurdes : jamais d'erreur", HF.consume(nil, 1, 3, 1, mw) == false and HF.track(nil, 1, 3, 3, 1) == false and HF.consume({}, 0 / 0, 3, 1, nil) == false)
	local minBurst = Plan.plan(3, { mode = "burst" }).t.card
	check("délai minimal serveur = scène la plus courte (" .. string.format("%.2f", minBurst) .. " s) < scène normale", minBurst > 0.3 and minBurst < Plan.plan(3).t.card)
end
HF.MAX = HF_MAX

---------------------------------------------------------------- 3. Hatch3D dans un faux Roblox minimal
suite("Hatch3D : contrôleur (faux Roblox minimal, translations seules)")
local V3mt
local function V3(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3mt)
end
V3mt = {
	__add = function(a, b)
		return V3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
	end,
	__sub = function(a, b)
		return V3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
	end,
	__mul = function(a, b)
		if type(a) == "number" then
			return V3(b.X * a, b.Y * a, b.Z * a)
		end
		return V3(a.X * b, a.Y * b, a.Z * b)
	end,
	__index = function(v, k)
		if k == "Magnitude" then
			return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		end
		return nil
	end,
}
local CFmt = {}
local function CF(p)
	return setmetatable({ Position = p or V3(0, 0, 0) }, CFmt)
end
CFmt.__mul = function(a, b)
	if getmetatable(b) == V3mt then
		return a.Position + b
	end
	return CF(a.Position + b.Position)
end
CFmt.__index = function(c, k)
	if k == "Rotation" then
		return CF(V3(0, 0, 0))
	elseif k == "ToObjectSpace" then
		return function(self, o)
			return CF(o.Position - self.Position)
		end
	elseif k == "Inverse" then
		return function(self)
			return CF(V3(0, 0, 0) - self.Position)
		end
	end
	return nil
end
local function anyTable()
	return setmetatable({}, {
		__index = function(t, k)
			local v = anyTable()
			rawset(t, k, v)
			return v
		end,
	})
end
local color = {
	Lerp = function(self)
		return self
	end,
}
color.__index = color
local function C3()
	return setmetatable({}, color)
end
local function signal()
	local s = { fns = {} }
	function s:Connect(fn)
		self.fns[#self.fns + 1] = fn
		local me = self
		return {
			Disconnect = function()
				for i, f in ipairs(me.fns) do
					if f == fn then
						table.remove(me.fns, i)
						break
					end
				end
			end,
		}
	end
	function s:Fire(...)
		local list = {}
		for i, f in ipairs(self.fns) do
			list[i] = f
		end
		for _, f in ipairs(list) do
			f(...)
		end
	end
	return s
end
local PARTS = { Part = true, WedgePart = true, MeshPart = true }
local GUIS = { TextButton = true }
local Inst = {}
local function newInst(class)
	local o = { __class = class, __children = {}, __props = { Name = class, Transparency = 0, Size = V3(1, 1, 1), CFrame = CF(), Enabled = true } }
	if GUIS[class] then
		o.__props.Activated = signal()
	end
	return setmetatable(o, Inst)
end
local methods = {}
Inst.__index = function(o, k)
	if methods[k] then
		return methods[k]
	end
	if k == "Position" and PARTS[o.__class] then
		return o.__props.CFrame.Position
	end
	local v = o.__props[k]
	if v == nil then
		for _, c in ipairs(o.__children) do
			if c.__props.Name == k then
				return c
			end
		end
	end
	return v
end
Inst.__newindex = function(o, k, v)
	if k == "Parent" then
		local old = o.__props.Parent
		if old then
			for i, c in ipairs(old.__children) do
				if c == o then
					table.remove(old.__children, i)
					break
				end
			end
		end
		if v then
			v.__children[#v.__children + 1] = o
		end
	end
	o.__props[k] = v
end
function methods.IsA(o, c)
	return o.__class == c or (c == "BasePart" and PARTS[o.__class] == true) or (c == "GuiObject")
end
function methods.GetChildren(o)
	local out = {}
	for i, c in ipairs(o.__children) do
		out[i] = c
	end
	return out
end
function methods.GetDescendants(o)
	local out = {}
	local function walk(n)
		for _, c in ipairs(n.__children) do
			out[#out + 1] = c
			walk(c)
		end
	end
	walk(o)
	return out
end
function methods.FindFirstChild(o, name)
	for _, c in ipairs(o.__children) do
		if c.__props.Name == name then
			return c
		end
	end
	return nil
end
function methods.Destroy(o)
	o.Parent = nil
	o.__props.Destroyed = true
end
function methods.Clone(o)
	local c = newInst(o.__class)
	for k, v in pairs(o.__props) do
		if k ~= "Parent" then
			c.__props[k] = v
		end
	end
	for _, ch in ipairs(o.__children) do
		local cc = ch:Clone()
		cc.Parent = c
	end
	return c
end
function methods.SetAttribute(o, k, v)
	o.__props["@" .. k] = v
end
function methods.GetAttribute(o, k)
	return o.__props["@" .. k]
end
local function parts(o)
	local out = {}
	for _, d in ipairs(o:GetDescendants()) do
		if PARTS[d.__class] then
			out[#out + 1] = d
		end
	end
	return out
end
function methods.GetBoundingBox(o)
	local lo, hi = nil, nil
	for _, p in ipairs(parts(o)) do
		local c, s = p.__props.CFrame.Position, p.__props.Size
		local a, b = V3(c.X - s.X / 2, c.Y - s.Y / 2, c.Z - s.Z / 2), V3(c.X + s.X / 2, c.Y + s.Y / 2, c.Z + s.Z / 2)
		lo = lo and V3(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z)) or a
		hi = hi and V3(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z)) or b
	end
	lo = lo or V3()
	hi = hi or V3()
	return CF((lo + hi) * 0.5), hi - lo
end
function methods.GetPivot(o)
	return o.__props.WorldPivot or CF()
end
function methods.GetScale(o)
	return o.__props.__scale or 1
end
function methods.ScaleTo(o, k)
	local f = k / (o.__props.__scale or 1)
	local piv = o:GetPivot().Position
	for _, p in ipairs(parts(o)) do
		p.__props.Size = p.__props.Size * f
		p.__props.CFrame = CF(piv + (p.__props.CFrame.Position - piv) * f)
	end
	o.__props.__scale = k
end
function methods.PivotTo(o, cf)
	local delta = cf.Position - o:GetPivot().Position
	for _, p in ipairs(parts(o)) do
		p.__props.CFrame = CF(p.__props.CFrame.Position + delta)
	end
	o.__props.WorldPivot = cf
end

local frames = signal()
local keys = signal()
local function fakeEnv()
	return {
		Instance = { new = newInst },
		Vector3 = { new = V3, zero = V3() },
		Vector2 = {
			new = function()
				return {}
			end,
		},
		CFrame = {
			new = function(x, y, z)
				if type(x) == "table" then
					return CF(x)
				end
				return CF(V3(x, y, z))
			end,
			Angles = function()
				return CF()
			end,
			lookAt = function(a)
				return CF(a)
			end,
		},
		Color3 = { new = C3, fromRGB = C3 },
		UDim2 = {
			new = function()
				return {}
			end,
			fromScale = function()
				return {}
			end,
			fromOffset = function()
				return {}
			end,
		},
		UDim = {
			new = function()
				return {}
			end,
		},
		ColorSequence = {
			new = function()
				return {}
			end,
		},
		NumberSequence = {
			new = function()
				return {}
			end,
		},
		NumberSequenceKeypoint = {
			new = function()
				return {}
			end,
		},
		TweenInfo = {
			new = function()
				return {}
			end,
		},
		Enum = anyTable(),
		task = { delay = function() end },
		warn = function() end,
	}
end
if not math.clamp then
	math.clamp = function(x, a, b)
		return math.max(a, math.min(b, x))
	end
end
local Hatch3D = load("src/StarterPlayerScripts/Hatch3D.lua", fakeEnv())
local fakeAnim = {
	new = function(model, opts)
		return PetAnim.new
			and {
				state = "Idle",
				t = 0,
				Play = function(self, s)
					self.state = s
				end,
				Step = function(self, dt)
					self.t = self.t + dt
				end,
				Destroy = function() end,
				root = opts and opts.root,
			}
	end,
	rootHop = PetAnim.rootHop,
}

local function eclosionModel()
	local m = newInst("Model")
	local function add(name, y)
		local p = newInst("MeshPart")
		p.Name = name
		p.Size = V3(1, 0.5, 1)
		p.CFrame = CF(V3(0, y, 0))
		p.Parent = m
		return p
	end
	add("Coquille_haut__FFFFFF__oeuf_r3", 0.8)
	add("Coquille_bas__FFFFFF__oeuf_r3", 0.3)
	for i = 1, 6 do
		add("Eclat__FFFFFF__oeuf_r3" .. (i > 1 and ("." .. i) or ""), 0.4)
	end
	return m
end

local function newWorld(opts)
	opts = opts or {}
	frames = signal()
	keys = signal()
	local RS = newInst("Folder")
	local hm = newInst("Folder")
	hm.Name = "HatchModels"
	hm.Parent = RS
	local e3 = eclosionModel()
	e3.Name = "r3"
	e3.Parent = hm
	local pg = newInst("PlayerGui")
	local log = { sounds = {}, fallback = {} }
	local H = Hatch3D.new({
		Plan = Plan,
		PetAnim = opts.badAnim and {
			new = function()
				error("boum")
			end,
			rootHop = PetAnim.rootHop,
		} or fakeAnim,
		playerGui = pg,
		RS = RS,
		RunService = { RenderStepped = frames },
		UserInputService = { InputBegan = keys },
		TweenService = {
			Create = function()
				return { Play = function() end }
			end,
		},
		sound = function(ev, item)
			log.sounds[#log.sounds + 1] = ev .. ":" .. item.name
		end,
		fallback = function(item)
			log.fallback[#log.fallback + 1] = item.name
		end,
	})
	return H, pg, log
end
local function mkItem(name, r, counter)
	counter.seen = counter.seen or {}
	return {
		onSeen = function()
			counter.seen[name] = (counter.seen[name] or 0) + 1
		end,
		name = name,
		r = r,
		petIdx = 1,
		rarityText = "R" .. r,
		sub = "+1/s",
		onReveal = function()
			counter.rev[name] = (counter.rev[name] or 0) + 1
		end,
		onDone = function()
			counter.done[name] = (counter.done[name] or 0) + 1
		end,
	}
end
local function run(seconds)
	local n = math.floor(seconds / 0.05)
	for _ = 1, n do
		frames:Fire(0.05)
	end
end
local function find(pg, name)
	local g = pg:FindFirstChild("Hatch3D")
	if not g then
		return nil
	end
	for _, d in ipairs(g:GetDescendants()) do
		if d.__props.Name == name then
			return d
		end
	end
	return nil
end

do -- une éclosion de bout en bout
	local cnt = { rev = {}, done = {} }
	local H, pg, log = newWorld()
	local okQ = H.enqueue(mkItem("A", 3, cnt))
	check("enqueue accepte l'élément et ouvre la scène", okQ == true and H.busy() and pg:FindFirstChild("Hatch3D").Enabled == true)
	local p = Plan.plan(3)
	local egg = find(pg, "r3")
	local top, shard = nil, nil
	for _, d in ipairs(egg and egg:GetDescendants() or {}) do
		if Plan.partKind(d.Name) == "top" then
			top = d
		elseif Plan.partKind(d.Name) == "shard" then
			shard = d
		end
	end
	check("l'œuf publié (HatchModels.r3) est cloné dans la scène, pas le repli", egg ~= nil and top ~= nil and shard ~= nil)
	check("éclats invisibles avant la séparation", shard and shard.Transparency == 1)
	run(p.t.split - 0.15)
	local topY0 = top and top.Position.Y or 0 -- œuf posé, tremblement fini
	check("rien de révélé avant la séparation", cnt.rev.A == nil)
	run(0.5)
	check("révélation : onReveal appelé une fois, onDone pas encore", cnt.rev.A == 1 and cnt.done.A == nil)
	check("coquille du haut montée après la séparation", top and top.Position.Y > topY0)
	check("sons : tremblement puis fissure puis révélation, une fois chacun", table.concat(log.sounds, ",") == "shake:A,crack:A,reveal:A")
	check("pet de repli cloné dans la scène (pas de PetModels)", find(pg, "PetRepli") ~= nil)
	run(p.total + 20)
	check("scène jouée jusqu'à la carte sans passer : onSeen une fois", cnt.seen.A == 1)
	check("bouton « Passer » caché sur la carte", find(pg, "Passer").Visible == false)
	check("fermeture seule à la durée totale (retour Studio) : onDone une fois, scène fermée et vidée", cnt.done.A == 1 and cnt.rev.A == 1 and not H.busy() and pg:FindFirstChild("Hatch3D").Enabled == false and find(pg, "r3") == nil)
	find(pg, "Continuer").Activated:Fire()
	check("Continuer après la fermeture : sans effet", cnt.done.A == 1)
	H.destroy()
	check("destroy après coup : aucun rappel en double", cnt.done.A == 1 and cnt.rev.A == 1)
end

do -- éclosions multiples, passage, « Tout passer », débordement
	local cnt = { rev = {}, done = {} }
	local H, pg = newWorld()
	H.enqueue(mkItem("A", 1, cnt))
	H.enqueue(mkItem("B", 2, cnt))
	H.enqueue(mkItem("C", 9, cnt))
	check("file : 2 en attente derrière la première", H.pending() == 2)
	run(0.3)
	find(pg, "Fond").Activated:Fire() -- passe vers la révélation
	check("tap : révélation immédiate", cnt.rev.A == 1)
	check("bouton « Passer » visible pendant l'animation", find(pg, "Passer").Visible == true)
	find(pg, "Fond").Activated:Fire() -- vers la carte
	check("deuxième tap : carte avec « Suivant (2) » et « Tout passer »", find(pg, "Continuer").Text == "Suivant (2)" and find(pg, "ToutPasser").Visible == true)
	find(pg, "Fond").Activated:Fire() -- ferme
	check("troisième tap : A terminée, B commence", cnt.done.A == 1 and H.busy() and H.pending() == 1)
	keys:Fire({ KeyCode = Enum and Enum.KeyCode and Enum.KeyCode.Space or "space" })
	find(pg, "ToutPasser").Activated:Fire()
	check("Tout passer : B et C révélés une fois, C résumée sur la carte", cnt.rev.B == 1 and cnt.rev.C == 1 and cnt.done.C == 1 and H.pending() == 0)
	check("résumé « Et aussi » sur la carte", string.find(find(pg, "Aussi").Text, "C", 1, true) ~= nil)
	find(pg, "Continuer").Activated:Fire()
	check("passée (tap, Tout passer) ou résumée : jamais comptée comme vue", cnt.seen.A == nil and cnt.seen.B == nil and cnt.seen.C == nil)
	check("fin de file : tout terminé une seule fois, scène fermée", cnt.done.A == 1 and cnt.done.B == 1 and cnt.done.C == 1 and not H.busy())
	-- débordement : 1 en cours + 30 demandés -> 24 gardés, 6 résumés sans animation
	local c2 = { rev = {}, done = {} }
	H.enqueue(mkItem("X0", 2, c2))
	for i = 1, 30 do
		H.enqueue(mkItem("X" .. i, 2, c2))
	end
	check("débordement : 24 en attente, les 6 plus anciens rendus tout de suite", H.pending() == 24 and c2.done.X1 == 1 and c2.done.X6 == 1 and c2.done.X7 == nil)
	run(4) -- la première (mode éclair : 30 en attente au démarrage = mode normal, elle a démarré seule) atteint sa carte
	local guard = 0
	while H.busy() and guard < 400 do
		find(pg, "Fond").Activated:Fire()
		run(0.05)
		guard = guard + 1
	end
	local all = true
	for i = 0, 30 do
		if c2.rev["X" .. i] ~= 1 or c2.done["X" .. i] ~= 1 then
			all = false
		end
	end
	check("31 éclosions : chacune révélée et terminée exactement une fois", all and not H.busy())
	H.destroy()
end

do -- bouton « Passer » ; une éclosion en attente jouée jusqu'au bout compte comme vue
	local cnt = { rev = {}, done = {} }
	local H, pg = newWorld()
	H.enqueue(mkItem("P", 3, cnt))
	H.enqueue(mkItem("Q", 3, cnt))
	run(0.3)
	find(pg, "Passer").Activated:Fire()
	check("bouton Passer : révélation immédiate", cnt.rev.P == 1)
	run(10)
	check("P passée : pas de onSeen", cnt.seen.P == nil)
	find(pg, "Continuer").Activated:Fire()
	run(10)
	check("Q jouée sans passer : onSeen une fois", cnt.seen.Q == 1 and cnt.rev.Q == 1)
	find(pg, "Continuer").Activated:Fire()
	check("fin : P et Q terminées une fois", cnt.done.P == 1 and cnt.done.Q == 1 and not H.busy())
	H.destroy()
end

do -- erreur pendant la construction : repli 2D pour tout le reste, 3D coupée
	local cnt = { rev = {}, done = {} }
	local H, pg, log = newWorld({ badAnim = true })
	local ok1 = H.enqueue(mkItem("E1", 4, cnt))
	H.enqueue(mkItem("E2", 4, cnt))
	check("erreur à la construction : l'élément part au repli 2D, rien de perdu", log.fallback[1] == "E1" and not H.busy())
	check("3D coupée pour la session : enqueue refuse ensuite", H.enabled() == false and H.enqueue(mkItem("E3", 4, cnt)) == false)
	check("scène masquée après l'erreur", pg:FindFirstChild("Hatch3D") == nil or pg:FindFirstChild("Hatch3D").Enabled == false)
	check("premier enqueue accepté (la 3D était active)", ok1 == true)
	H.destroy()
end

---------------------------------------------------------------- 4. Données
suite("Données : identifiants des œufs d'éclosion")
do
	local cfg = read("src/ReplicatedStorage/Config.lua")
	local line = string.match(cfg, "hatch = ({%s*r1 = [^}]*})")
	local json = read("blender/uploaded_ids_icons_eclosion.json")
	local okIds, n = line ~= nil, 0
	for r = 1, 10 do
		local cid = line and string.match(line, "r" .. r .. " = (%d+)")
		local jid = string.match(json, '"oeuf_r' .. r .. '_eclosion"%s*:%s*{%s*"id"%s*:%s*"(%d+)"')
		if cid == nil or cid ~= jid then
			okIds = false
		else
			n = n + 1
		end
	end
	check("Config.Assets.models.hatch r1..r10 = uploaded_ids_icons_eclosion.json (" .. n .. "/10)", okIds and n == 10)
	check("Config.HATCH_3D déclaré", string.find(cfg, "Config.HATCH_3D = {", 1, true) ~= nil)
	local main = read("src/ServerScriptService/Main.server.lua")
	local data = read("src/ServerScriptService/Data.lua")
	check(
		"profil : champ hf par défaut et assaini (migration sans changement de version)",
		string.find(data, "hf = HatchFloor.START", 1, true) ~= nil and string.find(data, "d.hf = HatchFloor.sanitize(saved.hf)", 1, true) ~= nil
	)
	check(
		"serveur : envoi numéroté (hid), suivi HatchFloor.track, action hatchSeen validée par HatchFloor.consume",
		string.find(main, "hid = s.hatchSeq", 1, true) ~= nil
			and string.find(main, "HatchFloor.track(s.hatchPend", 1, true) ~= nil
			and string.find(main, "function actions.hatchSeen", 1, true) ~= nil
			and string.find(main, "HF.consume(s.hatchPend", 1, true) ~= nil
	)
	check("serveur : groupe « hatch » chargé et publié", string.find(main, 'assets.loadGroup("hatch")', 1, true) ~= nil and string.find(main, "Builder.exportHatch(assets)", 1, true) ~= nil)
end

print(string.format("Éclosion 3D : %d réussis, %d échoués", passed, failed))
if failed > 0 then
	process.exit(1)
end
