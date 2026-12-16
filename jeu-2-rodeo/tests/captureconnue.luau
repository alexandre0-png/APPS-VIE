--!nocheck
-- Tests Lune des retours v95 (R7) : « si on possede deja l'animal, il n'y a pas de cercle de capture ». VRAI script serveur
-- sur le faux runtime : l'atterrissage sur une espece (et une variante) DEJA possedee demarre exactement la meme capture
-- (message Mounted avec TameTime, cercle client) qu'une espece nouvelle ; la capture se termine apres TameTime s en selle
-- (Captured, New = false) ; seule la recompense de collection differe. Le cercle cote client est verifie dans runtime.luau.
-- Retours v103 (l'utilisateur, en remplacement de R7 v95 pour l'AFFICHAGE) : le cercle n'est plus DESSINE pour un animal
-- deja possede. La regle serveur est inchangee (meme minuterie TameTime, memes missions) ; Mounted porte New/NewSpecies et
-- le client decide avec Capture.showRing (verifie ici en pur, et dans runtime.luau sur le vrai client).
local process = require("@lune/process")
local FakeServer = require("./lib/fakeserver")
local CaptureRules = require("../src/ReplicatedStorage/WildRush/Capture")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local tracks = {}
local w = FakeServer.new({
	beforeBoot = function(world)
		local Track = world.module("Services/Track")
		local real = Track.LiveSegments
		Track.LiveSegments = function(self)
			tracks[1] = self
			return real(self)
		end
		-- variante de base partout : un buffle sauvage est alors une variante DEJA possedee (Buffalo_Base, buffle de depart)
		local Variants = world.module("WildRush/Variants")
		Variants.pick = function(name)
			return Variants.List[name][1]
		end
	end,
})
local Rules = w.module("WildRush/Rules")
Rules.obstacleHit = function()
	return false
end
w.GameConfig.Hitbox.AnimalHalfWidth = -1e6
local Capture = w.module("WildRush/Capture")
local AnimalConfig = w.module("WildRush/AnimalConfig")

local p = w.join(9301, "Connue")
w.advance(1.5)
w.fire(w.Remotes.Run, p)
w.advance(w.GameConfig.Protect.StartSeconds + 1)

local function count(action)
	return #w.events(p, action)
end

