--!nocheck
-- Robustesse du serveur (audit final D) : chaque scenario execute le VRAI script serveur sur le faux runtime
-- (tests/lib/fakeserver.luau) et injecte une panne (erreur de module, echec de creation, requete au mauvais moment).
-- Limite : faux runtime (pas de physique, de replication ni de vrai DataStore) ; voir la note IMPL-ROBUSTESSE-SERVEUR.
local process = require("@lune/process")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function startRun(w, p)
	w.advance(1.1) -- GameConfig.RunStartCooldown
	w.fire(w.Remotes.Run, p)
	w.advance(0.3)
	return #w.events(p, "RunStarted")
end

-- 1. endRun protege : une erreur dans le calcul des recompenses n'empeche ni RunEnded, ni la sauvegarde, ni le nettoyage
do
	local w = FakeServer.new()
	local Progress = w.module("Services/Progress")
	local DataService = w.module("Services/DataService")
	local a = w.join(5001, "Ana")
	w.advance(1)
	check("1 : course demarree", startRun(w, a) == 1)
	local realOnRunEnd = Progress.onRunEnd
	Progress.onRunEnd = function()
		error("panne injectee dans le calcul des recompenses")
	end
	-- (a) reapparition du personnage en course : endRun(run, "Respawn")
	w.respawn(a)
	w.advance(0.5)
	local ended = w.events(a, "RunEnded")
	check("1a : RunEnded envoye malgre l'erreur de recompense", #ended == 1)
	check("1a : valeurs de repli lisibles", ended[1] ~= nil and type(ended[1][3].Distance) == "number" and type(ended[1][3].Breakdown) == "table")
	check("1a : une nouvelle course demarre ensuite", startRun(w, a) == 2)
	-- (b) erreur de course (Heartbeat) puis erreur de recompense : endRun(run, "Error") termine quand meme
	local Track = w.module("Services/Track")
	local realUpdate = Track.Update
	Track.Update = function()
		error("panne injectee dans la piste")
	end
	w.advance(0.3)
	Track.Update = realUpdate
	check("1b : RunEnded envoye apres une erreur de course", #w.events(a, "RunEnded") == 2)
	check("1b : une nouvelle course demarre ensuite", startRun(w, a) == 3)
	-- (c) depart en pleine course : sauvegarde, verrou, slot et piste liberes malgre l'erreur
	local writesBefore = w.dsWrites()
	local errorsBefore = w.threadErrors()
	w.leave(a)
	w.advance(2)
	check("1c : aucune erreur non rattrapee au depart", w.threadErrors() == errorsBefore)
	check("1c : sauvegarde finale ecrite", w.dsWrites() > writesBefore)
	check("1c : piste detruite", w.trackFolder(a) == nil)
	check("1c : profil oublie", DataService.get(a) == nil)
	Progress.onRunEnd = realOnRunEnd
	local a2 = w.join(5001, "Ana")
	w.advance(1.5)
	local prof = DataService.get(a2)
	check("1c : verrou rendu (reconnexion acceptee)", prof ~= nil and prof.Loaded and not prof.LockBusy and not prof.Failed)
	check("1c : slot libere (piste recreee)", w.trackFolder(a2) ~= nil)
end

print(string.format("robustesse : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
