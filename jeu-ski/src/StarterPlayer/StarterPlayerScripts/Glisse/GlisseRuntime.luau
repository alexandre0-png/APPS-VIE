--!strict
-- GlisseRuntime : API publique côté client de la glisse, pour les systèmes du lot suivant (TrickSystem, tutoriel,
-- compétitions côté client). Remplie par GlisseClient ; lecture seule pour les autres modules.
--
--   GlisseRuntime.events:connect(function(event, state) ... end)  (Shared.Signal du socle)
--       event.type ∈ takeoff | land | jump | crash | getup | collide | nan_recovered | chrono_start | chrono_finish | trick
--       trick : trick (figure réussie, GlisseTricks : spin, flips, grab, grind)
--       land : airTime, airYaw (rotation cumulée, rad), impact, misalign, switch, quality (0..1)
--   GlisseRuntime.getState()      -> état GlissePhysics courant (ne pas modifier) ou nil
--   GlisseRuntime.getDiscipline() -> "ski" | "snowboard" | "none"
--   GlisseRuntime.setSpin(axis)   -> rotation de figure en l'air (-1..1), consommée à chaque image : À APPELER À
--                                    CHAQUE IMAGE tant que la rotation est maintenue
--   land.misalignIgnored = true    -> réception trop lente pour évaluer l'alignement : ne pas noter de figure
--   GlisseRuntime.setGrab(name?)  -> accroche visuelle de grab (réservé, sans effet physique)
-- Aucune récompense ne doit être accordée côté client à partir de ces événements : le serveur valide.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Signal"))

local GlisseRuntime = {}

GlisseRuntime.events = Signal.new()
GlisseRuntime._state = nil :: any
GlisseRuntime._discipline = "none"
GlisseRuntime.spinAxis = 0
GlisseRuntime.grab = nil :: string?

function GlisseRuntime.getState(): any
	return GlisseRuntime._state
end

function GlisseRuntime.getDiscipline(): string
	return GlisseRuntime._discipline
end

function GlisseRuntime.setSpin(axis: number)
	if type(axis) == "number" and axis == axis then
		GlisseRuntime.spinAxis = math.clamp(axis, -1, 1)
	end
end

function GlisseRuntime.setGrab(name: string?)
	GlisseRuntime.grab = name
end

return GlisseRuntime
