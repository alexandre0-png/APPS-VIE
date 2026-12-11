-- TouchGesture : logique PURE des gestes « lasso » du client (aucun service Roblox, testable avec Lune).
-- Principe : le lasso est une intention explicite. Un doigt pose ou un clic maintenu ne declenche jamais rien tout seul :
--   * appui long STRICT (tactile 0.5 s, souris 0.4 s) sans sortir de la zone morte ;
--   * un doigt qui glisse (swipe : deplacement, saut) annule definitivement l'appui long de ce toucher ;
--   * en selle, il faut une cible a portee (animal sauvage devant) ; en l'air (saut-lasso en cours), le maintien est libre.
-- Le serveur revalide tout : ces regles ne protegent que le joueur contre un declenchement involontaire.
local TouchGesture = {}

TouchGesture.Config = {
	SwipeX = 22, -- px : glissement lateral (direction)
	SwipeUp = 60, -- px : glissement vers le haut (saut)
	DeadZone = 14, -- px : tolerance de tremblement du doigt pendant l'appui long
	MouseDeadZone = 10, -- px : idem souris
	HoldTouch = 0.5, -- s : appui long tactile
	HoldMouse = 0.4, -- s : clic maintenu (un clic court ne fait rien)
	TargetAhead = 95, -- studs : portee de detection d'une cible devant la monture
	TargetBehind = 12, -- studs : tolerance derriere (animal qui vient d'etre depasse)
	TargetSide = 45, -- studs : ecart lateral maximal
}

function TouchGesture.holdTime(kind: string): number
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

-- ctx = { Flying : boolean, HasTarget : boolean }. Vrai une seule fois, quand le lasso doit partir.
function TouchGesture.ready(g, now: number, ctx): boolean
	if g.Fired or g.Moved then
		return false
	end
	if now - g.T0 < TouchGesture.holdTime(g.Kind) then
		return false
	end
	return ctx ~= nil and (ctx.Flying == true or ctx.HasTarget == true)
end

-- Le lasso part : le geste ne repartira pas avant d'etre releve.
function TouchGesture.fire(g)
	g.Fired = true
end

-- Touche ou bouton explicite (E, X manette) : pas de duree, mais la regle « en selle sans cible = rien » reste.
function TouchGesture.keyAllowed(ctx): boolean
	return ctx ~= nil and (ctx.Flying == true or ctx.HasTarget == true)
end

-- Cible a portee : rider = {x,y,z} ; animals = liste de {x,z} (monde). L'avant de la piste est -Z.
function TouchGesture.hasTarget(rider, animals): boolean
	if not rider then
		return false
	end
	local c = TouchGesture.Config
	for _, a in ipairs(animals or {}) do
		local ahead = rider.z - a.z
		if ahead >= -c.TargetBehind and ahead <= c.TargetAhead and math.abs(a.x - rider.x) <= c.TargetSide then
			return true
		end
	end
	return false
end

return TouchGesture
