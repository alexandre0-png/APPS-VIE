--!strict
-- SnowboardController : spécificités du snowboard autour du moteur commun (GlissePhysics). Les sensations viennent
-- des paramètres GlisseConfig.disciplines.snowboard (transitions de carre, dérapage latéral, portance, switch).

local SnowboardController = {}

SnowboardController.id = "snowboard"
SnowboardController.label = "Snowboard"
SnowboardController.help =
	"Carre frontside plus franche que backside. Frein : dérapage latéral. Réception en switch possible."

-- De profil : regular = pied gauche devant (corps tourné vers la droite de la trajectoire), goofy = inverse.
-- En switch, la planche avance talon inversé : le corps garde son côté, la trajectoire est inversée.
function SnowboardController.bodyYaw(cfg: any, state: any): number
	local d = cfg.disciplines.snowboard
	local side = d.stanceSide or 1
	if state.switch then
		side = -side
	end
	return -d.stance * side
end

function SnowboardController.spray(state: any, snow: any): number
	local base = if state.skidding then 1 elseif state.carving then 0.55 else 0.15
	return math.clamp(base * snow.spray * math.clamp(state.speed / 45, 0, 1.5), 0, 1)
end

return SnowboardController
