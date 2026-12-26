--!strict
-- FreestyleService : sessions freestyle côté serveur. Dans une zone taguée `GlisseConfig.freestyle.zoneTag`, chaque
-- skieur est échantillonné par le serveur (position et orientation de la HumanoidRootPart, sol par raycast serveur) ;
-- FreestyleValidator en déduit les figures et le score. Le client n'envoie que l'annonce d'un grab (borné).
-- Fin de session -> Progression.reportPlan (activité « freestyle », montants Config/Rewards, anti-répétition,
-- événement de mission freestyle_scored) ; chaque figure validée -> Missions.report("trick_landed").
-- Rejets de vraisemblance (rotation, trajectoire, durée) -> AntiExploit.flag.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Modules.Glisse.GlisseConfig)
local Tricks = require(ReplicatedStorage.Modules.Glisse.GlisseTricks)
local Grind = require(ReplicatedStorage.Modules.Glisse.GlisseGrind)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local Validator = require(script.Parent.FreestyleValidator)
local Policy = require(script.Parent.GlissePolicy)
local Equipment = require(script.Parent.GlisseEquipment)
local Api = require(script.Parent.FreestyleApi)

local function optional(name: string): any
	local inst = ServerScriptService:FindFirstChild(name)
	if not inst then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if not ok then
		warn("[Freestyle] require " .. name .. " : " .. tostring(mod))
		return nil
	end
	return mod
end
local RemoteRouter = optional("RemoteRouter")
local AntiExploit = optional("AntiExploit")
local Progression = optional("Progression")
local Missions = optional("Missions")

local fc = Config.freestyle
local Rewards = require(ReplicatedStorage.Config.Rewards)
local lastPaid: { [Player]: { [string]: number } } = {}
local SUSPICIOUS = { spin_rate = true, ballistic = true, air_too_long = true, grind_speed = true, grind_climb = true }

-- Rails et boîtes (tag Config.grind.tag) : géométrie calculée une fois par pièce. Contrat (docs/INTERFACES.md) : rails
-- ANCRÉS et figés ; une pièce déplacée est recalculée (changement de CFrame / Size). Liste tenue par signaux (pas de
-- GetTagged à chaque échantillon).
local railCache: { [BasePart]: any } = {}
local railParts: { [BasePart]: boolean } = {}
local railSeq = 0
local function railOf(part: BasePart): any?
	local r = railCache[part]
	if r == nil then
		railSeq += 1
		r = Grind.railFromPart(Config, Vector3, part.CFrame, part.Size, part:GetAttribute("Kind"), "r" .. railSeq) or false
		railCache[part] = r
	end
	return if r then r else nil
end
local function addRail(inst: Instance)
	if inst:IsA("BasePart") and not railParts[inst] then
		railParts[inst] = true
		inst:GetPropertyChangedSignal("CFrame"):Connect(function()
			railCache[inst] = nil
		end)
		inst:GetPropertyChangedSignal("Size"):Connect(function()
			railCache[inst] = nil
		end)
	end
end
for _, inst in CollectionService:GetTagged(Config.grind.tag) do
	addRail(inst)
end
CollectionService:GetInstanceAddedSignal(Config.grind.tag):Connect(addRail)
CollectionService:GetInstanceRemovedSignal(Config.grind.tag):Connect(function(inst)
	if inst:IsA("BasePart") then
		railCache[inst] = nil
		railParts[inst] = nil
	end
end)

-- Pieds sur un rail (mesure SERVEUR) : sur le dessus (jamais à côté, sur la neige), dans la largeur utile, rail dans
-- le Workspace.
local function railAt(feet: Vector3): (any?, number?)
	local gc = Config.grind
	for inst in railParts do
		if inst.Parent and inst:IsDescendantOf(Workspace) then
			local rail = railOf(inst)
			if rail then
				local t, lateral, height, along = Grind.project(rail, feet)
				if t >= 0 and t <= 1 and lateral <= rail.halfWidth + gc.serverLateral and height >= -gc.serverBelow and height <= gc.serverAbove then
					return rail, along
				end
			end
		end
	end
	return nil, nil
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
pcall(function()
	rayParams.CollisionGroup = Config.riderCollisionGroup -- ignore les skieurs, voit le décor
end)

-- zones en cache (pas de GetTagged par joueur et par image)
local zones: { BasePart } = {}
local function refreshZones()
	zones = {}
	for _, z in CollectionService:GetTagged(fc.zoneTag) do
		if z:IsA("BasePart") then
			table.insert(zones, z)
		end
	end
end
refreshZones()
CollectionService:GetInstanceAddedSignal(fc.zoneTag):Connect(refreshZones)
CollectionService:GetInstanceRemovedSignal(fc.zoneTag):Connect(refreshZones)

local function zoneAt(pos: Vector3): BasePart?
	for _, zone in zones do
		if zone:IsA("BasePart") and zone:IsDescendantOf(Workspace) then
			local p = zone.CFrame:PointToObjectSpace(pos)
			if math.abs(p.X) <= zone.Size.X / 2 and math.abs(p.Y) <= zone.Size.Y / 2 and math.abs(p.Z) <= zone.Size.Z / 2 then
				return zone
			end
		end
	end
	return nil
