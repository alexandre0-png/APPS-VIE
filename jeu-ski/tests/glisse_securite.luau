-- Tests de non-régression des défauts de sécurité relevés par la revue (2026-12-12), un bloc par défaut.
-- C1 : GlisseRestart prolongeait sans fin la fenêtre AntiExploit.allowMovement.
-- E1 : le groupe GlisseRider rendait les skieurs invisibles aux raycasts/overlaps par défaut.
-- E2 : réapparition à pied dans le groupe des skieurs (sans contrôleur actif) -> chute à travers le sol.
-- + le recalage PositionCorrected d'AntiExploit doit être appliqué par le client (sinon réécrit à chaque image).
local fs = require("@lune/fs")
local Policy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

local net = Config.net
local RIDING = { alive = true, discipline = "ski", hasStart = true }

-- C1 -------------------------------------------------------------------------------------------------------------
do
	-- Scénario de l'attaquant : une demande toutes les 1,4 s pendant 60 s (sous la limite de débit du RemoteRouter).
	-- Avant correctif : chaque appel prolongeait la fenêtre -> 100 % du temps sans contrôle de mouvement.
	local st = Policy.newRestartState()
	local accepted, openTime = 0, 0
	local windowEnd = -math.huge
	local t = 0
	while t < 60 do
		local ok, _, tk = Policy.requestRestart(st, t, RIDING, net)
		if ok then
			Policy.armRestart(st, tk, t, { alive = true, discipline = "ski", sameCharacter = true }, net)
			accepted += 1
			-- AntiExploit.allowMovement : max(allowUntil, now + s)
			local newEnd = math.max(windowEnd, t + net.restartAllowSeconds)
			openTime += newEnd - math.max(windowEnd, t)
			windowEnd = newEnd
		end
		-- l'attaquant ne va jamais au départ : la fenêtre expire -> "missed"
		local v = Policy.checkArrival(st, t + net.restartAllowSeconds, 999, net)
		check("C1 : attaquant loin du départ -> recalage (missed)", v == nil or v == "missed", v)
		t += 1.4
	end
	local maxAccepted = math.ceil(60 / net.restartCooldown)
	check("C1 : demandes acceptées bornées par le délai", accepted <= maxAccepted, accepted .. " > " .. maxAccepted)
	check("C1 : temps sans contrôle de mouvement < 50 % (était 100 %)", openTime / 60 < 0.5, string.format("%.0f %%", openTime / 60 * 100))
	-- pas de prolongation d'une fenêtre ouverte
	local st2 = Policy.newRestartState()
	local _, _, tk2 = Policy.requestRestart(st2, 0, RIDING, net)
	check("C1 : première demande acceptée", tk2 ~= nil)
	Policy.armRestart(st2, tk2, 0, { alive = true, discipline = "ski", sameCharacter = true }, net)
	local ok2, why2 = Policy.requestRestart(st2, 0.5, RIDING, net)
	check("C1 : seconde demande pendant la fenêtre refusée (pending)", not ok2 and why2 == "pending", why2)
	check("C1 : arrivée près du départ acceptée", Policy.checkArrival(st2, 0.6, 3, net) == "arrived")
	local ok3, why3 = Policy.requestRestart(st2, 1, RIDING, net)
	check("C1 : nouvelle demande avant le délai refusée (cooldown)", not ok3 and why3 == "cooldown", why3)
	check("C1 : après le délai, acceptée", (Policy.requestRestart(st2, net.restartCooldown + 0.01, RIDING, net)))
	-- refus de contexte
	local st3 = Policy.newRestartState()
	local _, w1 = Policy.requestRestart(st3, 0, { alive = false, discipline = "ski", hasStart = true }, net)
	local _, w2 = Policy.requestRestart(st3, 0, { alive = true, discipline = "none", hasStart = true }, net)
	local _, w3 = Policy.requestRestart(st3, 0, { alive = true, discipline = "ski", hasStart = false }, net)
	local _, w4 = Policy.requestRestart(st3, 0 / 0, RIDING, net)
	check("C1 : refus si mort / à pied / sans départ / temps invalide", w1 == "dead" and w2 == "not_riding" and w3 == "no_start" and w4 == "invalid")
	-- abandon à la mort
	local st4 = Policy.newRestartState()
	local _, _, tk4 = Policy.requestRestart(st4, 0, RIDING, net)
	Policy.armRestart(st4, tk4, 0, { alive = true, discipline = "ski", sameCharacter = true }, net)
	Policy.cancelRestart(st4)
	check("C1 : demande abandonnée à la mort", Policy.checkArrival(st4, 0.1, 999, net) == nil)
	-- cohérence des réglages avec AntiExploit
	local mv = Limits.Movement
	check("C1 : fenêtre >= aller-retour + 1 échantillon AntiExploit", net.restartAllowSeconds >= mv.SampleInterval * 2 and net.restartAllowSeconds <= 3, net.restartAllowSeconds)
	check("C1 : délai >= fenêtre", net.restartCooldown >= net.restartAllowSeconds)
	check("C1 : rayon d'arrivée borné (<= 30 studs)", net.restartArriveRadius > 0 and net.restartArriveRadius <= 30)
	-- le serveur impose la destination : le client ne la choisit plus
	local server = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	check("C1 : le serveur envoie le départ dans l'accusé", server:find("fire%(Names%.GlisseRestartOk, player, target%)") ~= nil)
	check("C1 : le serveur passe par GlissePolicy.requestRestart", server:find("Policy%.requestRestart") ~= nil)
	check("C1 : recalage serveur si départ manqué", server:find("Names%.PositionCorrected") ~= nil)
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	check("C1 : le client ne se replace plus seul après délai si le socle répond", client:find("restartAcked") == nil)
end

