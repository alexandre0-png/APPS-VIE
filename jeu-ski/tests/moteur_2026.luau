-- Changements du moteur Roblox de 2026 : prix réels côté client, chat, PlayerModule, chargement avant téléportation, budgets
-- DataStore, vibration du téléphone, propriétés du projet. Vrais modules, faux moteur (horloge virtuelle).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local H = require("./lib/harness")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local SRC = "src/"

-- Ordonnanceur : fils coopératifs réveillés à leur échéance ; task.spawn démarre tout de suite, comme Roblox.
local function scheduler()
	local S = { t = 0, queue = {}, seq = 0 }
	local function push(co, at, ...)
		S.seq += 1
		table.insert(S.queue, { co = co, at = at, seq = S.seq, args = table.pack(...) })
	end
	S.task = {
		spawn = function(fn, ...)
			local co = coroutine.create(fn)
			assert(coroutine.resume(co, ...))
			return co
		end,
		wait = function(d)
			push(coroutine.running(), S.t + (d or 0))
			coroutine.yield()
			return d
		end,
		delay = function(d, fn, ...)
			push(coroutine.create(fn), S.t + d, ...)
		end,
	}
	function S.run(seconds)
		local untilT = S.t + seconds
		while true do
			table.sort(S.queue, function(a, b)
				return if a.at ~= b.at then a.at < b.at else a.seq < b.seq
			end)
			local n = S.queue[1]
			if not n or n.at > untilT then
				break
			end
			table.remove(S.queue, 1)
			S.t = math.max(S.t, n.at)
			assert(coroutine.resume(n.co, table.unpack(n.args, 1, n.args.n)))
		end
		S.t = untilT
	end
	return S
end

local function load(path, env)
	env.type = type
	return luau.load(fs.readFile(SRC .. path), { debugName = path, environment = env })()
end

---------------------------------------------------------------------------------------------------- 1. Prix
local PriceModel = require("../src/ReplicatedStorage/Shared/UI/PriceModel")

local function priceRig(fetch)
	local S = scheduler()
	local rig = { S = S, calls = 0, changes = {} }
	rig.m = PriceModel.new({
		fetch = function(id, kind)
			rig.calls += 1
			return fetch(S, id, kind)
		end,
		spawn = S.task.spawn,
		delay = S.task.delay,
		now = function()
			return S.t
		end,
	})
	rig.m.onChange = function(key)
		table.insert(rig.changes, key)
	end
	return rig
end
local ROWS = { { key = "vip", id = 5, kind = "gamepass" }, { key = "pack", id = 6, kind = "product" } }