end

local runs: { [Player]: any } = {}

-- interrupted : fin provoquée par le joueur (changement de discipline, retour au départ, fin de glisse) ; en plein vol,
-- le combo en cours est PERDU (sinon encaisser juste avant une mauvaise réception éviterait la chute).
local function finishRun(player: Player, now: number, died: boolean?, interrupted: boolean?)
	local r = runs[player]
	runs[player] = nil
	if not r then
		return
	end
	if died or (interrupted and r.run.tracker.inAir) then
		Tricks.onCrash(r.run.session) -- mort, reset ou abandon en l'air : le combo en cours est perdu, pas encaissé
	end
	local summary, plan = Validator.finishRun(r.run, now, player.UserId)
	-- délai serveur entre deux sessions récompensées (anti-enchaînement : jetons, réputation, missions)
	local paid = lastPaid[player] or {}
	lastPaid[player] = paid
	if plan then
		local cycle = Rewards.Activities.freestyle and Rewards.Activities.freestyle.cycleMinutes
		local ok, wait = Policy.rewardAllowed(paid, "freestyle", now, cycle, Config.rewardCycleFraction)
		if ok then
			Policy.markRewarded(paid, "freestyle", now)
		else
			summary.cooldownSec = math.ceil(wait)
			plan = nil
		end
	end
	summary.zone = r.zoneName
	summary.startedAtServer = r.startedAtServer -- Workspace:GetServerTimeNow() (comparable aux manches de Compétitions)
	local contest = Api.contestHandler(player)
	-- versement et notification hors de la boucle d'échantillonnage (reportPlan peut suspendre)
	task.spawn(function()
		local rewarded = false
		if contest then
			-- concours : la compétition classe et récompense elle-même (aucun versement ici)
			local ok, err = pcall(contest, summary, plan)
			if not ok then
				warn("[Freestyle] handler de concours : " .. tostring(err))
			end
		elseif plan and Progression and type(Progression.reportPlan) == "function" then
			local ok, res = pcall(Progression.reportPlan, player, plan, {
				content = fc.contentKey,
				durationSec = math.floor(summary.durationSec),
				goldSeconds = fc.refSeconds,
				discipline = r.run.discipline,
				score = summary.score,
			})
			rewarded = ok and type(res) == "table" and res.ok == true
			if not ok then
				warn("[Freestyle] reportPlan : " .. tostring(res))
			end
		end
		Api.sessionFinished:fire(player, summary, plan)
		if RemoteRouter and player.Parent then
			RemoteRouter.fire(Names.FreestyleResult, player, {
				score = summary.score,
				tricks = summary.tricksLanded,
				combos = summary.combosBanked,
				bestCombo = summary.bestCombo,
				rewarded = rewarded,
				cooldownSec = summary.cooldownSec,
			})
		end
	end)
end

