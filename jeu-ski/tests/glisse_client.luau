-- Client de glisse, logique pure : réglages (attributs Ski_*), suspension (remontée, zone, match), déplacement serveur,
-- cycle du retour au départ (refus motivé, délai, vide), tutoriel, file de messages du HUD, mixage audio, assistance
-- à trois niveaux dans la physique. Aucune API Roblox ici : le câblage est contrôlé par lecture des sources.
local fs = require("@lune/fs")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local GlisseInput = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local Rules = require("../src/ReplicatedStorage/Modules/Glisse/GlisseClientRules")
local Messages = require("../src/ReplicatedStorage/Modules/Glisse/GlisseMessages")
local Mix = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAudioMix")
local V = Terrain.V

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

-- 1. Réglages ------------------------------------------------------------------------------------------------------
do
	local s = Rules.settingsFrom(Config, {
		Ski_Discipline = "snowboard",
		Ski_Assist = "strong",
		Ski_CameraSensitivity = 5,
		Ski_ReduceCameraMotion = true,
		Ski_ReduceEffects = true,
		Ski_ParticleScale = 0.24,
	})
	check("réglages : discipline lue", s.discipline == "snowboard")
	check("réglages : assistance lue", s.assist == "strong")
	check("réglages : sensibilité bornée", s.cameraSensitivity == Config.camera.sensitivityMax)
	check("réglages : caméra réduite", s.reduceCamera == true)
	check("réglages : particules", math.abs(s.particleScale - 0.24) < 1e-9)
	local bad = Rules.settingsFrom(Config, { Ski_Discipline = "luge", Ski_Assist = "max", Ski_CameraSensitivity = 0 / 0, Ski_ParticleScale = math.huge })
	check("réglages invalides : discipline ignorée", bad.discipline == nil)
	check("réglages invalides : assistance ignorée", bad.assist == nil)
	check("réglages invalides : sensibilité neutre", bad.cameraSensitivity == 1)
	check("réglages invalides : particules pleines", bad.particleScale == 1)
	check("réglages absents : table vide acceptée", Rules.settingsFrom(Config, nil).cameraSensitivity == 1)
	check("réduction sans échelle : 0,3", Rules.settingsFrom(Config, { Ski_ReduceEffects = true }).particleScale == 0.3)
end

-- 2. Assistance à trois niveaux (physique) ----------------------------------------------------------------------------
do
	check("niveau off = 0", Physics.assistLevel(Config, "off") == 0)
	check("niveau light = 0,5", Physics.assistLevel(Config, "light") == 0.5)
	check("niveau strong = 1", Physics.assistLevel(Config, "strong") == 1)
	check("booléen true = 1 (compatibilité)", Physics.assistLevel(Config, true) == 1)
	check("inconnu = 0", Physics.assistLevel(Config, "turbo") == 0 and Physics.assistLevel(Config, 0 / 0) == 0)
	-- plafond de vitesse interpolé : off > light > strong
	local function capAt(level: any): number
		local ctx = Physics.newContext(Config, V, "ski", level)
		local slope = Terrain.slope(Config, 30)
		local st = Physics.newState(ctx, V.new(0, 0, 0), 0)
		st.vel = V.new(0, 0, -110)
		st.speed = 110
		Physics.step(ctx, st, { steer = 0, tuck = 0, brake = 0, jump = false }, slope, 1 / 60)
		return st.vel.Magnitude
	end
	local off, light, strong = capAt("off"), capAt("light"), capAt("strong")
	check("plafond : strong au plafond débutant", strong <= Config.assist.speedCap + 1e-3, strong)
	check("plafond : light = plafond débutant entier (équité en course)", light <= Config.assist.speedCap + 1e-3 and off > light + 1, light)
	local ctx = Physics.newContext(Config, V, "ski", "off")
	Physics.setAssist(ctx, "strong")
	check("setAssist : niveau changé en cours de descente", ctx.assistK == 1 and ctx.assist == true)
	-- virages clavier : rampe intermédiaire en « light »
	local function rampAfter(assist: any): number
		local s = GlisseInput.new(Config)
		s.assist = assist
		local out = GlisseInput.update(s, { right = true }, 0.1)
		return out.steer
	end
	local r0, r5, r1 = rampAfter(false), rampAfter(0.5), rampAfter(1)
	check("rampe clavier : light entre off et strong", r5 < r0 and r5 > r1, string.format("%.3f %.3f %.3f", r0, r5, r1))
end