-- pose le cavalier sur un animal de l'espece voulue : l'animal est place juste devant, le saut plonge dessus (maintien)
local function landOn(species)
	for _ = 1, 30 do
		local track = tracks[1]
		local found
		for _, seg in ipairs(track:LiveSegments()) do
			for _, a in ipairs(seg.Animals) do
				if not a.Taken and a.Model and a.Name == species and not found then
					found = a
				end
			end
		end
		if found then
			local root = p.Character.HumanoidRootPart.Position
			found.X = math.clamp(root.X - track.Origin.X, -19, 19)
			found.Z = root.Z - track.Origin.Z - 12
			if found.BState then
				found.BState.x, found.BState.z, found.BState.cx = found.X, found.Z, found.X
			end
			local mounted = count("Mounted")
			w.fire(w.Remotes.Jump, p)
			w.fire(w.Remotes.Tame, p, true)
			for _ = 1, 150 do
				w.advance(1 / 60)
				if count("Mounted") > mounted then
					break
				end
			end
			w.fire(w.Remotes.Tame, p, false)
			if count("Mounted") > mounted then
				local ev = w.events(p, "Mounted")
				return ev[#ev][3]
			end
		end
		w.advance(0.5)
	end
	return nil
end

local function waitCapture(need)
	local captured, cancels = count("Captured"), count("TameCancel")
	local t0 = w.now()
	while w.now() - t0 < need + 1 do
		w.advance(1 / 60)
		if count("Captured") > captured or count("TameCancel") > cancels then
			break
		end
	end
	local ev = w.events(p, "Captured")
	return count("Captured") > captured and ev[#ev][3] or nil, w.now() - t0
end

-- 1. espece ET variante deja possedees (buffle de base, monture de depart)
local DataService = w.module("Services/DataService")
local xp0 = (DataService.data(p) or {}).XP or 0
-- audit v100 : journal des evenements de mission (missions « Capturer N animaux » et succes p_capture_*)
local ProgressSvc = w.module("Services/Progress")
local missionEvents = {}
local realEvent = ProgressSvc.event
ProgressSvc.event = function(player, event)
	table.insert(missionEvents, event)
	return realEvent(player, event)
end
local captures0 = (DataService.data(p) or {}).Captures or 0
local m1 = landOn("Buffalo")
check("atterrissage sur un buffle (espece possedee) : message Mounted", m1 ~= nil)
if m1 then
	local need = Capture.tameTime(AnimalConfig.Animals.Buffalo)
	check(
		string.format("espece possedee : cercle de capture lance (TameTime %.1f s = %.1f s)", m1.TameTime or -1, need),
		m1.TameTime == need
	)
	check(
		"v103 : Mounted d'un animal possede : New = false, NewSpecies = false => aucun cercle dessine",
		m1.New == false and m1.NewSpecies == false and not CaptureRules.showRing(m1)
	)
	local cap, took = waitCapture(need)
	check("espece possedee : capture terminee apres le cercle", cap ~= nil)
	check(
		string.format("espece possedee : le cercle dure TameTime (%.2f s)", took),
		cap ~= nil and took >= need - 0.05 and took <= need + 0.2
	)
	check(
		"espece possedee : aucune nouveaute (New = false, NewSpecies = false)",
		cap ~= nil and cap.New == false and cap.NewSpecies == false
	)
	-- retours v98 S11 : un animal deja possede ne rapporte rien (ni pieces ni XP)
	check("espece possedee : aucune recompense (S11)", cap ~= nil and cap.Reward == 0)
	check("espece possedee : aucune XP (S11)", ((DataService.data(p) or {}).XP or 0) == xp0)
	-- audit v100 : une capture CONNUE ne rapporte rien mais compte toujours pour les missions et succes « Capturer N »
	-- (sinon « Capturer 3 animaux » au palier 1, ou seuls Buffle et Zebre existent, deviendrait impossible)
	local capEv = nil
	for _, ev in ipairs(missionEvents) do
		if ev.type == "capture" and ev.animal == "Buffalo" then
			capEv = ev
		end
	end
	check("espece possedee : evenement de mission « capture » emis (Capturer N animaux)", capEv ~= nil)
	check(
		"espece possedee : compteur de captures du profil + 1 (succes p_capture_*)",
		((DataService.data(p) or {}).Captures or 0) == captures0 + 1
	)
	local discover = false
	for _, ev in ipairs(missionEvents) do
		discover = discover or ev.type == "discover"
	end
	check("espece possedee : aucun « nouveau pelage » compte (w_discover)", not discover)
end

-- 2. espece nouvelle (zebre) : meme deroulement, meme duree pour la meme difficulte
w.advance(1)
local m2 = landOn("Zebra")
if m2 then
	local need = Capture.tameTime(AnimalConfig.Animals.Zebra)
	check("espece nouvelle : meme message Mounted et meme cercle (TameTime)", m2.TameTime == need)
	check(
		"v103 : Mounted d'une espece nouvelle : New = true => cercle dessine",
		m2.New == true and CaptureRules.showRing(m2)
	)
	local cap = waitCapture(need)
	check("espece nouvelle : capture apres le cercle, NewSpecies = true", cap ~= nil and cap.NewSpecies == true)
	local data = DataService.data(p) or {}
	check("espece nouvelle : XP gagnee (nouveaute)", (data.XP or 0) > xp0)
	check("espece nouvelle : variante enregistree au profil", table.find(data.Variants or {}, "Zebra_Base") ~= nil)
else
	print("  (aucun zebre sur la piste de ce banc : cas « espece nouvelle » non joue)")
end
-- v103 : regle pure Capture.showRing (repli sur la collection du client si le serveur n'envoie pas New)
check("showRing : boss toujours dessine", CaptureRules.showRing({ Boss = true, New = false }))
-- decision v110 (remplace v108) : une variante jamais capturee compte comme une espece : cercle dessine
check(
	"showRing : nouvelle variante d'une espece possedee : cercle (decision v110)",
	CaptureRules.showRing({ Animal = "Buffalo", New = true, NewSpecies = false })
)
check(
	"showRing : espece ET variante possedees : aucun cercle",
	not CaptureRules.showRing({ Animal = "Buffalo", New = false, NewSpecies = false })
)
check("showRing : nouvelle espece : cercle", CaptureRules.showRing({ Animal = "Zebra", New = true, NewSpecies = true }))
check(
	"showRing : repli, espece possedee cote client : rien",
	not CaptureRules.showRing({ Animal = "Buffalo" }, { Buffalo = true })
)
check(
	"showRing : repli, espece inconnue cote client : dessine",
	CaptureRules.showRing({ Animal = "Zebra" }, { Buffalo = true })
)
check(
	"showRing : sans information : dessine",
	CaptureRules.showRing({ Animal = "Zebra" }) and CaptureRules.showRing(nil)
)
check("aucune erreur de thread", w.threadErrors() == 0)

print(string.format("captureconnue : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
