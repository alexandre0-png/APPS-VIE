-- Analytics (serveur) : rapport de performance basique, imprimé toutes les 60 s dans la console serveur et lisible
-- via Analytics.snapshot() : FPS serveur (Heartbeat), mémoire, joueurs, budget DataStore, rapports clients (FPS, ping),
-- compteurs RemoteRouter / AntiExploit / PlayerData.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local PerfStats = require(script.PerfStats)
local ClientPerf = require(script.ClientPerf)
local Budget = require(script.Parent.DataStoreBudget)

local REPORT_INTERVAL = 60

local Analytics = {}

local serverFps = PerfStats.new(120)
local clientFps = PerfStats.new(500)
local clientPing = PerfStats.new(500)
local clientGroups = ClientPerf.new() -- par tactile × qualité réellement appliquée
local providers = {} -- [nom] = fn() -> table
local last = nil

function Analytics.registerProvider(name: string, fn)
	providers[name] = fn
end

function Analytics.snapshot()
	local snap = {
		at = os.time(),
		players = #Players:GetPlayers(),
		serverFps = serverFps:summary(),
		memoryMb = math.floor(Stats:GetTotalMemoryUsageMb()),
		dataStoreBudget = Budget.update(),
		clientFps = clientFps:summary(),
		clientPingMs = clientPing:summary(),
		clientGroups = clientGroups:summary(),
	}
	for name, fn in providers do
		local ok, value = pcall(fn)
		snap[name] = if ok then value else ("erreur : " .. tostring(value))
	end
	last = snap
	return snap
end

function Analytics.lastSnapshot()
	return last
end

local function fmt(s)
	if not s or s.n == 0 then
		return "-"
	end
	return string.format("p10=%d p50=%d p90=%d (n=%d)", s.p10, s.p50, s.p90, s.n)
end

function Analytics.init(deps)
	local router = deps and deps.router
	if router then
		router.on(Names.ClientPerfReport, function(_player, fps, p10, pingMs, memoryMb, quality, decorCap, touch)
			clientFps:push(fps)
			clientPing:push(pingMs)
			clientGroups:push(fps, p10, memoryMb, quality, decorCap, touch)
		end)
	end
	local frames, windowStart = 0, os.clock()
	RunService.Heartbeat:Connect(function()
		frames += 1
		local t = os.clock()
		if t - windowStart >= 1 then
			serverFps:push(frames / (t - windowStart))
			frames, windowStart = 0, t
		end
	end)
	task.spawn(function()
		while true do
			task.wait(REPORT_INTERVAL)
			local okSnap, s = pcall(Analytics.snapshot) -- une erreur de mesure ne doit pas tuer le rapport périodique
			if not okSnap then
				warn("[Perf] snapshot : " .. tostring(s))
				continue
			end
			print(
				string.format(
					"[Perf] joueurs=%d mémoire=%dMo fpsServeur %s | fpsClients %s | ping %s | budgetDS=%d",
					s.players,
					s.memoryMb,
					fmt(s.serverFps),
					fmt(s.clientFps),
					fmt(s.clientPingMs),
					s.dataStoreBudget
				)
			)
			local groups = ClientPerf.format(s.clientGroups)
			if groups then
				print(groups)
			end
		end
	end)
end

return Analytics