-- 3. Suspension et déplacement serveur ---------------------------------------------------------------------------------
do
	check("remontée : suspension dure", Rules.ridingBlock({ onLift = true, noGlide = true }) == "lift")
	check("siège : suspension dure", Rules.ridingBlock({ seated = true }) == "seated")
	check("match : à pied", Rules.ridingBlock({ inMatch = true }) == "match" and Rules.blockIsWalk("match"))
	check("zone sans glisse : à pied", Rules.ridingBlock({ noGlide = true }) == "zone" and Rules.blockIsWalk("zone"))
	check("remontée : pas « à pied »", not Rules.blockIsWalk("lift"))
	check("libre : rien", Rules.ridingBlock({}) == nil)
	-- un seul mécanisme de pause : release (remontée, siège), hold (verrou de départ), walk (zone, match)
	check("verrou de départ : hold", Rules.ridingBlock({ raceLocked = true }) == "locked" and Rules.blockKind("locked") == "hold")
	check("remontée prioritaire sur le verrou", Rules.ridingBlock({ raceLocked = true, onLift = true }) == "lift")
	check("hold garde la glisse installée", Rules.keepsRide("locked") and Rules.keepsRide(nil))
	check("release / walk retirent la glisse", not Rules.keepsRide("lift") and not Rules.keepsRide("zone"))
	check("sortie de zone : confirmée ; sortie de verrou : immédiate", Rules.exitNeedsConfirm("zone") and not Rules.exitNeedsConfirm("locked") and not Rules.exitNeedsConfirm("lift"))
	check("recalage AntiExploit et retour au départ : CFrame du corps", Rules.correctionIsBody("speed") and Rules.correctionIsBody("glisse_restart") and Rules.correctionIsBody(nil))
	check("placement serveur (course, apparition) : direction de la descente", not Rules.correctionIsBody("server") and not Rules.correctionIsBody("lift_exit"))
	check("déplacement serveur détecté (50 studs)", Rules.externalMove(Config, 50, 30, 1 / 60))
	check("intégration normale non détectée (2 studs)", not Rules.externalMove(Config, 2, 120, 1 / 60))
	check("vitesse énorme : seuil élargi", not Rules.externalMove(Config, 40, 1000, 1 / 60))
	check("écart NaN : ignoré", not Rules.externalMove(Config, 0 / 0, 10, 1 / 60))
end

-- 4. Retour au départ ---------------------------------------------------------------------------------------------
do
	local net = Config.net
	local f = Rules.newRestart()
	check("sans socle : replacement local", Rules.requestRestart(f, 0, net, false) == "local")
	check("première demande : envoi", Rules.requestRestart(f, 0, net, true) == "send")
	check("demande en cours : attente", Rules.requestRestart(f, 1, net, true) == "busy")
	check("sans réponse après le délai : renvoi possible", Rules.requestRestart(f, net.restartAckTimeout + 0.1, net, true) == "send")
	local key, params = Rules.restartDenied(f, 4, "cooldown", 3.2)
	check("refus délai : message « patiente »", key == "ui.glisse.restart_wait.hint" and params.s == 4, key)
	local r, wait = Rules.requestRestart(f, 5, net, true)
	check("pendant le délai annoncé : pas de renvoi, secondes restantes", r == "cooldown" and wait == 3, tostring(r) .. " " .. tostring(wait))
	check("après le délai : envoi", Rules.requestRestart(f, 7.3, net, true) == "send")
	check("refus remontée : message dédié", (Rules.deniedMessage("on_lift", 0)) == "ui.glisse.restart_lift.hint")
	check("refus compétition : message dédié", (Rules.deniedMessage("in_competition", 0)) == "ui.glisse.restart_competition.hint")
	check("refus inconnu : message générique", (Rules.deniedMessage("???", nil)) == "ui.glisse.restart_denied.hint")
	local _, p2 = Rules.restartDenied(Rules.newRestart(), 0, "cooldown", math.huge)
	check("délai infini : borné et message lisible", p2.s == 1)
	-- vide : une seule demande, puis plus rien (la physique continue, jamais figée)
	local v = Rules.newRestart()
	check("vide : première image -> demande", Rules.voidRescue(v, 0))
	check("vide : images suivantes -> pas de rafale", not Rules.voidRescue(v, 0.1) and not Rules.voidRescue(v, 5))
	Rules.restartAck(v)
	check("vide : après accusé, nouvelle chute -> nouvelle demande", Rules.voidRescue(v, 10))
	Rules.cancelRestart(v)
	check("annulation (réapparition) : état propre", v.pending == false and v.voidAsked == false)
