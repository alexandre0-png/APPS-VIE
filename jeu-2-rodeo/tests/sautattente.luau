--!nocheck
-- Tests Lune des retours v95 (R2) : « je saute, j'attends, et je ne meurs jamais » et « le perso s'arrete quand plusieurs
-- animaux sont cote a cote ». VRAI script serveur sur le faux runtime (tests/lib/fakeserver.luau) :
--   1. sauter et attendre (aucune commande) finit TOUJOURS par une defaite (Missed), protection de depart comprise ;
--   2. en l'air, la vitesse du cavalier ne tombe jamais sous 75 % de sa vitesse d'avant-saut, meme au-dessus d'une rangee
--      d'animaux cote a cote (freinage d'atterrissage doux), et le cavalier avance toujours ;
--   3. un bot qui ne fait que « sauter et attendre » au milieu des animaux finit par perdre (aucun etat stationnaire).
-- Limite : faux runtime (ni replication, ni rendu) ; la vitesse est mesuree sur la position du HumanoidRootPart.
local process = require("@lune/process")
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

local MIN_FRAC = 0.75 -- plancher demande par l'utilisateur (R2) : jamais sous 75 % de la vitesse d'avant-saut

-- monde neuf : obstacles et collisions animales neutralises (seule la regle « rater un animal » peut finir la course)
local function newWorld()
	local tracks = {}
	local state = { noAnimals = false }
	local w = FakeServer.new({
		beforeBoot = function(world)
			local Track = world.module("Services/Track")
			local real = Track.LiveSegments
			Track.LiveSegments = function(self)
				tracks[1] = self
				local segs = real(self)
				if state.noAnimals then
					for _, seg in ipairs(segs) do
						for _, a in ipairs(seg.Animals) do
							a.Taken = true -- piste vide : aucun animal ou se poser
						end
					end
				end
				return segs
			end
		end,
	})
	local Rules = w.module("WildRush/Rules")
	Rules.obstacleHit = function()
		return false
	end
	w.GameConfig.Hitbox.AnimalHalfWidth = -1e6
	return w, tracks, state
end

local function count(w, p, action)
	return #w.events(p, action)
end
local function defeats(w, p)
	local n = count(w, p, "ReviveOffer") + count(w, p, "Revived")
	for _, e in ipairs(w.events(p, "RunEnded")) do
		if e[3].Reason == "Missed" then
			n += 1
		end
	end
	return n
end
local function rootZ(p)
	return p.Character.HumanoidRootPart.Position.Z
end

local F = nil -- GameConfig.Flight (lu sur le premier monde)
local MAX_FLIGHT = nil

