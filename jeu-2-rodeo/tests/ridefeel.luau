-- Tests Lune de la sensation de course : lissage de pose (RideSmooth), animation procedurale (RideAnim),
-- gestes de lasso (TouchGesture) et ecran de fin (RunSummary). Modules purs : aucun service Roblox.
-- NON couvert ici (Studio requis) : replication reelle a 20 Hz, axes des Motor6D R15, rendu de la selle.
local process = require("@lune/process")
local RideSmooth = require("../src/ReplicatedStorage/WildRush/RideSmooth")
local RideAnim = require("../src/ReplicatedStorage/WildRush/RideAnim")
local TouchGesture = require("../src/ReplicatedStorage/WildRush/TouchGesture")
local RunSummary = require("../src/ReplicatedStorage/WildRush/RunSummary")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. LISSAGE : serveur a 60 Hz, replication a 20 Hz (1 image sur 3), vitesse 30 studs/s ------------------------------
do
	local s = RideSmooth.new()
	local speed, dt = 30, 1 / 60
	local engineZ = 0 -- valeur que le client lit (replication ou ce qu'il a ecrit)
	local now, rawMaxDev, smoothMaxDev = 0, 0, 0
	local prevRaw, prevSmooth = 0, 0
	local errMax = 0
	local replicatedZ = 0 -- ce que le moteur montrerait sans lissage
	for frame = 1, 240 do
		now += dt
		local truth = -speed * now
		if frame % 3 == 0 then
			engineZ = truth -- nouvelle valeur repliquee
			replicatedZ = truth
		end
		local rawZ = replicatedZ
		RideSmooth.observe(s, 0, 0, engineZ, now)
		local _, _, z = RideSmooth.sample(s, now, dt)
		engineZ = z -- le client ecrit la pose lissee
		if frame > 30 then
			rawMaxDev = math.max(rawMaxDev, math.abs((rawZ - prevRaw) - (-speed * dt)))
			smoothMaxDev = math.max(smoothMaxDev, math.abs((z - prevSmooth) - (-speed * dt)))
			errMax = math.max(errMax, math.abs(z - truth))
		end
		prevRaw, prevSmooth = rawZ, z
	end
	check("lissage : la pose brute saute d'environ 1 stud (20 Hz)", rawMaxDev > 0.9)
	check("lissage : pas par image regulier (ecart < 0.3 stud, brut > 0.9)", smoothMaxDev < 0.3)
	check("lissage : retard borne (< 2.5 studs a 30 studs/s)", errMax < 2.5)
end

-- 2. LISSAGE : teleportation, arret, valeurs invalides ----------------------------------------------------------------
do
	local s = RideSmooth.new()
	RideSmooth.observe(s, 0, 0, 0, 0)
	RideSmooth.sample(s, 0.016, 0.016)
	RideSmooth.observe(s, 0, 0, -500, 0.05) -- saut de 500 studs : teleportation
	local _, _, z = RideSmooth.sample(s, 0.066, 0.016)
	check("lissage : teleportation sans glissement", math.abs(z + 500) < 1e-6)
	local nanOk = RideSmooth.observe(s, 0 / 0, 0, 0, 0.1)
	check("lissage : NaN ignore", nanOk == false)
	-- le serveur s'arrete : la pose revient doucement vers la derniere valeur serveur (pas de derive infinie)
	local s2 = RideSmooth.new()
	for i = 1, 10 do
		RideSmooth.observe(s2, 0, 0, -i * 1.5, i * 0.05)
		RideSmooth.sample(s2, i * 0.05, 0.016)
	end
	local last
	for i = 1, 90 do
		local t = 0.5 + i / 60
		_, _, last = RideSmooth.sample(s2, t, 1 / 60)
	end
	check("lissage : arret serveur = retour a la valeur serveur", math.abs(last - -15) < 0.05)
	check(
		"lissage : echantillon non initialise = origine",
		select(3, RideSmooth.sample(RideSmooth.new(), 0, 0.016)) == 0
	)
end

-- 3. ANIMATION PROCEDURALE ----------------------------------------------------------------------------------------------
do
	local a = RideAnim.new()
	local maxPitchRun, minPitchRun = 0, 0
	for _ = 1, 120 do
		local o = RideAnim.step(a, 1 / 60, { State = "run", Speed01 = 0.8, Anger01 = 0 })
		maxPitchRun, minPitchRun = math.max(maxPitchRun, o.Pitch), math.min(minPitchRun, o.Pitch)
	end
	check("animation : balancement de course present et faible", maxPitchRun > 0.01 and maxPitchRun < 0.15)
	-- saut : cabrage (nez en l'air = tangage positif)
	local peak = 0
	for i = 1, 40 do
		local o = RideAnim.step(a, 1 / 60, { State = "jump", Speed01 = 0.8 })
		if i < 20 then
			peak = math.max(peak, o.Pitch)
		end
	end
	check("animation : cabrage au saut (nez leve)", peak > 0.15)
	-- atterrissage : ruade (nez bas) et ecrasement du cavalier
	local low, dip = 0, 0
	for _ = 1, 40 do
		local o = RideAnim.step(a, 1 / 60, { State = "run", Speed01 = 0.8 })
		low, dip = math.min(low, o.Pitch), math.max(dip, math.abs(o.RiderDip))
	end
	check("animation : ruade a l'atterrissage (nez baisse)", low < -0.1)
	check("animation : ecrasement du cavalier a l'atterrissage", dip > 0.05)
	-- le ressort revient au calme
	local calm
	for _ = 1, 240 do
		calm = RideAnim.step(a, 1 / 60, { State = "idle", Speed01 = 0 })
	end
	check(
		"animation : retour au calme (inclinaison ~ 0)",
		math.abs(calm.Pitch) < 0.01 and math.abs(calm.RiderDip) < 0.01
	)
	-- changement de monture : cabrage
	local b = RideAnim.new()
	RideAnim.swap(b)
	local pk = 0
	for _ = 1, 20 do
		pk = math.max(pk, RideAnim.step(b, 1 / 60, { State = "run", Speed01 = 0.5 }).Pitch)
	end
	check("animation : changement de monture = cabrage", pk > 0.2)
	-- etat « buck » : ruades repetees, toujours bornees
	local c = RideAnim.new()
	local hi, lo = -1, 1
	for _ = 1, 180 do
		local o = RideAnim.step(c, 1 / 60, { State = "buck", Speed01 = 0.5 })
		hi, lo = math.max(hi, o.Pitch), math.min(lo, o.Pitch)
	end
	check("animation : ruades repetees et bornees", hi > 0.2 and lo < -0.1 and hi <= 0.85 and lo >= -0.85)
	-- robustesse : entrees invalides
	local d = RideAnim.new()
	local o = RideAnim.step(d, 0 / 0, { State = 42, Speed01 = "x", Anger01 = 1 / 0 })
	check(
		"animation : entrees invalides sans NaN",
		o.Pitch == o.Pitch and o.Roll == o.Roll and o.RiderDip == o.RiderDip
	)
	local o2 = RideAnim.step(d, 1 / 60, nil)
	check("animation : sans entree = course par defaut", o2.Joints.RightHip ~= nil)
	-- pose assise : cuisses vers l'avant, genoux flechis, buste incline vers l'avant en course
	local e = RideAnim.new()
	local seated
	for _ = 1, 60 do
		seated = RideAnim.step(e, 1 / 60, { State = "run", Speed01 = 1 })
	end
	check(
		"pose assise : cuisses en avant, genoux flechis",
		seated.Joints.RightHip[1] > 0.8 and seated.Joints.RightKnee[1] < -0.5
	)
	check("pose assise : buste en avant a pleine vitesse", seated.Joints.Waist[1] < -0.2)
	check("pose assise : cavalier enfonce dans la selle", seated.SeatDrop > 0.5)
	local allBounded = true
	for _, angles in pairs(seated.Joints) do
		for _, v in ipairs(angles) do
			allBounded = allBounded and math.abs(v) <= 1.6
		end
	end
	check("pose assise : angles bornes", allBounded)
	local covered = true
	for key in pairs(RideAnim.R15Joints) do
		covered = covered and seated.Joints[key] ~= nil
	end
	check("pose assise : toutes les articulations R15 couvertes", covered)
end

-- 3b. SECOUSSE DE COLERE PLEINE (attribut Tantrum) : cabrage + ruades + tremblement ~1,2 s, puis retour au calme -----------------
do
	local a = RideAnim.new()
	for _ = 1, 60 do
		RideAnim.step(a, 1 / 60, { State = "run", Speed01 = 0.7 })
	end
	local hi, lo, rollMax, t, calmRoll, endedAt = -1, 1, 0, 0, 0, nil
	local zeroCross, prevSign = 0, 0
	for _ = 1, 150 do
		local on = t < 1.2 -- le serveur garde l'attribut vrai pendant Rules.TANTRUM_TIME
		local o = RideAnim.step(a, 1 / 60, { State = on and "buck" or "run", Speed01 = 0.7, Tantrum = on })
		t += 1 / 60
		if t <= 1.2 then
			hi, lo = math.max(hi, o.Pitch), math.min(lo, o.Pitch)
			rollMax = math.max(rollMax, math.abs(o.Roll))
			local sign = o.Roll > 0.02 and 1 or (o.Roll < -0.02 and -1 or 0)
			if sign ~= 0 and sign ~= prevSign then
				zeroCross += 1
				prevSign = sign
			end
		end
		if not o.Tantrum and not endedAt then
			endedAt = t
		end
		if t > 2.2 then
			calmRoll = math.max(calmRoll, math.abs(o.Roll))
		end
	end
	check("secousse : cabrage puis ruade (tangage des deux cotes)", hi > 0.3 and lo < -0.15)
	check("secousse : tremblement du corps visible (roulis)", rollMax > 0.08)
	check("secousse : bornes respectees", hi <= 0.85 and lo >= -0.85 and rollMax <= 0.35)
	check(
		"secousse : tremblement a basse frequence (< 10 Hz : pas de repliement a 60 images/s)",
		zeroCross >= 6 and zeroCross <= 2 * 10 * 1.2
	)
	check("secousse : terminee apres TANTRUM_TIME", endedAt ~= nil and math.abs(endedAt - RideAnim.TANTRUM_TIME) < 0.05)
	check("apres la secousse : retour au balancement normal (roulis < 0,06)", calmRoll < 0.06)
	-- attribut reste vrai plus longtemps (latence) : une seule secousse par front montant
	local b = RideAnim.new()
	local starts, was = 0, false
	for _ = 1, 240 do
		local o = RideAnim.step(b, 1 / 60, { State = "run", Speed01 = 0.5, Tantrum = true })
		if o.Tantrum and not was then
			starts += 1
		end
		was = o.Tantrum
	end
	check("secousse : un seul declenchement par front montant de l'attribut", starts == 1)
	check(
		"enveloppe de secousse : 0 hors fenetre, 1 au plateau",
		RideAnim.tantrumEnvelope(-1) == 0
			and RideAnim.tantrumEnvelope(5) == 0
			and RideAnim.tantrumEnvelope(0 / 0) == 0
			and RideAnim.tantrumEnvelope(0.5) == 1
	)
	-- agitation (jauge haute) : tremblement leger a 6 Hz, jamais l'ancien ~50 Hz replie
	local c = RideAnim.new()
	local crosses, ps, amp = 0, 0, 0
	for _ = 1, 120 do
		local o = RideAnim.step(c, 1 / 60, { State = "idle", Speed01 = 0, Anger01 = 1 })
		amp = math.max(amp, math.abs(o.Roll))
		local sign = o.Roll > 0.005 and 1 or (o.Roll < -0.005 and -1 or 0)
		if sign ~= 0 and sign ~= ps then
			crosses += 1
			ps = sign
		end
	end
	check(
		"agitation : tremblement leger (<= 0,05 rad) et lent (~6 Hz)",
		amp <= 0.05 and crosses >= 18 and crosses <= 30
	)
end

-- 4. GESTES DE SAUT / PLONGEON (sortie basique : un pouce pose immobile ne fait JAMAIS sauter) ----------------------------
do
	local T = TouchGesture
	local saddle, flying = { Flying = false }, { Flying = true, FlightStart = 0 }
	local g = T.new("Touch", 300, 600, 0)
	check("pouce immobile en selle : jamais de saut (0.3 s)", not T.ready(g, 0.3, saddle))
	check("pouce immobile en selle : jamais de saut (0.5 s, ancien appui long)", not T.ready(g, 0.55, saddle))
	check("pouce immobile en selle : jamais de saut (10 s)", not T.ready(g, 10, saddle))
	check("pouce immobile : hors course = rien", not T.ready(g, 5, nil))
	check("en selle : aucun delai d'appui (math.huge)", T.holdTime("Touch", false) == math.huge)
	-- en l'air : un toucher bref commence APRES le decollage suffit pour plonger
	local tap = T.new("Touch", 300, 600, 1)
	local fly1 = { Flying = true, FlightStart = 0.9 }
	check(
		"en l'air : toucher bref (HoldFlight) = plongeon",
		not T.ready(tap, 1.02, fly1) and T.ready(tap, 1.07, fly1)
	)
	T.fire(tap)
	check("en l'air : ne part qu'une fois", not T.ready(tap, 2, fly1))
	local early = T.new("Touch", 300, 600, 0.5)
	check("en l'air : doigt pose AVANT le saut = jamais de plongeon tout seul", not T.ready(early, 3, fly1))
	check(
		"en l'air : le maintien envoye dure au moins FlightTapHold (>= HoldMax serveur)",
		T.releaseDelay(0, 0.05, true) > 0
			and math.abs(T.releaseDelay(0, 0.05, true) - (T.Config.FlightTapHold - 0.05)) < 1e-9
			and T.releaseDelay(0, 1, true) == 0
			and T.releaseDelay(0, 0.01, false) == 0
	)
	local GC = require("../src/ReplicatedStorage/WildRush/GameConfig")
	check(
		"en l'air : FlightTapHold couvre le maintien serveur le plus long",
		T.Config.FlightTapHold >= GC.Flight.HoldMax
	)
	-- zone morte et swipe
	local h = T.new("Touch", 300, 600, 1)
	check("geste : tremblement du pouce dans la zone morte tolere", not T.move(h, 305, 596) and not h.Moved)
	check("geste : sortie de la zone morte = annulation", T.move(h, 300, 570) and h.Moved)
	check("geste : annule = jamais de plongeon", not T.ready(h, 3, flying))
	check("geste : annulation signalee une seule fois", not T.move(h, 300, 500))
	-- souris : en selle rien (ni clic court ni maintenu) ; en l'air clic = plongeon
	local m = T.new("Mouse", 500, 400, 0)
	check("souris : clic court en selle = rien", not T.ready(m, 0.15, saddle))
	check("souris : clic maintenu en selle = rien (plus de saut au clic)", not T.ready(m, 3, saddle))
	local m2 = T.new("Mouse", 500, 400, 1)
	T.move(m2, 515, 400)
	check("souris : mouvement de la souris annule", not T.ready(m2, 2, fly1))
	check("souris : tolerance plus serree que le tactile", T.Config.MouseDeadZone <= T.Config.DeadZone)
	-- touche explicite : toujours permise en course (saut en selle, plongeon en l'air), jamais hors course
	check("touche E : en selle = saut (alias silencieux)", T.keyAllowed(saddle))
	check("touche E : en l'air = plongeon", T.keyAllowed(flying))
	check("touche E : hors course = rien", not T.keyAllowed(nil))
	-- glissements : saut seulement si surtout vertical ; un glisser diagonal vers le haut ne change pas de voie
	check("glisser : seuils de l'audit (SwipeX 36 px)", T.Config.SwipeX == 36)
	check("glisser vertical 80 px = saut", T.classify(5, -80) == "up")
	check("glisser diagonal (60 haut, 50 cote) : ni saut ni voie", T.classify(50, -60) == nil)
	check("glisser lateral 40 px = voie", T.classify(-40, 5) == "left" and T.classify(40, -10) == "right")
	check("tremblement 20 px : rien", T.classify(20, -20) == nil and T.classify(0, -30) == nil)
	check("glisser vers le bas : jamais de saut", T.classify(0, 200) == nil)
	check("mouvement surtout vers le haut detecte", T.mostlyUp(10, -40) and not T.mostlyUp(40, -10))
	check(
		"plus de detection de cible cote client (barriere supprimee)",
		T.hasTarget == nil and T.Config.TargetAhead == nil and T.Config.HoldTouch == nil and T.Config.HoldMouse == nil
	)
end

-- 5. ECRAN DE FIN -----------------------------------------------------------------------------------------------------
do
	local ended = {
		Distance = 812,
		Best = 812,
		Coins = 1500,
		CoinsRun = 120,
		Captures = 2,
		Reason = "Obstacle",
		Breakdown = {
			Zone = "Savane",
			Mult = 1,
			Distance = 812,
			Crates = 6,
			CrateCoins = 120,
			MissionCoins = 40,
			PerkCoins = 10,
			Total = 170,
		},
	}
	local before = {
		SeasonPoints = 100,
		Level = {
			Id = 2,
			Objectives = {
				{ Kind = "RunDistance", Have = 400, Target = 1500, Stars = 0, Done = false },
				{ Kind = "Captures", Have = 1, Target = 3, Stars = 0, Done = false },
			},
		},
	}
	local after = {
		SeasonPoints = 180,
		Level = {
			Id = 2,
			Objectives = {
				{ Kind = "RunDistance", Have = 812, Target = 1500, Stars = 1, Done = false },
				{ Kind = "Captures", Have = 1, Target = 3, Stars = 0, Done = false },
			},
		},
	}
	local sm = RunSummary.build(ended, before, after, 700)
	check(
		"fin : titre selon la raison",
		sm.Title == "CHOC CONTRE UN OBSTACLE !" and RunSummary.title(nil) == "FIN DE COURSE"
	)
	check(
		"fin : caisses et pieces lues dans Breakdown",
		sm.Crates == 6 and sm.CrateCoins == 120 and sm.MissionCoins == 40 and sm.PerkCoins == 10 and sm.Total == 170
	)
	check(
		"fin : nouveau record (812 > 700)",
		sm.NewRecord and not RunSummary.build(ended, before, after, 900).NewRecord
	)
	check("fin : points de saison gagnes (+80)", sm.SeasonGain == 80 and sm.Season == 180)
	check(
		"fin : un objectif avance (Distance +412, 1 etoile)",
		#sm.Objectives == 1
			and sm.Objectives[1].Kind == "RunDistance"
			and sm.Objectives[1].Gain == 412
			and sm.Objectives[1].Stars == 1
	)
	check("fin : pas de passage de niveau", not sm.LevelUp)
	local rows = RunSummary.rows(sm, 1)
	local byLabel = {}
	for _, r in ipairs(rows) do
		byLabel[r.Label] = r.Value
	end
	check(
		"fin : lignes distance / caisses / total / captures / saison",
		byLabel["DISTANCE"] == "812\u{00A0}m"
			and byLabel["CAISSES DE PIÈCES"] == "6 · +120"
			and byLabel["TOTAL PIÈCES"] == "+170"
			and byLabel["CAPTURES"] == "2"
			and byLabel["POINTS DE SAISON"] == "+80"
	)
	check(
		"fin : lignes missions et habitats si > 0",
		byLabel["MISSIONS"] == "+40" and byLabel["HABITATS"] == "+10" and byLabel["NOUVEAU RECORD !"] ~= nil
	)
	local start = RunSummary.rows(sm, 0)
	check(
		"fin : compte a rebours : 0 au depart, nombre de lignes constant",
		start[1].Value == "0\u{00A0}m" and #start == #rows
	)
	local mid = RunSummary.rows(sm, 0.5)
	check(
		"fin : compte a rebours croissant",
		tonumber(string.match(mid[1].Value, "%d+")) > 0 and tonumber(string.match(mid[1].Value, "%d+")) < 812
	)
	local lines = RunSummary.objectiveLines(sm, function(k)
		return k == "RunDistance" and "Distance" or k
	end)
	check(
		"fin : ligne d'objectif avance",
		#lines == 1 and lines[1]:find("Distance") ~= nil and lines[1]:find("%+412") ~= nil
	)
	-- passage de niveau
	local after2 = { SeasonPoints = 180, Level = { Id = 3, Objectives = {} } }
	check(
		"fin : passage de niveau detecte",
		RunSummary.build(ended, before, after2, 700).LevelUp
			and RunSummary.objectiveLines(RunSummary.build(ended, before, after2, 700))[1]:find("NIVEAU") ~= nil
	)
	-- sans vues Progress ni Breakdown : jamais d'erreur
	local bare = RunSummary.build({ Distance = 50, Best = 80, CoinsRun = 30, Coins = 10 }, nil, nil, nil)
	check(
		"fin : sans Progress ni Breakdown",
		bare.SeasonGain == nil
			and #bare.Objectives == 0
			and bare.CrateCoins == 30
			and bare.Total == 30
			and not bare.NewRecord
	)
	local bareRows = RunSummary.rows(bare, 1)
	local hasSeason = false
	for _, r in ipairs(bareRows) do
		hasSeason = hasSeason or r.Label == "POINTS DE SAISON"
	end
	check("fin : pas de ligne saison sans donnees", not hasSeason)
	local noSeason = false
	for _, r in ipairs(RunSummary.rows(sm, 1, { Season = false })) do
		noSeason = noSeason or r.Label == "POINTS DE SAISON"
	end
	check("fin : ligne saison masquee par le drapeau (Season = false)", not noSeason)
	check("fin : milliers et metres au format unique", RunSummary.meters(12500) == "12\u{00A0}500\u{00A0}m")
	check(
		"fin : nom reel du boss dans le titre",
		RunSummary.title("Boss", "Elephant ancestral") == "ELEPHANT ANCESTRAL T’A ÉCRASÉ !"
			and RunSummary.title("Boss") == "LE BOSS T’A ÉCRASÉ !"
	)
	check(
		"fin : message vide = valeurs a zero",
		RunSummary.build(nil, nil, nil, nil).Distance == 0
			and RunSummary.build({ Distance = 0 / 0 }, nil, nil, nil).Distance == 0
	)
end

print(string.format("ridefeel : %d OK, %d echec(s)", passed, failed))
process.exit(failed == 0 and 0 or 1)
