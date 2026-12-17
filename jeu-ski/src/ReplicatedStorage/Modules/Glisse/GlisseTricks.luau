--!strict
-- GlisseTricks : figures et combos, logique pure partagée (client : affichage ; serveur : score validé).
-- Une figure = une phase en l'air réceptionnée : rotation (multiple de 180°), grab éventuel, temps de vol, switch,
-- qualité de réception. Les combos enchaînent des figures séparées de moins de `combo.window` secondes au sol ;
-- une chute annule le combo en cours. Le score d'une session est la somme des combos encaissés, plafonnée.
-- Toutes les valeurs viennent de GlisseConfig.tricks.

local Tricks = {}

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

local function clamp(x: number, a: number, b: number): number
	if x < a then
		return a
	elseif x > b then
		return b
	end
	return x
end

-- Rotation landée arrondie au multiple de 180° (dans la tolérance), bornée à maxSpinDeg ; 0 sinon.
function Tricks.spinDegrees(tc: any, airYaw: number): number
	if not finite(airYaw) then
		return 0
	end
	local a = math.abs(airYaw)
	local half = math.pi
	local n = math.floor(a / half + 0.5)
	if n < 1 then
		return 0
	end
	if math.abs(a - n * half) > tc.spinTolerance then
		return 0 -- réception entre deux demi-tours : rotation non comptée
	end
	return math.min(n * 180, tc.maxSpinDeg)
end

-- Nombre de saltos complets (signé : + = backflip, - = frontflip) d'une rotation cumulée, à flipTolerance près d'un
-- multiple de 360° ; 0 si la rotation tombe entre deux tours ou dépasse maxFlips.
function Tricks.flipCount(tc: any, airFlip: any): number
	if not finite(airFlip) then
		return 0
	end
	local turns = math.abs(airFlip) / (2 * math.pi)
	local k = math.floor(turns + 0.5)
	if k < 1 or k > tc.maxFlips or math.abs(turns - k) * 2 * math.pi > tc.flipTolerance then
		return 0
	end
	return if airFlip > 0 then k else -k
end

-- Évalue une phase en l'air. air = { airTime, airYaw, grab?, grabHold?, switch?, quality? }.
-- Retour : trick { points, spin, grab, airTime, switch, sketchy } ou nil (rien de notable).
function Tricks.evaluate(tc: any, air: any): any?
	local airTime = if finite(air.airTime) then air.airTime else 0
	if airTime < tc.minAirTime or airTime ~= airTime then
		return nil
	end
	local spin = Tricks.spinDegrees(tc, air.airYaw)
	local flips = Tricks.flipCount(tc, air.airFlip)
	local points = (tc.spins[spin] or 0) + (tc.flips[math.abs(flips)] or 0)
	local grab = nil
	if type(air.grab) == "string" and tc.grabs[air.grab] and finite(air.grabHold) and air.grabHold >= tc.grabMinHold then
		grab = air.grab
		points += tc.grabs[air.grab]
	end
	points += math.max(0, airTime - tc.minAirTime) * tc.airPointsPerSecond
	if spin == 0 and flips == 0 and airTime < tc.minAirTime * 2 then
		return nil -- ni rotation ni grand vol : pas une figure (un grab seul ne qualifie JAMAIS une figure)
	end
	if air.switch == true then
		points *= 1 + tc.switchBonus
	end
	local quality = if finite(air.quality) then clamp(air.quality, 0, 1) else 1
	local sketchy = quality < tc.sketchyQuality
	if sketchy then
		points *= 0.5
	end
	points = math.floor(clamp(points, 0, tc.maxTrickScore) + 0.5)
	return { points = points, spin = spin, flips = flips, grab = grab, airTime = airTime, switch = air.switch == true, sketchy = sketchy }
end

-- Détecteur de session -------------------------------------------------------------------------------------------
function Tricks.newSession(tc: any): any
	return {
		tc = tc,
		score = 0, -- combos encaissés
		combo = { tricks = {}, sum = 0, lastLand = -math.huge },
		tricksLanded = 0,
		grabsCounted = 0,
		combosBanked = 0,
		bestCombo = 0,
	}
end