-- E1 -------------------------------------------------------------------------------------------------------------
do
	local rider = Policy.groupFor("ski")
	check("E1 : ski et snowboard dans le groupe skieur", rider == Policy.RIDER_GROUP and Policy.groupFor("snowboard") == rider)
	check("E1 : skieur visible des raycasts/overlaps par défaut", Policy.visibleToDefaultQueries(rider))
	check("E1 : pas de collision physique entre skieurs", not Policy.collidable(rider, rider))
	check("E1 : marcheur visible", Policy.visibleToDefaultQueries(Policy.groupFor("none")))
	local server = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	check(
		"E1 : le serveur applique la matrice de GlissePolicy (pas de règle en dur)",
		server:find("for _, pair in Policy%.collisions") ~= nil and server:find("CollisionGroupSetCollidable%(RIDER") == nil
	)
end

-- E2 -------------------------------------------------------------------------------------------------------------
do
	check("E2 : discipline au spawn = à pied", Policy.spawnDiscipline() == "none")
	check("E2 : à pied = groupe Default", Policy.groupFor(Policy.spawnDiscipline()) == "Default")
	check("E2 : discipline inconnue/nil = groupe Default", Policy.groupFor(nil) == "Default" and Policy.groupFor("x") == "Default")
	local server = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	check("E2 : le serveur n'impose plus « ski » au spawn", server:find('SetAttribute%("GlisseDiscipline", "ski"%)') == nil)
	check("E2 : le serveur utilise spawnDiscipline", server:find("Policy%.spawnDiscipline%(%)") ~= nil)
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	check(
		"E2 : le client confirme « none » au spawn s'il est à pied",
		client:find("if not settings%.riding then%s+fireDiscipline%(%)") ~= nil and client:find('if settings%.riding then settings%.discipline else "none"') ~= nil
	)
end

-- Recalage AntiExploit (PositionCorrected) ---------------------------------------------------------------------------
do
	local N = Defs.Names
	check("recalage : remote PositionCorrected déclarée s2c", N.PositionCorrected ~= nil and Defs.Definitions[N.PositionCorrected].direction == "s2c")
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	check("recalage : le client écoute PositionCorrected", client:find("RNames%.PositionCorrected") ~= nil)
	check("recalage : le client réinitialise son état physique (placeAtRoot)", client:find("placeAtRoot%(cf, not Rules%.correctionIsBody%(reason%)%)") ~= nil)
end

