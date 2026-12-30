-- BattleClient : client de la bataille de neige (visée, lancer, projectiles, HUD, effets). NON testé en Studio.
-- Le client n'envoie QUE l'intention de tir (direction unitaire, charge 0..1) via ThrowSnowball ; origine, vitesse, dégâts, touches,
-- éliminations, scores, zone et réapparitions sont décidés et diffusés par le serveur (BattleEvent). Tout l'état affiché passe par
-- Shared/UI/BattleHudModel (pur, testé sous Lune) ; ici seulement les Instances, les entrées et les effets.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Competitions = require(Config.Competitions)
local Locale = require(Config.Locale)
local LocaleUI = require(Config.LocaleUI)
local PerfBudget = require(Config.PerfBudget)
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local Names = Remotes.Names
local BattleHudModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("BattleHudModel"))
local SnowBallistics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SnowBallistics"))
local ThrowInput = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ThrowInput"))
local Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Text"))
local SoundBank = require(script.Parent:WaitForChild("SoundBank"))

Locale.merge(LocaleUI)

local player = Players.LocalPlayer
local cfg, hudCfg = Competitions.Battle, Competitions.BattleHud
local model = BattleHudModel.new(cfg, hudCfg, tostring(player.UserId), SnowBallistics)
local text = Text.new(Locale)
local language = text:pickLanguage(nil, player.LocaleId)

local function t(key: string, params: { [string]: any }?): string
	return text:t(key, language, params)
end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

----------------------------------------------------------------------------------------------------
-- Sons : clés de Config/Competitions.BattleHud.Sounds -> ids de Config/Sounds (absent / 0 / non approuvé = silencieux)
----------------------------------------------------------------------------------------------------
local bank = SoundBank.new()
local function play(name: string)
	bank:play(hudCfg.Sounds[name])
end

