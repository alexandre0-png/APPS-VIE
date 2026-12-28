--!strict
-- DescentApi : MESURE SERVEUR de la descente libre (DescentService + DescentValidator). Aucun versement ici :
-- le service Descent de la session Économie s'abonne et décide de la récompense (Progression.reportActivity).
--
--   DescentApi.descentFinished:connect(fn(player, summary, req?))
--       summary = { trackId, distance (studs le long de l'axe, 0..longueur), durationSec, avgSpeed (≤ world.maxSpeed),
--                   fraction 0..1, completed: bool (départ ≤ descent.startWindow et arrivée franchie), reason
--                   ("finished"|"off_track"|"jump"|"timeout"|"ended"), valid: bool, suspicious: int, factor?,
--                   maxSpeed (studs/s mesurés par le serveur, ≤ world.maxSpeed), tricksLanded (figures VALIDÉES par le
--                   serveur pendant la descente, snowpark), trickScore (somme de leurs points, chacun ≤ maxTrickScore) }
--       req = PROPOSITION de requête pour Progression.reportActivity (activity "descent", difficulty, factor, result
--             "finish", content = trackId, durationSec, discipline, txId "descent:<guid>:<userId>"), ou nil si la mesure
--             n'est pas récompensable (invalide, < 20 s, < 25 % de la piste). Économie reste libre de l'utiliser.
--   DescentApi.setHandler(fn?) -- fn(player, summary, req?) appelé à chaque fin de descente (service Descent
--       d'Économie : record, Progression.reportActivity, missions). La Glisse ne verse JAMAIS rien elle-même.
--   DescentApi.getLive(player) -- { trackId, distance, durationSec } ou nil
--   DescentApi.lastTrack(player) -- identifiant de la piste de la dernière descente mesurée (terminée ou interrompue), ou nil
--
-- summary.countable = true : descente VALIDE (mêmes seuils que la récompense : part de piste, durée, vitesse), qu'elle soit payée
-- ou non (délai en cours : req nil et summary.cooldownSec) ; elle compte alors pour les missions, le défi du jour et les succès.
-- summary.discipline = discipline de la descente comptée.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)

local DescentApi = {}

DescentApi.descentFinished = Signal.new()
DescentApi._live = nil :: ((Player) -> any)?
DescentApi._last = nil :: ((Player) -> string?)?
DescentApi.handler = nil :: ((Player, any, any?) -> ())?

function DescentApi.setHandler(fn: ((Player, any, any?) -> ())?)
	DescentApi.handler = fn
end

function DescentApi.getLive(player: Player): any
	return if DescentApi._live then DescentApi._live(player) else nil
end

function DescentApi.lastTrack(player: Player): string?
	return if DescentApi._last then DescentApi._last(player) else nil
end

return DescentApi
