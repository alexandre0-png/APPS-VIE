-- Classements partagés (OrderedDataStore) : DataStore indisponible, budgets, file bornée, pas de boucle bloquante.
-- Couvre LiveBoardStore (course hebdomadaire) et GlobalBoards en mode asynchrone (courses, batailles, concours).
local H = require("./lib/harness")
local Store = require("../src/ServerScriptService/Live/LiveBoardStore")
local LiveCore = require("../src/ServerScriptService/Live/LiveCore")
local Boards = require("../src/ServerScriptService/Competitions/GlobalBoards")

-- Horloge + ordonnanceur factices : spawn exécute tout de suite jusqu'au 1er wait ; les wait avancent le temps, avec garde-fou.
local function world()
	local w = { t = 1000, waits = 0, ds = { data = {}, down = false, budget = true, writes = 0, reads = 0 } }
	function w.clock()
		return w.t
	end
	function w.wait(s)
		w.waits += 1
		if w.waits > 5000 then
			error("boucle sans fin : trop d'attentes")
		end
		w.t += s
	end
	function w.spawn(f, ...)
		return f(...)
	end
	w.adapter = {
		write = function(board, userId, ms)
			w.ds.writes += 1
			if w.ds.down or not w.ds.budget then
				return false
			end
			w.ds.data[board] = w.ds.data[board] or {}
			local old = w.ds.data[board][userId]
			if old == nil or ms < old then
				w.ds.data[board][userId] = ms
			end
			return true
		end,
		read = function(board, _count)
			w.ds.reads += 1
			if w.ds.down or not w.ds.budget then
				return nil
			end
			local rows = {}
			for uid, ms in w.ds.data[board] or {} do
				table.insert(rows, { userId = uid, ms = ms })
			end
			return rows
		end,
	}
	return w
end

local function newStore(w, extra)
	local o = { adapter = w.adapter, clock = w.clock, spawn = w.spawn, wait = w.wait, insert = LiveCore.boardInsert, boardSize = 10 }
	for k, v in extra or {} do
		o[k] = v
	end
	return Store.new(o)
end