----------------------------------------------------------------------------------------------------
-- Interface
----------------------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "BattleHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local WHITE, DANGER, ACCENT = Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 120, 110), Color3.fromRGB(74, 168, 255)
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local function label(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size, l.Position, l.AnchorPoint = size, pos, anchor
	l.FontFace = FONT
	l.TextSize = textSize
	l.TextColor3 = WHITE
	l.TextStrokeTransparency = 0.5
	l.Text = ""
	l.Parent = parent
	return l
end

-- Barre de vie (bas gauche) et munitions
local healthBack = Instance.new("Frame")
healthBack.Size, healthBack.Position, healthBack.AnchorPoint = UDim2.fromOffset(260, 18), UDim2.new(0, 24, 1, -64), Vector2.new(0, 1)
healthBack.BackgroundColor3 = Color3.fromRGB(20, 28, 40)
healthBack.BackgroundTransparency = 0.25
healthBack.Parent = gui
Instance.new("UICorner", healthBack).CornerRadius = UDim.new(0, 9)
local healthFill = Instance.new("Frame")
healthFill.Size = UDim2.fromScale(1, 1)
healthFill.BackgroundColor3 = ACCENT
healthFill.Parent = healthBack
Instance.new("UICorner", healthFill).CornerRadius = UDim.new(0, 9)
local ammoLabel = label(gui, UDim2.fromOffset(260, 22), UDim2.new(0, 24, 1, -36), Vector2.new(0, 1), 16)
ammoLabel.TextXAlignment = Enum.TextXAlignment.Left
local ammoColor = ammoLabel.TextColor3
local protectedLabel = label(gui, UDim2.fromOffset(260, 20), UDim2.new(0, 24, 1, -90), Vector2.new(0, 1), 14)
protectedLabel.TextXAlignment = Enum.TextXAlignment.Left
protectedLabel.TextColor3 = ACCENT

-- Score / manche / chrono (haut centre)
-- Ligne longue (score d'équipe, forts) : réduite pour tenir dans la largeur sur un téléphone en portrait.
local function fit(l: TextLabel, maxWidth: number): TextLabel
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = l.TextSize
	limit.Parent = l
	local width = Instance.new("UISizeConstraint")
	width.MaxSize = Vector2.new(maxWidth, math.huge)
	width.Parent = l
	l.TextScaled = true
	return l
end
local scoreLabel = fit(label(gui, UDim2.new(1, -24, 0, 26), UDim2.new(0.5, 0, 0, 14), Vector2.new(0.5, 0), 22), 480)
local roundLabel = label(gui, UDim2.fromOffset(360, 20), UDim2.new(0.5, 0, 0, 42), Vector2.new(0.5, 0), 15)
local teamLabel = label(gui, UDim2.fromOffset(360, 20), UDim2.new(0.5, 0, 0, 64), Vector2.new(0.5, 0), 15) -- mon camp
local zoneLabel = fit(label(gui, UDim2.new(1, -24, 0, 20), UDim2.new(0.5, 0, 0, 86), Vector2.new(0.5, 0), 16), 480)

scoreLabel.Name, roundLabel.Name, teamLabel.Name, zoneLabel.Name = "Score", "Round", "MyTeam", "Zones"

-- Killfeed (haut droite)
local feed = Instance.new("Frame")
feed.BackgroundTransparency = 1
feed.Size, feed.Position, feed.AnchorPoint = UDim2.fromOffset(320, 140), UDim2.new(1, -16, 0, 14), Vector2.new(1, 0)
feed.Parent = gui
local feedLayout = Instance.new("UIListLayout")
feedLayout.SortOrder = Enum.SortOrder.LayoutOrder
feedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
feedLayout.Padding = UDim.new(0, 2)
feedLayout.Parent = feed

-- Viseur, jauge de charge, marqueur de touche
local crosshair = Instance.new("Frame")
crosshair.Size, crosshair.Position, crosshair.AnchorPoint = UDim2.fromOffset(6, 6), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)
crosshair.BackgroundColor3 = WHITE
crosshair.BackgroundTransparency = 0.15
crosshair.Parent = gui
Instance.new("UICorner", crosshair).CornerRadius = UDim.new(1, 0)
local chargeBack = Instance.new("Frame")
chargeBack.Size, chargeBack.Position, chargeBack.AnchorPoint = UDim2.fromOffset(90, 6), UDim2.new(0.5, 0, 0.5, 34), Vector2.new(0.5, 0)
chargeBack.BackgroundColor3 = Color3.fromRGB(20, 28, 40)
chargeBack.BackgroundTransparency = 0.35
chargeBack.Visible = false
chargeBack.Parent = gui
local chargeFill = Instance.new("Frame")
chargeFill.Size = UDim2.fromScale(0, 1)
chargeFill.BackgroundColor3 = ACCENT
chargeFill.Parent = chargeBack
local hitMark = label(gui, UDim2.fromOffset(40, 40), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 34)
hitMark.Text = "✕"
hitMark.TextTransparency = 1

-- Flash de dégâts, écran d'élimination, bannière
local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = DANGER
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = gui
local deadLabel = label(gui, UDim2.fromOffset(520, 40), UDim2.fromScale(0.5, 0.42), Vector2.new(0.5, 0.5), 30)
local banner = label(gui, UDim2.fromOffset(620, 60), UDim2.fromScale(0.5, 0.28), Vector2.new(0.5, 0.5), 44)
local bannerSub = label(gui, UDim2.fromOffset(620, 30), UDim2.fromScale(0.5, 0.28), Vector2.new(0.5, 0), 22)
bannerSub.Position = UDim2.new(0.5, 0, 0.28, 34)

-- Flèche de provenance du coup (victime) : pivote autour du viseur selon la caméra ; lisible sur mobile (≥ 36 px)
local hurtArrow = label(gui, UDim2.fromOffset(44, 44), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 34)
hurtArrow.Text = "▲"
hurtArrow.TextColor3 = DANGER
hurtArrow.TextTransparency = 1

-- Chiffres de dégâts flottants (tireur) : petit pool de labels projetés à l'écran (aucune Part, aucun BillboardGui)
local numberLabels = {}
for i = 1, 8 do
	local l = label(gui, UDim2.fromOffset(80, 28), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 24)
	l.TextColor3 = Color3.fromRGB(255, 226, 120)
	l.TextTransparency = 1
	l.Visible = false
	numberLabels[i] = l
end

-- Bouton de lancer tactile
local throwButton = Instance.new("TextButton")
throwButton.Name = "Throw"
throwButton.Size, throwButton.AnchorPoint = UDim2.fromOffset(96, 96), Vector2.new(1, 1)
throwButton.BackgroundColor3 = ACCENT
throwButton.BackgroundTransparency = 0.2
throwButton.FontFace = FONT
throwButton.TextSize = 18
throwButton.TextColor3 = Color3.fromRGB(8, 18, 30)
throwButton.Text = t("ui.battle.hud.throw.btn")
throwButton.Visible = UserInputService.TouchEnabled
throwButton.Parent = gui
Instance.new("UICorner", throwButton).CornerRadius = UDim.new(1, 0)
-- À gauche du bouton Saut de Roblox (70 px sur téléphone, 120 px au-delà) : plus haut, il recouvrait « Abandonner » sur un téléphone en
-- paysage. En portrait étroit la barre de vie occupe cette place : le bouton passe au-dessus du saut.
local function placeThrowButton()
	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	if math.min(vp.X, vp.Y) > 500 then
		throwButton.Position = UDim2.new(1, -186, 1, -90)
	elseif vp.X >= 500 then
		throwButton.Position = UDim2.new(1, -110, 1, -20)
	else
		throwButton.Position = UDim2.new(1, -20, 1, -104)
	end
end
placeThrowButton()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeThrowButton)
end