H.test("prix : « … » pendant la lecture, puis prix régional réel ; mis en cache puis rafraîchi", function()
	local kinds = {}
	local r = priceRig(function(S, id, kind)
		kinds[id] = kind
		S.task.wait(0.4)
		return { PriceInRobux = if id == 5 then 149 else 99 }
	end)
	H.eq(r.m:label("vip", 299), "R$ 299", "jamais demandé : prix de base")
	r.m:request(ROWS)
	H.eq(r.m:label("vip", 299), "R$ …")
	r.m:request(ROWS)
	H.eq(r.calls, 2, "aucune double lecture")
	r.S.run(0.5)
	H.eq(r.m:label("vip", 299), "R$ 149")
	H.eq(r.m:label("pack", 99), "R$ 99")
	H.eq(kinds[5] .. "/" .. kinds[6], "gamepass/product")
	H.eq(#r.changes, 2)
	r.m:request(ROWS)
	H.eq(r.calls, 2, "cache")
	r.S.run(PriceModel.Refresh)
	r.m:request(ROWS)
	H.eq(r.calls, 4, "rafraîchi")
	H.eq(r.m:label("vip", 299), "R$ 149", "l'ancien prix reste affiché pendant le rafraîchissement")
end)

H.test("prix : échec, réponse invalide ou trop lente -> prix de base ; nouvel essai plus tard ; réponse tardive prise", function()
	local mode = "error"
	local r = priceRig(function(S)
		if mode == "error" then
			error("HTTP 503")
		elseif mode == "slow" then
			S.task.wait(20)
		end
		return { PriceInRobux = if mode == "bad" then "x" else 120 }
	end)
	r.m:request(ROWS)
	H.eq(r.m:label("vip", 299), "R$ 299")
	r.m:request(ROWS)
	H.eq(r.calls, 2, "pas d'essai immédiat")
	mode = "bad"
	r.S.run(PriceModel.RetryAfter + 1)
	r.m:request(ROWS)
	H.eq(r.m:label("vip", 299), "R$ 299")
	mode = "slow"
	r.S.run(PriceModel.RetryAfter + 1)
	r.m:request(ROWS)
	r.S.run(PriceModel.Timeout + 1)
	H.eq(r.m:label("vip", 299), "R$ 299", "délai dépassé")
	r.S.run(20)
	H.eq(r.m:label("vip", 299), "R$ 120", "réponse tardive")
	for _, bad in { 0 / 0, -5, math.huge, "9" } do
		H.eq(PriceModel.priceOf({ PriceInRobux = bad }), nil)
	end
	r.m:request({ { key = "none", id = 0, kind = "gamepass" } })
	H.eq(r.m:label("none", 7), "R$ 7", "produit non créé : aucune lecture")
end)

H.test("prix : l'écran lit le prix par le client et ne montre plus celui de la configuration directement", function()
	local src = fs.readFile(SRC .. "StarterPlayer/StarterPlayerScripts/UIController/Screens/ProductsScreen.luau")
	H.ok(string.find(src, "MarketplaceService:GetProductInfoAsync", 1, true))
	H.ok(not string.find(src, "row.priceLabel", 1, true))
end)

H.test("historique : un passe (ancienne entrée comprise) est un prix de base, un produit garde le montant payé", function()
	local PH = require("../src/ServerScriptService/Boutique/PurchaseHistory")
	local rows = PH.list({
		["gp:1"] = { kind = "gamepass", key = "station_vip", robux = 299, at = 3 },
		p1 = { kind = "bundle", key = "starter", robux = 60, at = 2 },
		p2 = { kind = "bundle", key = "mountain", robux = 249, at = 1, estimated = true },
	}, 10)
	H.eq(rows[1].estimated, true)
	H.eq(rows[2].estimated, false)
	H.eq(rows[3].estimated, true)
end)

---------------------------------------------------------------------------------------------------- 2, 3, 5. Projet
H.test("projet : TextChatService, verrou souris coupé, anciens scripts de joueur, streaming inchangé", function()
	local tree = serde.decode("json", fs.readFile("default.project.json")).tree
	H.eq(tree.TextChatService["$properties"].ChatVersion, "TextChatService")
	H.eq(tree.StarterPlayer["$properties"].EnableMouseLockOption, false)
	local ws = tree.Workspace["$properties"]
	H.eq(ws.PlayerScriptsUseInputActionSystem, "Disabled")
	H.eq(ws.UseFixedSimulation, "Disabled")
	H.eq(ws.StreamingMinRadius, 256)
	H.eq(ws.StreamingIntegrityMode, nil, "pas de pause de jeu en pleine descente (choix documenté)")
end)

H.test("aucune trace de l'ancien chat, ni des anciennes valeurs de budget hors du repli", function()
	local function walk(dir)
		for _, e in fs.readDir(dir) do
			local p = dir .. "/" .. e
			if fs.isDir(p) then
				if e ~= "AnimClips" then
					walk(p)
				end
			else
				local s = fs.readFile(p)
				for _, bad in { ".Chatted", "SayMessageRequest", "DefaultChatSystemChatEvents", "ChatMakeSystemMessage", 'GetService("Chat")' } do
					H.ok(not string.find(s, bad, 1, true), p .. " : " .. bad)
				end
				if e ~= "DataStoreBudget.luau" then
					H.ok(not string.find(s, "DataStoreRequestType", 1, true), p .. " : passer par DataStoreBudget")
				end
			end
		end
	end
	walk("src")
end)

local PlayerControls = require("../src/StarterPlayer/StarterPlayerScripts/Glisse/PlayerControls")

local function folder(children)
	return {
		children = children or {},
		FindFirstChild = function(self, n)
			return self.children[n]
		end,
	}
end
local function fakeControls()
	local c = { on = true, calls = 0 }
	function c:Enable()
		self.on, self.calls = true, self.calls + 1
	end
	function c:Disable()
		self.on, self.calls = false, self.calls + 1
	end
	return c
end
local function controlsRig(starter, scripts)
	local S = scheduler()
	local rig = { S = S, requires = 0, warnings = 0, scripts = scripts }
	rig.pc = PlayerControls.new({
		starterPlayer = starter,
		playerScripts = function()
			return rig.scripts
		end,
		load = function(m)
			rig.requires += 1
			return m.value()
		end,
		spawn = S.task.spawn,
		wait = S.task.wait,
		warn = function()
			rig.warnings += 1
		end,
	})
	rig.pc:start()
	return rig
end

H.test("PlayerModule : nouveau chemin d'abord, ancien ensuite ; résolu une seule fois", function()
	local new, old = fakeControls(), fakeControls()
	local control = {
		value = function()
			return new
		end,
	}
	local legacy = {
		value = function()
			return {
				GetControls = function()
					return old
				end,
			}
		end,
	}
	local r = controlsRig(folder({ PlayerModule = folder({ ControlModule = control }) }), folder({ PlayerModule = legacy }))
	r.pc:set(false)
	H.ok(not new.on and old.on, "nouveau chemin")
	r = controlsRig(folder(), folder({ PlayerModule = legacy }))
	for _ = 1, 50 do
		r.pc:set(false)
		r.pc:set(true)
	end
	H.ok(old.on)
	H.eq(r.requires, 1, "require une seule fois")
end)

H.test("PlayerModule tardif : set() ne suspend jamais, l'état voulu est appliqué à l'arrivée ; échec retenu", function()
	local c = fakeControls()
	local r = controlsRig(folder(), nil)
	r.pc:set(false) -- hors coroutine : une attente ici lèverait une erreur
	r.S.run(2)
	H.eq(c.calls, 0)
	r.scripts = folder({
		PlayerModule = {
			value = function()
				return {
					GetControls = function()
						return c
					end,
				}
			end,
		},
	})
	r.S.run(1)
	H.eq(c.on, false, "glisse commencée pendant la recherche : contrôles coupés à l'arrivée")
	-- à pied pendant la recherche : contrôles laissés actifs, sans appel inutile
	local walk = fakeControls()
	local w = controlsRig(folder(), nil)
	w.pc:set(true)
	w.scripts = folder({
		PlayerModule = {
			value = function()
				return {
					GetControls = function()
						return walk
					end,
				}
			end,
		},
	})
	w.S.run(1)
	H.ok(walk.on and walk.calls == 0)
	-- absent : une seule alerte, plus aucun essai
	local none = controlsRig(folder(), folder())
	none.S.run(PlayerControls.TIMEOUT + 2)
	H.eq(none.pc.status, "failed")
	H.eq(none.warnings, 1)
	H.eq(#none.S.queue, 0, "aucune boucle qui continue")
	none.pc:set(false)
	-- illisible (nouvelle version sans API) : échec immédiat
	local bad = controlsRig(
		folder(),
		folder({
			PlayerModule = {
				value = function()
					return nil
				end,
			},
		})
	)
	H.eq(bad.pc.status, "failed")
	H.eq(bad.requires, 1)
end)

---------------------------------------------------------------------------------------------------- 4. Téléportations
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")

local function teleportRig(streamSeconds)
	local S = scheduler()
	local rig = { S = S, moves = {}, streams = 0 }
	local env = {
		game = {
			GetService = function()
				return { Config = { Competitions = Competitions } }
			end,
		},
		require = function(m)
			return m
		end,
		task = S.task,
		Vector3 = Vector3,
		CFrame = CFrame,
		warn = function() end,
		pcall = pcall,
	}
	rig.T = load("ServerScriptService/Competitions/Teleport.luau", env)
	rig.ae = {
		reposition = function(player, cf, reason)
			table.insert(rig.moves, { player = player, at = S.t, reason = reason })
			player.Character.root.Position = cf.Position
			return true
		end,
	}
	function rig.character(pos)
		local ch = { root = { Position = pos }, humanoid = { Health = 100 } }
		ch.root.IsA = function()
			return true
		end
		function ch:FindFirstChild()
			return self.root
		end
		function ch:FindFirstChildOfClass()
			return self.humanoid
		end
		return ch
	end
	function rig.player(pos)
		local p = { Parent = true, Character = rig.character(pos) }
		function p:RequestStreamAroundAsync(at, timeout)
			rig.streams += 1
			rig.asked = { at = at, timeout = timeout }
			if streamSeconds == "error" then
				error("streaming indisponible")
			end
			S.task.wait(streamSeconds)
		end
		return p
	end
	return rig
end
local FAR = { X = 3000, Y = 100, Z = 0 }

H.test("téléportation : zone chargée AVANT le déplacement, joueurs en parallèle, sans suspendre la boucle de manche", function()
	local r = teleportRig(1)
	local arrived = 0
	local players = {}
	for i = 1, 8 do
		players[i] = r.player(Vector3.new(i, 0, 0))
		-- hors coroutine : une suspension de l'appelant lèverait une erreur
		local res = r.T.to(r.ae, players[i], FAR, nil, "race_start", {
			valid = function()
				return true
			end,
			arrived = function()
				arrived += 1
			end,
		})
		H.eq(res, "pending")
		H.ok(r.T.isPending(players[i]))
	end
	H.eq(r.streams, 8, "tous demandés tout de suite")
	H.eq(r.asked.timeout, 5)
	H.eq(#r.moves, 0, "personne ne bouge avant le chargement")
	r.S.run(1.1)
	H.eq(#r.moves, 8)
	H.eq(arrived, 8)
	H.ok(not r.T.isPending(players[1]))
	r.S.run(10)
	H.eq(#r.moves, 8, "jamais deux fois")
end)

H.test("téléportation : réseau lent borné sous le compte à rebours ; erreur de streaming = déplacement quand même ; proche = immédiat", function()
	local r = teleportRig(5)
	r.T.to(r.ae, r.player(Vector3.zero), FAR, nil, "race_start")
	r.S.run(20)
	H.eq(#r.moves, 1)
	H.ok(math.abs(r.moves[1].at - Competitions.Teleport.MaxWaitSeconds) < 1e-6)
	H.ok(Competitions.Teleport.MaxWaitSeconds + Competitions.Race.StartSettleSeconds < Competitions.Race.CountdownSeconds, "sur la ligne avant le signal")
	H.ok(Competitions.Teleport.MaxWaitSeconds < Competitions.Battle.CountdownSeconds)
	H.ok(Competitions.Teleport.SkipDistance < 256, "sous StreamingMinRadius")
	local e = teleportRig("error")
	H.eq(e.T.to(e.ae, e.player(Vector3.zero), FAR, nil, "battle_spawn"), true)
	H.eq(#e.moves, 1)
	local n = teleportRig(1)
	H.eq(n.T.to(n.ae, n.player(Vector3.new(2990, 100, 0)), FAR, nil, "battle_spawn"), true)
	H.eq(n.streams, 0)
	H.eq(#n.moves, 1)
end)

H.test("téléportation : revérifie joueur, personnage, vie et manche après l'attente ; une demande récente remplace l'ancienne", function()
	local cancelled = 0
	local function case(change)
		local r = teleportRig(1)
		local p = r.player(Vector3.zero)
		local valid = { ok = true }
		r.T.to(r.ae, p, FAR, nil, "race_start", {
			valid = function()
				return valid.ok
			end,
			cancelled = function()
				cancelled += 1
			end,
		})
		change(p, valid, r)
		r.S.run(10)
		H.eq(#r.moves, 0)
		H.ok(not r.T.isPending(p), "aucune entrée oubliée")
	end
	case(function(p)
		p.Parent = nil
	end)
	case(function(p, _, r)
		p.Character = r.character(Vector3.zero)
	end)
	case(function(p)
		p.Character.humanoid.Health = 0
	end)
	case(function(_, valid)
		valid.ok = false
	end)
	H.eq(cancelled, 4)
	local r = teleportRig(1)
	local p = r.player(Vector3.zero)
	r.T.to(r.ae, p, FAR, nil, "race_start")
	r.S.run(0.5)
	r.T.to(r.ae, p, { X = -3000, Y = 0, Z = 0 }, nil, "battle_spawn")
	r.S.run(10)
	H.eq(#r.moves, 1)
	H.eq(r.moves[1].reason, "battle_spawn")
	H.eq(r.T.to(r.ae, { Parent = true }, FAR, nil, "race_start"), false, "sans personnage")
end)

H.test("apparition au village : chargement demandé avant le déplacement, personnage immobilisé pendant l'attente", function()
	local log = {}
	local Workspace = { Audit = {}, Village = {} }
	local env = {
		game = {
			GetService = function(_, n)
				if n == "CollectionService" then
					return {
						GetTagged = function()
							return {}
						end,
					}
				end
				local node = { WaitForChild = nil :: any }
				node.WaitForChild = function(_, name)
					return if name == "WorldAudit" then Workspace.Audit elseif name == "Village" then Workspace.Village else node
				end
				return node
			end,
		},
		require = function(m)
			return m
		end,
		Vector3 = Vector3,
		CFrame = CFrame,
		pcall = pcall,
		print = function() end,
	}
	Workspace.Audit.villageSpawnPoint = function()
		return { x = 10, y = 20, z = 30 }
	end
	Workspace.Audit.needsRespawnFix = function()
		return true
	end
	local P = load("ServerScriptService/CharacterSpawn/Placement.luau", env)
	local root = { Position = Vector3.new(0, -50, 0), Anchored = false, Parent = true }
	root.IsA = function()
		return true
	end
	local character = {
		WaitForChild = function()
			return root
		end,
	}
	local player = { Parent = true, Character = character, UserId = 1 }
	local swap = false
	function player:RequestStreamAroundAsync(pos)
		table.insert(log, "stream " .. pos.X .. " ancré=" .. tostring(root.Anchored))
		if swap then
			self.Character = {}
		end
	end
	local ae = {
		reposition = function()
			table.insert(log, "move ancré=" .. tostring(root.Anchored))
			return true
		end,
	}
	H.eq(P.place(player, ae), true)
	H.eq(table.concat(log, "|"), "stream 10 ancré=true|move ancré=false")
	table.clear(log)
	swap = true
	H.eq(P.place(player, ae), false)
	H.eq(#log, 1, "réapparu pendant l'attente : aucun déplacement")
	H.eq(root.Anchored, false)
	-- second placement demandé pendant l'attente du premier : ignoré, et la racine n'est pas laissée ancrée
	swap = false
	player.Character = character
	local nested
	local stream = player.RequestStreamAroundAsync
	function player:RequestStreamAroundAsync(pos)
		self.RequestStreamAroundAsync = stream
		nested = P.place(self, ae)
	end
	H.eq(P.place(player, ae), true)
	H.eq(nested, false)
	H.eq(root.Anchored, false)
end)

---------------------------------------------------------------------------------------------------- 6. Budgets
local function budgetRig(types, left, players)
	local clock = { t = 0 }
	local asked = {}
	local B = load("ServerScriptService/DataStoreBudget.luau", {
		game = {
			GetService = function(_, n)
				if n == "Players" then
					return {
						GetPlayers = function()
							return table.create(players or 0, true)
						end,
					}
				end
				return {
					GetRequestBudgetForRequestType = function(_, item)
						asked[item] = true
						return left[item]
					end,
				}
			end,
		},
		Enum = {
			DataStoreRequestType = setmetatable({}, {
				__index = function(_, k)
					if types[k] then
						return k
					end
					error(k .. " is not a valid member")
				end,
			}),
		},
		os = {
			clock = function()
				return clock.t
			end,
		},
		pcall = pcall,
		math = math,
	})
	return B, asked, clock
end

H.test("budgets : UpdateAsync = min(lecture, écriture) ; écriture ordonnée = OrderedWrite ; repli sur les anciens noms", function()
	local B, asked = budgetRig({ StandardRead = true, StandardWrite = true, OrderedWrite = true, UpdateAsync = true }, { StandardRead = 40, StandardWrite = 3, OrderedWrite = 7, UpdateAsync = 0 })
	H.eq(B.update(), 3)
	H.eq(B.orderedWrite(), 7)
	H.eq(asked.UpdateAsync, nil)
	local old = budgetRig({ UpdateAsync = true, SetIncrementSortedAsync = true }, { UpdateAsync = 12, SetIncrementSortedAsync = 4 })
	H.eq(old.update(), 12)
	H.eq(old.orderedWrite(), 4)
	local none = budgetRig({}, {})
	H.eq(none.update(), 1, "enum inconnue : la requête part, Roblox la met en file")
end)

H.test("budgets : lectures triées par quota local, OrderedList jamais interrogé, recharge bornée", function()
	local B, asked, clock = budgetRig({ OrderedList = true, GetSortedAsync = true }, { OrderedList = 0, GetSortedAsync = 0 }, 1)
	local n = 0
	while B.takeList() do
		n += 1
		H.ok(n < 100)
	end
	H.eq(n, 15)
	H.eq(next(asked), nil)
	clock.t = 60
	n = 0
	while B.takeList() do
		n += 1
	end
	H.eq(n, 7, "5 + 2 × 1 joueur par minute")
	clock.t = 60 + 3600
	n = 0
	while B.takeList() do
		n += 1
	end
	H.eq(n, 7, "pas d'accumulation")
end)

---------------------------------------------------------------------------------------------------- 7. Vibration
H.test("téléphone : effet bref sur choc marqué seulement, espacé ; rien sur une petite réception", function()
	local F = require("../src/ReplicatedStorage/Modules/Glisse/GlisseFeedback")
	local fc = require("../src/ReplicatedStorage/Config/GlisseLink").feedback
	local mem = F.newHaptic()
	H.ok(not F.phoneShock(mem, fc, { type = "land", impact = 8 }, 0))
	H.ok(F.phoneShock(mem, fc, { type = "land", impact = 40 }, 1))
	H.ok(not F.phoneShock(mem, fc, { type = "crash" }, 1.1), "espacement")
	H.ok(F.phoneShock(mem, fc, { type = "crash" }, 2))
	H.ok(not F.phoneShock(mem, fc, { type = "jump" }, 9))
	H.ok(not F.phoneShock(mem, fc, nil, 9))
end)

H.finish("moteur_2026")
