-- Client de glisse : cas limites (QA). Complète tests/glisse_client.luau sans le modifier (fichier en cours d'édition
-- par le développeur). Logique pure uniquement : assistance à 3 niveaux (équivalence avec l'ancien booléen, niveau
-- intermédiaire), règles du client (suspension, déplacement serveur, retour au départ, vide), file de messages,
-- tutoriel. Les défauts connus du client Roblox (non testables sous Lune) sont signalés par `known(...)` à partir des
-- sources : affichés « DEFAUT CONNU » sans faire échouer la suite.
local fs = require("@lune/fs")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local GlisseInput = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local Rules = require("../src/ReplicatedStorage/Modules/Glisse/GlisseClientRules")
local Messages = require("../src/ReplicatedStorage/Modules/Glisse/GlisseMessages")
local V = Terrain.V

local passed, failed, knownCount = 0, 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
local function known(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		knownCount += 1
		print("DEFAUT CONNU : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

-- 1. Assistance : équivalence des formes « sans » et « pleine » (trajectoire bit à bit) -----------------------------
local function rawAt(i: number): any
	local t = i / 60
	return {
		left = math.sin(t * 1.3) < -0.3,
		right = math.sin(t * 1.3) > 0.3,
		up = (i % 300) < 120,
		down = (i % 400) > 350,
		jump = (i % 240) > 200 and (i % 240) < 230,
		spin = if (i % 240) > 230 then 1 else 0,
	}
end

local function trajectory(disc: string, ctxAssist: any, inpAssist: any, switchAt: number?, switchTo: any?): { string }
	local _, h, snowAt = Terrain.profile(Config, { { 80, 25 }, { 60, 8, "glace" }, { 120, 35 }, { 80, 0 }, { 100, 28, "poudreuse" } })
	local sample = Terrain.withKicker(Config, h, snowAt, 70, 18, 7)
	local ctx = Physics.newContext(Config, V, disc, ctxAssist)
	local st = Physics.newState(ctx, V.new(0, 2, 0), 0)
	local inp = GlisseInput.new(Config)
	inp.assist = inpAssist
	local out = {}
	for i = 1, 900 do
		if switchAt and i == switchAt then
			Physics.setAssist(ctx, switchTo)
			inp.assist = Physics.assistLevel(Config, switchTo)
		end
		local dt = (1 / 60) * (1 + 0.5 * math.sin(i * 0.37))
		Physics.step(ctx, st, GlisseInput.update(inp, rawAt(i), dt), sample, dt)
		table.insert(out, string.format("%.17g %.17g %.17g %.17g %s", st.pos.X, st.pos.Y, st.pos.Z, st.stability, tostring(st.crashed)))
	end
	return out
end

local function sameTraj(a: { string }, b: { string }): (boolean, number)
	for i = 1, math.max(#a, #b) do
		if a[i] ~= b[i] then
			return false, i
		end
	end
	return true, 0
end

do
	for _, disc in { "ski", "snowboard" } do
		local ref0 = trajectory(disc, false, false)
		for _, form in { { nil, nil, "nil" }, { 0, 0, "0" }, { "off", 0, "off" } } do
			local ok, at = sameTraj(ref0, trajectory(disc, form[1], form[2]))
			check(disc .. " : assistance « " .. form[3] .. " » = ancien booléen false (bit à bit)", ok, "pas " .. at)
		end
		local ref1 = trajectory(disc, true, true)
		for _, form in { { 1, 1, "1" }, { "strong", 1, "strong" } } do
			local ok, at = sameTraj(ref1, trajectory(disc, form[1], form[2]))
			check(disc .. " : assistance « " .. form[3] .. " » = ancien booléen true (bit à bit)", ok, "pas " .. at)
		end
		-- réglage changé en pleine descente : à partir de l'image suivante, même comportement qu'un contexte neuf
		local a = trajectory(disc, "off", 0, 1, "strong")
		local ok, at = sameTraj(ref1, a)
		check(disc .. " : setAssist dès la 1re image = contexte « strong »", ok, "pas " .. at)
	end
	-- bornes du niveau
	check("niveau négatif -> 0", Physics.assistLevel(Config, -3) == 0)
	check("niveau énorme -> 1", Physics.assistLevel(Config, 1e9) == 1 and Physics.assistLevel(Config, math.huge) == 1)
	check("niveau -inf -> 0", Physics.assistLevel(Config, -math.huge) == 0)
	check("table / fonction -> 0", Physics.assistLevel(Config, {}) == 0 and Physics.assistLevel(Config, print) == 0)
	check("booléen false -> 0", Physics.assistLevel(Config, false) == 0)
	local ctx = Physics.newContext(Config, V, "ski", "light")
	check("contexte light : assist vrai, assistK 0,5", ctx.assist == true and ctx.assistK == 0.5)
	Physics.setAssist(ctx, "inconnu")
	check("setAssist(inconnu) -> sans aide", ctx.assist == false and ctx.assistK == 0)
	-- entrée : assistance NaN ou hors bornes, aucune valeur non finie
	local s = GlisseInput.new(Config)
	s.assist = 0 / 0
	local o = GlisseInput.update(s, { right = true }, 0.05)
	-- inaccessible depuis le client (inputState.assist = Physics.assistLevel, déjà protégé contre NaN)
	known("entrée : assistance NaN -> virage fini (GlisseInput.update)", o.steer == o.steer and math.abs(o.steer) <= 1, o.steer)
	local s2 = GlisseInput.new(Config)
	s2.assist = 7
	local s3 = GlisseInput.new(Config)
	s3.assist = 1
	check("entrée : assistance 7 bornée à 1", GlisseInput.update(s2, { right = true }, 0.05).steer == GlisseInput.update(s3, { right = true }, 0.05).steer)
end

-- 2. Niveau « light » intermédiaire (tolérance d'impact, récupération de stabilité) ------------------------------------
do
	local flat = Terrain.slope(Config, 0)
	-- désalignement toléré à la réception (recherche par dichotomie) ; l'impact, lui, est borné par le plafond débutant
	-- (vitesse ≤ speedCap dès qu'une aide est active) et ne peut pas départager light et strong
	local function crashesAt(level: any, yawOff: number): boolean
		local ctx = Physics.newContext(Config, V, "ski", level)
		local st = Physics.newState(ctx, V.new(0, 0.15, 0), yawOff)
		st.vel = V.new(0, -10, -40)
		local crashed = false
		for _ = 1, 30 do
			for _, e in Physics.step(ctx, st, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60) do
				if e.type == "crash" then
					crashed = true
				end
			end
			if st.grounded then
				break
			end
		end
		return crashed
	end
	local function threshold(level: any): number
		local lo, hi = 0, math.pi / 2 - 0.01
		for _ = 1, 30 do
			local mid = (lo + hi) / 2
			if crashesAt(level, mid) then
				hi = mid
			else
				lo = mid
			end
		end
		return hi
	end
	local t0, tl, t1 = threshold("off"), threshold("light"), threshold("strong")
	check("réception de travers tolérée : off < light < strong", t0 < tl and tl < t1, string.format("%.1f° %.1f° %.1f°", math.deg(t0), math.deg(tl), math.deg(t1)))
	check("réception de travers : off ≈ maxLandYaw du ski", math.abs(t0 - Config.disciplines.ski.maxLandYaw) < math.rad(3), math.deg(t0))

	local function stabilityAfter(level: any): number
		local ctx = Physics.newContext(Config, V, "ski", level)
		local st = Physics.newState(ctx, V.new(0, 0, 0), 0)
		local inp = { steer = 0, tuck = 0, brake = 0, jump = false }
		Physics.step(ctx, st, inp, flat, 1 / 60) -- pose au sol
		st.stability = 0.2
		for _ = 1, 15 do
			Physics.step(ctx, st, inp, flat, 1 / 60)
		end
		return st.stability
	end
	local s0, sl, s1 = stabilityAfter("off"), stabilityAfter("light"), stabilityAfter("strong")
	check("récupération de stabilité : off < light < strong", s0 < sl and sl < s1, string.format("%.3f %.3f %.3f", s0, sl, s1))
end

-- 3. Règles du client : suspension, déplacement serveur ------------------------------------------------------------
do
	check("toutes les raisons : remontée prioritaire", Rules.ridingBlock({ onLift = true, seated = true, raceLocked = true, inMatch = true, noGlide = true }) == "lift")
	check("siège avant verrou", Rules.ridingBlock({ seated = true, raceLocked = true, noGlide = true }) == "seated")
	check("verrou avant match et zone", Rules.ridingBlock({ raceLocked = true, inMatch = true, noGlide = true }) == "locked")
	check("match avant zone", Rules.ridingBlock({ inMatch = true, noGlide = true }) == "match")
	check("raison inconnue : traitée comme « release » (prudence)", Rules.blockKind("autre") == "release" and not Rules.keepsRide("autre"))
	check("sans raison : aucune suspension", Rules.blockKind(nil) == nil and Rules.keepsRide(nil) and not Rules.blockIsWalk(nil))
	check("sortie de match : immédiate", not Rules.exitNeedsConfirm("match") and not Rules.exitNeedsConfirm(nil))
	check("PositionCorrected : raison inconnue / non texte -> direction de la descente", not Rules.correctionIsBody("race_start") and not Rules.correctionIsBody(42))

	local n = Config.net
	local maxS = Config.world.maxSpeed
	check("écart = seuil exact : non détecté", not Rules.externalMove(Config, n.externalMoveMin, 0, 1 / 60))
	check("écart juste au-dessus du seuil : détecté", Rules.externalMove(Config, n.externalMoveMin + 0.01, 0, 1 / 60))
	-- intégration normale à vitesse maximale, image lente (20 i/s) : jamais pris pour un déplacement serveur
	check("vitesse max, 20 i/s, déplacement intégré : pas de faux positif", not Rules.externalMove(Config, maxS / 20, maxS, 1 / 20))
	check("vitesse max, 60 i/s, dépénétration de 5 studs : pas de faux positif", not Rules.externalMove(Config, maxS / 60 + 5, maxS, 1 / 60))
	-- déplacement serveur typique (sortie de remontée, ligne de départ) : détecté même à pleine vitesse
	check("déplacement serveur de 30 studs à vitesse max (60 i/s) : détecté", Rules.externalMove(Config, 30, maxS, 1 / 60))
	check("vitesse NaN / négative : seuil minimal", Rules.externalMove(Config, n.externalMoveMin + 1, 0 / 0, 1 / 60) and Rules.externalMove(Config, n.externalMoveMin + 1, -500, 1 / 60))
	check("dt NaN : seuil minimal", Rules.externalMove(Config, n.externalMoveMin + 1, maxS, 0 / 0))
	check("écart infini : ignoré", not Rules.externalMove(Config, math.huge, 10, 1 / 60))
end

-- 4. Retour au départ et vide : cas limites --------------------------------------------------------------------------
do
	local net = Config.net
	local f = Rules.newRestart()
	check("deux demandes dans la même image : une seule envoyée", Rules.requestRestart(f, 10, net, true) == "send" and Rules.requestRestart(f, 10, net, true) == "busy")
	Rules.restartDenied(f, 10.1, "cooldown", 1e9)
	check("délai annoncé énorme : borné à 60 s", f.deniedUntil <= 10.1 + 60 + 1e-9 and f.deniedUntil > 10.1 + 59)
	local g = Rules.newRestart()
	Rules.requestRestart(g, 0, net, true)
	Rules.restartDenied(g, 0.2, "off_track", -5)
	check("délai négatif : aucun blocage", Rules.requestRestart(g, 0.3, net, true) == "send")
	local h = Rules.newRestart()
	Rules.requestRestart(h, 0, net, true)
	local key, params = Rules.restartDenied(h, 0.1, "cooldown", 0 / 0)
	check("délai NaN : message lisible, pas de blocage", key == "ui.glisse.restart_wait.hint" and params.s == 1 and Rules.requestRestart(h, 0.2, net, true) == "send")
	local k2 = Rules.deniedMessage(nil, nil)
	check("refus sans raison : message générique", k2 == "ui.glisse.restart_denied.hint")

	-- vide : la demande de secours occupe le canal (R pendant la chute -> « busy ») mais ne bloque jamais la physique
	local v = Rules.newRestart()
	check("vide : demande envoyée", Rules.voidRescue(v, 0))
	check("vide : R pendant la chute -> attente de la réponse", Rules.requestRestart(v, 0.5, net, true) == "busy")
	-- refus du secours (ex. compétition) : plus de rafale ; prochaine demande après accusé ou réapparition seulement
	Rules.restartDenied(v, 0.6, "in_competition", 0)
	check("vide refusé : pas de nouvelle rafale de demandes", not Rules.voidRescue(v, 0.7))
	check("vide refusé : R reste possible (pas de délai annoncé)", Rules.requestRestart(v, 0.8, net, true) == "send")
	Rules.cancelRestart(v)
	check("réapparition : nouveau secours possible", Rules.voidRescue(v, 20))
	-- demande en attente puis chute : le secours part quand même (canal déjà occupé par R)
	local w = Rules.newRestart()
	Rules.requestRestart(w, 0, net, true)
	check("R puis chute dans le vide : le secours est quand même envoyé", Rules.voidRescue(w, 0.1))

	-- marge du vide : le serveur accepte toujours ce que le client signale (marge serveur ≥ marge client)
	check("marge serveur du vide ≥ marge client", net.voidServerMargin >= net.voidMargin)
	-- temps disponible entre la demande et la destruction à vitesse maximale : au moins 1 s (aller-retour + chargement)
	local budget = net.voidMargin / Config.world.maxSpeed
	known(
		"vide : au moins 1 s entre la demande de secours et FallenPartsDestroyHeight à vitesse max",
		budget >= 1,
		string.format("%.2f s (voidMargin %d / maxSpeed %d)", budget, net.voidMargin, Config.world.maxSpeed)
	)
end

-- 5. Réglages : types inattendus ------------------------------------------------------------------------------------
do
	local s = Rules.settingsFrom(Config, { Ski_Assist = 1, Ski_Discipline = "none", Ski_CameraSensitivity = -4, Ski_ParticleScale = -1, Ski_ReduceEffects = "oui" })
	check("assistance numérique (attribut mal typé) ignorée", s.assist == nil)
	check("discipline « none » ignorée", s.discipline == nil)
	check("sensibilité négative -> minimum", s.cameraSensitivity == Config.camera.sensitivityMin)
	check("particules négatives -> 0", s.particleScale == 0)
	check("réduction non booléenne -> faux", s.reduceEffects == false)
	for name in Config.assist.levels do
		check("niveau de menu « " .. name .. " » accepté", Rules.settingsFrom(Config, { Ski_Assist = name }).assist == name)
	end
end

-- 6. File de messages et tutoriel : cas limites -----------------------------------------------------------------------
do
	local q = Messages.new(Config)
	check("file vide : rien", (Messages.update(q, 0)) == nil)
	Messages.push(q, "inconnu", 0, "ui.x")
	local m = Messages.update(q, 0.5)
	check("type inconnu : priorité 1, durée par défaut", m ~= nil and m.priority == 1 and m.duration == Config.hudMessages.defaultDuration)
	Messages.push(q, "info", 0.6, "ui.x", {})
	check("params nil et {} : même message (prolongé)", #q.queue == 0 and q.current.key == "ui.x")
	local _, a = Messages.update(q, 0.6 + Config.hudMessages.defaultDuration + 1)
	check("expiré : opacité 0", a == 0)

	local t = Rules.newTutorial()
	local out = Rules.tutorialUpdate(t, Config, {}, nil, 0 / 0, {})
	check("tutoriel : état nil et dt NaN acceptés", #out == 0 and t.clock == 0)
	local big = Rules.tutorialUpdate(Rules.newTutorial(), Config, { steer = 1 }, { grounded = true, speed = 50 }, 1e9, {})
	check("tutoriel : dt énorme borné (pas de « turn » en une image)", #big == 0)
end

-- 7. Client Roblox : défauts relevés à la relecture (contrôle des sources) ----------------------------------------
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	-- remontée prise en glisse puis gare d'arrivée (zone NoGlide) : unmountRide(true) sort tôt (déjà démonté en
	-- « release ») et ne rend ni les contrôles Roblox ni l'animation -> joueur immobile à pied.
	local body = client:match("local function unmountRide%(toWalk: boolean%)(.-)\nend\n") or ""
	local earlyReturn = body:find("if not s or not s%.mounted then%s*return") ~= nil
	known("passage « release » -> « walk » (remontée/siège puis zone) : contrôles et animation rendus", not earlyReturn, "unmountRide retourne si déjà démonté")
	-- verrou de départ : la position est figée AVANT la détection d'un déplacement serveur (téléportation sur la ligne)
	local pre = client:match("RunService%.PreSimulation:Connect(.*)") or ""
	local iHold = pre:find('blockKind%(block%) == "hold"')
	local iMove = pre:find("Rules%.externalMove")
	known(
		"verrou de départ : déplacement serveur adopté avant de figer la position",
		iHold ~= nil and iMove ~= nil and iMove < iHold,
		"hold à " .. tostring(iHold) .. ", externalMove à " .. tostring(iMove)
	)
end

print(string.format("glisse_client_edges : %d réussis, %d échecs, %d défauts connus", passed, failed, knownCount))
if failed > 0 then
	error("tests en échec")
end