-- 1. SAUTER ET ATTENDRE SUR UNE PISTE SANS ANIMAL : defaite bornee, protection de depart comprise ------------------------
do
	local w, _, state = newWorld()
	F = w.GameConfig.Flight
	MAX_FLIGHT = F.AirMax * 1.5 + F.Grace -- Duration <= AirMax x DISTANCE_MULT_MAX, puis Grace
	local p = w.join(9101, "Saut")
	w.advance(1.5)
	state.noAnimals = true
	w.fire(w.Remotes.Run, p)
	w.advance(0.2)
	check("depart : course lancee", count(w, p, "RunStarted") == 1)
	-- le joueur saute des que possible et n'appuie sur rien d'autre ; aucune defaite ne doit tarder
	local t0 = w.now()
	local lastLeaps = 0
	local minRatio, stalled = math.huge, false
	local leapSpeed, prevZ, airFrames = nil, nil, 0
	local limit = w.GameConfig.Protect.StartSeconds + 3 * MAX_FLIGHT + 2
	while defeats(w, p) == 0 and w.now() - t0 < limit do
		w.fire(w.Remotes.Jump, p)
		w.advance(1 / 60)
		local leaps = w.events(p, "Leap")
		if #leaps > lastLeaps then
			lastLeaps = #leaps
			leapSpeed, prevZ, airFrames = leaps[#leaps][3].Speed, rootZ(p), 0
		elseif leapSpeed and prevZ and defeats(w, p) == 0 then
			local z = rootZ(p)
			local v = (prevZ - z) * 60
			prevZ = z
			airFrames += 1
			if airFrames > 2 and leapSpeed > 0 and count(w, p, "Remount") < lastLeaps then
				minRatio = math.min(minRatio, v / leapSpeed)
				stalled = stalled or v <= 0
			end
		end
	end
	local elapsed = w.now() - t0
	check(
		string.format("sauter et attendre : defaite en %.1f s (borne %.1f s)", elapsed, limit),
		defeats(w, p) >= 1 and elapsed < limit
	)
	local ended = w.events(p, "RunEnded")
	local offers = w.events(p, "ReviveOffer")
	check(
		"sauter et attendre : cause = animal rate (Missed)",
		(#ended >= 1 and ended[#ended][3].Reason == "Missed") or #offers >= 1
	)
	check("pendant la protection de depart, le saut rate remet en selle (pas de mort)", count(w, p, "Remount") >= 1)
	check(
		string.format(
			"en l'air (piste vide) : vitesse >= %d %% de l'avant-saut (min %.0f %%)",
			MIN_FRAC * 100,
			minRatio * 100
		),
		minRatio ~= math.huge and minRatio >= MIN_FRAC - 0.02
	)
	check("en l'air : le cavalier avance a chaque image (aucun arret)", not stalled)
	check("aucune erreur de thread", w.threadErrors() == 0)
end

-- 2. AU-DESSUS D'UNE RANGEE D'ANIMAUX COTE A COTE : on ralentit un peu, jamais l'arret ------------------------------------
do
	local w, tracks = newWorld()
	local p = w.join(9102, "Rangee")
	w.advance(1.5)
	w.fire(w.Remotes.Run, p)
	w.advance(w.GameConfig.Protect.StartSeconds + 1.5) -- hors protection de depart
	local brakes0 = count(w, p, "Brake")
	local minRatio, stalled, samples, trials = math.huge, false, 0, 0
	for _ = 1, 4 do
		if defeats(w, p) > 0 then
			break
		end
		-- attend d'etre en selle et en etat de sauter
		w.advance(0.8)
		local track = tracks[1]
		local live = {}
		for _, seg in ipairs(track:LiveSegments()) do
			for _, a in ipairs(seg.Animals) do
				if not a.Taken and a.Model then
					table.insert(live, a)
				end
			end
		end
		-- rangee de 5 animaux cote a cote, 14 studs devant le cavalier (dans l'arc), en travers de la plaine
		local px = (p.Character.HumanoidRootPart.Position.X - track.Origin.X)
		local pz = rootZ(p) - track.Origin.Z
		local row = 0
		for i, a in ipairs(live) do
			if i > 5 then
				break
			end
			a.X = math.clamp(px + (i - 3) * 4, -19, 19)
			a.Z = pz - 14
			if a.BState then
				a.BState.x, a.BState.z, a.BState.cx = a.X, a.Z, a.X
			end
			row += 1
		end
		local leaps = count(w, p, "Leap")
		w.fire(w.Remotes.Jump, p)
		w.advance(1 / 60)
		local ev = w.events(p, "Leap")
		if #ev > leaps and row >= 3 then
			trials += 1
			local v0 = ev[#ev][3].Speed
			local ropes, mounted = count(w, p, "Rope"), count(w, p, "Mounted")
			local prevZ = rootZ(p)
			for _ = 1, math.ceil(MAX_FLIGHT * 60) do
				w.advance(1 / 60)
				if count(w, p, "Rope") > ropes or count(w, p, "Mounted") > mounted or defeats(w, p) > 0 then
					break -- pose sur un animal (traction) ou fin : plus en vol libre
				end
				local z = rootZ(p)
				local v = (prevZ - z) * 60
				prevZ = z
				samples += 1
				minRatio = math.min(minRatio, v / math.max(v0, 1))
				stalled = stalled or v <= 0
			end
		end
	end
	check("rangee cote a cote : au moins 2 sauts au-dessus de la rangee", trials >= 2 and samples > 20)
	check("rangee cote a cote : le freinage d'atterrissage s'est declenche", count(w, p, "Brake") > brakes0)
	check(
		string.format(
			"rangee cote a cote : vitesse en l'air >= %d %% de l'avant-saut (min %.0f %%)",
			MIN_FRAC * 100,
			minRatio * 100
		),
		minRatio ~= math.huge and minRatio >= MIN_FRAC - 0.02
	)
	check("rangee cote a cote : le cavalier continue d'avancer (jamais arrete)", not stalled)
	check("aucune erreur de thread (rangee)", w.threadErrors() == 0)
end

-- 3. BOT « SAUTER ET ATTENDRE » AU MILIEU DES ANIMAUX : la course finit toujours par une defaite --------------------------
do
	local w = newWorld()
	local p = w.join(9103, "Attente")
	w.advance(1.5)
	w.fire(w.Remotes.Run, p)
	local t0 = w.now()
	local limit = 120
	while defeats(w, p) == 0 and w.now() - t0 < limit do
		w.fire(w.Remotes.Jump, p) -- saute des que possible, sans jamais viser ni plonger
		w.advance(0.1)
	end
	check(
		string.format("bot sauter-attendre parmi les animaux : defaite en %.0f s (< %d s)", w.now() - t0, limit),
		defeats(w, p) >= 1
	)
	check("bot sauter-attendre : plusieurs sauts effectues", count(w, p, "Leap") >= 2)
end

print(string.format("sautattente : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