-- Contre-revue (tour 1) : H1, H2, M1, F2, F4 ------------------------------------------------------------------------
do
	local function arm(st, token, now)
		return Policy.armRestart(st, token, now, { alive = true, discipline = "ski", sameCharacter = true }, net)
	end
	-- M1 : l'échéance part de l'armement (après le chargement de zone), pas de la demande
	local st = Policy.newRestartState()
	local ok, _, token = Policy.requestRestart(st, 0, RIDING, net)
	check("M1 : demande acceptée avec jeton", ok and token ~= nil)
	check("M1 : non armée -> jamais « missed » (chargement lent)", Policy.checkArrival(st, net.restartArmTimeout - 1, 999, net) == "waiting")
	check("M1 : armement après 1,5 s de chargement", (arm(st, token, 1.5)))
	check("M1 : pas de « missed » avant 1,5 s + fenêtre", Policy.checkArrival(st, 1.5 + net.restartAllowSeconds - 0.01, 999, net) == "waiting")
	check("M1 : « missed » après 1,5 s + fenêtre", Policy.checkArrival(st, 1.5 + net.restartAllowSeconds, 999, net) == "missed")
	-- M1 : mort, réapparition ou retour à pied pendant le chargement -> pas de fenêtre
	for label, info in
		{
			mort = { alive = false, discipline = "ski", sameCharacter = true },
			reapparition = { alive = true, discipline = "ski", sameCharacter = false },
			a_pied = { alive = true, discipline = "none", sameCharacter = true },
		}
	do
		local s2 = Policy.newRestartState()
		local _, _, tk = Policy.requestRestart(s2, 0, RIDING, net)
		local armed = Policy.armRestart(s2, tk, 1, info, net)
		check("M1 : " .. label .. " pendant le chargement -> pas de fenêtre", not armed and s2.pending == nil)
	end
	-- M1 : jeton périmé (annulé puis nouvelle demande) -> l'ancien handler n'arme rien
	local s3 = Policy.newRestartState()
	local _, _, old = Policy.requestRestart(s3, 0, RIDING, net)
	Policy.cancelRestart(s3)
	local _, _, new = Policy.requestRestart(s3, net.restartCooldown + 1, RIDING, net)
	check("M1 : jeton périmé refusé", not arm(s3, old, net.restartCooldown + 1.1) and new ~= old)
	check("M1 : jeton courant accepté", (arm(s3, new, net.restartCooldown + 1.1)))
	-- H1 / H2 : le serveur ferme la fenêtre à l'arrivée et impose le départ s'il est manqué
	local server = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	check("H1/H2 : avec closeWindow, téléportation serveur sans fenêtre", server:find("if hasCloseWindow and rootNow then") ~= nil and server:find("AntiExploit%.closeWindow%(player, ref%)") ~= nil)
	local idx = server:find("if hasCloseWindow and rootNow then")
	local fenetre = server:find("AntiExploit%.allowMovement")
	check("H1/H2 : allowMovement seulement en mode dégradé (après la branche closeWindow)", idx ~= nil and fenetre ~= nil and fenetre > idx)
	check("H2 : sans closeWindow, pas de replacement serveur défait par AntiExploit", server:find("root%.CFrame = ref") == nil)
	check("H1 : avertissement au démarrage si closeWindow manque", server:find("closeWindow absent") ~= nil)
	-- F-a : délai d'armement appliqué ; F-b : le contrôle d'arrivée suit le jeton ; Mo2 : signalement si franc
	local sT = Policy.newRestartState()
	local _, _, tkT = Policy.requestRestart(sT, 0, RIDING, net)
	local okT, whyT = Policy.armRestart(sT, tkT, net.restartArmTimeout + 1, { alive = true, discipline = "ski", sameCharacter = true }, net)
	check("F-a : armement trop tardif refusé", not okT and whyT == "timeout" and sT.pending == nil, whyT)
	check("F-b : watchArrival vérifie le jeton", server:find("st%.pending%.token ~= token") ~= nil)
	check("Mo2 : léger retard près du départ non signalé", not Policy.missedIsSuspicious(net.restartArriveRadius * 1.5, net))
	check("Mo2 : départ franchement manqué signalé", Policy.missedIsSuspicious(net.restartArriveRadius * 10, net) and Policy.missedIsSuspicious(0 / 0, net))
	check("M1 : le serveur arme après le chargement", server:find("RequestStreamAroundAsync") < server:find("Policy%.armRestart"))
	check("M1 : téléportation / fenêtre après l'armement", server:find("Policy%.armRestart") < server:find("if hasCloseWindow and rootNow then"))
	-- F2 : la mort annule la demande
	check("F2 : mort -> annulation", server:find("Died:Once") ~= nil)
	-- F4 : les rayons du client ignorent les skieurs (même groupe que le serveur)
	check("F4 : groupe des rayons = groupe des skieurs", Config.riderCollisionGroup == Policy.RIDER_GROUP)
	local ground = fs.readFile("src/ReplicatedStorage/Modules/Glisse/GlisseGround.luau")
	check("F4 : GlisseGround règle CollisionGroup", ground:find("params%.CollisionGroup = cfg%.riderCollisionGroup") ~= nil)
end