local function comboMult(tc: any, n: number): number
	local counted = math.min(n, tc.combo.maxTricks)
	return math.min(tc.combo.maxMult, 1 + math.max(0, counted - 1) * tc.combo.multPerTrick)
end
Tricks.comboMult = comboMult

-- Valeur actuelle du combo en cours (non encaissé).
function Tricks.comboValue(sess: any): number
	local c = sess.combo
	if #c.tricks == 0 then
		return 0
	end
	return math.floor(c.sum * comboMult(sess.tc, #c.tricks) + 0.5)
end

-- Encaisse le combo en cours. Retour : points encaissés.
function Tricks.bank(sess: any): number
	local v = Tricks.comboValue(sess)
	if v > 0 then
		local room = sess.tc.maxRunScore - sess.score
		v = math.max(0, math.min(v, room))
		sess.score += v
		sess.combosBanked += 1
		sess.bestCombo = math.max(sess.bestCombo, v)
	end
	sess.combo = { tricks = {}, sum = 0, lastLand = -math.huge }
	return v
end

-- Décollage à l'instant t : si le combo a expiré (trop longtemps au sol), il est encaissé avant.
function Tricks.onTakeoff(sess: any, t: number)
	if finite(t) and #sess.combo.tricks > 0 and t - sess.combo.lastLand > sess.tc.combo.window then
		Tricks.bank(sess)
	end
end

-- Réception d'une phase en l'air à l'instant t. Retour : trick évalué ou nil.
function Tricks.onLand(sess: any, t: number, air: any): any?
	-- plafond de grabs comptés par session (le grab est déclaratif côté serveur)
	if air.grab ~= nil and sess.grabsCounted >= sess.tc.maxGrabsPerSession then
		air = table.clone(air)
		air.grab = nil
	end
	local trick = Tricks.evaluate(sess.tc, air)
	if trick and trick.grab then
		sess.grabsCounted += 1
	end
	if not trick then
		return nil
	end
	local c = sess.combo
	if finite(t) and #c.tricks > 0 and t - c.lastLand > sess.tc.combo.window then
		Tricks.bank(sess)
		c = sess.combo
	end
	table.insert(c.tricks, trick)
	c.sum += trick.points
	c.lastLand = if finite(t) then t else c.lastLand
	sess.tricksLanded += 1
	return trick
end

-- Grind (rail / boîte) terminé à l'instant t : figure de `points` (calculés par GlisseGrind.points, bornés), ajoutée
-- au combo comme une figure aérienne. Retour : trick ou nil.
function Tricks.onGrind(sess: any, t: number, duration: any, kind: any, points: any): any?
	if not finite(points) or points <= 0 then
		return nil
	end
	local trick = {
		points = math.floor(clamp(points, 0, sess.tc.maxTrickScore) + 0.5),
		spin = 0,
		flips = 0,
		grab = nil,
		grind = if finite(duration) then duration else 0,
		grindKind = if kind == "box" then "box" else "rail",
		airTime = 0,
		switch = false,
		sketchy = false,
	}
	local c = sess.combo
	if finite(t) and #c.tricks > 0 and t - c.lastLand > sess.tc.combo.window then
		Tricks.bank(sess)
		c = sess.combo
	end
	table.insert(c.tricks, trick)
	c.sum += trick.points
	c.lastLand = if finite(t) then t else c.lastLand
	sess.tricksLanded += 1
	return trick
end

-- Chute : le combo en cours est perdu.
function Tricks.onCrash(sess: any)
	sess.combo = { tricks = {}, sum = 0, lastLand = -math.huge }
end

-- Temps qui passe au sol : encaisse le combo quand la fenêtre est dépassée. Retour : points encaissés (0 sinon).
function Tricks.tick(sess: any, t: number): number
	local c = sess.combo
	if finite(t) and #c.tricks > 0 and t - c.lastLand > sess.tc.combo.window then
		return Tricks.bank(sess)
	end
	return 0
end

-- Fin de session : encaisse ce qui reste et renvoie le résumé.
function Tricks.finish(sess: any): any
	Tricks.bank(sess)
	return {
		score = sess.score,
		tricksLanded = sess.tricksLanded,
		combosBanked = sess.combosBanked,
		bestCombo = sess.bestCombo,
		factor = clamp(sess.score / sess.tc.runParScore, 0, 1),
	}
end

return Tricks