end

-- 5. Tutoriel -------------------------------------------------------------------------------------------------------
do
	local t = Rules.newTutorial()
	local st = { grounded = true, crashed = false, speed = 20 }
	local got = {}
	for _ = 1, 40 do
		for _, a in Rules.tutorialUpdate(t, Config, { steer = 0.8, brake = 0 }, st, 1 / 60, {}) do
			got[a] = (got[a] or 0) + 1
		end
	end
	check("virage maintenu : « turn » notifié une fois", got.turn == 1, got.turn)
	local t2 = Rules.newTutorial()
	local b = {}
	for _ = 1, 30 do
		for _, a in Rules.tutorialUpdate(t2, Config, { steer = 0, brake = 1 }, st, 1 / 60, {}) do
			b[a] = true
		end
	end
	check("freinage : « brake »", b.brake == true)
	local j = Rules.tutorialUpdate(Rules.newTutorial(), Config, { steer = 0, brake = 0 }, st, 1 / 60, { { type = "jump" } })
	check("saut : « jump »", j[1] == "jump")
	local none = {}
	local t3 = Rules.newTutorial()
	for _ = 1, 60 do
		for _, a in Rules.tutorialUpdate(t3, Config, { steer = 1, brake = 1 }, { grounded = false, speed = 30 }, 1 / 60, {}) do
			none[a] = true
		end
	end
	check("en l'air : ni virage ni frein", none.turn == nil and none.brake == nil)
end

-- 5bis. Menu ouvert : freinage doux jusqu'à l'arrêt, jamais de chute provoquée ------------------------------------------
do
	local m = Rules.newMenuBrake()
	local inp = Rules.menuInput(m, Config, { steer = 1, tuck = 1, brake = 0, jump = true, spin = 1 }, true, 0.5)
	check("menu : commandes neutralisées", inp.steer == 0 and inp.tuck == 0 and inp.jump == false and inp.spin == 0)
	check("menu : frein progressif", inp.brake > 0 and inp.brake < Config.menuBrake.max)
	for _ = 1, 100 do
		Rules.menuInput(m, Config, {}, true, 0.1)
	end
	check("menu : frein plafonné", m.level == Config.menuBrake.max)
	local after = Rules.menuInput(m, Config, { steer = 0.5, brake = 0 }, false, 1 / 60)
	check("menu fermé : frein relâché aussitôt", m.level == 0 and after.brake == 0 and after.steer == 0.5)
	-- vraie physique : de 90 studs/s, menu ouvert 25 s, sur plusieurs pentes
	for _, deg in { 8, 15, 25, 35 } do
		for _, disc in { "ski", "snowboard" } do
			local ctx = Physics.newContext(Config, V, disc, "off")
			local slope = Terrain.slope(Config, deg)
			local st = Physics.newState(ctx, V.new(0, 0, 0), 0)
			local dir = V.new(0, -math.sin(math.rad(deg)), -math.cos(math.rad(deg)))
			st.vel = dir * 90
			st.speed = 90
			local mb = Rules.newMenuBrake()
			local crashes, maxSpeed = 0, 0
			local input = GlisseInput.new(Config)
			for _ = 1, 25 * 60 do
				local i = GlisseInput.update(input, {}, 1 / 60)
				Rules.menuInput(mb, Config, i, true, 1 / 60)
				for _, e in Physics.step(ctx, st, i, slope, 1 / 60) do
					if e.type == "crash" then
						crashes += 1
					end
				end
				maxSpeed = math.max(maxSpeed, st.speed)
			end
			check(string.format("menu %s %d° : aucune chute", disc, deg), crashes == 0, crashes)
			if deg <= 15 then
				-- pentes douces : quasi-arrêt (au pas) ; le frein seul ne peut pas immobiliser sur une pente raide
				check(string.format("menu %s %d° : quasi-arrêt (< 5 studs/s)", disc, deg), st.speed < 5, st.speed)
			else
				check(string.format("menu %s %d° : ralenti nettement (< 50 %%)", disc, deg), st.speed < 45, st.speed)
			end
		end
	end
end