local function sample(player: Player, r: any, now: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	local offset = Equipment.rootOffset(character)
	local feet = root.Position - Vector3.new(0, offset, 0)
	rayParams.FilterDescendantsInstances = { character }
	local hit = Workspace:Raycast(feet + Vector3.new(0, 3, 0), Vector3.new(0, -60, 0), rayParams)
	local groundY = if hit then hit.Position.Y else nil
	local up = root.CFrame.UpVector
	if groundY == nil or feet.Y - groundY > fc.airHeight then
		-- talus : relire dans l'axe du corps avant de conclure à un vol
		local along = Workspace:Raycast(root.Position, -up * (offset + fc.airHeight), rayParams)
		local height = if along then (along.Position - root.Position).Magnitude - offset else nil
		if along and along.Normal.Y >= fc.bodySupportMinNormal and Validator.bodySupport(Config, if groundY then feet.Y - groundY else math.huge, height, up.Y) then
			hit = along
			groundY = feet.Y - (height :: number)
		end
	end
	local discipline = character:GetAttribute("GlisseDiscipline")
	-- lacet et salto lus sur l'axe droit du corps (l'axe avant devient vertical pendant un salto)
	local yaw, flip = Validator.orientation(root.CFrame, Policy.bodyYaw(Config, discipline), CFrame, Vector3.yAxis)
	-- sur un rail : le dessus du rail est le sol (pas une phase en l'air) et le grind est suivi par le validateur
	-- (dans un snowpark seulement : un rail hors zone n'est jamais noté)
	local rail, along = nil, nil
	if zoneAt(feet) then
		rail, along = railAt(feet)
	end
	local events = Validator.runPush(r.run, {
		t = now,
		x = feet.X,
		y = feet.Y,
		z = feet.Z,
		groundY = if rail then (rail.p0 + rail.dir * along).Y else groundY,
		rail = if rail then { id = rail.id, kind = rail.kind, along = along, slope = rail.dir.Y } else nil,
		yaw = yaw,
		flip = flip,
		-- pente du sol sous le joueur (raycast serveur) le long de la trajectoire : retirée du salto au sol, lèvre
		groundPitch = if rail then Validator.groundPitch(rail.up.X, rail.up.Y, rail.up.Z, yaw) elseif hit then Validator.groundPitch(hit.Normal.X, hit.Normal.Y, hit.Normal.Z, yaw) else nil,
		crashed = character:GetAttribute("GlisseState") == 2,
	})
	for _, e in events do
		if e.trick then
			Api.trickLanded:fire(player, e.trick)
		end
		if e.trick and Missions and type(Missions.report) == "function" then
			r.missionTricks = (r.missionTricks or 0) + 1
			if r.missionTricks <= fc.maxMissionTricksPerSession then
				task.spawn(pcall, Missions.report, player, "trick_landed", { discipline = discipline })
			end
		elseif e.type == "rejected" and SUSPICIOUS[e.reason] and AntiExploit then
			pcall(AntiExploit.flag, player, "movement", "freestyle:" .. e.reason)
		end
	end
end

local lastRepositioned: { [Player]: number } = {} -- os.clock() de la dernière téléportation serveur / correction
local acc = 0
RunService.Heartbeat:Connect(function(dt: number)
	acc += dt
	local period = 1 / fc.sampleRate
	if acc < period then
		return
	end
	acc = math.min(acc - period, period) -- cadence conservée sans rattrapage en rafale
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local discipline = character and character:GetAttribute("GlisseDiscipline")
		local riding = root ~= nil and humanoid ~= nil and humanoid.Health > 0 and Policy.isRiding(discipline)
		local r = runs[player]
		if not riding then
			if r then
				finishRun(player, now, humanoid == nil or humanoid.Health <= 0, true)
			end
		elseif root then
			local zone = zoneAt(root.Position)
			if zone and not r then
				r = {
					run = Validator.newRun(Config, Tricks, discipline :: string, now, HttpService:GenerateGUID(false)),
					startedAtServer = Workspace:GetServerTimeNow(), -- même horloge que Compétitions
					zoneName = string.sub(zone.Name, 1, 40),
					outsideSince = nil :: number?,
				}
				runs[player] = r
				local rep = lastRepositioned[player]
				if rep and now - rep < fc.settleSeconds then
					Validator.settle(r.run.tracker, rep + fc.settleSeconds)
				end
			end
			if r then
				if r.run.discipline ~= discipline then
					finishRun(player, now, false, true) -- changement de discipline : nouvelle session à la prochaine image
				else
					sample(player, r, now)
					r.outsideSince = if zone then nil else (r.outsideSince or now)
					local outsideTooLong = r.outsideSince ~= nil and now - r.outsideSince > fc.idleEndSeconds
					if outsideTooLong or now - r.run.startedAt > fc.maxRunSeconds then
						finishRun(player, now)
					end
				end
			end
		end
	end
end)

if RemoteRouter then
	-- Annonce d'un grab : arguments validés par le RemoteRouter (liste autorisée, maintien borné, débit limité).
	RemoteRouter.on(Names.GlisseTrickGrab, function(player: Player, name: string, hold: number)
		local r = runs[player]
		if r then
			Validator.claimGrab(r.run.tracker, name, hold, os.clock())
		end
	end)
end

-- Téléportation faite par le serveur (closeWindow) ou correction AntiExploit : la session continue, mais la phase en
-- l'air en cours est abandonnée et le suivi attend un échantillon au sol (place() d'un concours = pas de figure gratuite).
if AntiExploit and AntiExploit.Repositioned and type(AntiExploit.Repositioned.connect) == "function" then
	AntiExploit.Repositioned:connect(function(player: Player, _cf: any, reason: any)
		-- mémorisé même sans session : place() d'un concours téléporte APRÈS la fin de session (flush), la session
		-- suivante naît alors avec le même délai de stabilisation (échantillon au sol périmé ignoré)
		lastRepositioned[player] = os.clock()
		local r = runs[player]
		if r then
			local bad = Validator.settle(r.run.tracker, os.clock() + fc.settleSeconds)
			r.run.grind = nil -- un grind ne survit pas à une téléportation
			if bad then
				r.run.rejected[bad] = (r.run.rejected[bad] or 0) + 1 -- rejet déjà constaté : compté malgré l'abandon
			end
			if reason ~= "server" then
				-- correction d'anomalie (vitesse, téléportation) pendant la session : tracée dans le résumé
				r.run.rejected.reposition = (r.run.rejected.reposition or 0) + 1
			end
		end
	end)
end

Api._end = function(player: Player, interrupted: boolean?)
	if runs[player] then
		finishRun(player, os.clock(), false, interrupted == true)
	end
end
Api._live = function(player: Player): any
	local r = runs[player]
	if not r then
		return nil
	end
	return {
		score = r.run.session.score,
		combo = Tricks.comboValue(r.run.session),
		tricksLanded = r.run.session.tricksLanded,
		startedAt = r.run.startedAt,
	}
end

Players.PlayerRemoving:Connect(function(player: Player)
	-- départ : session abandonnée sans récompense (la sauvegarde du joueur est en cours de libération)
	runs[player] = nil
	lastPaid[player] = nil
	lastRepositioned[player] = nil
	Api.clear(player)
end)
