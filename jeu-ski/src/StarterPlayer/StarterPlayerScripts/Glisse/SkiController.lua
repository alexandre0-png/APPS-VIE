--!strict
-- SkiController : spécificités du ski autour du moteur commun (GlissePhysics). Les sensations viennent des
-- paramètres GlisseConfig.disciplines.ski ; ce module fournit l'orientation du corps, les effets et le texte d'aide.

local SkiController = {}

SkiController.id = "ski"
SkiController.label = "Ski"
SkiController.help =
	"Carving : virage progressif sans frein. Frein : chasse-neige lent, dérapage rapide. Bâtons : avant à l'arrêt."

-- Rotation du corps par rapport à la trajectoire : face à la pente.
function SkiController.bodyYaw(_cfg: any, _state: any): number
	return 0
end

-- Intensité des projections de neige (0..1) selon l'état physique.
function SkiController.spray(state: any, snow: any): number
	local base = if state.skidding then 0.9 elseif state.carving then 0.45 elseif state.plowing then 0.35 else 0.1
	return math.clamp(base * snow.spray * math.clamp(state.speed / 50, 0, 1.5), 0, 1)
end

return SkiController