H.test("DataStore en panne : submit et rows ne bloquent pas, le classement local s'affiche, la file est bornée", function()
	local w = world()
	w.ds.down = true
	local threads = {}
	local s = newStore(w, {
		maxPending = 10,
		spawn = function(f)
			table.insert(threads, f)
		end,
	})
	local waits0 = w.waits
	for uid = 1, 40 do
		s:submit("W1_a", uid, 100 - uid)
	end
	H.eq(w.waits - waits0, 0, "submit ne cède jamais la main")
	H.eq(#threads, 1, "un seul thread de vidage")
	local rows = s:rows("W1_a")
	H.ok(#rows == 10 and rows[1].userId == 40, "classement local trié et borné à boardSize")
	H.ok(s.pendingCount <= 10, "file bornée : " .. s.pendingCount)
	H.ok(s.stats.dropped >= 30, "les plus anciennes sont évincées : " .. s.stats.dropped)
	local t0 = w.t
	threads[1]() -- le thread de vidage s'exécute : réessais puis abandon, avec des attentes finies
	H.eq(s.pendingCount, 0, "écritures abandonnées après maxTries")
	H.ok(not s.draining, "thread de vidage terminé (pas de boucle permanente)")
	H.ok(w.t - t0 < 600, "temps simulé fini : " .. (w.t - t0))
end)

H.test("reprise du DataStore : les écritures en file passent, meilleur temps conservé, relecture partagée", function()
	local w = world()
	w.ds.down = true
	local runs = {}
	local s = newStore(w, {
		spawn = function(f)
			table.insert(runs, f)
		end,
	}) -- aucun thread automatique : on pilote les passes à la main
	s:submit("W1_a", 7, 90)
	s:submit("W1_a", 7, 80) -- meilleur temps : une seule entrée en file
	s:submit("W1_a", 7, 95) -- moins bon : ignoré
	H.eq(s.pendingCount, 1, "1 entrée par joueur et par tableau")
	H.eq(s:drainOnce(), 1, "1re tentative échoue (DataStore en panne)")
	H.eq(s.pendingCount, 1, "toujours en file")
	w.ds.down = false
	H.eq(s:drainOnce(), 0, "attente croissante : pas de nouvelle tentative avant nextAt")
	w.t += 10
	H.eq(s:drainOnce(), 1, "tentative après l'attente")
	H.eq(s.pendingCount, 0, "écrite")
	H.eq(w.ds.data["W1_a"][7], 80000, "meilleur temps en millisecondes")
	-- un autre serveur a écrit un meilleur temps : fusionné avec le local à la lecture
	w.ds.data["W1_a"][9] = 70000
	w.t += 100
	s:rows("W1_a") -- lance la relecture partagée
	runs[#runs]()
	local rows = s:rows("W1_a")
	H.eq(rows[1].userId, 9)
	H.eq(rows[2].userId, 7)
end)

H.test("budget : au plus perPass écritures par passe, lectures dédoublonnées et attente après échec", function()
	local w = world()
	local s = newStore(w, { spawn = function() end, perPass = 5 })
	for uid = 1, 30 do
		s:submit("W1_b", uid, 50 + uid)
	end
	H.eq(s:drainOnce(), 5, "5 écritures par passe")
	H.eq(w.ds.writes, 5, "budget respecté")
	-- 50 affichages simultanés = une seule lecture partagée
	local w2 = world()
	local pending = {}
	local s2 = newStore(w2, {
		spawn = function(f)
			table.insert(pending, f)
		end,
		wait = function() end,
	})
	for _ = 1, 50 do
		s2:rows("W1_c")
	end
	H.eq(#pending, 1, "une seule lecture lancée")
	-- lecture en échec : pas de nouvelle lecture avant l'attente, puis attente doublée, plafonnée
	w2.ds.down = true
	pending[1]()
	H.eq(w2.ds.reads, 1)
	for _ = 1, 20 do
		s2:rows("W1_c")
	end
	H.eq(#pending, 1, "attente de 15 s après l'échec")
	w2.t += 16
	s2:rows("W1_c")
	H.eq(#pending, 2, "relecture après l'attente")
	pending[2]()
	H.eq(s2.fails["W1_c"], 2)
	H.ok(s2.backoffUntil["W1_c"] - w2.t >= 30 - 1, "attente doublée")
	for _ = 1, 10 do
		w2.t += 130
		s2:rows("W1_c")
		pending[#pending]()
	end
	H.ok(s2.backoffUntil["W1_c"] - w2.t <= s2.readBackoffMax, "attente plafonnée")
end)

H.test("mémoire bornée : tableaux locaux limités à maxBoards, file sans doublon", function()
	local w = world()
	local s = newStore(w, { spawn = function() end, maxBoards = 3 })
	for week = 1, 20 do
		s:submit("W" .. week .. "_x", 1, 60)
		s:rows("W" .. week .. "_x")
	end
	local n = 0
	for _ in s.memory do
		n += 1
	end
	H.eq(n, 3, "3 tableaux gardés")
	H.ok(#s.order == 3, "ordre borné")
	local r = 0
	for _ in s.remote do
		r += 1
	end
	H.ok(r <= 3, "caches distants bornés : " .. r)
end)

H.test("entrées invalides ignorées sans erreur", function()
	local w = world()
	local s = newStore(w, { spawn = function() end })
	s:submit("W1_a", "x" :: any, 5)
	s:submit("W1_a", 1, 0 / 0)
	s:submit("W1_a", 1, -3)
	H.eq(s.pendingCount, 0)
	H.eq(#s:rows("W1_z"), 0)
end)

H.test("fermeture : flush vide la file dans le délai donné et ne boucle pas si le DataStore reste en panne", function()
	local w = world()
	local s = newStore(w, { spawn = function() end })
	for uid = 1, 12 do
		s:submit("W1_f", uid, 60 + uid)
	end
	H.eq(s:flush(30), 0, "tout écrit")
	H.eq(w.ds.writes, 12)
	w.ds.down = true
	for uid = 1, 3 do
		s:submit("W1_f2", uid, 60 + uid)
	end
	local left = s:flush(15)
	H.ok(left >= 0 and w.waits < 100, "flush borné, restant " .. left)
end)

-- ===== GlobalBoards asynchrone =====
local function boardsWorld(extra)
	local w = world()
	w.queueRuns = {}
	local data = {}
	local adapter = {
		update = function(board, key, fn)
			w.ds.writes += 1
			if w.ds.down or not w.ds.budget then
				return false
			end
			data[board] = data[board] or {}
			local new = fn(data[board][key])
			if new ~= nil then
				data[board][key] = new
			end
			return true
		end,
		top = function(board, ascending, count)
			w.ds.reads += 1
			if w.ds.down then
				error("DataStore indisponible")
			end
			local rows = {}
			for k, v in data[board] or {} do
				table.insert(rows, { key = k, value = v })
			end
			table.sort(rows, function(a, b)
				if ascending then
					return a.value < b.value
				end
				return a.value > b.value
			end)
			while #rows > count do
				table.remove(rows)
			end
			return rows
		end,
	}
	local o = {
		adapter = adapter,
		wait = w.wait,
		clock = w.clock,
		async = true,
		spawn = function(f)
			table.insert(w.queueRuns, f)
		end,
		maxQueue = 20,
	}
	for k, v in extra or {} do
		o[k] = v
	end
	w.boards = Boards.new(o)
	w.data = data
	return w
end

H.test("GlobalBoards async : une arrivée de course ne bloque jamais, même DataStore en panne (aucune attente côté appelant)", function()
	local w = boardsWorld()
	w.ds.down = true
	local now = 1700000000
	for i = 1, 8 do
		local n = w.boards:submitRaceTime("track", "classic", "k" .. i, 60 + i, now, { day = true, week = true, all = true })
		H.eq(n, 3, "3 tableaux acceptés en file")
	end
	H.eq(w.waits, 0, "aucune attente pendant les soumissions")
	H.eq(w.ds.writes, 0, "aucune écriture synchrone")
	H.ok(#w.boards.queue <= 20, "file bornée : " .. #w.boards.queue)
	H.ok(w.boards.stats.dropped >= 4, "excédent évincé")
	H.eq(#w.queueRuns, 1, "un seul thread de vidage")
end)

H.test("GlobalBoards async : vidage à budget limité, reprise après panne, abandon après maxTries", function()
	local w = boardsWorld({ maxQueue = 100 })
	local now = 1700000000
	for i = 1, 12 do
		w.boards:addBattleWin("ffa", "k" .. i, now)
	end
	H.eq(w.boards:drainOnce(), 5, "perPass")
	H.eq(#w.boards.queue, 31, "36 écritures - 5")
	w.ds.down = true
	local before = w.ds.writes
	w.boards:drainOnce()
	w.t += 1000
	for _ = 1, 120 do
		w.boards:drainOnce()
		w.t += 100
	end
	H.eq(#w.boards.queue, 0, "toutes abandonnées (jamais de file infinie)")
	H.ok(w.boards.stats.failures >= 31, "échecs comptés")
	H.ok(w.ds.writes - before <= 31, "victoires : au plus une tentative chacune : " .. (w.ds.writes - before))
end)

H.test("GlobalBoards async : lecture en panne = nil sans erreur, attente après échec, dernier classement conservé", function()
	local w = boardsWorld()
	local now = 1700000000
	w.boards:submitRaceTime("track", "classic", "a", 55, now)
	for _ = 1, 5 do
		w.boards:drainOnce()
	end
	H.eq(w.boards:topRace("track", "classic", "all", now, 20)[1].key, "a", "lecture normale")
	w.ds.down = true
	local reads = w.ds.reads
	local r = w.boards:topRace("track", "classic", "all", now + 100, 20)
	H.eq(r and r[1].key, "a", "dernier classement connu servi")
	for i = 1, 30 do
		w.boards:topRace("track", "classic", "all", now + 100 + i, 20)
	end
	H.ok(w.ds.reads - reads <= 3, "peu de lectures pendant 30 s de panne (attente 10 s puis 20 s) : " .. (w.ds.reads - reads))
	H.eq(w.boards:topRace("track", "classic", "day", now, 20), nil, "tableau jamais lu et DataStore en panne : nil")
end)

H.test("GlobalBoards async : une victoire n'est jamais comptée deux fois (écriture en vol, éviction, budget, erreur)", function()
	local w = boardsWorld({ maxQueue = 3 })
	local now = 1700000000
	-- (a) écriture en vol + éviction de la tête pendant l'écriture : retrait par identité, aucune victoire rejouée ou perdue
	local boards = w.boards
	local calls = 0
	local realUpdate = boards.adapter.update
	boards.adapter.update = function(board, key, fn)
		calls += 1
		if calls == 1 then
			-- pendant l'écriture de la tête, 3 nouvelles victoires évincent la tête de la file
			boards:addBattleWin("ffa", "z1", now)
			boards:addBattleWin("ffa", "z2", now)
			boards:addBattleWin("ffa", "z3", now)
		end
		return realUpdate(board, key, fn)
	end
	boards:addBattleWin("ffa", "a", now)
	local before = #boards.queue
	boards:drainOnce()
	for _, board in w.data do
		for key, v in board do
			H.ok(v <= 1, key .. " compté " .. v .. " fois")
		end
	end
	H.ok(before >= 1)
	-- (b) budget épuisé : aucun essai consommé, jamais abandonné
	local w2 = boardsWorld()
	w2.ds.budget = false
	w2.boards.adapter.update = function()
		return "budget"
	end
	w2.boards:addBattleWin("ffa", "b", now)
	for _ = 1, 50 do
		w2.boards:drainOnce()
		w2.t += 10
	end
	H.eq(#w2.boards.queue > 0, true, "toujours en file : le budget n'abandonne pas")
	H.eq(w2.boards.queue[1].tries, 0, "aucun essai consommé")
	-- (c) erreur réelle sur un incrément : au plus une fois (pas de rejeu)
	local w3 = boardsWorld()
	local seen = 0
	w3.boards.adapter.update = function()
		seen += 1
		return false
	end
	w3.boards:addBattleWin("ffa", "c", now)
	for _ = 1, 20 do
		w3.boards:drainOnce()
		w3.t += 100
	end
	H.eq(seen, 3, "incrément tenté une seule fois par période (3 tableaux)")
	H.eq(#w3.boards.queue, 0)
end)

H.finish("board_resilience")