----------------------------------------------------------------------------------------------------
-- Projectiles (pool de Parts), impacts (émetteur de neige)
----------------------------------------------------------------------------------------------------
local projectileFolder = Instance.new("Folder")
projectileFolder.Name = "BattleProjectiles"
projectileFolder.Parent = Workspace
local pool, inUse = {}, {}
local function newBall(): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * (cfg.Snowball.Radius * 2.2)
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(245, 250, 255)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	return p
end
for _ = 1, hudCfg.MaxVisibleProjectiles do
	table.insert(pool, newBall())
end

local burst = Instance.new("Part")
burst.Name = "SnowBurst"
burst.Transparency = 1
burst.Anchored, burst.CanCollide, burst.CanQuery, burst.CanTouch = true, false, false, false
burst.Size = Vector3.one
local emitter = Instance.new("ParticleEmitter")
emitter.Enabled = false
emitter.Texture = "rbxasset://textures/particles/smoke_main.dds" -- éclat de neige poudreuse
emitter.Rotation = NumberRange.new(0, 360)
emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.2) })
emitter.Lifetime = NumberRange.new(0.35, 0.7)
emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
emitter.Speed = NumberRange.new(8, 18)
emitter.SpreadAngle = Vector2.new(180, 180)
emitter.Acceleration = Vector3.new(0, -30, 0)
emitter.Parent = burst
burst.Parent = projectileFolder

local function emitAt(pos: Vector3, count: number)
	burst.Position = pos
	emitter:Emit(count)
end

----------------------------------------------------------------------------------------------------
-- Entrées : maintenir = charger, relâcher = lancer
----------------------------------------------------------------------------------------------------
local remoteThrow = Remotes.get(Names.ThrowSnowball) :: RemoteEvent
local camera = Workspace.CurrentCamera
local hold = ThrowInput.new() -- charge en cours, commande tenue, doigt sur le bouton
local ammoAlertUntil = 0 -- compteur de munitions en rouge après un tir à vide

local function aimDirection(): Vector3?
	camera = Workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not root then
		return nil
	end
	local vp = camera.ViewportSize
	local ray = camera:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, projectileFolder }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	local target = if hit then hit.Position else ray.Origin + ray.Direction * 200
	local origin = root.Position + Vector3.new(0, cfg.Snowball.SpawnHeight - 1, 0) -- équivalent client de l'origine serveur
	local d = BattleHudModel.aimDirection(target - origin)
	return if d then Vector3.new(d.X, d.Y, d.Z) else nil
end

-- Animation de lancer : clips snow_* via Anim/AnimActor (R15). Repli : ancien tween d'épaule (R6, joueur à ski, clips absents).
local AnimActor: any = nil
task.spawn(function()
	local anim = script.Parent.Parent:WaitForChild("Anim", 10)
	local mod = anim and anim:WaitForChild("AnimActor", 10)
	if mod then
		local ok, m = pcall(require, mod)
		if ok then
			AnimActor = m
		end
	end
end)
local aimCue: string? = nil

