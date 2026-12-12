-- TouchGesture : logique PURE des gestes « saut / plongeon » du client (aucun service Roblox, testable avec Lune).
-- Sortie basique (audit B n°1 : morts involontaires sur mobile) : un pouce POSE IMMOBILE ne fait JAMAIS rien.
--   * en selle : saut seulement sur geste EXPLICITE : glisser vers le haut (surtout vertical, classify), Espace, A / R2
--     manette, ou la touche E. Plus aucun « appui long = saut » (ni tactile, ni souris).
--   * en l'air : un NOUVEAU toucher / clic (commence apres le decollage, ex. un second doigt) = PLONGEON vers l'animal le plus
--     proche (le serveur choisit la cible) ; le maintien envoye dure au moins FlightTapHold (un toucher rapide suffit).
--     Un doigt deja pose avant le saut ne plonge pas tout seul.
--   * un doigt qui glisse annule definitivement l'appui de ce toucher ; un glisser surtout vertical ne change pas de voie.
-- Le serveur revalide tout : ces regles ne protegent que le joueur contre un declenchement involontaire.
local TouchGesture = {}

TouchGesture.Config = {
	SwipeX = 36, -- px : glissement lateral (direction)
	SwipeUp = 60, -- px : glissement vers le haut (saut), et au moins 2 fois plus vertical que lateral
	DeadZone = 14, -- px : tolerance de tremblement du doigt pour le toucher en l'air
	MouseDeadZone = 10, -- px : idem souris
	HoldFlight = 0.06, -- s : en l'air, un toucher / clic bref suffit pour plonger
	FlightTapHold = 0.2, -- s : duree minimale du maintien envoye en l'air (>= GameConfig.Flight.HoldMax)
}

-- Delai avant que l'appui parte : en l'air seulement (bref) ; en selle jamais (math.huge).
function TouchGesture.holdTime(_kind: string, flying: boolean?): number
	if flying then
		return TouchGesture.Config.HoldFlight
	end
	return math.huge
end

-- Nouveau geste : kind = "Touch" | "Mouse".
function TouchGesture.new(kind: string, x: number, y: number, now: number)
	return { Kind = kind, X0 = x, Y0 = y, T0 = now, Moved = false, Fired = false }
end

-- Position courante du pointeur. Retourne true quand le geste vient de quitter la zone morte (annulation definitive).
function TouchGesture.move(g, x: number, y: number): boolean
	if g.Moved then
		return false
	end
	local dead = g.Kind == "Mouse" and TouchGesture.Config.MouseDeadZone or TouchGesture.Config.DeadZone
	local dx, dy = x - g.X0, y - g.Y0
	if dx * dx + dy * dy > dead * dead then
		g.Moved = true
		return true
	end
	return false
end

-- ctx = { Flying : boolean, FlightStart : instant du decollage }. Vrai une seule fois, quand le plongeon doit partir :
-- en l'air, geste immobile commence APRES le decollage et tenu HoldFlight. En selle : jamais (le saut est un geste explicite).
function TouchGesture.ready(g, now: number, ctx): boolean
	if g.Fired or g.Moved or ctx == nil or ctx.Flying ~= true then
		return false
	end
	if type(ctx.FlightStart) == "number" and g.T0 < ctx.FlightStart then
		return false -- doigt pose avant le saut : jamais de plongeon tout seul
	end
	return now - g.T0 >= TouchGesture.holdTime(g.Kind, true)
end

-- Le geste part : il ne repartira pas avant d'etre releve.
function TouchGesture.fire(g)
	g.Fired = true
end

-- Touche ou bouton explicite (E, X manette) : toujours permis en course (saut en selle, plongeon en l'air).
function TouchGesture.keyAllowed(ctx): boolean
	return ctx ~= nil
end

-- Glissement depuis le point de depart du segment : "up" (saut), "left" / "right" (direction) ou nil.
-- Saut : au moins SwipeUp vers le haut ET au moins 2 fois plus vertical que lateral. Direction : au moins SwipeX de cote
-- et plus lateral que vertical vers le haut (un glisser diagonal vers le haut ne change pas de voie).
function TouchGesture.classify(dx: number, dy: number): string?
	local up = -dy
	if up >= TouchGesture.Config.SwipeUp and up >= 2 * math.abs(dx) then
		return "up"
	end
	if math.abs(dx) >= TouchGesture.Config.SwipeX and math.abs(dx) > up then
		return dx < 0 and "left" or "right"
	end
	return nil
end

-- Le mouvement est-il surtout vers le haut (aucun changement de voie pendant ce glisser) ?
function TouchGesture.mostlyUp(dx: number, dy: number): boolean
	return -dy > math.abs(dx)
end

-- Relache d'un maintien en l'air : delai restant avant d'envoyer « relache » (0 = tout de suite).
-- pressedAt : instant de l'appui ; flying : appui fait en l'air. En selle, la relache est immediate.
function TouchGesture.releaseDelay(pressedAt: number, now: number, flying: boolean?): number
	if not flying then
		return 0
	end
	return math.max(0, TouchGesture.Config.FlightTapHold - (now - pressedAt))
end

return TouchGesture
