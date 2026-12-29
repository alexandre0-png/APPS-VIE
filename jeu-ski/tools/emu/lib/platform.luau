--!nocheck
-- Émulateur Roblox : services de PLATEFORME, communs à tous les serveurs d'une expérience : DataStore et Marketplace.
-- Installé par tools/emu/net.luau (sections « DataStore » et « Marketplace »). Aucun achat réel : tout est factice.
--
-- Une PLATEFORME (E.newPlatform()) porte ce qui survit à un serveur : les magasins DataStore, les passes possédées par compte,
-- les reçus de produits non confirmés. Deux mondes de l'émulateur créés avec la même plateforme (opts.platform) sont deux
-- serveurs de la même expérience : même stockage, mêmes achats. Sans opts.platform, chaque monde a la sienne.
--
-- Options du monde (toutes facultatives) :
--   dataStore = "ok" | "apiDisabled" | "unpublished"            (modes historiques)
--   dataStoreOpts = {
--     latency = 0.15,        -- durée d'une requête (s) ; opts.dataStoreLatency reste lu
--     budgets = true,        -- budgets par type de requête, file d'attente de 30, erreurs 301-306
--     startupBurst = nil,    -- budget supplémentaire accordé une fois au démarrage (défaut : 2 × la base du type)
--     writeCooldown = 0,     -- règle HISTORIQUE des 6 s entre deux écritures d'une clé (supprimée par Roblox le 23/06/2023)
--     forceRecall = false,   -- UpdateAsync rappelle toujours sa fonction une 2e fois (mode hostile : la fonction doit être pure)
--     maxBytes = 4194304,    -- taille maximale d'une valeur sérialisée
--   }
--   marketplace = {
--     catalog = { [id] = { kind = "product" | "gamepass", price = n, name = "…", forSale = true } },  -- prix CONFIGURÉS
--     policy = "decline" | "manual" | "accept",   -- invite d'achat : fermée seule après autoDelay (historique), tenue par le
--                                                 -- scénario, ou acceptée seule
--     autoDelay = 1, ownsDelay = 0.2, infoDelay = 0.2,
--     falseTtl = 10, trueTtl = 180,               -- cache par serveur de UserOwnsGamePassAsync
--     order = "finishedFirst" | "receiptFirst",   -- ordre entre PromptProductPurchaseFinished et ProcessReceipt
--     receiptDelay = 0.3, rejoinDelay = 0.5,
--   }
--
-- Sources (documentation Roblox, lues le 2026-12-24) :
--   create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits (limites, files de 30, codes 301-306, 4 Mo)
--   create.roblox.com/docs/reference/engine/classes/DataStoreService (GetRequestBudgetForRequestType, base + par joueur)
--   devforum.roblox.com/t/removal-of-6s-cool-down-for-data-stores/2436230 (fin de la règle des 6 s)
--   create.roblox.com/docs/reference/engine/classes/MarketplaceService (ProcessReceipt, reçu, rappels, cache des passes)
-- Sémantiques NON documentées, choisies ici et signalées par une note (w:note) quand elles jouent : montant du budget de
-- démarrage, durée du cache « vrai » d'une passe (« plusieurs minutes »), cache « faux » de 10 s (observation du personnel
-- Roblox, 2018), invite ignorée quand une autre est déjà ouverte, ordre entre l'événement de fin d'invite et le reçu.
local serde = require("@lune/serde")