local function throwAnimation()
	if AnimActor then
		if aimCue then
			AnimActor.stop(aimCue, 0.1)
			aimCue = nil
		end
		if AnimActor.cue("snow_throw", { fadeIn = 0.08 }) then
			return
		end
	end
	local character = player.Character
	local arm = character and character:FindFirstChild("RightUpperArm")
	local shoulder: any = arm and arm:FindFirstChild("RightShoulder")
	if not shoulder then
		return
	end
	-- Rotation ajoutée par-dessus l'animation en cours (Transform : le seul réglage inscriptible des articulations R15 actuelles).
	local a = hudCfg.ThrowAnimation
	local elapsed = 0
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= a.Seconds or not shoulder.Parent then
			conn:Disconnect()
			return
		end
		shoulder.Transform = CFrame.Angles(math.rad(a.ReleaseDegrees) * math.sin(math.pi * elapsed / a.Seconds), 0, 0) * shoulder.Transform
	end)
end

local function beginCharge()
	if hold.pressedAt or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen then
		return
	end
	local now = serverNow()
	local result = hold:press(now, model:canThrow(now))
	if result == "empty" then
		ammoAlertUntil = now + 0.5
		play("empty")
	end
	if result ~= "charge" then
		return
	end
	chargeBack.Visible = true
	if AnimActor then
		aimCue = AnimActor.cue("snow_aim", { fadeIn = 0.15 }) -- boucle tant que la charge dure (arrêtée au tir ou à l'annulation)
	end
end

local function stopAim()
	if AnimActor and aimCue then
		AnimActor.stop(aimCue)
		aimCue = nil
	end
end

local function releaseThrow()
	local started = hold:release()
	chargeBack.Visible = false
	if not started then
		return
	end
	local now = serverNow()
	if not model:canThrow(now) then
		stopAim()
		return
	end
	local dir = aimDirection()
	if not dir then
		stopAim()
		return
	end
	model:markThrown(now)
	remoteThrow:FireServer(dir, BattleHudModel.charge(now - started, hudCfg))
	throwAnimation()
end

ContextActionService:BindAction("BattleThrow", function(_, state)
	if not model.inMatch then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		beginCharge()
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		releaseThrow()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2, Enum.KeyCode.F)

throwButton.InputBegan:Connect(function(input)
	if hold:touchBegan(input) then
		beginCharge()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if hold:touchEnded(input) then
		releaseThrow()
	end
end)

----------------------------------------------------------------------------------------------------
-- Événements serveur
----------------------------------------------------------------------------------------------------
local feedLabels = {}
-- Nom affichable d'un UserId (texte) : joueurs présents ; sinon « ? » (pas d'appel réseau dans le killfeed).
local function nameOf(id: any): string
	local p = if type(id) == "string" then Players:GetPlayerByUserId(tonumber(id) or -1) else nil
	return if p then p.DisplayName else "?"
end

-- Camps : nom traduit + symbole (la couleur ne suffit jamais seule). En mode individuel, un camp est un joueur.
local function teamColor(team: number): Color3
	local c = hudCfg.Teams[team].color
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function factionName(f: any): string
	local team = model:teamOf(f)
	if team then
		return hudCfg.Teams[team].symbol .. " " .. t(hudCfg.Teams[team].nameKey)
	end
	-- personne, ou fort « d'équipe » dans un mode sans équipes
	return if type(f) == "string" then nameOf(f) else t("ui.battle.hud.neutral.label")
end
local function zoneName(id: any): string
	local key = "ui.battle.zone." .. tostring(id) .. ".label"
	return if Locale.Strings[key] then t(key) else t("ui.battle.hud.fort.label", { name = tostring(id) })
end

-- Repère discret au-dessus des COÉQUIPIERS (liste du serveur, jamais un adversaire) : masqué par le décor, pas de vision à travers les murs.
local allyMarks: { [string]: BillboardGui } = {}
local function updateAllies()
	local s = model.status
	local wanted = {}
	local team = if s then model:teamOf(s.team) else nil
	if s and team then
		for _, id in s.allies do
			local ally = Players:GetPlayerByUserId(tonumber(id) or -1)
			local character = ally and ally.Character
			local head = character and character:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				wanted[id] = true
				local mark = allyMarks[id]
				if not mark then
					mark = Instance.new("BillboardGui")
					mark.Name = "BattleAlly"
					mark.Size = UDim2.fromOffset(110, 20)
					mark.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0) -- au-dessus du nom affiché par Roblox
					mark.AlwaysOnTop = false
					mark.MaxDistance = hudCfg.AllyMarkerDistance
					mark.ResetOnSpawn = false
					label(mark, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 14).Name = "Tag"
					mark.Parent = gui.Parent
					allyMarks[id] = mark
				end
				mark.Adornee = head
				local tag = mark:FindFirstChild("Tag") :: TextLabel
				tag.Text = hudCfg.Teams[team].symbol .. " " .. t("ui.battle.hud.ally.label")
				tag.TextColor3 = teamColor(team)
			end
		end
	end
	for id, mark in allyMarks do
		if not wanted[id] then
			mark:Destroy()
			allyMarks[id] = nil
		end
	end
