--!strict
-- FreestyleApi : interface SERVEUR du freestyle pour les autres services (Compétitions, Missions, classements).
-- Les scores sont mesurés par le serveur (FreestyleService + FreestyleValidator) ; rien ne vient du client.
--
--   FreestyleApi.trickLanded:connect(fn(player, trick))
--       trick = { points: int 0..tricks.maxTrickScore, spin: 0|180..1080, flips: int (+ backflip, − frontflip, 0..±2),
--                 grab: string?, airTime: s, switch: bool, sketchy: bool }
--   FreestyleApi.sessionFinished:connect(fn(player, summary, plan?))
--       summary = { score: int 0..tricks.maxRunScore, tricksLanded, combosBanked, bestCombo, factor 0..1,
--                   durationSec, discipline, zone, suspicious: int, rejected = { [raison] = n } }
--       plan = { rewardKey = "freestyle", quality = factor, result = "finish", txId } ou nil (< minRunSeconds / minRewardScore)
--   FreestyleApi.setContestHandler(player, fn?)  -- fn(summary, plan?) : une compétition prend la main sur la fin de
--       session (classement, récompense via Progression.reportPlan avec SON txId) ; FreestyleService ne verse alors
--       rien lui-même. nil = retour au versement libre. Le handler est retiré au départ du joueur.
--   FreestyleApi.endSession(player, interrupted?)  -- termine la session en cours (fin de manche d'un concours),
--       déclenche sessionFinished. interrupted = true (retour au départ) : combo en cours perdu si le joueur est en l'air.
--   FreestyleApi.getLive(player)     -- { score (encaissé), combo (en cours), tricksLanded, startedAt } ou nil
-- Signaux : Shared.Signal (connect / fire), écouteurs isolés.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Signal)

local FreestyleApi = {}

FreestyleApi.trickLanded = Signal.new()
FreestyleApi.sessionFinished = Signal.new()

local handlers: { [Player]: ((any, any?) -> ())? } = {}
FreestyleApi._end = nil :: ((Player, boolean?) -> ())?
FreestyleApi._live = nil :: ((Player) -> any)?

function FreestyleApi.setContestHandler(player: Player, fn: ((any, any?) -> ())?)
	handlers[player] = fn
end

function FreestyleApi.contestHandler(player: Player): ((any, any?) -> ())?
	return handlers[player]
end

function FreestyleApi.clear(player: Player)
	handlers[player] = nil
end

function FreestyleApi.endSession(player: Player, interrupted: boolean?)
	if FreestyleApi._end then
		FreestyleApi._end(player, interrupted)
	end
end

function FreestyleApi.getLive(player: Player): any
	return if FreestyleApi._live then FreestyleApi._live(player) else nil
end

return FreestyleApi