-- Revue d'intégration (Technique, 2026-12-14) : retour au départ refusé hors contexte de glisse sur piste ----------
do
	local base = { alive = true, discipline = "ski", hasStart = true, onTrack = true }
	local function why(extra)
		local info = table.clone(base)
		for k, v in extra do
			info[k] = v
		end
		local _, w = Policy.requestRestart(Policy.newRestartState(), 0, info, net)
		return w
	end
	check("contexte : assis (siège / remontée) refusé", why({ seated = true }) == "seated")
	check("contexte : attribut de remontée refusé", why({ onLift = true }) == "on_lift")
	check("contexte : en match refusé", why({ inMatch = true }) == "in_match")
	check("contexte : course ou concours en cours refusé", why({ inCompetition = true }) == "in_competition")
	check("contexte : zone NoGlide refusée", why({ noGlide = true }) == "no_glide_zone")
	check("contexte : hors piste (village) refusé", why({ onTrack = false }) == "off_track")
	-- chute dans le vide : secours hors piste et sans délai, mais jamais depuis une remontée / un match / une compétition
	check("vide : hors piste accepté", why({ onTrack = false, inVoid = true }) == nil)
	check("vide : remontée toujours refusée", why({ inVoid = true, onLift = true }) == "on_lift")
	check("vide : compétition toujours refusée", why({ inVoid = true, inCompetition = true }) == "in_competition")
	do
		local stv = Policy.newRestartState()
		local vinfo = table.clone(base)
		vinfo.inVoid = true
		vinfo.onTrack = false
		local ok1 = Policy.requestRestart(stv, 0, vinfo, net)
		Policy.cancelRestart(stv)
		local ok2 = Policy.requestRestart(stv, 0.5, vinfo, net)
		check("vide : rafale refusée (délai minimal)", ok1 and not ok2)
		local ok3 = Policy.requestRestart(stv, net.voidCooldown + 0.01, vinfo, net)
		check("vide : délai réduit (voidCooldown) au lieu du délai normal", ok3 and net.voidCooldown < net.restartCooldown)
		Policy.cancelRestart(stv)
		local normal = table.clone(base)
		check("hors vide : délai rétabli", not (Policy.requestRestart(stv, net.voidCooldown + 1, normal, net)))
	end
	check("contexte : sur piste accepté", why({}) == nil)
	-- le contexte est revérifié à l'armement (après le chargement de zone)
	local st = Policy.newRestartState()
	local _, _, tk = Policy.requestRestart(st, 0, base, net)
	local ok, w = Policy.armRestart(st, tk, 0.5, { alive = true, discipline = "ski", sameCharacter = true, seated = true, onTrack = true }, net)
	check("contexte : assis pendant le chargement -> annulé", not ok and w == "seated" and st.pending == nil, w)
	-- le serveur renseigne toujours tous les champs (booléens)
	local server = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	for _, field in { "seated", "onLift", "inMatch", "inCompetition", "noGlide", "onTrack", "inVoid" } do
		check("serveur : champ " .. field .. " renseigné", server:find("\n\t\t" .. field .. " = ") ~= nil)
	end
	check("serveur : échec de chargement des pistes visible (erreur non fatale)", server:find("task%.spawn%(error, msg, 0%)") ~= nil and server:find("GlisseTracksError") ~= nil)
	check("serveur : compétition lue dans Competitions.activity():current(UserId)", server:find("mod%.activity") ~= nil and server:find("tostring%(player%.UserId%)") ~= nil)
	check("serveur : retour au départ = fin de session freestyle interrompue", server:find("FreestyleApi%.endSession%(player, true%)") ~= nil)
	check("serveur : pas d'exemption « vide » en mode dégradé", server:find("inVoid = %(hasCloseWindow or") ~= nil)
	check("serveur : refus motivé envoyé (GlisseRestartDenied)", server:find("deny%(player, why") ~= nil and server:find("deny%(player, whyArm") ~= nil)
	check("serveur : SeatPart contrôlé", server:find("humanoid%.SeatPart ~= nil") ~= nil)
	check("serveur : closeWindow aussi à l'arrivée en mode dégradé", server:find('verdict == "arrived"') ~= nil and server:find("AntiExploit%.closeWindow%(player, root%.CFrame%)") ~= nil)
	-- zone de piste : sur la neige oui, au-dessus (remontée) non, à côté (village) non
	local Zones = require("../src/ReplicatedStorage/Modules/Glisse/GlisseZones")
	local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
	local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")
	local area = Zones.newTrackArea(Config, TrackKit, { PisteTest })
	local prep = TrackKit.prepare(PisteTest)
	local p = TrackKit.worldPoint(prep, 300, 0)
	local h = TrackKit.heightAt(prep, p.x, p.z)
	check("piste : sur la neige -> autorisé", Zones.onTrack(area, p.x, h + 1, p.z))
	check("piste : 30 studs au-dessus (remontée) -> refusé", not Zones.onTrack(area, p.x, h + 30, p.z))
	local far = TrackKit.worldPoint(prep, 300, PisteTest.bounds.playableHalfWidth + 40)
	check("piste : hors de la largeur jouable -> refusé", not Zones.onTrack(area, far.x, h, far.z))
	check("piste : NaN -> refusé", not Zones.onTrack(area, 0 / 0, 0, 0))
	check("piste : aucune piste -> refusé", not Zones.onTrack(Zones.newTrackArea(Config, TrackKit, {}), p.x, h, p.z))
end

print(string.format("glisse_securite : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