-- 6. File de messages ----------------------------------------------------------------------------------------------
do
	local q = Messages.new(Config)
	Messages.push(q, "trick", 0, nil, nil, "Back 360")
	local m, a = Messages.update(q, 0.05)
	check("message affiché avec fondu d'entrée", m ~= nil and m.text == "Back 360" and a > 0 and a < 1)
	Messages.push(q, "crash", 0.1, "ui.glisse.crash.hint")
	m = Messages.update(q, 0.2)
	check("plus prioritaire : remplace", m.kind == "crash")
	Messages.push(q, "switch", 0.3, "ui.glisse.switch.hint")
	m = Messages.update(q, 0.4)
	check("moins prioritaire : attend", m.kind == "crash" and #q.queue == 1)
	m = Messages.update(q, 0.1 + Config.hudMessages.durations.crash + 0.01)
	check("puis s'affiche à la fin du précédent", m ~= nil and m.kind == "switch")
	local q2 = Messages.new(Config)
	Messages.push(q2, "denied", 0, "ui.glisse.restart_wait.hint", { s = 3 })
	Messages.push(q2, "denied", 1, "ui.glisse.restart_wait.hint", { s = 3 })
	check("doublon : prolongé, pas dupliqué", #q2.queue == 0 and (Messages.update(q2, 3)) ~= nil)
	for i = 1, 10 do
		Messages.push(q2, "info", 3, "k" .. i)
	end
	check("file bornée", #q2.queue <= Config.hudMessages.maxQueue)
	local _, fade = Messages.update(q2, 1 + Config.hudMessages.durations.denied - Config.hudMessages.fadeIn - 0.1)
	check("fondu de sortie", fade < 1 and fade > 0, fade)
	Messages.clear(q2)
	check("vidée", (Messages.update(q2, 100)) == nil)
end

-- 7. Mixage audio (Config/Sounds = source unique des identifiants et volumes) ------------------------------------------
do
	local Sounds = require("../src/ReplicatedStorage/Config/Sounds")
	local still = Mix.loops(Config, { speed = 0, grounded = true })
	check("arrêt : pas de vent ni de glisse", still.windLow.volume == 0 and still.windHigh.volume == 0 and still.glide.volume == 0)
	local slow = Mix.loops(Config, { speed = 35, grounded = true })
	check("vitesse moyenne : vent léger surtout", slow.windLow.volume > slow.windHigh.volume, string.format("%.2f %.2f", slow.windLow.volume, slow.windHigh.volume))
	local fast = Mix.loops(Config, { speed = 120, grounded = true, carving = true, edge = 0.8 })
	check("pleine vitesse : vent fort plein", fast.windHigh.volume == 1 and fast.windHigh.volume > fast.windLow.volume)
	check("carving : son de carre", fast.carve.volume > 0.5 and fast.skid.volume == 0)
	check("au sol : son de glisse", fast.glide.volume > 0)
	local skid = Mix.loops(Config, { speed = 40, grounded = true, skidding = true, skid = 0.6 })
	check("dérapage : son de dérapage", skid.skid.volume > 0 and skid.carve.volume == 0)
	local air = Mix.loops(Config, { speed = 60, grounded = false })
	check("en l'air : ni neige ni glisse", air.carve.volume == 0 and air.skid.volume == 0 and air.glide.volume == 0)
	local crash = Mix.loops(Config, { speed = 60, grounded = true, crashed = true, carving = true, edge = 1 })
	check("chute : pas de carre", crash.carve.volume == 0)
	check("NaN : silence", Mix.loops(Config, { speed = 0 / 0 }).windHigh.volume == 0)
	check("réception -> land", (Mix.oneShot(Config, { type = "land", impact = 40 })) == "land")
	check("chute -> crash", (Mix.oneShot(Config, { type = "crash" })) == "crash")
	check(
		"portes -> départ / intermédiaire / arrivée",
		(Mix.oneShot(Config, { type = "chrono_start" })) == "gateStart"
			and (Mix.oneShot(Config, { type = "chrono_split" })) == "gateSplit"
			and (Mix.oneShot(Config, { type = "chrono_finish" })) == "gateFinish"
	)
	check("événement sans son -> nil", (Mix.oneShot(Config, { type = "collide" })) == nil)
	check("pas : arrêt -> aucun", Mix.stepInterval(Config, 0) == nil)
	local i1, i2 = Mix.stepInterval(Config, 8), Mix.stepInterval(Config, 16)
	check("pas : plus rapides en courant", i1 ~= nil and i2 ~= nil and i2 < i1)
	-- chaque rôle pointe vers une entrée de Config/Sounds, id numérique > 0, vol 0..1 ; aucun id dans GlisseConfig
	for role, key in Config.audio.roles do
		local id, entry = Mix.resolve(Config, Sounds, role)
		check("rôle " .. role .. " -> Config/Sounds." .. key, id ~= nil and entry ~= nil and type(entry.vol) == "number" and entry.vol >= 0 and entry.vol <= 1, key)
	end
	check("id 0 : ignoré sans erreur", (Mix.resolve(Config, { vent_leger_loop = { id = 0, loop = true, vol = 0.3 } }, "windLow")) == nil)
	check("clé absente : ignorée", (Mix.resolve(Config, {}, "windLow")) == nil)
	check("Config/Sounds absent : ignoré", (Mix.resolve(Config, nil, "windLow")) == nil)
	check("id texte hors format : refusé", (Mix.resolve(Config, { vent_leger_loop = { id = "http://x" } }, "windLow")) == nil)
	local src = fs.readFile("src/ReplicatedStorage/Modules/Glisse/GlisseConfig.luau")
	check("GlisseConfig : aucun identifiant de son en dur", src:find("rbxassetid://%d") == nil and src:find("rbxasset://sounds") == nil)
	local doc = fs.readFile("docs/SONS_GLISSE.md")
	for role, key in Config.audio.roles do
		check("rôle " .. role .. " documenté", doc:find("`" .. key .. "`") ~= nil)
	end
end

-- 8. Câblage du client (lecture des sources) -------------------------------------------------------------------------
do
	local dir = "src/StarterPlayer/StarterPlayerScripts/Glisse/"
	local client = fs.readFile(dir .. "GlisseClient.client.luau")
	check("client : attributs Ski_* écoutés", client:find("GetAttributeChangedSignal") ~= nil and client:find("Ski_Assist") ~= nil)
	check("client : remontée -> suspension", client:find("Rules%.ridingBlock") ~= nil and client:find("liftAttr") ~= nil)
	check("client : déplacement serveur adopté", client:find("Rules%.externalMove") ~= nil)
	check(
		"client : verrou de départ par le mécanisme de pause unique",
		client:find("Config%.tracks%.raceLockAttr") ~= nil
			and client:find('Rules%.blockKind%(block%) == "hold"') ~= nil
			and client:find('"RaceLocked"') == nil
			and client:find("player:GetAttribute%(liftAttr%)") == nil
	)
	check("client : raison de PositionCorrected prise en compte", client:find("Rules%.correctionIsBody%(reason%)") ~= nil)
	check("client : refus de retour au départ affiché", client:find("GlisseRestartDenied") ~= nil and client:find("Rules%.restartDenied") ~= nil)
	check("client : chute dans le vide sans blocage", client:find("Rules%.voidRescue") ~= nil)
	check("client : chrono annulé à la réapparition, à pied et au replacement", client:find("Chrono%.cancel%(chrono%)") ~= nil and select(2, client:gsub("cancelChrono%(%)", "")) >= 4)
	check("client : demande de retour au départ annulée à la réapparition", client:find("hud:clearMessages%(%)") ~= nil and select(2, client:gsub("Rules%.cancelRestart%(restartFlow%)", "")) >= 2)
	check("client : portes par signaux (plus de balayage périodique)", client:find("GetInstanceAddedSignal") ~= nil)
	check("client : tutoriel notifié", client:find("notifyAction") ~= nil and client:find("Rules%.tutorialUpdate") ~= nil)
	check("client : HUD Interface alimenté", client:find("setSpeed") ~= nil and client:find("startTimer") ~= nil)
	check("client : audio branché", client:find("GlisseAudio") ~= nil)
	local hud = fs.readFile(dir .. "GlisseHud.luau")
	check("HUD : textes localisés (plus de table TEXTS en dur)", hud:find("local TEXTS = {") == nil)
	check("HUD : file de messages", hud:find("Messages%.update") ~= nil)
	local controls = fs.readFile(dir .. "Controls.luau")
	check("manette : déchausser / rechausser", controls:find("ButtonL3") ~= nil or controls:find("DPadDown") ~= nil)
	local audio = fs.readFile(dir .. "GlisseAudio.luau")
	check("audio : SoundGroup et Config/Sounds", audio:find("SoundGroup") ~= nil and audio:find("Mix%.resolve") ~= nil and audio:find("warn%(") == nil)
	local server = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	check("serveur : refus motivé", server:find("Names%.GlisseRestartDenied") ~= nil)
	check("serveur : secours dans le vide", server:find("inVoid") ~= nil)
end

print(string.format("glisse_client : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