end

-- Match fini ou quitté : HUD fermé tout de suite, charge en cours annulée, repères et boules rendus.
local countdownToken = 0
local function closeIfOver()
	if model.inMatch then
		return
	end
	gui.Enabled = false
	if hold.pressedAt or hold.wantThrow or hold.finger then
		hold:cancel()
		chargeBack.Visible = false
		stopAim()
	end
	updateAllies()
	for id, ball in inUse do
		ball.Parent = nil
		table.insert(pool, ball)
		inUse[id] = nil
	end
end

local function onBattleEvent(ev: any)
	local now = serverNow()
	local me = tostring(player.UserId)
	if not model:onEvent(ev, now) then
		return -- invalide, ou événement d'un match quitté : ni son ni effet
	end
	local kind = ev.type
	if kind == "status" then
		updateAllies()
	end
	closeIfOver()
	if kind == "throw" and ev.owner == me then
		play("throw")
	elseif kind == "impact" and ev.pos and typeof(ev.pos) == "Vector3" then
		emitAt(ev.pos, if ev.reason == "player" then 16 else 9)
		if ev.reason ~= "expired" then
			play("impact")
		end
	elseif kind == "hit" then
		if ev.attacker == me then
			play("hit")
			hitMark.TextTransparency = 0
			TweenService:Create(hitMark, TweenInfo.new(hudCfg.HitMarkerSeconds), { TextTransparency = 1 }):Play()
		end
		if ev.victim == me then
			play("hurt")
			if AnimActor then
				AnimActor.cue("snow_hit", { fadeIn = 0.05 })
			end
			flash.BackgroundTransparency = 0.6
			TweenService:Create(flash, TweenInfo.new(hudCfg.DamageFlashSeconds), { BackgroundTransparency = 1 }):Play()
		end
	elseif kind == "eliminated" and ev.victim == me then
		play("eliminated")
	elseif kind == "respawn" and ev.player == me then
		play("respawn")
	elseif kind == "go" then
		play("go")
	elseif kind == "round_start" then
		play("roundStart")
	end
end

local battleEvent = Remotes.get(Names.BattleEvent) :: RemoteEvent
battleEvent.OnClientEvent:Connect(onBattleEvent)
local battleState = Remotes.get(Names.BattleState) :: RemoteEvent
-- Compte à rebours de départ (BattleState countdown { goAt }) : un son par seconde (3-2-1), puis « go » via l'événement serveur.
battleState.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
	end
	model:onState(state)
	closeIfOver()
	if state.phase == "left" or state.phase == "ended" then
		countdownToken += 1 -- plus de 3-2-1 après un abandon pendant le décompte
	end
	if state.phase == "ended" and state.win == true then
		play("win")
	elseif state.phase == "countdown" and type(state.goAt) == "number" then
		countdownToken += 1
		local token = countdownToken
		for n = 3, 1, -1 do
			local delay = state.goAt - n - serverNow()
			if delay > -0.2 then
				task.delay(math.max(0, delay), function()
					if token == countdownToken then
						play("countdown" .. n)
					end
				end)
			end
		end
	end
end)

----------------------------------------------------------------------------------------------------
-- Rendu (chaque image)
----------------------------------------------------------------------------------------------------
local function renderFeed()
	for _, l in feedLabels do
		l:Destroy()
	end
	table.clear(feedLabels)
	for i, e in model.killfeed do
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 0.5
		l.BackgroundColor3 = Color3.fromRGB(20, 28, 40)
		l.AutomaticSize = Enum.AutomaticSize.X
		l.Size = UDim2.fromOffset(0, 22)
		l.FontFace = FONT
		l.TextSize = 14
		l.TextColor3 = WHITE
		l.LayoutOrder = i
		if e.zone then
			-- pris (→ camp), perdu (✕ ancien camp) ou redevenu neutre
			l.Text = " " .. zoneName(e.zone) .. (if e.kind == "zone_lost" then "  ✕  " else "  →  ") .. factionName(e.faction) .. " "
		else
			local killer = if e.killer then nameOf(e.killer) else "—"
			l.Text = " " .. killer .. "  ➜  " .. nameOf(e.victim) .. " "
		end
		l.Parent = feed
		table.insert(feedLabels, l)
	end
