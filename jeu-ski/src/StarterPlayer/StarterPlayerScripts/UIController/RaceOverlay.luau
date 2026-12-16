-- UIController/RaceOverlay : bandeau de course (lobby, décompte, départ, annulation), bouton d'abandon et fiche de résultat.
-- Tout vient du serveur (RaceState / RaceResult) : chrono, place, pénalité, records, récompense versée (oui/non, sans montant).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hud = require(ReplicatedStorage.Shared.UI.Hud)
local BattleModel = require(ReplicatedStorage.Shared.UI.BattleModel)
local RaceModel = require(ReplicatedStorage.Shared.UI.RaceModel)
local TracksConfig = require(ReplicatedStorage.Config.Tracks)
local UI = require(ReplicatedStorage.Config.UI)
local Theme = require(script.Parent.Theme)
local W = require(script.Parent.Widgets)

local RaceOverlay = {}
local c = Theme.c

-- env : { leave(), leaveBattle() }
function RaceOverlay.build(ctx, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiRace",
		ResetOnSpawn = false,
		DisplayOrder = 8,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local banner = W.frame(gui, {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, ctx.px(90)),
		Size = UDim2.new(0, ctx.px(380), 0, ctx.px(60)),
		BackgroundColor3 = c.Background,
		BackgroundTransparency = 0.2,
		Visible = false,
	})
	W.corner(banner, 10)
	W.padding(banner, 6)
	local bannerText = W.label(ctx, banner, { text = "", size = 30, bold = true, alignX = Enum.TextXAlignment.Center, sizeUDim = UDim2.fromScale(1, 1) })

	local state = nil -- dernier RaceState normalisé
	local battle = nil -- dernier BattleState normalisé (queued | countdown)
	local checkpointTotal = 0 -- nombre de points de contrôle de la piste en cours (config)
	local splitText = nil -- temps intermédiaire affiché brièvement

	local leave = W.button(ctx, gui, {
		text = ctx.t("ui.race.leave.btn"),
		sizeUDim = UDim2.new(0, ctx.size(150), 0, ctx.size(48)),
		position = UDim2.new(1, -ctx.px(8), 0, ctx.size(52) + ctx.px(16)),
		name = "Leave",
		visible = false,
		onClick = function()
			if battle and not state then
				env.leaveBattle()
			else
				env.leave()
			end
		end,
	})
	leave.AnchorPoint = Vector2.new(1, 0)

	local card = W.frame(gui, {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, ctx.px(420), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = c.Panel,
		Visible = false,
	})
	W.corner(card, 12)
	W.stroke(card, c.Accent, 2)
	W.padding(card, ctx.size(12))
	W.list(card, true, ctx.size(6))

	local lastText = nil

	local view = { gui = gui }

	local function serverNow(): number
		return workspace:GetServerTimeNow()
	end

	local function refresh()
		if battle and not state then
			local text = nil
			if battle.phase == "queued" then
				text = ctx.t("ui.battle.queued.label")
			elseif battle.phase == "countdown" then
				local s = RaceModel.secondsUntil(battle.goAt, serverNow())
				text = if s and s > 0 then ctx.t("ui.race.countdown.label", { s = s }) else ctx.t("ui.race.go.label")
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
			if s and s == 0 and serverNow() - (state.goAt or 0) < 1.5 then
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
		end
	end

	-- Reçoit un RaceState brut ; pilote aussi le HUD (mode course, chrono cosmétique aligné sur l'heure serveur).
	function view.setState(raw: any, hud)
		local s = RaceModel.normalizeState(raw)
		if not s then
			return
		end
		if s.phase ~= "event" then
			state = s
		end
		if s.phase == "lobby" and s.trackId then
			local track = TracksConfig.get(s.trackId)
			checkpointTotal = if track and type(track.checkpoints) == "table" then #track.checkpoints else 0
		end
		-- Progression : le serveur confirme chaque point franchi ; le HUD montre le prochain et le temps intermédiaire.
		if s.phase == "event" and s.event and s.event.type == "checkpoint" and checkpointTotal > 0 then
			local index = tonumber(s.event.index) or 0
			Hud.setCheckpoint(hud, math.min(index + 1, checkpointTotal), checkpointTotal, nil)
			if tonumber(s.event.t) then
				splitText = Hud.formatTime(UI.Hud, s.event.t)
				task.delay(2.5, function()
					splitText = nil
				end)
			end
		end
		local inRace = s.phase == "lobby" or s.phase == "countdown" or s.phase == "running" or s.phase == "event"
		leave.Visible = inRace or battle ~= nil
		if s.phase == "running" and s.goAt then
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
		if not b then
			return
		end
		if b.phase == "queued" or b.phase == "countdown" then
			battle = b
			leave.Visible = true
			leave:SetAttribute("Mode", "battle")
		elseif b.phase == "ended" then
			battle = nil
			leave.Visible = false
			banner.Visible = false
			for _, child in card:GetChildren() do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
			local order = 0
			local function line(text: string, size: number, color: Color3?, bold: boolean?)
				order += 1
				W.label(ctx, card, { text = text, size = size, color = color or c.Text, bold = bold, height = size + 10, order = order })
			end
			line(ctx.t("ui.battle.result.title"), 30, c.Accent, true)
			local outcome = BattleModel.outcome(b)
			line(ctx.t("ui.battle." .. outcome .. ".label"), 26, if outcome == "win" then c.Focus else c.Text, true)
			if outcome ~= "aborted" then
				if b.rank then
					line(ctx.t("ui.battle.rank.label", { n = b.rank }), 20)
				end
				if b.score then
					line(ctx.t("ui.battle.score.label", { n = b.score }), 18, c.TextDim)
				end
				if b.eliminations then
					line(ctx.t("ui.battle.elims.label", { n = b.eliminations }), 18, c.TextDim)
				end
				if b.deaths then
					line(ctx.t("ui.battle.deaths.label", { n = b.deaths }), 18, c.TextDim)
				end
				if b.reward then
					line(ctx.t("ui.race.reward.label"), 18, c.TextDim)
				end
			end
			order += 1
			W.button(ctx, card, {
				text = ctx.t("ui.race.close.btn"),
				kind = "primary",
				sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
				order = order,
				name = "Close",
				onClick = function()
					card.Visible = false
				end,
			})
			card.Visible = true
		end
		refresh()
	end

	function view.showResult(raw: any, hud)
		local r = RaceModel.normalizeResult(raw)
		if not r then
			return
		end
		Hud.stopTimer(hud, os.clock())
		Hud.setCheckpoint(hud, nil, nil, nil)
		Hud.setMode(hud, "free")
		leave.Visible = false
		state = nil
		banner.Visible = false
		for _, child in card:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local order = 0
		local function line(text: string, size: number, color: Color3?, bold: boolean?)
			order += 1
			W.label(ctx, card, { text = text, size = size, color = color or c.Text, bold = bold, height = size + 10, order = order })
		end
		line(ctx.t("ui.race.result.title"), 30, c.Accent, true)
		if r.status == "finished" then
			if r.rank and r.runners then
				line(ctx.t("ui.race.rank.label", { rank = r.rank, total = r.runners }), 26, c.Text, true)
			end
			if r.time then
				line(ctx.t("ui.race.time.label", { time = Hud.formatTime(UI.Hud, r.time) }), 22)
			end
			if r.penalty then
				line(ctx.t("ui.race.penalty.label", { s = string.format("%.1f", r.penalty) }), 18, c.TextDim)
			end
			if r.personalBest then
				line(ctx.t("ui.race.pb.label"), 20, c.Focus, true)
			end
			if r.dayBest then
				line(ctx.t("ui.race.daybest.label"), 18, c.Focus)
			end
			if r.weekBest then
				line(ctx.t("ui.race.weekbest.label"), 18, c.Focus)
			end
			if r.reward then
				line(ctx.t("ui.race.reward.label"), 18, c.TextDim)
			end
		else
			line(ctx.t(if r.status == "dq" then "ui.race.dq.label" else "ui.race.dnf.label"), 24, c.Danger, true)
		end
		order += 1
		W.button(ctx, card, {
			text = ctx.t("ui.race.close.btn"),
			kind = "primary",
			sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
			order = order,
			name = "Close",
			onClick = function()
				card.Visible = false
			end,
		})
		card.Visible = true
	end

	local conn = RunService.RenderStepped:Connect(refresh)
	function view.destroy()
		conn:Disconnect()
		gui:Destroy()
	end
	return view
end

return RaceOverlay
