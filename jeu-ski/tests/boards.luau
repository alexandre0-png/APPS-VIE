-- Tests GlobalBoards : meilleur temps seul, périodes, retries, échec de store, cache, entrées invalides, victoires de bataille.
local H = require("./lib/harness")
local Boards = require("../src/ServerScriptService/Competitions/GlobalBoards")

local MONDAY = 1796601600
local DAY = 86400

local function fakeStore(opts)
	opts = opts or {}
	local st = { data = {}, calls = 0, topCalls = 0, failUpdates = opts.failUpdates or 0 }
	st.adapter = {
		update = function(board, key, fn)
			st.calls += 1
			if st.failUpdates > 0 then
				st.failUpdates -= 1
				return false
			end
			st.data[board] = st.data[board] or {}
			local new = fn(st.data[board][key])
			if new ~= nil then
				st.data[board][key] = new
			end
			return true
		end,
		top = function(board, ascending, count)
			st.topCalls += 1
			if opts.failTop then
				error("down")
			end
			local rows = {}
			for k, v in st.data[board] or {} do
				table.insert(rows, { key = k, value = v })
			end
			table.sort(rows, function(a, b)
				if a.value ~= b.value then
					if ascending then
						return a.value < b.value
					end
					return a.value > b.value
				end
				return a.key < b.key
			end)
			while #rows > count do
				table.remove(rows)
			end
			return rows
		end,
	}
	return st
end

