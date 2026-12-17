--!nocheck
-- Tests Lune des retours v95 (R8) : « il y a toujours une zone grise quand on veut rejouer rapidement ».
-- 1. RunReveal (pur) : voile de depart pose jusqu'a la piste (au plus MaxWait), chien de garde (aucun voile persistant).
-- 2. RenderDiag : verdict GREY (camera qui ne vise aucun sol, piste absente) avec la piece visee dans la ligne.
-- 3. VRAI serveur sur le faux runtime : cycle fin de course -> REJOUER immediat, et fin -> zoo -> JOUER rapide : au moment
--    ou RunStarted part, la piste du NOUVEAU run est dans la scene (dossier parente, sol sous le cavalier, monture) : le
--    client peut lever le voile des qu'il la recoit (HubZoo.trackReady, meme critere).
-- Limite : ni replication ni rendu (Studio requis pour voir le resultat) ; le cote client est verifie dans runtime.luau.
local process = require("@lune/process")
local RunReveal = require("../src/ReplicatedStorage/WildRush/RunReveal")
local RenderDiag = require("../src/StarterPlayer/StarterPlayerScripts/RenderDiag")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. RUNREVEAL (pur) ----------------------------------------------------------------------------------------------------
do
	local st = RunReveal.new()
	check("etat initial : rien a faire", RunReveal.step(st, 10, true) == nil and st.Phase == "idle")
	RunReveal.gate(st, 100)
	check("depart : couvert tant que la piste n'est pas la", RunReveal.step(st, 100.5, false) == nil)
	check("depart : voile minimal meme si la piste est deja la", RunReveal.step(st, 100.05, true) == nil)
	check("depart : piste prete = voile leve", RunReveal.step(st, 100.6, true) == "reveal" and st.Phase == "idle")
	RunReveal.gate(st, 200)
	check(
		"depart : piste jamais recue = voile leve de force a MaxWait",
		RunReveal.step(st, 200 + RunReveal.MaxWait - 0.01, false) == nil
			and RunReveal.step(st, 200 + RunReveal.MaxWait, false) == "force"
			and st.Forced == 1
	)
	RunReveal.cover(st, 300)
	check("voile du canon : tenu pendant l'attente du serveur", RunReveal.step(st, 303, nil) == nil)
	check(
		"voile du canon oublie : retire au-dela de CoverHold",
		RunReveal.step(st, 300 + RunReveal.CoverHold, nil) == "force"
	)
	RunReveal.cover(st, 400, 2)
	RunReveal.clear(st)
	check("voile retire normalement : plus d'echeance", RunReveal.step(st, 1e6, nil) == nil)
	check("CoverHold couvre l'attente du canon (WaitTimeout 4 s)", RunReveal.CoverHold > 4 and RunReveal.MaxWait <= 2)
	check(
		"entrees invalides sans erreur",
		RunReveal.step(nil, 1, true) == nil and RunReveal.step(st, 0 / 0, true) == nil
	)
	local grounds = { { cx = 0, cz = -50, hx = 30, hz = 75 } }
	check("sol sous le cavalier", RunReveal.groundUnder(grounds, 5, -10) == true)
	check("pas de sol (hors piste)", RunReveal.groundUnder(grounds, 5, 40) == false)
	check(
		"pas de sol (liste vide / NaN)",
		RunReveal.groundUnder({}, 0, 0) == false and RunReveal.groundUnder(grounds, 0 / 0, 0) == false
	)
end

-- 2. RENDERDIAG : verdict GREY ------------------------------------------------------------------------------------------
do
	local base = {
		InRun = true,
		HubMode = false,
		CameraType = "Scriptable",
		Rider = { x = 0, y = 7, z = 0 },
		RiderScreen = { x = 0.5, y = 0.7, on = true, depth = 40 },
		Cam = { x = 0, y = 40, z = 30 },
		MountFound = true,
		SceneryMode = "run",
		DecorNear = 10,
		TrackNear = 12,
		LookGround = true,
		LookHit = "Workspace.WildRushWorld.Tracks.1.Segment.Ground@45",
	}
	local ok = table.concat(RenderDiag.verdict(base), ",")
	check("verdict : sol vise et piste presente = pas de GREY", ok:find("GREY", 1, true) == nil)
	check(
		"ligne : piece visee par la camera ecrite",
		RenderDiag.format(base):find("lookhit=Workspace.WildRushWorld", 1, true) ~= nil
	)
	local sky = table.clone(base)
	sky.LookGround, sky.LookHit = false, nil
	check(
		"verdict : camera qui ne vise que le ciel = GREY:NO_GROUND",
		table.concat(RenderDiag.verdict(sky), ","):find("GREY:NO_GROUND", 1, true) ~= nil
	)
	check("ligne : lookhit=sky", RenderDiag.format(sky):find("lookhit=sky", 1, true) ~= nil)
	local empty = table.clone(base)
	empty.TrackNear = 0
	check(
		"verdict : piste absente = GREY:NO_TRACK",
		table.concat(RenderDiag.verdict(empty), ","):find("GREY:NO_TRACK", 1, true) ~= nil
	)
	local hub = table.clone(sky)
	hub.InRun, hub.HubMode = false, true
	check(
		"verdict : au zoo, pas de GREY de course",
		table.concat(RenderDiag.verdict(hub), ","):find("GREY", 1, true) == nil
	)
	check(
		"ligne precoce prevue juste apres le depart",
		RenderDiag.EarlyDelay > 0 and RenderDiag.EarlyDelay < RenderDiag.FirstDelay
	)