return function(E, H)
	local impl, rawNew, W, P, isInst = H.impl, H.rawNew, H.W, H.P, H.isInst
	local Enum = E.Enum

	----------------------------------------------------------------------------------------------------------------------
	-- Plateforme
	----------------------------------------------------------------------------------------------------------------------
	function E.newPlatform()
		return {
			stores = {}, -- [clé de magasin] = { ordered, entries = { [clé] = { value, version, created, updated, userIds, metadata } } }
			versionSeq = 0,
			market = {
				owned = {}, -- [userId] = { [passId] = true }
				receipts = {}, -- [userId] = { reçu… } : produits payés, pas encore confirmés par PurchaseGranted
				resolved = {}, -- [PurchaseId] = true
				seq = 0,
				log = {}, -- journal : { t, kind, userId, id, what }
			},
		}
	end
	local function platformOf(w)
		if not w.platform then
			w.platform = w.opts.platform or E.newPlatform()
		end
		return w.platform
	end
	E.platformOf = platformOf

	local function deep(v)
		if type(v) ~= "table" then
			return v
		end
		local out = {}
		for k, x in v do
			out[k] = deep(x)
		end
		return out
	end

	local function serverThread(w, f)
		local co = w:newThread(f, { peer = w.server })
		w:resume(co)
		return co
	end

	----------------------------------------------------------------------------------------------------------------------
	-- DataStore
	----------------------------------------------------------------------------------------------------------------------
	-- Limites par serveur et par minute : base + parJoueur × joueurs (documentation 2026, « Server limits », types Standard* / Ordered*).
	local RATES = {
		StandardRead = { 60, 40 },
		StandardWrite = { 60, 40 },
		StandardList = { 5, 2 },
		StandardRemove = { 60, 40 },
		OrderedRead = { 60, 40 },
		OrderedWrite = { 30, 5 },
		OrderedList = { 5, 2 },
		OrderedRemove = { 30, 5 },
		OnUpdate = { 30, 5 },
	}
	-- Anciens noms de l'enum (déconseillés) : même réserve que le ou les nouveaux types équivalents.
	local ALIAS = {
		GetAsync = { "StandardRead" },
		SetIncrementAsync = { "StandardWrite" },
		UpdateAsync = { "StandardRead", "StandardWrite" },
		GetSortedAsync = { "OrderedList" },
		SetIncrementSortedAsync = { "OrderedWrite" },
		ListAsync = { "StandardList" },
		GetVersionAsync = { "StandardRead" },
		RemoveVersionAsync = { "StandardRemove" },
	}
	-- Budget lu par le jeu : GetRequestBudgetForRequestType(OrderedList) répond 0 même quand GetSortedAsync passe (relevé 2026).
	local READS_ZERO = { OrderedList = true }
	local QUEUE_MAX = 30
	-- méthode → { types de budget (magasin standard), types (magasin ordonné), file, file ordonnée, code et nom de l'abandon }
	local METHOD = {
		GetAsync = { { "StandardRead" }, { "OrderedRead" }, "get", "get", 301, "GetAsync" },
		SetAsync = { { "StandardWrite" }, { "OrderedWrite" }, "set", "oset", 302, "SetAsync" },
		IncrementAsync = { { "StandardWrite" }, { "OrderedWrite" }, "set", "oset", 303, "IncrementAsync" },
		UpdateAsync = { { "StandardRead", "StandardWrite" }, { "OrderedRead", "OrderedWrite" }, "set", "oset", 304, "UpdateAsync" },
		GetSortedAsync = { { "OrderedList" }, { "OrderedList" }, "oget", "oget", 305, "GetSortedAsync" },
		RemoveAsync = { { "StandardRemove" }, { "OrderedRemove" }, "set", "oset", 306, "RemoveAsync" },
	}
	local function lowest(st, kinds): number
		local n = math.huge
		for _, k in kinds do
			n = math.min(n, st.budget[k] or 0)
		end
		return n
	end
	local function spend(st, kinds)
		for _, k in kinds do
			st.budget[k] -= 1
		end
	end
	local WRITES = { SetAsync = true, IncrementAsync = true, UpdateAsync = true, RemoveAsync = true }
	local DEFAULT_FAILURE = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)"

	local function playerCount(w): number
		local n = 0
		for _, c in rawget(w.server.services.Players, "_ch") do
			if rawget(c, "_c") == "Player" then
				n += 1
			end
		end
		return n
	end

	local function dsState(w)
		local st = w.ds
		if st then
			return st
		end
		local cfg = w.opts.dataStoreOpts or {}
		st = {
			cfg = cfg,
			latency = cfg.latency or w.opts.dataStoreLatency or 0.15,
			budgets = cfg.budgets ~= false,
			budget = {},
			lastRefill = w.now,
			frozen = false,
			queues = { get = {}, set = {}, oget = {}, oset = {} },
			lastWrite = {},
			faults = { next = 0, rate = 0, rng = cfg.seed or 12345, from = nil, untilT = nil },
			stats = { calls = 0, byMethod = {}, queued = 0, dropped = 0, failed = 0, recalls = 0, cooldownWaits = 0 },
		}
		for name, r in RATES do
			st.budget[name] = r[1] + (cfg.startupBurst or 2 * r[1])
		end
		w.ds = st
		w:note("DataStore : budget de démarrage supposé (base + 2 × base par type ; le montant réel n'est pas documenté)", "GetRequestBudgetForRequestType au démarrage")
		return st
	end

	local function refill(w, st)
		local dt = w.now - st.lastRefill
		st.lastRefill = w.now
		if dt <= 0 or st.frozen then
			return
		end
		local n = playerCount(w)
		for name, r in RATES do
			local rate = r[1] + r[2] * n
			local b = st.budget[name]
			if b < rate then
				st.budget[name] = math.min(rate, b + rate / 60 * dt)
			end
		end
	end

	-- Consomme une unité de budget ; budget épuisé : file d'attente (30 au plus), puis abandon avec le code 30x.
	local function acquire(w, st, self, method: string, key: string?)
		if not st.budgets then
			return
		end
		local m = METHOD[method]
		local ordered = rawget(self, "_ordered") == true
		local kinds = if ordered then m[2] else m[1]
		local queue = st.queues[if ordered then m[4] else m[3]]
		refill(w, st)
		if lowest(st, kinds) >= 1 and #queue == 0 then
			spend(st, kinds)
			return
		end
		if #queue >= QUEUE_MAX then
			st.stats.dropped += 1
			error(("%d: %s request dropped. Request was throttled, but throttled request queue was full."):format(m[5], m[6]), 4)
		end
		local token = {}
		table.insert(queue, token)
		st.stats.queued += 1
		local peer = w.server
		table.insert(w.warnings, {
			t = w.now,
			peer = peer.name,
			script = "DataStoreService",
			text = ("DataStore request was added to queue. If request queue fills, further requests will be dropped. Try sending fewer requests.Key = %s"):format(tostring(key)),
		})
		while true do
			w.task.wait(0.25)
			refill(w, st)
			if queue[1] == token and lowest(st, kinds) >= 1 then
				table.remove(queue, 1)
				spend(st, kinds)
				return
			end
		end
	end

	-- Panne injectée pour cette requête ? Retour : message d'erreur, « réponse perdue » (écriture faite, erreur quand même).
	local function fault(w, st, method: string): (string?, boolean)
		local f = st.faults
		if f.methods and not f.methods[method] then
			return nil, false
		end
		if f.untilT and w.now >= (f.from or 0) and w.now < f.untilT then
			return f.message or DEFAULT_FAILURE, false
		end
		if f.next > 0 then
			f.next -= 1
			return f.message or DEFAULT_FAILURE, f.lost == true
		end
		if f.rate > 0 then
			f.rng = (f.rng * 1103515245 + 12345) % 2147483648
			if f.rng / 2147483648 < f.rate then
				return f.message or DEFAULT_FAILURE, f.lost == true
			end
		end
		return nil, false
	end

	local function storable(v, path: string, depth: number)
		local t = type(v)
		if t == "string" or t == "boolean" or v == nil then
			return
		elseif t == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				error(("104: Cannot store %s in data store. Data stores can only accept valid UTF-8 characters."):format("nan/inf à " .. path), 4)
			end
			return
		elseif t == "table" and not isInst(v) and not rawget(v, "_emuType") then
			if depth > 60 then
				error("104: Cannot store cyclic table in data store.", 4)
			end
			local n, arr = 0, 0
			for k in v do
				n += 1
				if type(k) == "number" then
					arr += 1
				elseif type(k) ~= "string" then
					error(("104: Cannot store Dictionary in data store. Data stores can only accept valid UTF-8 characters. (clé %s à %s)"):format(E.typeof(k), path), 4)
				end
			end
			if arr > 0 and arr ~= n then
				error(("104: Cannot store Array in data store. Data stores can only accept valid UTF-8 characters. (table mixte à %s)"):format(path), 4)
			end
			if arr > 0 and arr ~= #v then
				error(("104: Cannot store Array in data store (tableau à trous à %s)"):format(path), 4)
			end
			for k, x in v do
				storable(x, path .. "." .. tostring(k), depth + 1)
			end
			return
		end
		error(("104: Cannot store %s in data store. Data stores can only accept valid UTF-8 characters."):format(E.typeof(v)), 4)
	end

	local function checkKey(key)
		if type(key) ~= "string" then
			error("invalid argument #1 (string expected, got " .. E.typeof(key) .. ")", 4)
		end
		if #key == 0 or #key > 50 then
			error("102: Key name can't be empty or exceed 50 character limit.", 4)
		end
	end

	-- Contrôles d'une valeur à écrire : types, entier pour un magasin ordonné, taille sérialisée.
	local function checkValue(self, st, key: string, value)
		if rawget(self, "_ordered") and (type(value) ~= "number" or value % 1 ~= 0) then
			error("103: double is not allowed in data stores / OrderedDataStore : entier attendu", 3)
		end
		storable(value, key, 0)
		local okEnc, encoded = pcall(serde.encode, "json", value)
		local size = if okEnc then #encoded else 0
		if size > (st.cfg.maxBytes or 4194304) then
			error("105: Serialized value exceeds 4MB limit.", 3)
		end
		return size
	end

	local function keyInfo(rec)
		if not rec then
			return nil
		end
		return {
			_emuType = "DataStoreKeyInfo",
			CreatedTime = math.floor(rec.created * 1000),
			UpdatedTime = math.floor(rec.updated * 1000),
			Version = rec.version,
			GetUserIds = function()
				return deep(rec.userIds or {})
			end,
			GetMetadata = function()
				return deep(rec.metadata or {})
			end,
		}
	end

	local function writeEntry(w, self, key: string, value, userIds, metadata)
		local platform = platformOf(w)
		local entries = rawget(self, "_store").entries
		local now = w.epoch + w.now
		platform.versionSeq += 1
		local old = entries[key]
		local rec = {
			value = deep(value),
			version = ("%016X.%010d"):format(math.floor(now * 1000), platform.versionSeq),
			created = if old then old.created else now,
			updated = now,
			userIds = if userIds ~= nil then deep(userIds) else (old and old.userIds),
			metadata = if metadata ~= nil then deep(metadata) else (old and old.metadata),
		}
		entries[key] = rec
		w.ds.lastWrite[rawget(self, "_storeKey") .. "\0" .. key] = w.now
		return rec
	end

	-- Entrée d'une requête : mode, budget, attente historique entre deux écritures d'une clé, première moitié de la latence,
	-- panne. Retour : monde, état, « réponse perdue ».
	local function enter(self, method: string, key: string?)
		local w = W(self)
		if (w.opts.dataStore or "ok") == "apiDisabled" then
			error("502: API Services rejected request with error. HTTP 403 (Forbidden)", 3)
		end
		local st = dsState(w)
		st.stats.calls += 1
		st.stats.byMethod[method] = (st.stats.byMethod[method] or 0) + 1
		w.dsCalls = st.stats.calls
		acquire(w, st, self, method, key)
		local cd = st.cfg.writeCooldown or 0
		if cd > 0 and key and WRITES[method] then
			local last = st.lastWrite[rawget(self, "_storeKey") .. "\0" .. key]
			if last and w.now - last < cd then
				st.stats.cooldownWaits += 1
				w:note("DataStore : écriture mise en attente (règle historique des 6 s sur une même clé, option writeCooldown)", key)
				w.task.wait(cd - (w.now - last))
			end
		end
		w.task.wait(st.latency / 2)
		local message, lost = fault(w, st, method)
		if message and not (lost and WRITES[method]) then
			st.stats.failed += 1
			error(message, 3)
		end
		return w, st, message
	end

	-- Fin d'une écriture dont la réponse est perdue : la donnée est écrite, l'appelant reçoit quand même une erreur.
	local function leave(st, lostMessage: string?)
		if lostMessage then
			st.stats.failed += 1
			error(lostMessage, 3)
		end
	end

	local DSS = impl("DataStoreService")
	local function getStore(self, name, scope, ordered)
		local peer = rawget(self, "_peer")
		if peer.kind ~= "server" then
			error("DataStoreService: DataStore can't be accessed from client", 3)
		end
		local w = peer.world
		if (w.opts.dataStore or "ok") == "unpublished" then
			error("You must publish this place to the web to access DataStore.", 3)
		end
		if type(name) ~= "string" or #name == 0 or #name > 50 then
			error("101: DataStore name can't be empty or exceed 50 character limit.", 3)
		end
		if scope ~= nil and (type(scope) ~= "string" or #scope == 0 or #scope > 50) then
			error("101: DataStore scope can't be empty or exceed 50 character limit.", 3)
		end
		local platform = platformOf(w)
		local key = (if ordered then "O:" else "D:") .. name .. "/" .. tostring(scope or "global")
		local store = platform.stores[key]
		if not store then
			store = { ordered = ordered, entries = {} }
			platform.stores[key] = store
		end
		w.dsHandles = w.dsHandles or {}
		local handle = w.dsHandles[key]
		if not handle then
			handle = rawNew(peer, if ordered then "OrderedDataStore" else "DataStore")
			rawset(handle, "_store", store)
			rawset(handle, "_storeKey", key)
			rawset(handle, "_ordered", ordered)
			w.dsHandles[key] = handle
		end
		return handle
	end
	function DSS.GetDataStore(self, name, scope)
		return getStore(self, name, scope, false)
	end
	function DSS.GetOrderedDataStore(self, name, scope)
		return getStore(self, name, scope, true)
	end
	function DSS.GetGlobalDataStore(self)
		return getStore(self, "__global", nil, false)
	end
	function DSS.GetRequestBudgetForRequestType(self, t)
		if E.enumTypeName(t) ~= "DataStoreRequestType" then
			error("invalid argument #1 to 'GetRequestBudgetForRequestType' (DataStoreRequestType expected)", 2)
		end
		local w = W(self)
		local st = dsState(w)
		if not st.budgets then
			return 100
		end
		refill(w, st)
		local name = t.Name
		if READS_ZERO[name] then
			return 0
		end
		return math.floor(math.max(0, lowest(st, ALIAS[name] or { name })))
	end

	local GDS = impl("GlobalDataStore")
	function GDS.GetAsync(self, key, _options)
		checkKey(key)
		local w, st = enter(self, "GetAsync", key)
		w.task.wait(st.latency / 2)
		local rec = rawget(self, "_store").entries[key]
		return deep(rec and rec.value), keyInfo(rec)
	end
	function GDS.SetAsync(self, key, value, userIds, options)
		checkKey(key)
		if value == nil then
			error("105: Argument 2 missing or nil (SetAsync)", 2)
		end
		if userIds ~= nil and type(userIds) ~= "table" then
			error("invalid argument #3 to 'SetAsync' (Array expected)", 2)
		end
		local w, st, lost = enter(self, "SetAsync", key)
		checkValue(self, st, key, value)
		w.task.wait(st.latency / 2)
		local metadata = nil
		if type(options) == "table" and options.GetMetadata then
			metadata = options:GetMetadata()
		end
		local rec = writeEntry(w, self, key, value, userIds, metadata)
		leave(st, lost)
		return rec.version
	end
	function GDS.UpdateAsync(self, key, fn)
		checkKey(key)
		if type(fn) ~= "function" then
			error("invalid argument #2 to 'UpdateAsync' (function expected)", 2)
		end
		local w, st, lost = enter(self, "UpdateAsync", key)
		local entries = rawget(self, "_store").entries
		local tries = 0
		while true do
			tries += 1
			local rec = entries[key]
			local version = rec and rec.version
			local co = coroutine.create(fn)
			w.threads[co] = w:current() or {}
			local res = table.pack(coroutine.resume(co, deep(rec and rec.value), keyInfo(rec)))
			if not res[1] then
				error(res[2], 2)
			end
			if coroutine.status(co) ~= "dead" then
				error("Callbacks cannot yield (UpdateAsync : la fonction de transformation a cédé la main)", 2)
			end
			local new = res[2]
			if new == nil then
				return nil -- la fonction a renvoyé nil : écriture annulée
			end
			checkValue(self, st, key, new)
			w.task.wait(st.latency / 2)
			local cur = entries[key]
			local conflict = (cur and cur.version) ~= version
			if conflict or (st.cfg.forceRecall and tries == 1) then
				-- La clé a changé pendant la requête (autre serveur, autre thread) : Roblox rappelle la fonction avec la valeur à jour.
				st.stats.recalls += 1
				if conflict then
					w:note("DataStore : UpdateAsync a rappelé la fonction de transformation (clé modifiée entre la lecture et l'écriture)", key)
				end
			else
				local written = writeEntry(w, self, key, new, res[3], res[4])
				leave(st, lost)
				return deep(new), keyInfo(written)
			end
		end
	end
	function GDS.RemoveAsync(self, key)
		checkKey(key)
		local w, st, lost = enter(self, "RemoveAsync", key)
		w.task.wait(st.latency / 2)
		local entries = rawget(self, "_store").entries
		local old = entries[key]
		entries[key] = nil
		st.lastWrite[rawget(self, "_storeKey") .. "\0" .. key] = w.now
		leave(st, lost)
		return deep(old and old.value), keyInfo(old)
	end
	function GDS.IncrementAsync(self, key, delta, userIds)
		checkKey(key)
		if delta ~= nil and (type(delta) ~= "number" or delta % 1 ~= 0) then
			error("invalid argument #2 to 'IncrementAsync' (integer expected)", 2)
		end
		local w, st, lost = enter(self, "IncrementAsync", key)
		w.task.wait(st.latency / 2)
		local rec = rawget(self, "_store").entries[key]
		local cur = rec and rec.value
		if cur ~= nil and type(cur) ~= "number" then
			error("Unable to increment: the value of the key is not a number", 2)
		end
		local written = writeEntry(w, self, key, (cur or 0) + (delta or 1), userIds, nil)
		leave(st, lost)
		return written.value, keyInfo(written)
	end
	local ODS = impl("OrderedDataStore")
	function ODS.GetSortedAsync(self, ascending, pageSize, minV, maxV)
		if type(ascending) ~= "boolean" then
			error("invalid argument #1 to 'GetSortedAsync' (boolean expected)", 2)
		end
		if type(pageSize) ~= "number" or pageSize < 1 or pageSize > 100 or pageSize % 1 ~= 0 then
			error("106: PageSize must be within a predefined range.", 2)
		end
		if minV ~= nil and maxV ~= nil and maxV < minV then
			error("107: MaxValue must be greater than or equal to MinValue.", 2)
		end
		local w, st = enter(self, "GetSortedAsync", nil)
		w.task.wait(st.latency / 2)
		local items = {}
		for k, rec in rawget(self, "_store").entries do
			local v = rec.value
			if (minV == nil or v >= minV) and (maxV == nil or v <= maxV) then
				table.insert(items, { key = k, value = v })
			end
		end
		table.sort(items, function(a, b)
			if a.value == b.value then
				return a.key < b.key
			end
			if ascending then
				return a.value < b.value
			end
			return a.value > b.value
		end)
		local pages = rawNew(rawget(self, "_peer"), "DataStorePages")
		rawset(pages, "_items", items)
		rawset(pages, "_page", 1)
		rawset(pages, "_size", pageSize)
		rawset(pages, "_store", self)
		P(pages).IsFinished = #items <= pageSize
		return pages
	end
	local PG = impl("Pages")
	function PG.GetCurrentPage(self)
		local items, page, size = rawget(self, "_items"), rawget(self, "_page"), rawget(self, "_size")
		local out = {}
		for i = (page - 1) * size + 1, math.min(#items, page * size) do
			table.insert(out, { key = items[i].key, value = items[i].value })
		end
		return out
	end
	function PG.AdvanceToNextPageAsync(self)
		if P(self).IsFinished then
			error("No pages to advance to", 2)
		end
		local store = rawget(self, "_store")
		if store then
			local w, st = enter(store, "GetSortedAsync", nil)
			w.task.wait(st.latency / 2)
		else
			W(self).task.wait(0.15)
		end
		local page = rawget(self, "_page") + 1
		rawset(self, "_page", page)
		P(self).IsFinished = #rawget(self, "_items") <= page * rawget(self, "_size")
	end

	-- Commandes du scénario sur le DataStore factice d'un monde (pannes, latence, budget, lecture brute du stockage).
	local DsControl = {}
	DsControl.__index = DsControl
	function E.dsControl(w)
		return setmetatable({ w = w, st = dsState(w), platform = platformOf(w) }, DsControl)
	end
	function DsControl:setLatency(seconds: number)
		self.st.latency = seconds
	end
	-- Panne totale pendant `seconds` s simulées (nil = jusqu'à restore()). opts : { message, methods = { "UpdateAsync", … } }
	function DsControl:outage(seconds: number?, opts)
		local f = self.st.faults
		f.from = self.w.now
		f.untilT = if seconds then self.w.now + seconds else math.huge
		f.message = opts and opts.message
		f.methods = nil
		if opts and opts.methods then
			f.methods = {}
			for _, m in opts.methods do
				f.methods[m] = true
			end
		end
	end
	-- Les n prochaines requêtes échouent. opts : { message, methods, lost = true (écriture faite, réponse perdue) }
	function DsControl:failNext(n: number, opts)
		local f = self.st.faults
		f.next = n
		f.message = opts and opts.message
		f.lost = opts and opts.lost
		f.methods = nil
		if opts and opts.methods then
			f.methods = {}
			for _, m in opts.methods do
				f.methods[m] = true
			end
		end
	end
	-- Taux d'échec aléatoire (générateur déterministe). opts : { message, lost, seed }
	function DsControl:failRate(rate: number, opts)
		local f = self.st.faults
		f.rate = rate
		f.message = opts and opts.message
		f.lost = opts and opts.lost
		if opts and opts.seed then
			f.rng = opts.seed
		end
	end
	function DsControl:restore()
		local f = self.st.faults
		f.next, f.rate, f.from, f.untilT, f.message, f.lost, f.methods = 0, 0, nil, nil, nil, nil, nil
	end
	-- Budget d'un type (nom de Enum.DataStoreRequestType). freeze = true : plus de recharge jusqu'à thaw().
	function DsControl:setBudget(typeName: string, value: number, freeze: boolean?)
		refill(self.w, self.st)
		for _, k in ALIAS[typeName] or { typeName } do
			self.st.budget[k] = value
		end
		if freeze then
			self.st.frozen = true
		end
	end
	function DsControl:thaw()
		self.st.frozen = false
		self.st.lastRefill = self.w.now
	end
	function DsControl:budget(typeName: string): number
		refill(self.w, self.st)
		return lowest(self.st, ALIAS[typeName] or { typeName })
	end
	function DsControl:queued(queueName: string): number
		return #self.st.queues[queueName]
	end
	function DsControl:stats()
		return self.st.stats
	end
	local function storeOf(self, name: string, scope: string?, ordered: boolean?)
		return self.platform.stores[(if ordered then "O:" else "D:") .. name .. "/" .. tostring(scope or "global")]
	end
	-- Valeur brute stockée (copie), sans passer par l'API du jeu ni consommer de budget.
	function DsControl:raw(name: string, scope: string?, key: string, ordered: boolean?)
		local store = storeOf(self, name, scope, ordered)
		local rec = store and store.entries[key]
		return deep(rec and rec.value), rec and rec.version
	end
	-- Écrit directement dans le stockage (ancien profil à migrer, écriture d'un « autre serveur »).
	function DsControl:put(name: string, scope: string?, key: string, value, ordered: boolean?)
		local k = (if ordered then "O:" else "D:") .. name .. "/" .. tostring(scope or "global")
		local store = self.platform.stores[k]
		if not store then
			store = { ordered = ordered == true, entries = {} }
			self.platform.stores[k] = store
		end
		local now = self.w.epoch + self.w.now
		self.platform.versionSeq += 1
		local old = store.entries[key]
		store.entries[key] = {
			value = deep(value),
			version = ("%016X.%010d"):format(math.floor(now * 1000), self.platform.versionSeq),
			created = if old then old.created else now,
			updated = now,
		}
	end
	function DsControl:keys(name: string, scope: string?, ordered: boolean?): { string }
		local out = {}
		local store = storeOf(self, name, scope, ordered)
		for k in (store and store.entries or {}) do
			table.insert(out, k)
		end
		table.sort(out)
		return out
	end

	----------------------------------------------------------------------------------------------------------------------
	-- Marketplace
	----------------------------------------------------------------------------------------------------------------------
	local function marketState(w)
		local ms = w.market
		if ms then
			return ms
		end
		local cfg = w.opts.marketplace or {}
		ms = {
			cfg = cfg,
			prompts = {}, -- toutes les invites, dans l'ordre
			open = {}, -- [userId] = invite ouverte
			cache = {}, -- [userId:passId] = { value, at } : cache par serveur de UserOwnsGamePassAsync
			inflight = {}, -- [PurchaseId] = true : ProcessReceipt en cours pour ce reçu sur ce serveur
			deliveries = {}, -- [PurchaseId] = nombre d'appels de ProcessReceipt sur ce serveur
			decisions = {}, -- { t, purchaseId, decision }
			faults = { ownsNext = 0, ownsUntil = nil, infoNext = 0 },
			ownsCalls = 0,
			ownsLive = 0,
		}
		w.market = ms
		w.prompts = ms.prompts
		return ms
	end

	local function logMarket(w, kind: string, userId: number, id: number, what: string)
		table.insert(platformOf(w).market.log, { t = w.epoch + w.now, kind = kind, userId = userId, id = id, what = what })
	end

	local MK = impl("MarketplaceService")
	local function fireBoth(w, sp, sigName: string, ...)
		local svc = w.server:service("MarketplaceService")
		svc[sigName]:_fire(...)
		local client = w.clientOf and w.clientOf[sp]
		if client and not client.left then
			local args = table.pack(...)
			for i = 1, args.n do
				if args[i] == sp then
					args[i] = client.map[sp]
				end
			end
			local csvc = client.peer:service("MarketplaceService")
			csvc[sigName]:_fire(table.unpack(args, 1, args.n))
		end
	end

	-- Appelle ProcessReceipt pour un reçu non confirmé. Un reçu confirmé (PurchaseGranted) n'est plus jamais présenté.
	local function deliver(w, receipt)
		local ms = marketState(w)
		local market = platformOf(w).market
		local pid = receipt.PurchaseId
		if market.resolved[pid] or ms.inflight[pid] then
			return
		end
		local svc = w.server:service("MarketplaceService")
		local cb = rawget(svc, "_cb").ProcessReceipt
		local function resolve()
			market.resolved[pid] = true
			local list = market.receipts[receipt.PlayerId] or {}
			for i, r in list do
				if r.PurchaseId == pid then
					table.remove(list, i)
					break
				end
			end
		end
		if not cb then
			-- Documentation : sans callback ProcessReceipt, le reçu est acquitté automatiquement.
			w:note("Marketplace : reçu acquitté automatiquement (aucun callback ProcessReceipt)", pid)
			resolve()
			return
		end
		ms.inflight[pid] = true
		ms.deliveries[pid] = (ms.deliveries[pid] or 0) + 1
		serverThread(w, function()
			local info = {
				PurchaseId = pid,
				PlayerId = receipt.PlayerId,
				ProductId = receipt.ProductId,
				PlaceIdWherePurchased = receipt.PlaceIdWherePurchased,
				CurrencySpent = receipt.CurrencySpent,
				CurrencyType = Enum.CurrencyType.Robux,
				ProductPurchaseChannel = Enum.ProductPurchaseChannel.InExperience,
			}
			local ok, decision = pcall(cb, info)
			ms.inflight[pid] = nil
			if not ok then
				w:logError({ peer = w.server }, "ProcessReceipt : " .. tostring(decision), "")
				table.insert(ms.decisions, { t = w.now, purchaseId = pid, decision = "error" })
				return
			end
			local granted = decision == Enum.ProductPurchaseDecision.PurchaseGranted
			table.insert(ms.decisions, { t = w.now, purchaseId = pid, decision = if granted then "PurchaseGranted" else "NotProcessedYet" })
			if granted then
				resolve()
				logMarket(w, "product", receipt.PlayerId, receipt.ProductId, "confirmé")
			elseif decision ~= Enum.ProductPurchaseDecision.NotProcessedYet then
				w:note("Marketplace : ProcessReceipt a renvoyé autre chose qu'un Enum.ProductPurchaseDecision (traité comme NotProcessedYet)", tostring(decision))
			end
		end)
	end

	-- Tous les reçus non confirmés d'un compte sont représentés (retour du joueur, ou nouvel achat réussi sur ce serveur).
	local function redeliver(w, userId: number)
		for _, r in table.clone(platformOf(w).market.receipts[userId] or {}) do
			deliver(w, r)
		end
	end
	E.marketRedeliver = redeliver

	-- Le callback vient d'être posé : les joueurs qui (re)viennent reçoivent leurs reçus en attente.
	E.CALLBACK_HOOK = E.CALLBACK_HOOK or {}
	E.CALLBACK_HOOK.ProcessReceipt = function(self, _fn)
		local w = W(self)
		local ms = marketState(w)
		if ms.hooked or rawget(self, "_peer").kind ~= "server" then
			return
		end
		ms.hooked = true
		w.server.services.Players.PlayerAdded:Connect(function(player)
			local userId = P(player).UserId
			w.task.delay(ms.cfg.rejoinDelay or 0.5, function()
				if rawget(player, "_par") ~= nil then
					redeliver(w, userId)
				end
			end)
		end)
	end

	-- Ferme une invite : accepted = achat payé ; sinon refus / fermeture (même événement, wasPurchased = false).
	local function settle(w, prompt, accepted: boolean, how: string?)
		local ms = marketState(w)
		if prompt.state ~= "open" then
			return false
		end
		prompt.state = if accepted then "accepted" else (how or "declined")
		prompt.closedAt = w.now
		if ms.open[prompt.userId] == prompt then
			ms.open[prompt.userId] = nil
		end
		local sp = prompt.player
		local present = rawget(sp, "_par") ~= nil
		local platform = platformOf(w)
		if prompt.kind == "gamepass" then
			if accepted then
				platform.market.owned[prompt.userId] = platform.market.owned[prompt.userId] or {}
				platform.market.owned[prompt.userId][prompt.id] = true
				logMarket(w, "gamepass", prompt.userId, prompt.id, "acheté")
			end
			-- Documentation : la fin de l'invite met à jour le cache de UserOwnsGamePassAsync avec la possession réelle.
			local owned = platform.market.owned[prompt.userId]
			ms.cache[prompt.userId .. ":" .. prompt.id] = { value = owned ~= nil and owned[prompt.id] == true, at = w.now }
			if present then
				fireBoth(w, sp, "PromptGamePassPurchaseFinished", sp, prompt.id, accepted)
			end
		elseif prompt.kind == "product" then
			local function finished()
				if rawget(sp, "_par") ~= nil then
					fireBoth(w, sp, "PromptProductPurchaseFinished", prompt.userId, prompt.id, accepted)
				end
			end
			if not accepted then
				finished()
				return true
			end
			platform.market.seq += 1
			local entry = ms.cfg.catalog and ms.cfg.catalog[prompt.id]
			local receipt = {
				PurchaseId = ("%08x-%04x-4%03x-a%03x-%012x"):format(
					(platform.market.seq * 2654435761) % 4294967296,
					platform.market.seq % 65536,
					(platform.market.seq * 7) % 4096,
					(platform.market.seq * 13) % 4096,
					math.floor(w.epoch + w.now) * 1000 + platform.market.seq
				),
				PlayerId = prompt.userId,
				ProductId = prompt.id,
				PlaceIdWherePurchased = w.opts.placeId or 0,
				CurrencySpent = if entry then entry.regional or entry.price else 99,
			}
			prompt.receipt = receipt
			platform.market.receipts[prompt.userId] = platform.market.receipts[prompt.userId] or {}
			table.insert(platform.market.receipts[prompt.userId], receipt)
			logMarket(w, "product", prompt.userId, prompt.id, "payé")
			local delay = ms.cfg.receiptDelay or 0.3
			if (ms.cfg.order or "finishedFirst") == "receiptFirst" then
				redeliver(w, prompt.userId)
				w.task.delay(delay, finished)
			else
				finished()
				w.task.delay(delay, function()
					redeliver(w, prompt.userId) -- ce reçu, et ceux restés « pas encore traités » (documentation : nouvel achat réussi)
				end)
			end
		else
			if present then
				fireBoth(w, sp, "PromptPurchaseFinished", sp, prompt.id, accepted)
			end
		end
		return true
	end

	local SIGNAL_KIND = { PromptGamePassPurchaseFinished = "gamepass", PromptProductPurchaseFinished = "product", PromptPurchaseFinished = "asset" }
	local function prompt(self, sigName: string, player, id)
		if not isInst(player) or rawget(player, "_c") ~= "Player" then
			error("Prompt : Player attendu en premier argument", 3)
		end
		if type(id) ~= "number" then
			error("Prompt : identifiant numérique attendu", 3)
		end
		local peer = rawget(self, "_peer")
		local w = peer.world
		local ms = marketState(w)
		local sp = player
		if peer.kind == "client" then
			sp = peer.client and peer.client.rev[player]
			if not sp then
				error("Prompt : seul le joueur local peut recevoir une invite depuis un LocalScript", 3)
			end
		end
		local userId = P(sp).UserId
		local rec = { n = #ms.prompts + 1, t = w.now, kind = SIGNAL_KIND[sigName], signal = sigName, id = id, from = peer.name, player = sp, userId = userId, state = "open" }
		table.insert(ms.prompts, rec)
		if ms.open[userId] then
			-- Non documenté : l'interface d'achat de Roblox n'affiche qu'une invite à la fois ; la suivante est ignorée, sans événement.
			rec.state = "ignored"
			w:note("Marketplace : invite ignorée car une invite est déjà ouverte pour ce joueur (comportement supposé, non documenté)", tostring(id))
			return
		end
		ms.open[userId] = rec
		local policy = ms.cfg.policy or "decline"
		if policy ~= "manual" then
			w.task.delay(ms.cfg.autoDelay or 1, function()
				settle(w, rec, policy == "accept", "closed")
			end)
		end
	end
	function MK.PromptGamePassPurchase(self, player, id)
		prompt(self, "PromptGamePassPurchaseFinished", player, id)
	end
	function MK.PromptProductPurchase(self, player, id)
		prompt(self, "PromptProductPurchaseFinished", player, id)
	end
	function MK.PromptPurchase(self, player, id)
		prompt(self, "PromptPurchaseFinished", player, id)
	end

	function MK.UserOwnsGamePassAsync(self, userId, passId)
		if type(userId) ~= "number" or type(passId) ~= "number" then
			error("UserOwnsGamePassAsync : (number, number) attendus", 2)
		end
		local w = W(self)
		local ms = marketState(w)
		ms.ownsCalls += 1
		local key = userId .. ":" .. passId
		local hit = ms.cache[key]
		if hit then
			local ttl = if hit.value then (ms.cfg.trueTtl or 180) else (ms.cfg.falseTtl or 10)
			if w.now - hit.at < ttl then
				return hit.value -- réponse en cache : immédiate
			end
		end
		w.task.wait(ms.cfg.ownsDelay or 0.2)
		local f = ms.faults
		if f.ownsNext > 0 or (f.ownsUntil and w.now < f.ownsUntil) then
			if f.ownsNext > 0 then
				f.ownsNext -= 1
			end
			error("MarketplaceService:UserOwnsGamePassAsync() failed because HTTP 503 (Service Unavailable)", 2)
		end
		local entry = ms.cfg.catalog and ms.cfg.catalog[passId]
		if passId <= 0 or (ms.cfg.catalog and (not entry or entry.kind ~= "gamepass")) then
			error("MarketplaceService:UserOwnsGamePassAsync() failed because HTTP 400 (identifiant de passe invalide)", 2)
		end
		ms.ownsLive += 1
		local owned = platformOf(w).market.owned[userId]
		local value = owned ~= nil and owned[passId] == true
		ms.cache[key] = { value = value, at = w.now }
		return value
	end
	function MK.PlayerOwnsAsset(self)
		W(self).task.wait(0.2)
		return false
	end
	function MK.GetProductInfo(self, id, infoType)
		if type(id) ~= "number" then
			error("invalid argument #1 to 'GetProductInfo' (number expected)", 2)
		end
		if infoType ~= nil and E.enumTypeName(infoType) ~= "InfoType" then
			error("invalid argument #2 to 'GetProductInfo' (InfoType expected)", 2)
		end
		local w = W(self)
		local ms = marketState(w)
		w.task.wait(ms.cfg.infoDelay or 0.2)
		if ms.faults.infoNext > 0 then
			ms.faults.infoNext -= 1
			error("MarketplaceService:getProductInfo() failed because HTTP 503 (Service Unavailable)", 2)
		end
		if id <= 0 then
			error("MarketplaceService:getProductInfo() failed because HTTP 400 (Bad Request)", 2)
		end
		local catalog = ms.cfg.catalog
		if not catalog then
			-- mode historique : tout produit existe, à 99 R$, hors vente
			return { Name = "Produit " .. id, Description = "", PriceInRobux = 99, IsForSale = false, ProductId = id, AssetId = id, Creator = { Id = 1, Name = "?" } }
		end
		local entry = catalog[id]
		local wanted = if infoType == nil then "asset" elseif infoType.Name == "GamePass" then "gamepass" elseif infoType.Name == "Product" then "product" else "asset"
		if not entry or entry.kind ~= wanted then
			error("MarketplaceService:getProductInfo() failed because HTTP 400 (Bad Request)", 2)
		end
		return {
			Name = entry.name or ("Produit " .. id),
			Description = entry.description or "",
			-- prix régional : vu du CLIENT seulement (le serveur lit le prix de base)
			PriceInRobux = if entry.regional and rawget(self, "_peer").kind == "client" then entry.regional else entry.price,
			IsForSale = entry.forSale ~= false,
			ProductId = id,
			AssetId = 0,
			ProductType = if entry.kind == "gamepass" then "Game Pass" else "Developer Product",
			IconImageAssetId = 0,
			Creator = { Id = w.opts.creatorId or 1, Name = "?", CreatorType = "User", CreatorTargetId = w.opts.creatorId or 1 },
		}
	end
	MK.GetProductInfoAsync = MK.GetProductInfo

	-- Commandes du scénario sur la Marketplace factice (répondre à une invite, rembourser, pannes).
	local MkControl = {}
	MkControl.__index = MkControl
	function E.marketControl(w)
		return setmetatable({ w = w, ms = marketState(w), market = platformOf(w).market }, MkControl)
	end
	-- Invite ouverte pour ce joueur (nil si aucune).
	function MkControl:open(userId: number)
		return self.ms.open[userId]
	end
	function MkControl:prompts()
		return self.ms.prompts
	end
	function MkControl:accept(prompt): boolean
		return settle(self.w, prompt, true)
	end
	function MkControl:decline(prompt): boolean
		return settle(self.w, prompt, false, "declined")
	end
	function MkControl:close(prompt): boolean
		return settle(self.w, prompt, false, "closed")
	end
	-- Réglage à chaud (policy, order, receiptDelay, trueTtl…).
	function MkControl:set(key: string, value)
		self.ms.cfg = table.clone(self.ms.cfg)
		self.ms.cfg[key] = value
	end
	-- Roblox représente un reçu DÉJÀ traité (rejeu) : le callback est rappelé avec le même reçu. Retour : nom de la décision
	-- (« PurchaseGranted », « NotProcessedYet », « error »). N'acquitte rien : seul le résultat du jeu est observé.
	function MkControl:replay(receipt): string
		local w = self.w
		local cb = rawget(w.server:service("MarketplaceService"), "_cb").ProcessReceipt
		local out = nil
		serverThread(w, function()
			local ok, decision = pcall(cb, {
				PurchaseId = receipt.PurchaseId,
				PlayerId = receipt.PlayerId,
				ProductId = receipt.ProductId,
				PlaceIdWherePurchased = receipt.PlaceIdWherePurchased,
				CurrencySpent = receipt.CurrencySpent,
				CurrencyType = Enum.CurrencyType.Robux,
				ProductPurchaseChannel = Enum.ProductPurchaseChannel.InExperience,
			})
			out = if not ok then "error : " .. tostring(decision) elseif decision == Enum.ProductPurchaseDecision.PurchaseGranted then "PurchaseGranted" else "NotProcessedYet"
		end)
		local deadline = w.now + 120
		while out == nil and w.now < deadline do
			w:step()
		end
		return out or "délai dépassé"
	end
	function MkControl:setPolicy(policy: string)
		self.ms.cfg = table.clone(self.ms.cfg)
		self.ms.cfg.policy = policy
	end
	function MkControl:setOrder(order: string)
		self.ms.cfg = table.clone(self.ms.cfg)
		self.ms.cfg.order = order
	end
	function MkControl:owns(userId: number, passId: number): boolean
		local owned = self.market.owned[userId]
		return owned ~= nil and owned[passId] == true
	end
	-- Passe achetée HORS de l'expérience (site Roblox) : le cache du serveur ne le sait pas tout de suite.
	function MkControl:grantPass(userId: number, passId: number)
		self.market.owned[userId] = self.market.owned[userId] or {}
		self.market.owned[userId][passId] = true
		logMarket(self.w, "gamepass", userId, passId, "acheté hors de l'expérience")
	end
	-- Remboursement d'une passe : retirée du compte ; le cache du serveur reste « vrai » jusqu'à son expiration.
	function MkControl:refundPass(userId: number, passId: number)
		if self.market.owned[userId] then
			self.market.owned[userId][passId] = nil
		end
		logMarket(self.w, "gamepass", userId, passId, "remboursé")
	end
	function MkControl:pendingReceipts(userId: number)
		return table.clone(self.market.receipts[userId] or {})
	end
	function MkControl:deliveries(purchaseId: string): number
		return self.ms.deliveries[purchaseId] or 0
	end
	function MkControl:decisions()
		return self.ms.decisions
	end
	function MkControl:resolved(purchaseId: string): boolean
		return self.market.resolved[purchaseId] == true
	end
	-- Les n prochains appels RÉELS de UserOwnsGamePassAsync échouent (HTTP 503) ; seconds : panne pendant un intervalle.
	function MkControl:failOwns(n: number?, seconds: number?)
		self.ms.faults.ownsNext = n or 0
		self.ms.faults.ownsUntil = if seconds then self.w.now + seconds else nil
	end
	function MkControl:failInfo(n: number)
		self.ms.faults.infoNext = n
	end
	function MkControl:ownsCalls(): (number, number)
		return self.ms.ownsCalls, self.ms.ownsLive
	end

	return E
end