H.test("temps de course : meilleur seul conservé sur jour, semaine et global ; classement trié en secondes", function()
	local st = fakeStore()
	local b = Boards.new({ adapter = st.adapter })
	H.eq(b:submitRaceTime("piste_test", "classic", "1", 40.5, MONDAY), 3)
	b:submitRaceTime("piste_test", "classic", "2", 38.25, MONDAY + 5)
	b:submitRaceTime("piste_test", "classic", "1", 45, MONDAY + 10) -- moins bon : ignoré
	b:submitRaceTime("piste_test", "classic", "1", 39.999, MONDAY + 20)
	local top = b:topRace("piste_test", "classic", "day", MONDAY + 30, 10)
	H.eq(#top, 2)
	H.eq(top[1].key, "2")
	H.eq(top[1].value, 38.25)
	H.eq(top[2].key, "1")
	H.eq(top[2].value, 39.999)
	H.eq(top[1].rank, 1)
	H.eq(b:topRace("piste_test", "classic", "all", MONDAY + 3000, 10)[1].key, "2")
end)

H.test("périodes : le lendemain repart d'un classement vide, la semaine et le global persistent", function()
	local st = fakeStore()
	local b = Boards.new({ adapter = st.adapter, cacheSeconds = 0 })
	b:submitRaceTime("t", "classic", "1", 50, MONDAY)
	local next = MONDAY + DAY + 5
	H.eq(#b:topRace("t", "classic", "day", next), 0, "nouveau jour")
	H.eq(#b:topRace("t", "classic", "week", next), 1, "même semaine")
	H.eq(#b:topRace("t", "classic", "all", next), 1)
	H.eq(#b:topRace("t", "classic", "week", MONDAY + 7 * DAY), 0, "semaine suivante")
	H.eq(Boards.periodIndex("all", MONDAY), 0)
end)

H.test("entrées invalides refusées sans écriture ; noms de tableaux assainis et bornés", function()
	local st = fakeStore()
	local b = Boards.new({ adapter = st.adapter })
	for _, bad in { 0, -3, 0 / 0, math.huge, 4000, "12", true } do
		H.eq(b:submitRaceTime("t", "classic", "1", bad, MONDAY), 0, tostring(bad))
	end
	H.eq(b:submitRaceTime(5, "classic", "1", 10, MONDAY), 0)
	H.eq(b:submitRaceTime("t", nil, "1", 10, MONDAY), 0)
	H.eq(b:submitRaceTime("t", "classic", "", 10, MONDAY), 0)
	H.eq(st.calls, 0, "aucun appel au store")
	b:submitRaceTime("piste/../é;drop", "classic", "1", 10, MONDAY)
	for name in st.data do
		H.ok(#name <= 50, name)
		H.ok(not string.find(name, "[^%w_:%-]"), "caractères : " .. name)
	end
	H.eq(b:topRace("t", "classic", "decade", MONDAY), nil, "période inconnue")
	H.eq(b:topRace(1, "classic", "day", MONDAY), nil)
end)

H.test("échecs d'écriture : réessais avec attente, abandon compté, aucune erreur", function()
	local waits = {}
	local st = fakeStore({ failUpdates = 2 })
	local b = Boards.new({
		adapter = st.adapter,
		wait = function(s)
			table.insert(waits, s)
		end,
	})
	H.eq(b:submitRaceTime("t", "classic", "1", 30, MONDAY), 3, "2 échecs absorbés par les réessais")
	H.eq(#waits, 2)
	H.eq(waits[2], 2 * waits[1])
	local st2 = fakeStore({ failUpdates = 100 })
	local b2 = Boards.new({ adapter = st2.adapter })
	H.eq(b2:submitRaceTime("t", "classic", "1", 30, MONDAY), 0)
	H.eq(b2.stats.failures, 3)
	local crash = Boards.new({
		adapter = {
			update = function()
				error("boom")
			end,
			top = function()
				error("boom")
			end,
		},
	})
	H.eq(crash:submitRaceTime("t", "classic", "1", 30, MONDAY), 0)
	H.eq(crash:topRace("t", "classic", "day", MONDAY), nil)
end)

H.test("lecture : cache (budget DataStore), invalidation par une nouvelle soumission, dernier résultat si le store tombe", function()
	local st = fakeStore()
	local b = Boards.new({ adapter = st.adapter, cacheSeconds = 30 })
	b:submitRaceTime("t", "classic", "1", 30, MONDAY)
	local a1 = b:topRace("t", "classic", "day", MONDAY + 1)
	local a2 = b:topRace("t", "classic", "day", MONDAY + 10)
	H.eq(st.topCalls, 1, "2e lecture servie par le cache")
	H.ok(a1 == a2)
	b:submitRaceTime("t", "classic", "2", 25, MONDAY + 11)
	H.eq(b:topRace("t", "classic", "day", MONDAY + 12)[1].key, "2", "cache invalidé")
	H.eq(st.topCalls, 2)
	local down = fakeStore({ failTop = true })
	local b2 = Boards.new({ adapter = down.adapter, cacheSeconds = 0 })
	H.eq(b2:topRace("t", "classic", "day", MONDAY), nil)
	H.eq(#b:topRace("t", "classic", "day", MONDAY + 100, 500), 2, "taille demandée bornée")
end)

H.test("victoires de bataille : compteur par mode et période, tri décroissant", function()
	local st = fakeStore()
	local b = Boards.new({ adapter = st.adapter })
	for _ = 1, 3 do
		b:addBattleWin("teams", "1", MONDAY)
	end
	b:addBattleWin("teams", "2", MONDAY)
	b:addBattleWin("ffa", "2", MONDAY)
	local top = b:topBattle("teams", "week", MONDAY + 1)
	H.eq(top[1].key, "1")
	H.eq(top[1].value, 3)
	H.eq(top[2].value, 1)
	H.eq(#b:topBattle("ffa", "all", MONDAY + 1), 1)
	H.eq(b:addBattleWin(7, "1", MONDAY), 0)
	H.eq(b:addBattleWin("teams", "", MONDAY), 0)
end)

H.test("remotes de classement : lecture seule, limitées, arguments énumérés, aucune donnée personnelle hors UserId", function()
	local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
	for _, name in { "RequestRaceBoard", "RequestBattleBoard" } do
		local d = Defs.Definitions[name]
		H.ok(d, name)
		H.eq(d.kind, "Function")
		H.eq(d.direction, "c2s")
		H.ok(d.rate.max <= 6 and d.rate.per >= 30, "anti-spam")
		for _, a in d.args do
			H.eq(a.type, "string")
			H.ok(a.maxLen and a.maxLen <= 48, "longueur bornée")
		end
	end
	H.eq(#Defs.Definitions.RequestBattleBoard.args, 2)
	H.eq(#Defs.Definitions.RequestRaceBoard.args, 3)
	-- une ligne de classement ne contient que rang, clé (UserId) et valeur
	local st = fakeStore()
	local b = Boards.new({ adapter = st.adapter })
	b:submitRaceTime("t", "classic", "42", 30, MONDAY)
	local row = b:topRace("t", "classic", "all", MONDAY + 1)[1]
	local fields = 0
	for k in row do
		fields += 1
		H.ok(k == "rank" or k == "key" or k == "value", "champ inattendu : " .. k)
	end
	H.eq(fields, 3)
end)

H.test("écritures économes : seules les périodes améliorées sont écrites ; cache de lecture borné et purgé", function()
	local store = {}
	local writes = 0
	local b = Boards.new({
		cacheSeconds = 30,
		adapter = {
			update = function(board, key, fn)
				store[board] = store[board] or {}
				local new = fn(store[board][key])
				if new ~= nil then
					writes += 1
					store[board][key] = new
				end
				return true
			end,
			top = function(board)
				local rows = {}
				for k, v in store[board] or {} do
					table.insert(rows, { key = k, value = v })
				end
				return rows
			end,
		},
	})
	H.eq(b:submitRaceTime("t", "classic", "1", 40, MONDAY, { day = false, week = false, all = false }), 0, "aucun record : aucune écriture")
	H.eq(writes, 0)
	H.eq(b:submitRaceTime("t", "classic", "1", 40, MONDAY, { day = true, week = false, all = true }), 2)
	H.eq(writes, 2)
	H.eq(b:submitRaceTime("t", "classic", "2", 41, MONDAY), 3, "sans filtre : trois périodes (compatibilité)")
	-- cache : 300 pistes lues en une minute ne dépassent pas le plafond ; les périmées disparaissent
	for i = 1, 300 do
		b:topRace("piste" .. i, "classic", "all", MONDAY + i * 0.1, 5)
	end
	local n = 0
	for _ in b.cache do
		n += 1
	end
	H.ok(n <= 129, "cache borné : " .. n)
	b:topRace("zzz", "classic", "all", MONDAY + 100000, 5)
	local m = 0
	for _ in b.cache do
		m += 1
	end
	H.eq(m, 1, "entrées périmées purgées")
end)

H.finish("boards")