end

-- Forts et colline : « Fort ouest ● Équipe bleue  ·  … » (qui tient quoi, dans l'ordre du serveur).
local function zonesText(zones: any): string
	local parts = {}
	for _, z in zones or {} do
		if type(z) == "table" and z.id ~= nil then
			table.insert(parts, zoneName(z.id) .. " : " .. factionName(z.owner))
		end
	end
	return table.concat(parts, "  ·  ")
end

-- Écrit une propriété seulement si elle change (`shown` : dernière valeur écrite par objet et propriété).
local shown: { [Instance]: { [string]: any } } = {}
local function put(inst: any, prop: string, value: any)
	local seen = shown[inst]
	if not seen then
		seen = {}
		shown[inst] = seen
	end
	if seen[prop] ~= value then
		seen[prop] = value
		inst[prop] = value
	end
end

-- Textes et jauge de vie : PerfBudget.Hud.textHz fois par seconde.
local function refreshTexts(s: any, now: number)
	-- vie / munitions / protection
	local frac = model:healthFraction()
	put(healthFill, "Size", UDim2.fromScale(frac, 1))
	put(healthFill, "BackgroundColor3", if frac < hudCfg.LowHealthFraction then DANGER else ACCENT)
	put(ammoLabel, "Text", t("ui.battle.hud.ammo.label", { n = math.floor(s.ammo), max = s.maxAmmo }))
	put(protectedLabel, "Text", if s.protectedUntil and s.protectedUntil > now then t("ui.battle.hud.protected.label") else "")

	-- score, manche, chrono
	local teams = model:teamView()
	if teams then
		put(
			scoreLabel,
			"Text",
			hudCfg.Teams[1].symbol .. " " .. t("ui.battle.hud.teams.hint", { blue = teams.scores[1], red = teams.scores[2], limit = teams.limit or "–" }) .. " " .. hudCfg.Teams[2].symbol
		)
		put(teamLabel, "Text", t("ui.battle.hud.your_team.label", { team = factionName(teams.team) }))
		put(teamLabel, "TextColor3", if hudCfg.Teams[teams.team] then teamColor(teams.team) else WHITE)
	else
		put(scoreLabel, "Text", t("ui.battle.hud.score.label", { n = model:myScore() }) .. (if s.scoreLimit then " / " .. s.scoreLimit else ""))
		put(teamLabel, "Text", "")
	end
	local timeLeft = if s.roundEndsAt then math.max(0, math.floor(s.roundEndsAt - now)) else nil
	local roundText = if s.rounds > 1 then t("ui.battle.hud.round.label", { n = s.round, total = s.rounds }) else ""
	if timeLeft then
		roundText ..= (if roundText ~= "" then "  ·  " else "") .. string.format("%d:%02d", timeLeft // 60, timeLeft % 60)
	end
	put(roundLabel, "Text", roundText)

	-- zone qui rétrécit : avertissement si le joueur est dehors
	local outside = false
	if s.ring then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local d = math.sqrt((root.Position.X - s.ring.X) ^ 2 + (root.Position.Z - s.ring.Z) ^ 2)
			outside = d > s.ring.radius
		end
	end
	put(zoneLabel, "Text", if outside then t("ui.battle.hud.ring_out.label") else zonesText(s.zones))
	put(zoneLabel, "TextColor3", if outside then DANGER else WHITE)

	-- élimination
	put(deadLabel, "Text", if model.dead then t("ui.battle.hud.eliminated.label", { s = math.ceil(model:respawnIn(now)) }) else "")

	-- bannière
	local b = model.banner
	if b then
		local txt = ""
		if b.kind == "go" then
			txt = t("ui.battle.hud.go.label")
		elseif b.kind == "round_start" then
			txt = t("ui.battle.hud.round_start.label", { n = b.round or 1 })
		elseif b.kind == "round_end" then
			txt = if b.winner ~= nil and tostring(b.winner) == tostring(s.faction) then t("ui.battle.hud.round_won.label") else t("ui.battle.hud.round_over.label")
		elseif b.kind == "recovered" then
			txt = t("ui.battle.hud.recovered.label")
		end
		put(banner, "Text", txt)
		-- score en manches sous le titre : lisible d'un coup d'œil à la fin de chaque manche
		local sub = ""
		if b.kind == "round_end" and b.wins then
			local mine, other = b.wins[tostring(s.faction)] or 0, 0
			for f, n in b.wins do
				if f ~= tostring(s.faction) then
					other = math.max(other, n)
				end
			end
			sub = t("ui.battle.hud.round_wins.label", { mine = mine, other = other })
		end
		put(bannerSub, "Text", sub)
	else
		put(banner, "Text", "")
		put(bannerSub, "Text", "")
	end
end

local TEXT_PERIOD = 1 / PerfBudget.Hud.textHz
local textAcc = TEXT_PERIOD
local lastFeedRevision = -1
RunService.RenderStepped:Connect(function(dt)
	local now = serverNow()
	model:expire(now)
	if gui.Enabled ~= model.inMatch then -- aussi coupé ailleurs (fin de match) : jamais comparé à une valeur mémorisée
		gui.Enabled = model.inMatch
	end
	if not model.inMatch then
		textAcc = TEXT_PERIOD -- textes à jour dès la première image du match suivant
		return
	end
	local s = model.status
	if not s then
		return
	end

	textAcc += dt
	if textAcc >= TEXT_PERIOD then
		textAcc = math.min(textAcc - TEXT_PERIOD, TEXT_PERIOD)
		refreshTexts(s, now)
	end

	-- flèche de provenance du dernier coup reçu
	local arrowShown = false
	local lastHurt = model.damageFlashes[#model.damageFlashes]
	if lastHurt and lastHurt.fromPos then
		local cam = Workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if cam and root then
			local look = cam.CFrame.LookVector
			local angle = BattleHudModel.bearing(look.X, look.Z, root.Position.X, root.Position.Z, lastHurt.fromPos.X, lastHurt.fromPos.Z)
			if angle then
				local fade = 1 - math.clamp((now - lastHurt.t) / hudCfg.HurtArrowSeconds, 0, 1)
				local rad = math.rad(angle)
				hurtArrow.Position = UDim2.new(0.5, math.sin(rad) * 110, 0.5, -math.cos(rad) * 110)
				hurtArrow.Rotation = angle
				hurtArrow.TextTransparency = 1 - fade * 0.9
				arrowShown = true
			end
		end
	end
	if not arrowShown then
		hurtArrow.TextTransparency = 1
	end

	-- chiffres de dégâts flottants : montent et s'effacent ; un label par coup (8 maximum)
	local cam = Workspace.CurrentCamera
	for i, l in numberLabels do
		local n = model.damageNumbers[i]
		if n and cam then
			local age = (now - n.t) / hudCfg.DamageNumberSeconds
			local screen, onScreen = cam:WorldToViewportPoint(Vector3.new(n.pos.X, n.pos.Y + 3 + age * 3, n.pos.Z))
			l.Visible = onScreen
			l.Position = UDim2.fromOffset(screen.X, screen.Y)
			l.Text = "-" .. tostring(n.damage)
			l.TextTransparency = math.clamp(age, 0, 1)
		else
			l.Visible = false
		end
	end

	-- jauge de charge
	if hold.wantThrow and not hold.pressedAt and model:canThrow(now) then
		beginCharge()
	end
	ammoLabel.TextColor3 = if now < ammoAlertUntil then Color3.fromRGB(255, 96, 84) else ammoColor
	if hold.pressedAt then
		chargeFill.Size = UDim2.fromScale(BattleHudModel.charge(now - hold.pressedAt, hudCfg), 1)
	end

	-- killfeed (reconstruit seulement si la liste change)
	if model.feedRevision ~= lastFeedRevision then
		lastFeedRevision = model.feedRevision
		renderFeed()
	end

	-- projectiles
	local list = model:projectilePositions(now)
	local seen = {}
	for _, p in list do
		local ball = inUse[p.id]
		if not ball then
			ball = table.remove(pool) or newBall()
			inUse[p.id] = ball
		end
		ball.Position = Vector3.new(p.pos.X, p.pos.Y, p.pos.Z)
		ball.Parent = projectileFolder
		seen[p.id] = true
	end
	for id, ball in inUse do
		if not seen[id] then
			ball.Parent = nil
			table.insert(pool, ball)
			inUse[id] = nil
		end
	end
end)
