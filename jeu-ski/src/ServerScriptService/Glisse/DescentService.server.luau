--!strict
-- DescentService : descente libre mesurée par le serveur. Tout skieur sur une piste de Config/Tracks est échantillonné
-- (10 Hz, position des pieds) ; DescentValidator mesure la progression le long de l'axe, le temps et la validité.
-- Fin de descente -> DescentApi.descentFinished (MESURE SEULE). Aucun versement ici : le service Descent de la
-- session Économie consomme la mesure et appelle Progression.reportActivity. Aucune valeur ne vient du client.

local CollectionService = game:GetService("CollectionService")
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
local Limits = require(ReplicatedStorage.Config.Limits)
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
		local allowDev = Workspace:GetAttribute("DevTracks") == true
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
local lastTrack: { [Player]: string } = {} -- piste de la dernière descente mesurée (« Recommencer »)
local lastValid: { [Player]: { trackId: string, endS: number } } = {} -- fin de la dernière descente valide (anti-découpage)

local function trackAt(feet: Vector3): (any?, number?)
	if not TrackKit then
		return nil, nil
	end
	for _, t in tracks do
		local pr = TrackKit.project(t.prep, feet.X, feet.Z)
		-- aire d'arrivée d'une piste (Descent.canStart faux) : ignorée, le départ d'une AUTRE piste peut s'y trouver
		if pr.dist <= t.def.bounds.playableHalfWidth and Descent.canStart(Config, t.prep, pr.s) then
			local h = TrackKit.heightAt(t.prep, feet.X, feet.Z)
			if math.abs(feet.Y - h) <= dc.maxHeightAboveTrack then
				return t, pr.s
			end
		end
	end
	return nil, nil
end

-- Zone piétonne (tag NoGlide, posé par le serveur : village, gares, arènes) contenant `pos`, ou nil.
local function noGlideZoneAt(pos: Vector3): BasePart?
	for _, zone in CollectionService:GetTagged(Limits.NoGlideTag) do
		if zone:IsA("BasePart") then
			local lp = zone.CFrame:PointToObjectSpace(pos)
			local h = zone.Size / 2
			if math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y and math.abs(lp.Z) <= h.Z then
				return zone
			end
		end
	end
	return nil
end

-- Vrai si le skieur vient d'entrer dans la zone piétonne qui contient l'arrivée de sa piste (Retour au Village, Vallée :
-- la fin de l'axe est dans le village). Position et zones lues par le serveur ; rien ne vient du client.
local function arrivedOnFoot(character: Model?, run: any): boolean
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not TrackKit then
		return false
	end
	local zone = noGlideZoneAt(root.Position - Vector3.new(0, Equipment.rootOffset(character :: Model), 0))
	if not zone then
		return false
	end
	local last = TrackKit.pointAt(run.prep, run.prep.length)
	return noGlideZoneAt(Vector3.new(last.x, last.y + 1, last.z)) == zone
end

-- Premières descentes récompensables du compte : sans délai (compteur persistant et borné, tenu par Progression).
local progression: () -> any
local function useFirstDescent(player: Player): boolean
	local P = progression()
	if not P or type(P.useFirstDescent) ~= "function" then
		return false
	end
	local ok, granted = pcall(P.useFirstDescent, player)
	return ok and granted == true
end

local function finish(player: Player, reason: string?)
	local r = runs[player]
	runs[player] = nil
	if not r then
		return
	end
	lastTrack[player] = r.run.track.id
	local character = player.Character
	if reason == "ended" and arrivedOnFoot(character, r.run) and Descent.reachFinish(r.run, os.clock()) then
		reason = "finished"
	end
	local summary, req = Descent.finish(r.run, reason, {
		trackDifficulty = trackDifficulty,
		discipline = r.discipline, -- celle de la glisse : déchausser à l'arrivée ne la change pas en « none »
		userId = player.UserId,
		economyRule = economyRule,
	})
	-- délai serveur entre deux descentes récompensables (boucle descente + retour au départ). Une descente valide mais non payée
	-- reste comptée (summary.countable) : missions, défi du jour, succès ; sauf la suite d'une descente déjà comptée.
	if req then
		local continued = Descent.isContinuation(r.run, lastValid[player])
		lastValid[player] = { trackId = r.run.track.id, endS = r.run.maxS }
		local paid = lastPaid[player] or {}
		lastPaid[player] = paid
		local cycle = Rewards.Activities.descent and Rewards.Activities.descent.cycleMinutes
		local ok, wait = Policy.rewardAllowed(paid, "descent", os.clock(), cycle, Config.rewardCycleFraction)
		local first = (ok or not continued) and useFirstDescent(player)
		if ok or first then
			Policy.markRewarded(paid, "descent", os.clock())
		else
			summary.cooldownSec = math.ceil(wait)
			-- part de piste plus élevée que pour une descente payée : sinon 25 % de piste puis « Recommencer », en boucle,
			-- ferait 50 descentes comptées en quelques minutes
			summary.countable = not continued and (summary.completed or summary.fraction >= Config.descent.unpaidMinFraction)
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

-- Licence / niveau (audit M5) : une descente n'est mesurée (donc payable) que sur une piste que le joueur a le droit
-- d'emprunter, comme le retour au départ : Progression.canEnterTrack(player, trackId).ok. Progression absent (tests,
-- mode dégradé) : mesure seule, rien n'est payé sans Progression. Réponse mise en cache 2 s par joueur et piste.
local progressionMod: any = false
progression = function(): any
	if progressionMod == false then
		-- ServerScriptService.Progression (dossier parent du dossier Glisse), introuvable = mesure seule
		local ok, mod = pcall(function()
			local root = script.Parent and script.Parent.Parent
			local inst = root and root:FindFirstChild("Progression")
			return if inst and inst:IsA("ModuleScript") then require(inst) else nil
		end)
		progressionMod = if ok and type(mod) == "table" then mod else nil
	end
	return progressionMod
end
local enterCache: { [Player]: { id: any, at: number, ok: boolean } } = {}
local function canEnter(player: Player, trackId: any, now: number): boolean
	local c = enterCache[player]
	if c and c.id == trackId and now - c.at < 2 then
		return c.ok
	end
	local P = progression()
	local allowed = true
	if P and type(P.canEnterTrack) == "function" then
		local ok, res = pcall(P.canEnterTrack, player, trackId)
		allowed = ok and type(res) == "table" and res.ok == true
	end
	enterCache[player] = { id = trackId, at = now, ok = allowed }
	return allowed
end
Players.PlayerRemoving:Connect(function(player: Player)
	enterCache[player] = nil
end)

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
				if t and s0 and canEnter(player, t.def.id, now) then
					runs[player] = {
						run = Descent.newRun(Config, TrackKit, t.def, t.prep, now, s0, HttpService:GenerateGUID(false)),
						startedAtServer = Workspace:GetServerTimeNow(),
						discipline = character:GetAttribute("GlisseDiscipline"),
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

Api._last = function(player: Player): string?
	return lastTrack[player]
end

Players.PlayerRemoving:Connect(function(player: Player)
	runs[player] = nil
	lastPaid[player] = nil
	lastTrack[player] = nil
	lastValid[player] = nil
end)
