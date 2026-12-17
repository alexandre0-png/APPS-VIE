--!strict
-- DescentService : descente libre mesurée par le serveur. Tout skieur sur une piste de Config/Tracks est échantillonné
-- (10 Hz, position des pieds) ; DescentValidator mesure la progression le long de l'axe, le temps et la validité.
-- Fin de descente -> DescentApi.descentFinished (MESURE SEULE). Aucun versement ici : le service Descent de la
-- session Économie consomme la mesure et appelle Progression.reportActivity. Aucune valeur ne vient du client.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Modules.Glisse.GlisseConfig)
local Descent = require(script.Parent.DescentValidator)
local Policy = require(script.Parent.GlissePolicy)
local Equipment = require(script.Parent.GlisseEquipment)
local Api = require(script.Parent.DescentApi)
-- facultatif : sans freestyle, le récapitulatif compte 0 figure
local FreestyleApi: any = nil
do
	local ok, mod = pcall(function()
		return require(script.Parent:FindFirstChild("FreestyleApi") :: any)
	end)
	FreestyleApi = if ok then mod else nil
end
local Rewards = require(ReplicatedStorage.Config.Rewards)
-- règle de durée minimale par piste d'Économie (Config/Economy.minRunSecondsFor) si disponible
local economyRule: ((number) -> number)? = nil
do
	local ok, EconomyConfig = pcall(require, ReplicatedStorage.Config.Economy)
	if ok and type(EconomyConfig) == "table" and type(EconomyConfig.minRunSecondsFor) == "function" then
		economyRule = EconomyConfig.minRunSecondsFor
	end
end

local TrackKit, tracks, trackDifficulty = nil, {}, {}
do
	local ok, err = pcall(function()
		local Tracks = require(ReplicatedStorage.Config.Tracks) :: any
		TrackKit = require(ReplicatedStorage.Shared.TrackKit) :: any
		local ProgressionConfig = require(ReplicatedStorage.Config.Progression) :: any
		trackDifficulty = ProgressionConfig.TrackDifficulty or {}
		local allowDev = RunService:IsStudio() or Workspace:GetAttribute("DevTracks") == true
		for _, def in Tracks.list(allowDev) do
			local okP, prep = pcall(TrackKit.prepare, def)
			if okP then
				table.insert(tracks, { def = def, prep = prep })
			end
		end
	end)
	if not ok then
		task.spawn(error, "[Glisse] ERREUR : pistes non chargées, descentes non mesurées : " .. tostring(err), 0)
	end
end

local dc = Config.descent
local runs: { [Player]: any } = {}
local lastPaid: { [Player]: { [string]: number } } = {}

local function trackAt(feet: Vector3): (any?, number?)
	if not TrackKit then
		return nil, nil
	end
	for _, t in tracks do
		local pr = TrackKit.project(t.prep, feet.X, feet.Z)
		if pr.dist <= t.def.bounds.playableHalfWidth then
			local h = TrackKit.heightAt(t.prep, feet.X, feet.Z)
			if math.abs(feet.Y - h) <= dc.maxHeightAboveTrack then
				return t, pr.s
			end
		end
	end
	return nil, nil
end

local function finish(player: Player, reason: string?)
	local r = runs[player]
	runs[player] = nil
	if not r then
		return
	end
	local character = player.Character
	local summary, req = Descent.finish(r.run, reason, {
		trackDifficulty = trackDifficulty,
		discipline = character and character:GetAttribute("GlisseDiscipline"),
		userId = player.UserId,
		economyRule = economyRule,
	})
	-- délai serveur entre deux descentes récompensables (boucle descente + retour au départ)
	if req then
		local paid = lastPaid[player] or {}
		lastPaid[player] = paid
		local cycle = Rewards.Activities.descent and Rewards.Activities.descent.cycleMinutes
		local ok, wait = Policy.rewardAllowed(paid, "descent", os.clock(), cycle, Config.rewardCycleFraction)
		if ok then
			Policy.markRewarded(paid, "descent", os.clock())
		else
			summary.cooldownSec = math.ceil(wait)
			req = nil
		end
	end
	summary.startedAtServer = r.startedAtServer
	task.spawn(function()
		Api.descentFinished:fire(player, summary, req)
		local handler = Api.handler -- service Descent d'Économie (versement) ; rien n'est versé ici
		if handler then
			local ok, err = pcall(handler, player, summary, req)
			if not ok then
				warn("[Descente] handler Économie : " .. tostring(err))
			end
		end
	end)
end

local acc = 0
-- Figures validées par le serveur (snowpark) pendant une descente : comptées pour le récapitulatif d'Économie.
if FreestyleApi and FreestyleApi.trickLanded then
	FreestyleApi.trickLanded:connect(function(player: Player, trick: any)
		local r = runs[player]
		if r and type(trick) == "table" then
			Descent.addTrick(r.run, trick.points)
		end
	end)
end

RunService.Heartbeat:Connect(function(dt: number)
	acc += dt
	local period = 1 / dc.sampleRate
	if acc < period then
		return
	end
	acc = math.min(acc - period, period)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local riding = root ~= nil
			and humanoid ~= nil
			and humanoid.Health > 0
			and Policy.isRiding(character and character:GetAttribute("GlisseDiscipline"))
			and not (character and character:GetAttribute(Config.tracks.liftAttr) == true)
		local r = runs[player]
		if not riding or not root or not character then
			if r then
				finish(player, "ended")
			end
		else
			local feet = root.Position - Vector3.new(0, Equipment.rootOffset(character), 0)
			if not r then
				local t, s0 = trackAt(feet)
				if t and s0 then
					runs[player] = {
						run = Descent.newRun(Config, TrackKit, t.def, t.prep, now, s0, HttpService:GenerateGUID(false)),
						startedAtServer = Workspace:GetServerTimeNow(),
					}
				end
			else
				local reason = Descent.push(r.run, { t = now, x = feet.X, y = feet.Y, z = feet.Z })
				if reason then
					finish(player, reason)
				end
			end
		end
	end
end)

Api._live = function(player: Player): any
	local r = runs[player]
	if not r then
		return nil
	end
	return { trackId = r.run.track.id, distance = math.max(0, r.run.maxS - r.run.startS), durationSec = os.clock() - r.run.startedAt }
end

Players.PlayerRemoving:Connect(function(player: Player)
	runs[player] = nil
	lastPaid[player] = nil
end)
