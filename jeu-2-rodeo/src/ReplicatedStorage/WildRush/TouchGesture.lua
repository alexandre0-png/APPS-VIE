-- TouchGesture : logique PURE des gestes « saut / plongeon » du client (aucun service Roblox, testable avec Lune).
-- v87 (retour Studio) : le saut n'est JAMAIS conditionne a une cible (plus de « AUCUNE CIBLE A PORTEE »).
--   * en selle : appui long STRICT (tactile 0.5 s, souris 0.4 s) sans sortir de la zone morte = saut (un pouce pose ou un
--     clic court ne declenche rien) ; glisser vers le haut / Espace / R2-A = saut immediat ;
--   * en l'air : toucher / clic bref (HoldFlight) = PLONGEON vers l'animal le plus proche devant/en dessous (le serveur
--     choisit la cible) ; le maintien envoye dure au moins FlightTapHold (un toucher rapide suffit) ;
--   * un doigt qui glisse (swipe : deplacement) annule definitivement l'appui de ce toucher.
-- Le serveur revalide tout : ces regles ne protegent que le joueur contre un declenchement involontaire.
local TouchGesture = {}

TouchGesture.Config = {
	SwipeX = 22, -- px : glissement lateral (direction)
	SwipeUp = 60, -- px : glissement vers le haut (saut)
	DeadZone = 14, -- px : tolerance de tremblement du doigt pendant l'appui long
	MouseDeadZone = 10, -- px : idem souris
	HoldTouch = 0.5, -- s : appui long tactile (en selle)
	HoldMouse = 0.4, -- s : clic maintenu (en selle ; un clic court ne fait rien)
	HoldFlight = 0.06, -- s : en l'air, un toucher / clic bref suffit pour plonger
	FlightTapHold = 0.2, -- s : duree minimale du maintien envoye en l'air (>= GameConfig.Flight.HoldMax)
}

function TouchGesture.holdTime(kind: string, flying: boolean?): number
	if flying then
		return TouchGesture.Config.HoldFlight
	end
	if kind == "Mouse" then
		return TouchGesture.Config.HoldMouse
	end
	return TouchGesture.Config.HoldTouch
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

-- ctx = { Flying : boolean }. Vrai une seule fois, quand le saut (en selle) ou le plongeon (en l'air) doit partir.
-- Aucune condition de cible : seul le contexte (nil = pas en course) bloque.
function TouchGesture.ready(g, now: number, ctx): boolean
	if g.Fired or g.Moved or ctx == nil then
		return false
	end
	return now - g.T0 >= TouchGesture.holdTime(g.Kind, ctx.Flying == true)
end

-- Le geste part : il ne repartira pas avant d'etre releve.
function TouchGesture.fire(g)
	g.Fired = true
end

-- Touche ou bouton explicite (E, X manette) : toujours permis en course (saut en selle, plongeon en l'air).
function TouchGesture.keyAllowed(ctx): boolean
	return ctx ~= nil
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
