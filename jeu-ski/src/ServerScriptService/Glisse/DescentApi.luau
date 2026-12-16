--!strict
-- DescentApi : interface SERVEUR de la descente libre mesurée par le serveur (DescentService + DescentValidator).
--
--   DescentApi.descentFinished:connect(fn(player, summary, req?))
--       summary = { trackId, distance (studs le long de l'axe, ≥ 0), durationSec, avgSpeed (≤ world.maxSpeed),
--                   fraction 0..1, completed: bool (départ ≤ startWindow et arrivée franchie), reason
--                   ("finished"|"off_track"|"jump"|"timeout"|"ended"), valid: bool, suspicious: int, factor?, cooldownSec? }
--       req = requête prête pour Progression.reportActivity (activity "descent", difficulty, factor, result "finish",
--             content = trackId, durationSec, discipline, txId "descent:<guid>:<userId>") ou nil (non récompensable,
--             invalide, ou délai entre deux récompenses non écoulé)
--   DescentApi.setHandler(fn?)  -- fn(player, summary, req?) : la session Économie prend la main sur le versement ;
--       DescentService n'appelle alors plus Progression.reportActivity. nil = versement par DescentService.
--   DescentApi.getLive(player) -- { trackId, distance, durationSec } ou nil

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)

local DescentApi = {}

DescentApi.descentFinished = Signal.new()
DescentApi.handler = nil :: ((Player, any, any?) -> ())?
DescentApi._live = nil :: ((Player) -> any)?

function DescentApi.setHandler(fn: ((Player, any, any?) -> ())?)
	DescentApi.handler = fn
end

function DescentApi.getLive(player: Player): any
	return if DescentApi._live then DescentApi._live(player) else nil
end

return DescentApi
