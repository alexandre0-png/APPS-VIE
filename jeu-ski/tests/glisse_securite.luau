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
		local ok = Policy.requestRestart(st, t, RIDING, net)
		if ok then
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
	check("C1 : première demande acceptée", (Policy.requestRestart(st2, 0, RIDING, net)))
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
	Policy.requestRestart(st4, 0, RIDING, net)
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
	check("E2 : le client confirme « none » au spawn s'il est à pied", client:find('remoteDiscipline:FireServer%("none"%)') ~= nil)
end

-- Recalage AntiExploit (PositionCorrected) ---------------------------------------------------------------------------
do
	local N = Defs.Names
	check("recalage : remote PositionCorrected déclarée s2c", N.PositionCorrected ~= nil and Defs.Definitions[N.PositionCorrected].direction == "s2c")
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	check("recalage : le client écoute PositionCorrected", client:find("RNames%.PositionCorrected") ~= nil)
	check("recalage : le client réinitialise son état physique (placeAtRoot)", client:find("placeAtRoot%(cf%)") ~= nil)
end

print(string.format("glisse_securite : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
