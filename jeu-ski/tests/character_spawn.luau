-- Démarrage réel de CharacterSpawn (faux moteur) : pas d'apparition avant TerrainReady, apparition après,
-- réapparition après la mort, apparition forcée après le délai, CharacterAutoLoads coupé.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")

local function signal()
	local s = { fns = {} }
	function s:Connect(fn)
		table.insert(self.fns, fn)
		return { Disconnect = function() end }
	end
	function s:Once(fn)
		return self:Connect(fn)
	end
	function s:Fire(...)
		for _, fn in table.clone(self.fns) do
			coroutine.wrap(fn)(...) -- comme Roblox : chaque écouteur dans son propre fil (peut céder)
		end
	end
	return s
end

local function boot()
	local clock = { t = 0 }
	local queue = {}
	local attrs = {}
	local Workspace = {}
	function Workspace:GetAttribute(k)
		return attrs[k]
	end
	local Players = { CharacterAutoLoads = true, RespawnTime = 5, PlayerAdded = signal(), PlayerRemoving = signal(), list = {} }
	function Players:GetPlayers()
		return self.list
	end
	local game = {}
	function game:GetService(n)
		return if n == "Players" then Players elseif n == "Workspace" then Workspace else error(n)
	end
	-- ordonnanceur : coroutines réveillées quand l'horloge virtuelle atteint leur échéance
	local function spawnCo(fn, ...)
		local co = coroutine.create(fn)
		table.insert(queue, { co = co, at = clock.t, args = table.pack(...) })
	end
	local function run(untilT)
		while true do
			table.sort(queue, function(a, b)
				return a.at < b.at
			end)
			local nxt = queue[1]
			if not nxt or nxt.at > untilT then
				break
			end
			table.remove(queue, 1)
			clock.t = math.max(clock.t, nxt.at)
			local ok, err = coroutine.resume(nxt.co, table.unpack(nxt.args, 1, nxt.args.n))
			assert(ok, err)
		end
		clock.t = untilT
	end
	local env = {
		game = game,
		task = {
			spawn = spawnCo,
			wait = function(d)
				table.insert(queue, { co = coroutine.running(), at = clock.t + (d or 0), args = table.pack() })
				return coroutine.yield()
			end,
		},
		os = {
			clock = function()
				return clock.t
			end,
		},
		warn = function() end,
		pcall = pcall,
		tostring = tostring,
	}
	local CS = luau.load(luau.compile(fs.readFile("src/ServerScriptService/CharacterSpawn/init.luau")), { debugName = "CharacterSpawn", environment = env })()
	local function newPlayer(id)
		local p = { UserId = id, Parent = Players, Character = nil, CharacterAdded = signal(), loads = 0 }
		function p:LoadCharacter()
			self.loads += 1
			local hum = { Died = signal() }
			function hum:IsA(c)
				return c == "Humanoid"
			end
			local char = {}
			function char:WaitForChild()
				return hum
			end
			self.Character = char
			self.humanoid = hum
			self.CharacterAdded:Fire(char)
		end
		return p
	end
	return CS, Players, attrs, run, newPlayer
end

H.test("apparition seulement après TerrainReady, puis réapparition après la mort ; autoload coupé", function()
	local CS, Players, attrs, run, newPlayer = boot()
	CS.init()
	H.eq(Players.CharacterAutoLoads, false)
	local p = newPlayer(1)
	table.insert(Players.list, p)
	Players.PlayerAdded:Fire(p)
	run(10)
	H.eq(p.loads, 0, "pas d'apparition avant le monde")
	attrs.TerrainReady = true
	run(11)
	H.eq(p.loads, 1, "apparition après TerrainReady")
	p.humanoid.Died:Fire()
	run(12)
	H.eq(p.loads, 1, "attente de RespawnTime")
	run(20)
	H.eq(p.loads, 2, "réapparition")
end)

H.test("TerrainReady jamais posé : apparition forcée après le délai ; joueur parti : rien", function()
	local CS, Players, _, run, newPlayer = boot()
	CS.init()
	local p, q = newPlayer(1), newPlayer(2)
	Players.PlayerAdded:Fire(p)
	Players.PlayerAdded:Fire(q)
	q.Parent = nil
	run(CS.READY_TIMEOUT - 1)
	H.eq(p.loads, 0)
	run(CS.READY_TIMEOUT + 1)
	H.eq(p.loads, 1, "apparition forcée")
	H.eq(q.loads, 0, "joueur parti")
end)

H.finish("character_spawn")
