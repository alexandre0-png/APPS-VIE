-- PauseRules : PAUSE SOLO de la course (logique PURE, testee sous Lune : tests/pausesolo.luau). Le serveur decide de tout.
-- Pendant la pause, la course du joueur est GELEE cote serveur (stepRun n'est plus appele pour lui : ni distance, ni
-- pieces, ni capture, ni colere, ni protection, ni boss ne progressent ; les autres joueurs ne sont pas touches).
-- Reprise : le client demande, le serveur lance un compte a rebours 3-2-1 (toujours gele) puis relance la course.
-- Garde-fous (jamais un moyen de gagner du temps, des pieces ou de contourner une regle) :
--  * le temps gele est retire de la duree de course (FrozenTotal, comme l'offre « Continuer ? ») et de l'horloge des
--    sauvages (PauseTotal) ;
--  * refusee en vol, en chute, pendant un petit saut, l'atterrissage, une protection (depart, revive), une secousse de
--    colere ou son avertissement, le boss, l'entrainement, l'offre de revive, et si un obstacle est tout proche devant ;
--  * la reprise ne donne AUCUNE protection ; au plus MaxPerRun pauses par course, MinRunBetween s de course entre deux ;
--  * au-dela de MaxPause s, reprise automatique (compte a rebours) : une course ne reste jamais gelee indefiniment.
local PauseRules = {}

PauseRules.MaxPerRun = 3
PauseRules.MinRunBetween = 20 -- s de course REELLEMENT jouee (horloge de course) apres le depart et apres chaque reprise
PauseRules.Countdown = 3 -- s : compte a rebours 3-2-1 avant la reprise (course toujours gelee)
PauseRules.MaxPause = 120 -- s : au-dela, reprise automatique
PauseRules.LandingGuard = 1.0 -- s apres un atterrissage : pas de pause (le delai de saut ne peut pas etre raccourci)
PauseRules.ClearAhead = 26 -- studs : un obstacle plus proche devant (dans le couloir du joueur) interdit la pause
PauseRules.ClearAheadTime = 0.8 -- s : ... ou a moins de 0,8 s de course a la vitesse actuelle
PauseRules.ClearSide = 6 -- studs : demi-largeur du couloir examine

-- Raisons de refus (cle courte envoyee au client, texte dans Reasons).
PauseRules.Reasons = {
	inactive = "Pas de course en cours.",
	tutorial = "Pas de pause pendant l'entraînement.",
	revive = "Pas de pause pendant « Continuer ? ».",
	paused = "Déjà en pause.",
	air = "Pas de pause en l'air.",
	landing = "Pas de pause à l'atterrissage.",
	protect = "Pas de pause pendant la protection.",
	anger = "Pas de pause pendant la colère.",
	boss = "Pas de pause contre le boss.",
	danger = "Obstacle trop proche !",
	limit = "Plus de pause pour cette course.",
	wait = "Pause bientôt disponible.",
}

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Un obstacle (non detruit) est-il devant le joueur, dans son couloir, a moins de max(ClearAhead, vitesse * ClearAheadTime) ?
-- La course va vers -Z : « devant » = o.Z < z.
function PauseRules.dangerAhead(x: number, z: number, speed: number, obstacles): boolean
	local reach = math.max(PauseRules.ClearAhead, finite(speed, 0) * PauseRules.ClearAheadTime)
	for _, o in ipairs(obstacles or {}) do
		if not o.Destroyed and type(o.X) == "number" and type(o.Z) == "number" then
			local ahead = z - o.Z
			if ahead > -4 and ahead < reach and math.abs(o.X - x) < PauseRules.ClearSide + (o.W or 0) / 2 then
				return true
			end
		end
	end
	return false
end

-- ctx : instantane de la course cote serveur (booleens et nombres simples, voir le serveur). Retourne ok, raison.
function PauseRules.canPause(ctx): (boolean, string?)
	if type(ctx) ~= "table" or not ctx.Active then
		return false, "inactive"
	end
	if ctx.Tutorial then
		return false, "tutorial"
	end
	if ctx.PendingRevive then
		return false, "revive"
	end
	if ctx.Paused then
		return false, "paused"
	end
	if (ctx.Used or 0) >= PauseRules.MaxPerRun then
		return false, "limit"
	end
	if ctx.Flight or ctx.Fall or ctx.JumpT then
		return false, "air"
	end
	if ctx.Switch or finite(ctx.SinceLand, math.huge) < PauseRules.LandingGuard then
		return false, "landing"
	end
	if ctx.Protect then
		return false, "protect"
	end
	if ctx.Tantrum or ctx.AngerWarned or ctx.AngerFx or ctx.AngerThrow then
		return false, "anger"
	end
	if ctx.Boss then
		return false, "boss"
	end
	if finite(ctx.RunClock, 0) - finite(ctx.LastResume, 0) < PauseRules.MinRunBetween then
		return false, "wait"
	end
	if ctx.Danger then
		return false, "danger"
	end
	return true, nil
end

-- ETAT de pause d'une course : nil (en course) ou { Phase = "paused" | "countdown", Since, ResumeAt }.
function PauseRules.start(now: number)
	return { Phase = "paused", Since = finite(now, 0), ResumeAt = nil }
end

-- Demande de reprise : lance le compte a rebours (une seule fois). Retourne true si le compte a rebours demarre.
function PauseRules.requestResume(p, now: number): boolean
	if type(p) ~= "table" or p.Phase ~= "paused" then
		return false
	end
	p.Phase, p.ResumeAt = "countdown", finite(now, 0) + PauseRules.Countdown
	return true
end

-- A chaque pas serveur : "countdown" (reprise automatique au-dela de MaxPause), "resume" (fin du compte a rebours) ou nil.
function PauseRules.step(p, now: number): string?
	if type(p) ~= "table" then
		return nil
	end
	now = finite(now, 0)
	if p.Phase == "paused" and now - p.Since >= PauseRules.MaxPause then
		PauseRules.requestResume(p, now)
		return "countdown"
	end
	if p.Phase == "countdown" and now >= (p.ResumeAt or math.huge) then
		return "resume"
	end
	return nil
end

-- Chiffre a afficher pendant le compte a rebours (3, 2, 1 ; 0 = fini).
function PauseRules.countdownDigit(left: number): number
	left = finite(left, 0)
	if left <= 0 then
		return 0
	end
	return math.clamp(math.ceil(left - 1e-6), 1, PauseRules.Countdown)
end

return PauseRules
