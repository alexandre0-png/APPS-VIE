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
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local Names = Remotes.Names
local BattleHudModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("BattleHudModel"))
local SnowBallistics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SnowBallistics"))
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
local scoreLabel = label(gui, UDim2.fromOffset(360, 28), UDim2.new(0.5, 0, 0, 14), Vector2.new(0.5, 0), 22)
local roundLabel = label(gui, UDim2.fromOffset(360, 20), UDim2.new(0.5, 0, 0, 44), Vector2.new(0.5, 0), 15)
local zoneLabel = label(gui, UDim2.fromOffset(420, 22), UDim2.new(0.5, 0, 0, 70), Vector2.new(0.5, 0), 16)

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
throwButton.Size, throwButton.Position, throwButton.AnchorPoint = UDim2.fromOffset(96, 96), UDim2.new(1, -28, 1, -150), Vector2.new(1, 1)
throwButton.BackgroundColor3 = ACCENT
throwButton.BackgroundTransparency = 0.2
throwButton.FontFace = FONT
throwButton.TextSize = 18
throwButton.TextColor3 = Color3.fromRGB(8, 18, 30)
throwButton.Text = t("ui.battle.hud.throw.btn")
throwButton.Visible = UserInputService.TouchEnabled
throwButton.Parent = gui
Instance.new("UICorner", throwButton).CornerRadius = UDim.new(1, 0)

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
local pressedAt: number? = nil
local wantThrow = false -- touche tenue alors que le tir n'était pas prêt (recharge) : la charge démarre dès qu'il l'est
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
	if pressedAt or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen then
		return
	end
	local ready, why = model:canThrow(serverNow())
	if not ready then
		wantThrow = why == "cooldown" or why == "no_ammo"
		if why == "no_ammo" then
			ammoAlertUntil = serverNow() + 0.5
			play("empty")
		end
		return
	end
	wantThrow = false
	pressedAt = serverNow()
	chargeBack.Visible = true
	if AnimActor then
		aimCue = AnimActor.cue("snow_aim", { fadeIn = 0.15 }) -- boucle tant que la charge dure (arrêtée au tir ou à l'annulation)
	end
end

local function releaseThrow()
	local started = pressedAt
	pressedAt = nil
	wantThrow = false
	chargeBack.Visible = false
	if not started then
		return
	end
	local now = serverNow()
	if not model:canThrow(now) then
		if AnimActor and aimCue then
			AnimActor.stop(aimCue)
			aimCue = nil
		end
		return
	end
	local dir = aimDirection()
	if not dir then
		if AnimActor and aimCue then
			AnimActor.stop(aimCue)
			aimCue = nil
		end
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
	if input.UserInputType == Enum.UserInputType.Touch then
		beginCharge()
	end
end)
throwButton.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		releaseThrow()
	end
end)

----------------------------------------------------------------------------------------------------
-- Événements serveur
----------------------------------------------------------------------------------------------------
local feedLabels = {}
local function factionName(f: any): string
	return tostring(f)
end
-- Nom affichable d'un UserId (texte) : joueurs présents ; sinon « ? » (pas d'appel réseau dans le killfeed).
local function nameOf(id: any): string
	local p = if type(id) == "string" then Players:GetPlayerByUserId(tonumber(id) or -1) else nil
	return if p then p.DisplayName else "?"
end

local function onBattleEvent(ev: any)
	local now = serverNow()
	local me = tostring(player.UserId)
	model:onEvent(ev, now)
	if type(ev) ~= "table" then
		return
	end
	local kind = ev.type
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
local countdownToken = 0
battleState.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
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
			l.Text = " " .. t("ui.battle.hud.fort.label", { name = e.zone }) .. " → " .. factionName(e.faction) .. " "
		else
			local killer = if e.killer then nameOf(e.killer) else "—"
			l.Text = " " .. killer .. "  ➜  " .. nameOf(e.victim) .. " "
		end
		l.Parent = feed
		table.insert(feedLabels, l)
	end
end

local lastFeedSize = -1
RunService.RenderStepped:Connect(function()
	local now = serverNow()
	model:expire(now)
	gui.Enabled = model.inMatch
	if not model.inMatch then
		for _, ball in inUse do
			ball.Parent = nil
		end
		return
	end
	local s = model.status
	if not s then
		return
	end

	-- vie / munitions / protection
	local frac = model:healthFraction()
	healthFill.Size = UDim2.fromScale(frac, 1)
	healthFill.BackgroundColor3 = if frac < hudCfg.LowHealthFraction then DANGER else ACCENT
	ammoLabel.Text = t("ui.battle.hud.ammo.label", { n = math.floor(s.ammo), max = s.maxAmmo })
	protectedLabel.Text = if s.protectedUntil and s.protectedUntil > now then t("ui.battle.hud.protected.label") else ""

	-- score, manche, chrono
	scoreLabel.Text = t("ui.battle.hud.score.label", { n = s.score })
	local timeLeft = if s.roundEndsAt then math.max(0, math.floor(s.roundEndsAt - now)) else nil
	local roundText = if s.rounds > 1 then t("ui.battle.hud.round.label", { n = s.round, total = s.rounds }) else ""
	if timeLeft then
		roundText ..= (if roundText ~= "" then "  ·  " else "") .. string.format("%d:%02d", timeLeft // 60, timeLeft % 60)
	end
	roundLabel.Text = roundText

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
	zoneLabel.Text = if outside then t("ui.battle.hud.ring_out.label") else ""
	zoneLabel.TextColor3 = DANGER

	-- élimination
	deadLabel.Text = if model.dead then t("ui.battle.hud.eliminated.label", { s = math.ceil(model:respawnIn(now)) }) else ""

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
		banner.Text = txt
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
		bannerSub.Text = sub
	else
		banner.Text = ""
		bannerSub.Text = ""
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
	if wantThrow and not pressedAt and model:canThrow(now) then
		beginCharge()
	end
	ammoLabel.TextColor3 = if now < ammoAlertUntil then Color3.fromRGB(255, 96, 84) else ammoColor
	if pressedAt then
		chargeFill.Size = UDim2.fromScale(BattleHudModel.charge(now - pressedAt, hudCfg), 1)
	end

	-- killfeed (reconstruit seulement si la liste change)
	if #model.killfeed ~= lastFeedSize then
		lastFeedSize = #model.killfeed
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
