-- Tests Lune : animation d'atterrissage en selle (LandingPose, pur) et son cablage client (lecture des sources).
-- Le rendu sur faux Instances (monture qui s'ecrase, rebond, poussiere, camera stable) est verifie dans tests/runtime.luau.
-- NON couvert (Studio requis) : rendu reel, axes des Motor6D des rigs.
local fs = require("@lune/fs")
local process = require("@lune/process")
local LandingPose = require("../src/ReplicatedStorage/WildRush/LandingPose")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Courbe : nulle aux bords, pic ~1 vers 0,11 s, rebond negatif borne, fondu exact
do
	local D = 0.6
	check("courbe : nulle a t = 0", LandingPose.curve(0, D) == 0)
	check("courbe : nulle a la fin", LandingPose.curve(D, D) == 0 and LandingPose.curve(D + 1, D) == 0)
	check(
		"courbe : nulle avant le debut et pour une entree invalide",
		LandingPose.curve(-0.1, D) == 0 and LandingPose.curve(0 / 0, D) == 0
	)
	local peak, peakT, minV, maxJump = -1, 0, 1, 0
	local prev = 0
	for i = 1, 600 do
		local t = i / 1000
		local c = LandingPose.curve(t, D)
		if c > peak then
			peak, peakT = c, t
		end
		minV = math.min(minV, c)
		maxJump = math.max(maxJump, math.abs(c - prev))
		prev = c
	end
	check("courbe : pic normalise ~1", math.abs(peak - 1) < 0.02)
	check("courbe : pic tot (0,08 a 0,14 s : compression lisible)", peakT > 0.08 and peakT < 0.14)
	check("courbe : petit rebond (entre -0,35 et -0,05)", minV < -0.05 and minV > -0.35)
	check("courbe : continue (aucun saut > 0,03 par ms : impact franc mais sans a-coup)", maxJump < 0.03)
	local near = LandingPose.curve(D - 0.002, D)
	check("courbe : fondu final vers 0", math.abs(near) < 0.01)
end

-- 2. Etat : demande, attente de la monture, demarrage unique, fin
do
	local s = LandingPose.new()
	check("etat : au repos, rien", LandingPose.step(s, 1 / 60, true).Active == false)
	check("etat : demande retenue", LandingPose.request(s, "cannon"))
	local out = LandingPose.step(s, 1 / 60, false)
	check("etat : sans monture visible, rien n'est joue (repli)", out.Active == false and s.Pending == "cannon")
	out = LandingPose.step(s, 1 / 60, true)
	check(
		"etat : la monture visible demarre l'animation (Started une fois)",
		out.Active and out.Started and out.Dust == 1
	)
	out = LandingPose.step(s, 1 / 60, true)
	check("etat : Started ne revient pas", out.Started == false and out.Dust == 0)
	check("etat : doublon rapproche ignore (remote + detection)", LandingPose.request(s, "mount") == false)
	local maxDrop, maxRider, minRider, maxCrouch = 0, 0, 0, 0
	for _ = 1, 60 do
		out = LandingPose.step(s, 1 / 60, true)
		maxDrop = math.max(maxDrop, out.MountDrop)
		maxRider = math.max(maxRider, out.RiderDrop)
		minRider = math.min(minRider, out.RiderDrop)
		maxCrouch = math.max(maxCrouch, out.Crouch)
	end
	check("etat : compression de la monture bornee (0,3 a 0,6 stud)", maxDrop > 0.3 and maxDrop <= 0.6)
	check("etat : le cavalier s'enfonce puis rebondit", maxRider > 0.2 and minRider < -0.01)
	check("etat : flexion du rig 0..1", maxCrouch > 0.5 and maxCrouch <= 1)
	check("etat : fini apres Duration (0,7 s pour le canon)", out.Active == false and not LandingPose.active(s))
	-- expiration d'une demande sans monture
	LandingPose.request(s, "mount")
	for _ = 1, 70 do
		LandingPose.step(s, 1 / 60, false)
	end
	check(
		"etat : demande sans monture expiree apres 1 s",
		s.Pending == nil and LandingPose.step(s, 1 / 60, true).Active == false
	)
	-- une demande plus forte remplace une plus faible en attente, jamais l'inverse
	LandingPose.request(s, "remount")
	check("etat : demande plus forte retenue", LandingPose.request(s, "cannon") and s.Pending == "cannon")
	check("etat : demande plus faible refusee", LandingPose.request(s, "remount") == false)
	check("etat : dt invalide sans erreur", LandingPose.step(s, 0 / 0, true) ~= nil)
end

-- 3. Amplitudes : le canon > atterrissage > retour en selle ; tout reste petit
do
	local k = LandingPose.Kinds
	check("especes : canon > animal > retour en selle", k.cannon.Amp > k.mount.Amp and k.mount.Amp > k.remount.Amp)
	check("especes : nom inconnu = atterrissage sur animal", LandingPose.kind("???") == k.mount)
	check(
		"amplitudes : cavalier jamais sorti de la selle (< 1 stud au total)",
		LandingPose.MountDrop + LandingPose.RiderDrop < 1
	)
	local c = LandingPose.crouch(1)
	check(
		"rig : pattes avant vers l'avant, arriere vers l'arriere, tete basse",
		c.LegFL > 0 and c.LegBL < 0 and c.Head < 0
	)
	check("rig : poids nul = aucune flexion", next(LandingPose.crouch(0)) == nil)
	check("rig : poids borne", LandingPose.crouch(5).LegFL == LandingPose.CrouchAngles.LegFL)
end

-- 4. Cablage client (sources) : cosmetique, local, camera intacte, aucune regle touchee
do
	local dir = "src/StarterPlayer/StarterPlayerScripts/"
	local ride = fs.readFile(dir .. "RideFX.lua")
	local client = fs.readFile(dir .. "WildRushClient.client.lua")
	local anim = fs.readFile(dir .. "AnimalAnimator.lua")
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	-- la cible de camera (Focus) est posee AVANT l'application des decalages d'atterrissage
	local focusAt = ride:find("self.Focus = { x = rx", 1, true)
	local landAt = ride:find("LandingPose.step(self.Land, dt, true)", 1, true)
	check(
		"RideFX : Focus de camera calcule avant l'atterrissage",
		focusAt ~= nil and landAt ~= nil and focusAt < landAt
	)
	check("RideFX : la compression change le pivot de la monture", ride:find("my - land.MountDrop", 1, true) ~= nil)
	check(
		"RideFX : la cabre du changement de monture est remplacee a l'atterrissage",
		ride:find("not (self.Land.Pending or LandingPose.active(self.Land))", 1, true) ~= nil
	)
	check(
		"client : Mounted, Remount, Cannon et Revived declenchent l'atterrissage",
		select(2, client:gsub('landing%("', "")) >= 4
	)
	local cannonBlock = client:match('action == "Cannon" then(.-)elseif action ==') or ""
	check(
		"client : bloc Cannon sans shake ni Burst",
		cannonBlock ~= "" and not cannonBlock:find("shake", 1, true) and not cannonBlock:find("Burst", 1, true)
	)
	check("AnimalAnimator : flexion par l'attribut local WRLand", anim:find('GetAttribute("WRLand")', 1, true) ~= nil)
	check("serveur : n'ecrit jamais WRLand (attribut client, aucun cout reseau)", server:find("WRLand", 1, true) == nil)
	check("serveur : rebond SwitchTime inchange", server:find("lift = math.sin(math.pi * s) * 2", 1, true) ~= nil)
end

print(string.format("atterrissage : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
