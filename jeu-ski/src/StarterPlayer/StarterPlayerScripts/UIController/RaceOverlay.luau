-- UIController/RaceOverlay : bandeau de course (lobby, décompte, départ, annulation), bouton d'abandon et fiche de résultat.
-- Tout vient du serveur (RaceState / RaceResult) : chrono, place, pénalité, records, récompense versée (oui/non, sans montant).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Hud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Hud"))
local BattleModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("BattleModel"))
local FreestyleModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("FreestyleModel"))
local RaceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RaceModel"))
local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit"))
local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local RaceOverlay = {}
local c = Theme.c

-- env : { leave(), leaveBattle(), leaveFreestyle() }
function RaceOverlay.build(ctx, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiRace",
		ResetOnSpawn = false,
		DisplayOrder = 8,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	-- Bandeau : carte sombre givrée, titre en Fredoka.
	local banner, bannerBody = W.panel(ctx, gui, {
		variant = "dark",
		name = "Banner",
		anchor = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, ctx.px(90)),
		sizeUDim = UDim2.new(0, ctx.px(400), 0, ctx.px(72)),
		visible = false,
	})
	local bannerText = W.label(ctx, bannerBody, { text = "", style = "heading", size = 30, alignX = Enum.TextXAlignment.Center, sizeUDim = UDim2.fromScale(1, 1) })

	local state = nil -- dernier RaceState normalisé
	local battle = nil -- dernier BattleState normalisé (queued | countdown)
	local freestyle = nil -- dernier FreestyleState normalisé (lobby | running | collecting)
	local checkpointTotal = 0 -- nombre de points de contrôle de la piste en cours (config)
	local trackPrep = nil -- géométrie de la piste en cours (TrackKit.prepare), pour la distance au prochain point
	local trackAbscissas = {} -- abscisses s des points de contrôle puis de l'arrivée
	local nextIndex = 1 -- prochain point de contrôle à franchir (confirmé par le serveur)
	local splitText = nil -- temps intermédiaire affiché brièvement
	local alertText = nil -- alerte brève (faux départ)

	local leave = W.button(ctx, gui, {
		text = ctx.t("ui.race.leave.btn"),
		kind = "danger",
		sizeUDim = UDim2.new(0, ctx.size(150), 0, ctx.size(48)),
		position = UDim2.new(1, -ctx.px(8), 0, ctx.size(52) + ctx.px(16)),
		name = "Leave",
		visible = false,
		onClick = function()
			if not state and battle then
				env.leaveBattle()
			elseif not state and freestyle then
				env.leaveFreestyle()
			else
				env.leave()
			end
		end,
	})
	leave.AnchorPoint = Vector2.new(1, 0)

	-- Carte de résultat : panneau de glace à hauteur automatique ; `card` = corps où se placent les lignes.
	local cardRoot, card = W.panel(ctx, gui, {
		variant = "ice",
		name = "Result",
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.5),
		sizeUDim = UDim2.new(0, ctx.px(440), 0, 0),
		visible = false,
	})
	cardRoot.AutomaticSize = Enum.AutomaticSize.Y
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	W.list(card, true, ctx.px(6))
	local cardScale = W.create("UIScale", { Scale = 1 }, cardRoot)

	local lastText = nil

	local view = { gui = gui }

	local cardOrder = 0
	local function resetCard()
		for _, child in card:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		cardOrder = 0
	end
	local function cardTitle(text: string)
		cardOrder += 1
		W.titleBar(ctx, card, text, { height = ctx.px(64), order = cardOrder })
	end
	-- Ligne de résultat : icône facultative (kit) + texte ; chiffres et titres en Fredoka (bold). rows : lignes de texte prévues.
	local function line(text: string, size: number, color: Color3?, bold: boolean?, iconName: string?, rows: number?)
		cardOrder += 1
		local h = size * (rows or 1) + 14
		local row = W.frame(card, { Name = "Row", Size = UDim2.new(1, 0, 0, ctx.px(h)), LayoutOrder = cardOrder })
		local inset = 0
		if iconName then
			local side = ctx.px(h - 4)
			W.icon(row, iconName, { size = side, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5) })
			inset = side + ctx.px(6)
		end
		W.label(ctx, row, {
			text = text,
			size = size,
			color = color,
			style = if bold == true then "heading" else "body",
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.new(1, -inset, 1, 0),
			position = UDim2.new(0, inset, 0, 0),
		})
	end
	local function cardClose()
		cardOrder += 1
		W.button(ctx, card, {
			text = ctx.t("ui.race.close.btn"),
			kind = "gold",
			sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
			order = cardOrder,
			name = "Close",
			onClick = function()
				cardRoot.Visible = false
			end,
		})
	end
	-- Récompense versée, sinon le motif de son absence (jamais un silence).
	local function rewardLine(result: any)
		local key, params = RaceModel.rewardLine(result)
		if key then
			line(ctx.t(key, params), if result.reward then 18 else 16, nil, nil, if result.reward then "icon_coin" else nil, if result.reward then 1 else 2)
		end
	end
	-- Ouverture : léger zoom (0,16 s), sans animation si « réduire les effets ».
	local function openCard()
		cardRoot.Visible = true
		if not ctx.reduceMotion() then
			cardScale.Scale = 0.92
			TweenService:Create(cardScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end

	-- Impulsion du texte du bandeau à chaque changement (décompte 3-2-1 animé) ; aucune animation si « réduire les effets ».
	local bannerScale = W.create("UIScale", { Scale = 1 }, bannerText)
	-- L'ombre du style (copie sœur) pulse avec le texte, sinon elle reste immobile derrière lui.
	local bannerShadow = bannerBody:FindFirstChild("Shadow")
	local shadowScale = if bannerShadow then W.create("UIScale", { Scale = 1 }, bannerShadow) else nil
	local function pulse()
		if ctx.reduceMotion() then
			return
		end
		local back = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		bannerScale.Scale = 1.35
		TweenService:Create(bannerScale, back, { Scale = 1 }):Play()
		if shadowScale then
			shadowScale.Scale = 1.35
			TweenService:Create(shadowScale, back, { Scale = 1 }):Play()
		end
	end

	local function serverNow(): number
		return workspace:GetServerTimeNow()
	end

	local function refresh()
		if freestyle and not state and not battle then
			local text = nil
			if freestyle.phase == "lobby" then
				local s = RaceModel.secondsUntil(freestyle.startsAt, serverNow())
				text = if s then ctx.t("ui.race.lobby.label", { s = s }) elseif freestyle.waiting then ctx.t("ui.play.waiting.label", freestyle.waiting) else nil
			elseif freestyle.phase == "running" and freestyle.round and freestyle.rounds then
				local s = RaceModel.secondsUntil(freestyle.runEndsAt, serverNow()) or 0
				if freestyle.liveTotal then
					text = ctx.t("ui.freestyle.livebanner.hint", {
						round = freestyle.round,
						rounds = freestyle.rounds,
						time = Hud.formatTime(UI.Hud, s),
						total = freestyle.liveTotal,
					})
				else
					text = ctx.t("ui.freestyle.round.label", { round = freestyle.round, rounds = freestyle.rounds, time = Hud.formatTime(UI.Hud, s) })
				end
			elseif freestyle.phase == "collecting" then
				text = ctx.t("ui.freestyle.collecting.label")
			end
			banner.Visible = text ~= nil
			if text ~= lastText then
				lastText = text
				bannerText.Text = text or ""
			end
			return
		end
		if battle and not state then
			local text = nil
			local phase = BattleModel.bannerPhase(battle, serverNow())
			if phase == "waiting" then
				text = if battle.waiting then ctx.t("ui.play.waiting.label", battle.waiting) else ctx.t("ui.battle.queued.label")
			elseif phase == "countdown" then
				text = ctx.t("ui.race.countdown.label", { s = RaceModel.secondsUntil(battle.goAt, serverNow()) or 0 })
			elseif phase == "go" then
				text = ctx.t("ui.race.go.label")
			end
			banner.Visible = text ~= nil
			if text ~= lastText then
				lastText = text
				bannerText.Text = text or ""
			end
			return
		end
		if not state or state.phase == "event" then
			return
		end
		local text = nil
		if state.phase == "lobby" then
			local s = RaceModel.secondsUntil(state.startsAt, serverNow())
			text = if s then ctx.t("ui.race.lobby.label", { s = s }) else nil
		elseif state.phase == "countdown" then
			local s = RaceModel.secondsUntil(state.goAt, serverNow())
			text = if s and s > 0 then ctx.t("ui.race.countdown.label", { s = s }) else ctx.t("ui.race.go.label")
		elseif state.phase == "running" then
			local s = RaceModel.secondsUntil(state.goAt, serverNow())
			if alertText then
				text = alertText
			elseif s and s == 0 and serverNow() - (state.goAt or 0) < 1.5 then
				text = ctx.t("ui.race.go.label")
			elseif splitText then
				text = splitText
			end
		elseif state.phase == "cancelled" then
			text = ctx.t("ui.race.cancelled.label")
		end
		banner.Visible = text ~= nil
		if text ~= lastText then
			lastText = text
			bannerText.Text = text or ""
			pulse()
		end
	end

	-- Reçoit un RaceState brut ; pilote aussi le HUD (mode course, chrono cosmétique aligné sur l'heure serveur).
	function view.setState(raw: any, hud)
		local s = RaceModel.normalizeState(raw)
		local nextState, accepted = RaceModel.track(state, raw)
		if not s or not accepted then
			return -- message illisible, ou d'une course que le joueur a quittée
		end
		if s.phase == "left" then
			-- départ demandé par le joueur (ou décidé par le serveur) : fermeture silencieuse, HUD libre, chrono arrêté
			state = nil
			leave.Visible = battle ~= nil or freestyle ~= nil
			banner.Visible = false
			lastText, splitText, alertText = nil, nil, nil
			Hud.setCheckpoint(hud, nil, nil, nil)
			Hud.resetTimer(hud)
			Hud.setMode(hud, "free")
			refresh()
			return
		end
		if s.phase ~= "event" then
			state = nextState or s -- « cancelled » reste affiché 3 s
		end
		if s.phase == "lobby" and s.trackId then
			local track = TracksConfig.get(s.trackId)
			checkpointTotal = if track and type(track.checkpoints) == "table" then #track.checkpoints else 0
			trackPrep, trackAbscissas, nextIndex = nil, {}, 1
			if track and checkpointTotal > 0 then
				local okPrep, prep = pcall(TrackKit.prepare, track)
				if okPrep then
					trackPrep = prep
					for i, cp in track.checkpoints do
						trackAbscissas[i] = cp.s
					end
					trackAbscissas[checkpointTotal + 1] = prep.length -- arrivée
				end
			end
		end
		if s.phase == "event" and s.event and s.event.type == "false_start" then
			alertText = ctx.t("ui.race.false_start.label")
			bannerText.TextColor3 = c.Danger
			task.delay(2.5, function()
				alertText = nil
				bannerText.TextColor3 = Theme.p.text
			end)
			refresh()
		end
		-- Progression : le serveur confirme chaque point franchi ; le HUD montre le prochain et le temps intermédiaire.
		if s.phase == "event" and s.event and s.event.type == "checkpoint" and checkpointTotal > 0 then
			local index = tonumber(s.event.index) or 0
			nextIndex = math.min(index + 1, checkpointTotal)
			Hud.setCheckpoint(hud, nextIndex, checkpointTotal, nil)
			if tonumber(s.event.t) then
				splitText = Hud.formatTime(UI.Hud, s.event.t)
				task.delay(2.5, function()
					splitText = nil
				end)
			end
		end
		local inRace = s.phase == "lobby" or s.phase == "countdown" or s.phase == "running" or s.phase == "event"
		leave.Visible = inRace or battle ~= nil or freestyle ~= nil
		if s.phase == "running" and s.goAt then
			nextIndex = 1
			Hud.setMode(hud, "race")
			if checkpointTotal > 0 then
				Hud.setCheckpoint(hud, 1, checkpointTotal, nil)
			end
			Hud.startTimer(hud, os.clock() - (serverNow() - s.goAt))
		elseif s.phase == "cancelled" then
			Hud.setCheckpoint(hud, nil, nil, nil)
			Hud.resetTimer(hud)
			Hud.setMode(hud, "free")
			task.delay(3, function()
				if state and state.phase == "cancelled" then
					state = nil
					banner.Visible = false
				end
			end)
		end
		refresh()
	end

	-- Reçoit un BattleState brut : file d'attente, décompte, puis fiche de fin de match.
	function view.setBattleState(raw: any)
		local b = BattleModel.normalize(raw)
		if not b or not BattleModel.concerns(battle, b) then
			return
		end
		if b.phase == "queued" or b.phase == "countdown" then
			battle = b
			leave.Visible = true
			leave:SetAttribute("Mode", "battle")
		elseif b.phase == "left" then
			battle = nil -- file quittée, match abandonné ou délai dépassé (motif par Notify)
			leave.Visible = state ~= nil or freestyle ~= nil
			banner.Visible = false
			lastText = nil
		elseif b.phase == "ended" then
			battle = nil
			leave.Visible = false
			banner.Visible = false
			resetCard()
			cardTitle(ctx.t("ui.battle.result.title"))
			local outcome = BattleModel.outcome(b)
			line(ctx.t("ui.battle." .. outcome .. ".label"), 26, if outcome == "win" then Theme.p.gold else nil, true)
			if outcome ~= "aborted" then
				if b.rank then
					line(ctx.t("ui.battle.rank.label", { n = b.rank }), 20, nil, nil, "icon_trophy")
				end
				if b.score then
					line(ctx.t("ui.battle.score.label", { n = ctx.number(b.score) }), 18)
				end
				if b.eliminations then
					line(ctx.t("ui.battle.elims.label", { n = ctx.number(b.eliminations) }), 18)
				end
				if b.deaths then
					line(ctx.t("ui.battle.deaths.label", { n = ctx.number(b.deaths) }), 18)
				end
				if b.reward then
					line(ctx.t("ui.race.reward.label"), 18, nil, nil, "icon_coin")
				end
			end
			cardClose()
			openCard()
		end
		refresh()
	end

	-- FreestyleState brut : inscription, manches (compte à rebours de manche), calcul, classement final.
	function view.setFreestyleState(raw: any, hud)
		local f = FreestyleModel.normalizeState(raw)
		if not f then
			return
		end
		if f.phase == "round_result" then
			return -- entracte : la carte détaillée appartient à CompetitionFeedback, rien à changer ici
		end
		if f.phase == "left" then
			f.phase = "cancelled" -- départ du concours : même fermeture que l'annulation, mais sans message « annulé »
			f.silent = true
		end
		if f.phase == "live" then
			-- Score en direct (serveur, <= 2 Hz) : HUD score/combo + total dans le bandeau ; champs absents tolérés.
			if freestyle then
				freestyle.round = f.round or freestyle.round
				freestyle.runEndsAt = f.runEndsAt or freestyle.runEndsAt
				freestyle.liveTotal = f.total
			end
			Hud.setMode(hud, "freestyle")
			Hud.setScore(hud, f.score or 0, f.combo or 0)
			refresh()
			return
		end
		if f.phase == "running" then
			Hud.setMode(hud, "freestyle")
			Hud.setScore(hud, 0, 0)
		elseif f.phase == "ended" or f.phase == "cancelled" then
			Hud.setScore(hud, 0, 0)
			Hud.setMode(hud, "free")
		end
		if f.phase == "lobby" or f.phase == "running" or f.phase == "collecting" then
			local previousTotal = freestyle and freestyle.liveTotal
			freestyle = f
			freestyle.liveTotal = if f.phase == "running" then nil else previousTotal
			leave.Visible = true
		elseif f.phase == "cancelled" then
			freestyle = nil
			leave.Visible = false
			if f.silent then
				banner.Visible = false
				return
			end
			lastText = ctx.t("ui.race.cancelled.label")
			bannerText.Text = lastText
			banner.Visible = true
			task.delay(3, function()
				if not freestyle then
					banner.Visible = false
				end
			end)
			return
		elseif f.phase == "ended" then
			freestyle = nil
			leave.Visible = false
			banner.Visible = false
			if f.detailed then
				return -- l'écran final détaillé (notes, médaille, manches) est celui de CompetitionFeedback
			end
			resetCard()
			cardTitle(ctx.t("ui.freestyle.result.title"))
			if f.status == "dq" or f.status == "dnf" or f.status == "incomplete" then
				line(ctx.t(if f.status == "dq" then "ui.race.dq.label" else "ui.race.dnf.label"), 24, c.Danger, true)
			else
				if f.rank and f.players then
					line(ctx.t("ui.race.rank.label", { rank = f.rank, total = f.players }), 26, nil, true, "icon_trophy")
				end
				if f.total then
					line(ctx.t("ui.freestyle.total.label", { n = ctx.number(f.total) }), 22, nil, nil, "icon_star")
				end
			end
			rewardLine(f)
			cardClose()
			openCard()
		end
		refresh()
	end

	-- FreestyleResult brut : résumé validé d'une session (score mesuré par le serveur).
	function view.showFreestyleResult(raw: any)
		local r = FreestyleModel.normalizeResult(raw)
		if not r or freestyle then
			return -- pendant un concours, le classement final remplace les résumés de manche
		end
		resetCard()
		cardTitle(ctx.t("ui.freestyle.session.title"))
		line(ctx.t("ui.freestyle.score.label", { n = ctx.number(r.score) }), 26, nil, true, "icon_star")
		line(ctx.t("ui.freestyle.tricks.label", { n = ctx.number(r.tricks) }), 18)
		line(ctx.t("ui.freestyle.combos.label", { n = ctx.number(r.combos) }), 18)
		line(ctx.t("ui.freestyle.bestcombo.label", { n = ctx.number(r.bestCombo) }), 18)
		if r.rewarded then
			line(ctx.t("ui.race.reward.label"), 18, nil, nil, "icon_coin")
		end
		cardClose()
		openCard()
	end

	function view.showResult(raw: any, hud)
		local r = RaceModel.normalizeResult(raw)
		if not r or not RaceModel.concludes(state, raw) then
			return -- résultat d'une course quittée : le chrono et le bandeau de l'épreuve en cours ne bougent pas
		end
		Hud.stopTimer(hud, os.clock())
		Hud.setCheckpoint(hud, nil, nil, nil)
		Hud.setMode(hud, "free")
		leave.Visible = false
		state = nil
		banner.Visible = false
		resetCard()
		cardTitle(ctx.t("ui.race.result.title"))
		if r.status == "finished" then
			if r.rank and r.runners then
				line(ctx.t("ui.race.rank.label", { rank = r.rank, total = r.runners }), 26, nil, true, "icon_trophy")
			end
			if r.time then
				line(ctx.t("ui.race.time.label", { time = Hud.formatTime(UI.Hud, r.time) }), 22, nil, nil, "icon_clock")
			end
			if r.penalty then
				line(ctx.t("ui.race.penalty.label", { s = string.format("%.1f", r.penalty) }), 18)
			end
			if r.personalBest then
				line(ctx.t("ui.race.pb.label"), 20, Theme.p.gold, true, "icon_crown")
			end
			if r.dayBest then
				line(ctx.t("ui.race.daybest.label"), 18, Theme.p.gold, nil, "icon_star")
			end
			if r.weekBest then
				line(ctx.t("ui.race.weekbest.label"), 18, Theme.p.gold, nil, "icon_star")
			end
		else
			line(ctx.t(if r.status == "dq" then "ui.race.dq.label" else "ui.race.dnf.label"), 24, c.Danger, true)
			local why = RaceModel.whyKey(r.reason)
			if why then
				line(ctx.t(why), 16, nil, nil, nil, 2)
			end
		end
		rewardLine(r)
		cardClose()
		openCard()
	end

	-- Distance (studs) au prochain point de contrôle : position locale du joueur -> point de la piste (géométrie de la config).
	local lastDistanceAt = 0
	local function updateDistance(hud)
		local now = os.clock()
		if now - lastDistanceAt < 0.25 or not trackPrep or not state or state.phase ~= "running" then
			return
		end
		lastDistanceAt = now
		local s = trackAbscissas[nextIndex]
		local character = Players.LocalPlayer.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		if s and body and body:IsA("BasePart") then
			local okAt, p = pcall(TrackKit.pointAt, trackPrep, s)
			if okAt then
				local d = (body.Position - Vector3.new(p.x, p.y, p.z)).Magnitude
				Hud.setCheckpoint(hud, nextIndex, checkpointTotal, d)
				Hud.setCompassTarget(hud, p.x, p.z)
			end
		end
	end
	view.updateDistance = updateDistance
	-- Carte de résultat ouverte (le joueur la ferme lui-même) : tutoriel et ligne d'objectif attendent.
	function view.cardOpen(): boolean
		return cardRoot.Visible
	end

	local conn = RunService.RenderStepped:Connect(refresh)
	function view.destroy()
		conn:Disconnect()
		gui:Destroy()
	end
	return view
end

return RaceOverlay
