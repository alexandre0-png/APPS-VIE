--!strict
-- FootLogic : décision PURE de l'état d'animation du personnage à pied (clips foot_*, lift_sit). Aucun accès Roblox.
-- Retourne nil quand le moteur ne doit pas piloter le corps (en l'air, à ski, assis sur un siège, mort, emote en cours) :
-- le script Animate d'origine reprend alors la main (voir Anim/AnimBinding : prise de contrôle comptée).
local FootLogic = {}

FootLogic.MOVE_ON = 0.8 -- studs/s : au-dessus, marche
FootLogic.MOVE_OFF = 0.4 -- hystérésis vers l'arrêt
FootLogic.RUN_ON = 12 -- studs/s : course
FootLogic.RUN_OFF = 10
FootLogic.WALK_REF = 7 -- vitesse de référence de foot_walk
FootLogic.RUN_REF = 15 -- vitesse de référence de foot_run
FootLogic.RATE_MIN, FootLogic.RATE_MAX = 0.6, 1.6

function FootLogic.new()
	return { moving = false, running = false }
end

-- a : { speed, grounded, riding, seated, dead, emoting, lifting, wantSkis } ; speed = vitesse horizontale réelle (studs/s)
-- Retourne state?, rate (multiplicateur de lecture du clip).
function FootLogic.decide(mem: any, a: any): (string?, number)
	if a.dead or a.riding or a.emoting then
		mem.moving, mem.running = false, false
		return nil, 1
	end
	if a.lifting then
		return "sit", 1
	end
	if a.seated or not a.grounded then
		mem.moving, mem.running = false, false
		return nil, 1
	end
	local speed = math.max(0, a.speed)
	if mem.moving then
		if speed < FootLogic.MOVE_OFF then
			mem.moving = false
		end
	elseif speed > FootLogic.MOVE_ON then
		mem.moving = true
	end
	if mem.running then
		if speed < FootLogic.RUN_OFF then
			mem.running = false
		end
	elseif speed >= FootLogic.RUN_ON then
		mem.running = true
	end
	if not mem.moving then
		mem.running = false
		return "idle", 1
	end
	local skis = a.wantSkis == true
	local ref = if mem.running then FootLogic.RUN_REF else FootLogic.WALK_REF
	local rate = math.clamp(speed / ref, FootLogic.RATE_MIN, FootLogic.RATE_MAX)
	if mem.running then
		return if skis then "runSkis" else "run", rate
	end
	return if skis then "walkSkis" else "walk", rate
end

-- Transition de la touche G (toggleRide) -> clip de chaussage à jouer, ou nil. before/after : { want, riding }.
function FootLogic.skiCue(before: any, after: any): string?
	if before.want == after.want then
		return nil
	end
	if after.want and not after.riding then
		return "don_skis" -- skis chaussés mais à pied (zone sans glisse)
	end
	if not after.want and (before.riding or before.want) then
		return "doff_skis"
	end
	return nil
end

return FootLogic