end

-- 2b. CABLAGE CLIENT (lecture du source : le rendu reel demande Studio)
do
	local fs = require("@lune/fs")
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubZoo.lua")
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		"client : RunStarted pose le voile jusqu'a la piste (revealRun)",
		client:find("pcall(hubState.zoo.revealRun)", 1, true) ~= nil
	)
	check(
		"HubZoo : voile evalue a chaque image, en course comme au zoo",
		zoo:find("pcall(stepReveal, dt)", 1, true) ~= nil
	)
	check(
		"HubZoo : piste prete = sol sous le cavalier + monture",
		zoo:find("RunReveal.groundUnder", 1, true) ~= nil and zoo:find("WRMount", 1, true) ~= nil
	)
	check("HubZoo : voile du canon soumis au chien de garde", zoo:find("RunReveal.cover(state.Reveal", 1, true) ~= nil)
	check("HubZoo : retrait force journalise", zoo:find("[RenderDiag] voile retire de force", 1, true) ~= nil)
end

-- 3. SERVEUR REEL : la piste du nouveau run est la quand RunStarted part ----------------------------------------------
do
	local w = FakeServer.new({ zooPaused = false })
	local snaps = {}
	local update = w.Remotes.Update
	local ext = rawget(update, "_ext")
	local realFire = ext.FireClient
	ext.FireClient = function(self, player, action, ...)
		if action == "RunStarted" then
			local tracks = w.workspace.WildRushWorld.Tracks
			local folder = tracks:FindFirstChild(tostring(player.UserId))
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local grounds, mount = {}, false
			for _, child in ipairs(folder and folder:GetChildren() or {}) do
				if child.ClassName == "Model" and rawget(child, "_attrs").WRMount == true then
					mount = true
				end
				local g = child:FindFirstChild("Ground")
				if g then
					local p, size = g.Position, g.Size
					table.insert(grounds, { cx = p.X, cz = p.Z, hx = size.X / 2, hz = size.Z / 2 })
				end
			end
			local rp = root and root.Position
			table.insert(snaps, {
				Parented = folder ~= nil and folder.Parent == tracks,
				Ground = rp ~= nil and RunReveal.groundUnder(grounds, rp.X, rp.Z),
				Mount = mount,
			})
		end
		return realFire(self, player, action, ...)
	end
	local p = w.join(9401, "Vite")
	w.advance(2)
	local function count(action)
		return #w.events(p, action)
	end
	local function die()
		-- saut sans animal : rate = defaite (hors protection de depart)
		w.advance(w.GameConfig.Protect.StartSeconds + 0.5)
		local ends = count("RunEnded")
		-- fluidite (B) : moins d'animaux cote a cote, les sauts reussissent plus souvent ; le banc attend jusqu'a 50 s (au
		-- lieu de 10) qu'un saut rate ou qu'un obstacle arrete la course (meme regle de mort, seul le delai du banc change)
		for _ = 1, 200 do
			w.fire(w.Remotes.Jump, p)
			w.advance(0.25)
			if count("ReviveOffer") > 0 and #w.events(p, "ReviveOffer") > (p._offers or 0) then
				p._offers = #w.events(p, "ReviveOffer")
				w.fire(w.Remotes.Run, p, "DeclineRevive")
				w.advance(0.1)
			end
			if count("RunEnded") > ends then
				return true
			end
		end
		return count("RunEnded") > ends
	end
	-- premiere course
	w.fire(w.Remotes.Run, p)
	w.advance(0.2)
	check("course 1 lancee", count("RunStarted") == 1)
	local ended1 = die()
	check("course 1 terminee", ended1)
	-- REJOUER immediat depuis l'ecran de fin (apres le delai anti-rafale du serveur)
	w.advance(1.05)
	w.fire(w.Remotes.Run, p)
	w.advance(0.05)
	check("REJOUER immediat : course 2 lancee", count("RunStarted") == 2)
	local ended2 = die()
	check("course 2 terminee", ended2)
	-- fin -> zoo -> JOUER rapide
	w.fire(w.Remotes.HubEnter, p)
	w.advance(0.3)
	check("retour au zoo", #w.events(p, "Hub") >= 1)
	w.fire(w.Remotes.Run, p)
	w.advance(0.05)
	check("zoo -> JOUER rapide : course 3 lancee", count("RunStarted") == 3)
	local allOk = #snaps == 3
	for i, s in ipairs(snaps) do
		check(string.format("depart %d : piste dans la scene au moment de RunStarted", i), s.Parented)
		check(string.format("depart %d : sol sous le cavalier au moment de RunStarted", i), s.Ground)
		check(string.format("depart %d : monture presente au moment de RunStarted", i), s.Mount)
		allOk = allOk and s.Parented and s.Ground and s.Mount
	end
	check("trois departs observes", #snaps == 3)
	check("aucune erreur de thread", w.threadErrors() == 0)
end

print(string.format("runreveal : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
