-- UIController (ModuleScript client) : orchestre HUD, menu principal, carte, tutoriel et paramètres.
-- Connecté aux systèmes existants : PlayerData (RequestProfile/DataReady), Economy (WalletChanged, lecture seule),
-- Remotes (Notify, SetLanguage), Config/Locale + Config/UI. Ne crée ni économie, ni sauvegarde, ni produit.
--
-- API pour les autres sessions (voir docs/INTERFACES.md, section Interface) :
--   UIController.Hud.*            alimentation du HUD (vitesse, chrono, score, rang, point de contrôle, mode, discipline)
--   UIController.registerScreen   branche l'écran réel d'un service (Boutique, Missions…) dans le menu
--   UIController.registerService  déclare un service disponible (tutoriel, menu)
--   UIController.hint             indice contextuel au premier usage d'une mécanique (freestyle, lift, map, race)
--   UIController.notifyAction     événement de jeu pour le tutoriel (turn, brake, jump, start_run…)
--   UIController.getSetting / onSettingChanged / text / openMenu / closeMenu
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Signal)
local HudModel = require(Shared.UI.Hud)
local Layout = require(Shared.UI.Layout)
local Menu = require(Shared.UI.Menu)
local Platform = require(Shared.UI.Platform)
local Settings = require(Shared.UI.Settings)
local Text = require(Shared.UI.Text)
local Tutorial = require(Shared.UI.Tutorial)
local Locale = require(Config.Locale)
local UI = require(Config.UI)
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))

local AccessModel = require(Shared.UI.AccessModel)
local GuideModel = require(Shared.UI.GuideModel)
local HelpModel = require(Shared.UI.HelpModel)
local Lifts = require(Config.Lifts)
local ProgressionConfig = require(Config.Progression)
local TracksConfig = require(Config.Tracks)

local BeginnerGuide = require(script.BeginnerGuide)
local GlisseBridge = require(script.GlisseBridge)
local GoalLine = require(script.GoalLine)
local HudView = require(script.HudView)
local LessonZone = require(script.LessonZone)
local MenuView = require(script.MenuView)
local EventsModel = require(Shared.UI.EventsModel)
local EventsScreen = require(script.Screens.EventsScreen)
local MapScreen = require(script.Screens.MapScreen)
local MissionsScreen = require(script.Screens.MissionsScreen)
local BoardsScreen = require(script.Screens.BoardsScreen)
local PlayScreen = require(script.Screens.PlayScreen)
local ProfileScreen = require(script.Screens.ProfileScreen)
local EquipmentScreen = require(script.Screens.EquipmentScreen)
local SeasonScreen = require(script.Screens.SeasonScreen)
local ShopScreen = require(script.Screens.ShopScreen)
local RaceOverlay = require(script.RaceOverlay)
local DescentModel = require(Shared.UI.DescentModel)
local RewardModel = require(Shared.UI.RewardModel)
local StreakModel = require(Shared.UI.StreakModel)
local AchievementsModel = require(Shared.UI.AchievementsModel)
local LiveModel = require(Shared.UI.LiveModel)
local MissionNotices = require(script.MissionNotices)
local RewardFeed = require(script.RewardFeed)
local SettingsApply = require(script.SettingsApply)
local SettingsScreen = require(script.Screens.SettingsScreen)
local State = require(script.State)
local Theme = require(script.Theme)
local TextModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("TextModel"))
local Toast = require(script.Toast)
local HintView = require(script.HintView)
local EmoteView = require(script.EmoteView)
local EmoteController = require(script.Parent:WaitForChild("Emotes"):WaitForChild("EmoteController"))
local Net = require(script.Net)
local DescentRecapView = require(script.DescentRecapView)
local BattleModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("BattleModel"))
local RaceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RaceModel"))
local HintModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("HintModel"))
local UISounds = require(script.UISounds)
local TutorialView = require(script.TutorialView)

local Names = Remotes.Names
local player = Players.LocalPlayer

local UIController = {}

local text = Text.new(Locale)
local services: { [string]: boolean } = {}
local menu = Menu.new(UI.Menu.Screens, services)
local hud = HudModel.new(UI.Hud)
local tutorial: any = nil
local hints = HintModel.new(UI.Hints) -- indices contextuels : une fois par session
local settingChanged = Signal.new()
local renderers: { [string]: any } = {}
local views: { hud: any, menu: any, tutorial: any, toast: any, race: any, hint: any, recap: any, emote: any, goal: any }? = nil
local started = false
local lastInput: string? = nil
-- Descentes finies (profil serveur, puis +1 par descente) et figures réussies ; descentes nil tant que le profil est inconnu.
local help = HelpModel.new(UI)
local badges: { [string]: boolean? } = {} -- pastilles du menu ({ missions = true } : série du jour ou mission à récupérer, voir MissionNotices)
local goals = GoalLine.new(function(): boolean
	return badges.missions == true
end)
-- Inscription en attente de réponse : le menu ne se ferme qu'à l'acceptation du serveur. { kind, trackId?, at }
local pendingJoin: { kind: string, trackId: string?, at: number }? = nil
local PENDING_JOIN_SECONDS = 6
local PROFILE_WAIT_SECONDS = 30
local profileKey = ""
local raceTrack: string? = nil -- piste de la course en cours
-- Derniers états serveur de course / bataille / freestyle et visibilité du HUD : rejoués après une reconstruction de
-- l'interface (rotation, changement de plateforme ou de langue) pour ne pas perdre bandeau, bouton Quitter et chrono.
local replay: { race: any, battle: any, freestyle: any, freestyleLive: any, hudVisible: boolean } = { race = nil, battle = nil, freestyle = nil, freestyleLive = nil, hudVisible = true }
-- Emotes : verrou côté client pendant une course, une bataille ou un concours (le serveur reste l'autorité : Competitions.activity).
EmoteController.setBusyProvider(function()
	return replay.race ~= nil or replay.battle ~= nil or replay.freestyle ~= nil
end)

----------------------------------------------------------------------------------------------------
-- Contexte de mise en page (recalculé quand l'appareil, la rotation ou la taille change)
local function detectPlatform(): string
	return Platform.pick({
		touch = UserInputService.TouchEnabled,
		keyboard = UserInputService.KeyboardEnabled,
		gamepad = UserInputService.GamepadEnabled,
		console = GuiService:IsTenFootInterface(),
		lastInput = lastInput,
	})
end

local function buildCtx()
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(UI.Layout.ReferenceSize.x, UI.Layout.ReferenceSize.y)
	local profile = Layout.profile(UI.Layout, viewport.X, viewport.Y, State.platform, tonumber(State.settings.text_scale))
	local ctx = {
		profile = profile,
		minFont = UI.Layout.MinFont,
		text = text,
	}
	function ctx.size(base: number): number
		return Layout.size(profile, base)
	end
	-- Taille mise à l'échelle sans plancher tactile (éléments non interactifs : textes, panneaux du HUD).
	function ctx.px(base: number): number
		return math.floor(base * profile.scale)
	end
	function ctx.font(base: number): number
		return Layout.font(UI.Layout, profile, base)
	end
	function ctx.t(key: string, params: { [string]: any }?): string
		return text:t(key, State.language, params)
	end
	function ctx.lang(): string
		return State.language
	end
	-- Nombre formaté selon la langue (séparateur de milliers) : pièces, scores, prix.
	function ctx.number(n: number): string
		return TextModel.number(n, State.language)
	end
	function ctx.sound(name: string)
		UISounds.play(name, State.settings.reduce_effects == true)
	end
	function ctx.reduceMotion(): boolean
		return State.settings.reduce_effects == true or State.settings.reduce_camera_motion == true
	end
	return ctx
end

-- Code de langue courant publié pour les autres scripts client (bandeau d'embarquement, etc.).
local function publishLanguage()
	player:SetAttribute("Ski_Language", State.language)
end

local function keyOf(ctx): string
	local shape = if ctx.profile.short then "bas" elseif ctx.profile.landscape then "paysage" else "portrait" -- une rotation à échelle égale compte
	return string.format("%d|%.2f|%s|%s|%d|%s", ctx.profile.minSize, ctx.profile.focusBoost, tostring(ctx.profile.compact), shape, math.floor(ctx.profile.scale * 10), State.language)
end

----------------------------------------------------------------------------------------------------
-- Actions (réglages, langue, tutoriel, discipline)
local function measuredSpeed(): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.AssemblyLinearVelocity.Magnitude
	end
	return 0
end

local rebuild: () -> ()
local textScaleToken = 0
local function setSetting(key: string, value: any)
	local nextValues, accepted = Settings.set(UI.Settings, State.settings, key, value)
	if accepted == nil or accepted == State.settings[key] then
		return
	end
	State.settings = nextValues
	SettingsApply.all(State.settings)
	State.persistSetting(key, accepted)
	State.changed:fire("settings", key)
	settingChanged:fire(key, accepted)
	if key == "text_scale" then
		-- Taille du texte : l'interface est reconstruite à la nouvelle échelle (regroupe les changements rapides du curseur).
		textScaleToken += 1
		local token = textScaleToken
		task.delay(0.4, function()
			if token == textScaleToken and rebuild then
				rebuild()
			end
		end)
	end
end

local function resetSettings()
	for key, spec in UI.Settings.Spec do
		if spec.keepOnReset then
			continue -- la discipline est un choix de jeu, pas un réglage de confort
		end
		local default = spec.default
		if key == "graphics_quality" then
			default = UI.Settings.QualityDefaultByPlatform[State.platform] or default
		end
		setSetting(key, default)
	end
end

local function setLanguage(code: string)
	if State.language == code then
		return
	end
	State.language = code
	publishLanguage()
	State.persistLanguage(code)
	State.changed:fire("language")
	rebuild()
end

-- Choix du joueur : SEUL chemin (tutoriel, Équipement, HUD tactile, touches). La glisse suit l'attribut Ski_Discipline et décide du moment :
-- en l'air ou à terre, elle attend la réception. Le choix est sauvegardé (réglage « discipline », revalidé par le serveur).
local function chooseDiscipline(discipline: string)
	if HudModel.setDiscipline(hud, discipline) then
		setSetting("discipline", discipline)
		State.discipline = discipline
		player:SetAttribute("Ski_Discipline", discipline)
		State.changed:fire("discipline")
		if tutorial then
			tutorial:notify("choose_discipline")
		end
	end
end

local function playerLevel(): number
	return (ProgressionConfig.levelFromXp(State.wallet.xp))
end

local function refreshHelp()
	player:SetAttribute("Ski_KeyHelp", help:visible()) -- lu par GlisseHud : aide des touches (premières descentes, snowpark)
end

----------------------------------------------------------------------------------------------------
-- Construction / reconstruction des vues
local function destroyViews()
	if views then
		views.hud.destroy()
		views.menu.destroy()
		views.tutorial.destroy()
		views.race.destroy()
		views.hint.destroy()
		views.recap.destroy()
		views.emote.destroy()
		views.goal.destroy()
		if views.toast.gui then
			views.toast.gui:Destroy()
		end
		views = nil
	end
end

-- Envoi d'un RemoteEvent c2s sans jamais lever d'erreur (remote absente = rien).
-- Retourne vrai seulement si l'événement est réellement parti (faux : anti-rebond, remote absente ou erreur d'envoi), pour que
-- les écrans d'achat n'attendent pas une réponse à une demande qui n'a pas été envoyée.
local lastFired: { [string]: number } = {}
-- Délais d'anti-rebond propres à certaines remotes : l'achat attend le délai serveur (1,5 s) ; MarkHint n'est jamais perdu (ids distincts).
local DEBOUNCE: { [string]: number } = { PromptPurchase = 1.6, MarkHint = 0, RequestGoToStart = 8 }
local function fireRemote(name: string, ...: any): boolean
	if not Names[name] then
		return false
	end
	-- Anti-rebond : un double clic n'envoie qu'un événement (les remotes de file sont limitées à 3 par 10 s).
	local now = os.clock()
	if lastFired[name] and now - lastFired[name] < (DEBOUNCE[name] or 0.6) then
		return false
	end
	local ok, remote = pcall(Remotes.get, Names[name])
	if not ok then
		return false
	end
	lastFired[name] = now
	local sent = pcall(function(...)
		(remote :: RemoteEvent):FireServer(...)
	end, ...)
	return sent
end

local function playSound(name: string)
	UISounds.play(name, State.settings.reduce_effects == true)
end

-- opts : voir UIController/Toast (clé de regroupement, affichage, toucher). Le son part quand le message s'affiche.
local function showToast(message: string, isError: boolean?, opts: any)
	if views then
		views.toast.show(message, isError, opts)
	end
end

local feed = RewardFeed.new({
	show = function(message: string, opts: any)
		showToast(message, false, opts)
	end,
	t = function(key: string, params: { [string]: any }?)
		return text:t(key, State.language, params)
	end,
	known = function(key: string): boolean
		return Locale.Strings[key] ~= nil
	end,
	openedSeconds = UI.Toast.OpenedSeconds,
	reduceMotion = function()
		return State.settings.reduce_effects == true or State.settings.reduce_camera_motion == true
	end,
})

local function openMissions()
	UIController.openMenu("missions")
end

-- Messages reçus avant le profil (récompenses d'hier, niveau gagné à l'arrivée) : la langue du joueur n'est connue qu'avec lui.
-- Rejoués dans l'ordre d'arrivée.
local held: { () -> () } = {}
local function afterProfile(fn: () -> ())
	if State.profileLoaded and #held == 0 then
		fn()
		return
	end
	table.insert(held, fn)
	if #held > 1 then
		return -- l'attente est déjà lancée
	end
	task.spawn(function()
		local deadline = os.clock() + PROFILE_WAIT_SECONDS
		while not State.profileLoaded and os.clock() < deadline do
			task.wait(0.1)
		end
		local list = held
		held = {}
		for _, f in list do
			f()
		end
	end)
end

local notices = MissionNotices.new({
	afterProfile = afterProfile,
	show = showToast,
	t = function(key: string, params: { [string]: any }?)
		return text:t(key, State.language, params)
	end,
	known = function(key: string): boolean
		return Locale.Strings[key] ~= nil
	end,
	lang = function(): string
		return State.language
	end,
	gains = feed.gainsText,
	openMissions = openMissions,
	onBadge = function(visible: boolean)
		badges.missions = visible or nil
		if views then
			views.menu.refreshBadges()
		end
	end,
})

-- Inscription acceptée par le serveur (état de course, de file ou de concours reçu) : le menu se ferme maintenant.
local function joinAccepted(kind: string)
	local pending = pendingJoin
	if pending and pending.kind == kind then
		pendingJoin = nil
		if os.clock() - pending.at <= PENDING_JOIN_SECONDS then
			menu:close()
		end
	end
end

-- Message d'un refus : le niveau requis quand on le connaît, sinon nil (texte générique de la clé).
local function refusalText(key: string): string?
	local level = nil
	if key == "race.error.track_locked" then
		local pending = pendingJoin
		level = if pending and pending.trackId then AccessModel.trackMinLevel(ProgressionConfig, TracksConfig.get(pending.trackId)) else nil
	elseif key == "freestyle.error.no_license" then
		level = ProgressionConfig.Licenses.park and ProgressionConfig.Licenses.park.minLevel
	elseif key == "lift.err.licence" then
		-- attribut publié par LiftService juste avant l'avis ; court délai si la réplication arrive après
		level = player:GetAttribute("LiftDeniedMinLevel")
		if level == nil then
			task.wait(0.15)
			level = player:GetAttribute("LiftDeniedMinLevel")
		end
	end
	return if type(level) == "number" and level == level then text:t("ui.level_required.label", State.language, { n = math.floor(level) }) else nil
end

local function requestJoin(kind: string, name: string, trackId: string?, ...: any)
	if fireRemote(name, ...) then
		pendingJoin = { kind = kind, trackId = trackId, at = os.clock() }
	end
end

local guide: any = nil -- repère du débutant (créé plus bas)
local function buildViews()
	destroyViews()
	local ctx = buildCtx()
	profileKey = keyOf(ctx)

	renderers.map = function(container: Instance, c)
		return MapScreen.render(container, c, {
			toast = showToast,
			goToStart = function(trackId: string): boolean
				return fireRemote("RequestGoToStart", trackId)
			end,
			onShown = function()
				if tutorial then
					tutorial:notify("open_map")
				end
				HintModel.trigger(hints, "map")
			end,
		})
	end
	renderers.missions = function(container: Instance, c)
		return MissionsScreen.render(container, c, {
			toast = showToast,
			onStreakClaimed = notices.streakClaimed,
		})
	end
	renderers.play = function(container: Instance, c)
		return PlayScreen.render(container, c, {
			toast = showToast,
			level = playerLevel,
			join = function(trackId: string, mode: string)
				requestJoin("race", "RaceJoin", trackId, trackId, mode)
			end,
			joinFreestyle = if Names.FreestyleJoin
				then function()
					requestJoin("freestyle", "FreestyleJoin", nil)
				end
				else nil,
			joinBattle = if Names.BattleJoin
				then function(mode: string)
					requestJoin("battle", "BattleJoin", nil, mode)
				end
				else nil,
		})
	end
	renderers.leaderboards = function(container: Instance, c)
		return BoardsScreen.render(container, c)
	end
	renderers.events = function(container: Instance, c)
		return EventsScreen.render(container, c)
	end
	renderers.shop = function(container: Instance, c)
		return ShopScreen.render(container, c, { toast = showToast, fire = fireRemote })
	end
	renderers.equipment = function(container: Instance, c)
		return EquipmentScreen.render(container, c, { toast = showToast, chooseDiscipline = chooseDiscipline })
	end
	renderers.season = function(container: Instance, c)
		return SeasonScreen.render(container, c, { toast = showToast })
	end
	renderers.profile = function(container: Instance, c)
		return ProfileScreen.render(container, c)
	end
	renderers.settings = function(container: Instance, c)
		return SettingsScreen.render(container, c, {
			setSetting = setSetting,
			setLanguage = setLanguage,
			resetSettings = resetSettings,
			replayTutorial = function()
				if tutorial then
					menu:close()
					guide.boarded = false -- la flèche revient, même loin du village
					tutorial:restart()
				end
			end,
		})
	end

	local toastGui = Instance.new("ScreenGui")
	toastGui.Name = "SkiToasts"
	toastGui.ResetOnSpawn = false
	toastGui.DisplayOrder = 30
	toastGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	toastGui.Parent = player:WaitForChild("PlayerGui")

	local tutorialModel = tutorial or Tutorial.new(UI.Tutorial, services, { status = "done" })
	views = {
		hud = HudView.build(ctx, hud, { speedFallback = measuredSpeed, now = os.clock, guideNameKey = BeginnerGuide.NameKey }),
		menu = MenuView.build(ctx, menu, { renderers = renderers, badges = badges }),
		tutorial = TutorialView.build(ctx, tutorialModel, {
			chooseDiscipline = chooseDiscipline,
			try = function(trackId: string, mode: string)
				requestJoin("race", "RaceJoin", trackId, trackId, mode)
			end,
		}),
		toast = { gui = toastGui, show = Toast.attach(ctx, toastGui) },
		recap = DescentRecapView.build(ctx, {
			menuOpen = function()
				return menu.isOpen
			end,
			otherTrack = function(trackId: string?): string?
				local track = goals.nextTrack(trackId)
				return if track then track.nameKey else nil
			end,
			playSound = function(name: string)
				playSound(name)
			end,
		}),
		hint = HintView.build(ctx, hints, {
			onShown = function(id: string)
				fireRemote("MarkHint", id) -- persistance serveur : l'indice ne reviendra pas aux prochaines sessions
			end,
			menuOpen = function()
				return menu.isOpen
			end,
			tutorialActive = function()
				return tutorial ~= nil and tutorial:isVisible()
			end,
		}),
		emote = EmoteView.build(ctx, {
			controller = EmoteController,
			data = function()
				return State
			end,
			menuOpen = function()
				return menu.isOpen
			end,
			tutorialActive = function()
				return tutorial ~= nil and tutorial:isVisible()
			end,
			toast = function(message: string)
				showToast(message)
			end,
			keyboard = function()
				return State.platform == "kb"
			end,
			gamepad = function()
				return State.platform == "pad"
			end,
			touch = function()
				return State.platform == "touch"
			end,
		}),
		race = RaceOverlay.build(ctx, {
			leave = function()
				fireRemote("RaceLeave")
			end,
			leaveBattle = function()
				fireRemote("BattleLeave")
			end,
			leaveFreestyle = function()
				fireRemote("FreestyleLeave")
			end,
		}),
	}
	views.goal = GoalLine.build(ctx, goals, function(): boolean
		local v = views
		return v == nil
			or menu.isOpen
			or replay.race ~= nil
			or replay.battle ~= nil
			or replay.freestyle ~= nil
			or not replay.hudVisible
			or hud.guide ~= nil
			or (tutorial ~= nil and tutorial:isVisible())
			or v.recap.isShown()
			or v.race.cardOpen()
			or v.hint.isShown()
	end)
	views.menu.focusCurrent()
	views.hud.setVisible(replay.hudVisible)
	-- Bas (en pixels) des boutons Menu et Quitter : le panneau Réglages de la glisse se place dessous.
	player:SetAttribute("Ski_TopRightInset", ctx.size(52) + ctx.size(48) + ctx.px(24))
	-- Haut de la carte de vitesse, mesuré depuis le bas (HudView : marge 10 + hauteur 80) : l'aide des touches se place au-dessus.
	player:SetAttribute("Ski_BottomInset", ctx.px(10) + ctx.px(80))
	if replay.race then
		views.race.setState(replay.race, hud)
	end
	if replay.battle then
		views.race.setBattleState(replay.battle)
	end
	if replay.freestyle then
		views.race.setFreestyleState(replay.freestyle, hud)
		if replay.freestyleLive then
			views.race.setFreestyleState(replay.freestyleLive, hud)
		end
	end
end

rebuild = function()
	if started then
		buildViews()
	end
end

----------------------------------------------------------------------------------------------------
-- Profil (PlayerData) : RequestProfile, puis DataReady

-- Retour quotidien, une fois par session et jamais pendant le tutoriel : récompense du jour à récupérer (pastilles + toast) et objectif
-- court (prochain déblocage réel). Lecture seule : le serveur décide du montant et de la réclamation.
local dailyDone = false
local function dailyReturn()
	if dailyDone or not State.profileLoaded or (tutorial and tutorial:isVisible()) then
		return
	end
	dailyDone = true
	task.spawn(function()
		-- l'écran de chargement (au plus WorldMaxSeconds) cacherait les toasts : on attend qu'il se lève
		local playerGui = player:WaitForChild("PlayerGui")
		local deadline = os.clock() + UI.Loading.WorldMaxSeconds + 5
		while playerGui:FindFirstChild("SkiLoading") and os.clock() < deadline do
			task.wait(0.5)
		end
		local streak = notices.fetchStreak()
		if streak and StreakModel.canClaim(streak) then
			showToast(text:t("ui.daily.ready.body", State.language, { n = TextModel.number(streak.nextReward, State.language) }), false, { onClick = openMissions })
		end
		if feed.openedRecently() then
			return -- « Pistes bleues ouvertes ! » vient de s'afficher : ce n'est pas le moment d'annoncer ce qui manque encore
		end
		local goal = AccessModel.nextUnlock(ProgressionConfig, Lifts.list(false), TracksConfig.list(false), TracksConfig.get, State.wallet.xp)
		if goal then
			showToast(text:t("ui.goal.next.label", State.language, { n = TextModel.number(goal.xp, State.language), name = text:t(goal.nameKey, State.language) }))
		end
	end)
end

local function createTutorial(skipRebuild: boolean?)
	if tutorial then
		return
	end
	tutorial = Tutorial.new(UI.Tutorial, services, State.tutorialSaved)
	tutorial.onChange = function(t)
		State.persistTutorial(t:serialize())
		if t.status == "done" then
			showToast(text:t("ui.tuto.done.body", State.language))
		end
		if t.status == "done" or t.status == "skipped" then
			task.delay(UI.Anim.ToastSeconds, dailyReturn)
		end
		if views then
			views.tutorial.refresh()
		end
	end
	if not skipRebuild then
		rebuild()
	end
end

local function applyProfile(snapshot: any)
	local firstLoad = tutorial == nil
	local previousLanguage = State.language
	State.applySnapshot(snapshot, function(saved: string?, localeId: string?)
		return text:pickLanguage(saved, localeId)
	end)
	local progression = if type(snapshot) == "table" then snapshot.progression else nil
	help:known(GuideModel.descents(progression), HelpModel.savedTricks(progression))
	refreshHelp()
	goals.applyProfile(snapshot)
	SettingsApply.all(State.settings)
	publishLanguage()
	HudModel.setDiscipline(hud, State.discipline)
	player:SetAttribute("Ski_Discipline", State.discipline)
	createTutorial(true)
	-- Une seule reconstruction : au premier profil (tutoriel créé) ou si la langue change ; jamais menu ouvert ni en course.
	local busy = menu.isOpen or replay.race ~= nil or replay.battle ~= nil or replay.freestyle ~= nil
	if firstLoad or (State.language ~= previousLanguage and not busy) then
		rebuild()
	end
	dailyReturn()
end

local function loadProfile()
	task.spawn(function()
		local ok, remote = pcall(Remotes.get, Names.RequestProfile)
		if not ok then
			return
		end
		for _ = 1, 10 do
			local okInvoke, snapshot = pcall(function()
				return (remote :: RemoteFunction):InvokeServer()
			end)
			if okInvoke and type(snapshot) == "table" then
				applyProfile(snapshot)
				return
			end
			task.wait(2)
		end
		-- Profil indisponible : l'interface reste utilisable avec les valeurs par défaut.
		createTutorial()
	end)
end

-- Repère du débutant : pendant les étapes qui précèdent l'embarquement et tant qu'aucune descente n'est finie.
local guideLast = 0
for i, step in UI.Tutorial.Steps do
	if step.id == UI.Tutorial.GuideUntil then
		guideLast = i
	end
end
guide = BeginnerGuide.new({
	hud = hud,
	descents = function()
		return help.descents
	end,
	guideStep = function()
		return tutorial ~= nil and tutorial.status == "active" and tutorial.index <= guideLast
	end,
	busy = function()
		return menu.isOpen or replay.race ~= nil or replay.battle ~= nil or replay.freestyle ~= nil
	end,
	onNear = function()
		if tutorial then
			tutorial:notify("near_lift")
		end
	end,
})

local function bindRemotes()
	notices.bind() -- missions prêtes (pastille, message groupé), récompenses d'hier : avant les niveaux gagnés grâce à elles
	task.spawn(function()
		local ok, remote = pcall(Remotes.get, Names.DataReady)
		if ok then
			(remote :: RemoteEvent).OnClientEvent:Connect(applyProfile)
		end
	end)
	task.spawn(function()
		local ok, remote = pcall(Remotes.get, Names.WalletChanged)
		if ok then
			(remote :: RemoteEvent).OnClientEvent:Connect(function(wallet: any, delta: any, reason: any)
				State.setWallet(wallet)
				feed.pushWallet(delta, reason)
				if next(RewardModel.gains(delta, reason)) ~= nil then
					playSound("piece")
				end
			end)
		end
	end)
	task.spawn(function()
		if Names.DescentResult then
			local ok, remote = pcall(Remotes.get, Names.DescentResult)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(payload: any)
					local view = DescentModel.normalize(payload)
					if not view then
						return
					end
					local ridden = if type(payload.trackId) == "string" then TracksConfig.get(payload.trackId) else nil
					if GuideModel.finished(payload, ridden and ridden.length) then
						help:descentFinished(payload.trackId, os.clock(), type(payload.recap) == "table" and payload.recap.durationSec)
						refreshHelp()
						goals.trackDone(payload.trackId)
						if tutorial then
							tutorial:notify("finish_run")
						end
					end
					local recap = DescentModel.recap(payload)
					-- Descente courue en course : la carte de résultat suffit (les gains s'affichent à part). Les deux cartes s'ouvraient l'une sur
					-- l'autre, dans un ordre ou dans l'autre selon le réseau.
					local racing = replay.race ~= nil and replay.race.phase == "running"
					if recap and views and not racing and not views.race.cardOpen() then
						views.recap.show(recap, payload.trackId)
					end
					for _, m in DescentModel.messages(view) do
						local params = m.params or {}
						if m.nameKey then
							params = { name = if Locale.Strings[m.nameKey] then text:t(m.nameKey, State.language) else "?" }
						end
						if m.sound then
							playSound(m.sound)
						end
						showToast(text:t(m.key, State.language, params), m.sound == "ui_erreur")
					end
				end)
			end
		end
	end)
	task.spawn(function()
		if Names.LiftRide then
			local ok, remote = pcall(Remotes.get, Names.LiftRide)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function()
					playSound("embarquement") -- début de trajet en remontée (annoncé par le serveur)
					guide.markBoarded()
					if tutorial then
						tutorial:notify("board_lift")
					end
				end)
			end
		end
	end)
	task.spawn(function()
		if Names.ProgressionChanged then
			local ok, remote = pcall(Remotes.get, Names.ProgressionChanged)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(summary: any)
					afterProfile(function()
						feed.pushProgression(summary)
						if next(RewardModel.progression(summary)) ~= nil then
							playSound("niveau")
						end
					end)
				end)
			end
		end
	end)
	task.spawn(function()
		if Names.RaceState then
			local ok, remote = pcall(Remotes.get, Names.RaceState)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(state: any)
					local current, accepted = RaceModel.track(replay.race, state)
					if not accepted then
						return -- message d'une course quittée : ni l'état rejoué ni l'écran ne changent
					end
					if state.phase == "lobby" then
						raceTrack = current.trackId -- seul le lobby nomme la piste
					elseif current == nil then
						help:raceAborted()
					end
					replay.race = current -- nil après « cancelled » ou « left » : menu, emotes et gestes redeviennent libres
					if current and state.phase ~= "event" then
						joinAccepted("race")
						if tutorial then
							tutorial:notify("join_race") -- course proposée par le tutoriel (ou lancée du menu) : l'étape « Défier les autres » passe
						end
						HintModel.trigger(hints, "race")
					end
					if views then
						views.race.setState(state, hud)
					end
					if state.phase == "running" then
						help:raceStarted(raceTrack)
						if tutorial then
							tutorial:notify("start_run")
						end
					end
				end)
			end
		end
		if Names.BattleState then
			local ok, remote = pcall(Remotes.get, Names.BattleState)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(state: any)
					if type(state) == "table" and BattleModel.concerns(replay.battle, state) then
						if state.phase == "queued" or state.phase == "countdown" then
							joinAccepted("battle")
						end
						replay.battle = if state.phase == "queued" or state.phase == "countdown" then state else nil
					end
					if views then
						views.race.setBattleState(state)
					end
				end)
			end
		end
		if Names.EventAnnounce then
			local ok, remote = pcall(Remotes.get, Names.EventAnnounce)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(raw: any)
					local a = EventsModel.normalizeAnnounce(raw)
					local nameKey = if a then "event." .. a.id .. ".name" else nil
					if not a or not nameKey or not Locale.Strings[nameKey] then
						return
					end
					local name = text:t(nameKey, State.language)
					if a.type == "announce" and a.minutes then
						showToast(text:t("ui.events.announce.label", State.language, { name = name, n = a.minutes }))
					elseif a.type == "start" then
						playSound("cloche")
						showToast(text:t("ui.events.start.label", State.language, { name = name }))
					end
				end)
			end
		end
		if Names.FreestyleState then
			local ok, remote = pcall(Remotes.get, Names.FreestyleState)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(state: any)
					if type(state) == "table" then
						if state.phase == "lobby" or state.phase == "running" then
							joinAccepted("freestyle")
						end
						if state.phase == "lobby" or state.phase == "running" or state.phase == "live" then
							HintModel.trigger(hints, "freestyle")
						end
						-- round_result (entracte, carte détaillée de CompetitionFeedback) ne change pas l'état rejoué
						if state.phase == "live" then
							replay.freestyleLive = state
						elseif state.phase == "lobby" or state.phase == "running" or state.phase == "collecting" then
							replay.freestyle = state
							replay.freestyleLive = nil
						elseif state.phase ~= "round_result" then
							replay.freestyle, replay.freestyleLive = nil, nil
						end
					end
					if views then
						views.race.setFreestyleState(state, hud)
					end
				end)
			end
		end
		if Names.FreestyleResult then
			local ok, remote = pcall(Remotes.get, Names.FreestyleResult)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(result: any)
					if views then
						views.race.showFreestyleResult(result)
					end
				end)
			end
		end
		if Names.RaceResult then
			local ok, remote = pcall(Remotes.get, Names.RaceResult)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(result: any)
					if not RaceModel.concludes(replay.race, result) then
						return
					end
					replay.race = nil
					if result.status ~= "finished" then
						help:raceAborted()
					end
					if type(result) == "table" and result.status == "finished" then
						help:raceFinished(result.trackId, os.clock())
						refreshHelp()
						goals.trackDone(result.trackId)
						if tutorial then
							tutorial:notify("finish_run")
						end
					end
					if views then
						views.race.showResult(result, hud)
					end
				end)
			end
		end
	end)
	task.spawn(function()
		if Names.InventoryChanged then
			local ok, remote = pcall(Remotes.get, Names.InventoryChanged)
			if ok then
				(remote :: RemoteEvent).OnClientEvent:Connect(function(inventory: any, equipped: any)
					State.setInventory(inventory, equipped)
				end)
			end
		end
	end)
	-- « Aller au départ » : réponse du serveur (GoToStartResult). Succès : fondu bref et fermeture du menu ; refus : message localisé.
	task.spawn(function()
		if not Names.GoToStartResult then
			return
		end
		local ok, remote = pcall(Remotes.get, Names.GoToStartResult)
		if not ok then
			return
		end
		local fadeGui = Instance.new("ScreenGui")
		fadeGui.Name = "SkiGoToStartFade"
		fadeGui.ResetOnSpawn = false
		fadeGui.IgnoreGuiInset = true
		fadeGui.DisplayOrder = 40
		fadeGui.Parent = player:WaitForChild("PlayerGui")
		local fade = Instance.new("Frame")
		fade.Size = UDim2.fromScale(1, 1)
		fade.BackgroundColor3 = Color3.new(0, 0, 0)
		fade.BackgroundTransparency = 1
		fade.BorderSizePixel = 0
		fade.Active = false
		fade.Parent = fadeGui;
		(remote :: RemoteEvent).OnClientEvent:Connect(function(success: any, info: any)
			if success == true then
				guide.markBoarded()
				showToast(text:t("ui.map.gostart.ok.body", State.language))
				UIController.closeMenu()
				local TweenService = game:GetService("TweenService")
				fade.BackgroundTransparency = 0
				TweenService:Create(fade, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
			elseif type(info) == "string" then
				local key = "ui.map.gostart." .. info .. ".body"
				showToast(text:t(if Locale.Strings[key] then key else "ui.map.gostart.busy.body", State.language), true)
			end
		end)
	end)
	-- Succès débloqué (AchievementUnlocked, serveur) : toast discret avec le titre ; clés validées (motif + existence dans Locale).
	task.spawn(function()
		if not Names.AchievementUnlocked then
			return
		end
		local ok, remote = pcall(Remotes.get, Names.AchievementUnlocked)
		if ok then
			local lastId, lastAt = "", -1e9
			(remote :: RemoteEvent).OnClientEvent:Connect(function(raw: any)
				local unlocked = AchievementsModel.normalizeUnlocked(raw)
				if not unlocked or not Locale.Strings[unlocked.titleKey] then
					return -- charge illisible ou clé de titre inconnue : rien à afficher
				end
				ProfileScreen.invalidateAchievements() -- la liste est périmée (un seul rafraîchissement, même si le toast est dédoublonné)
				if unlocked.id == lastId and os.clock() - lastAt < 3 then
					return
				end
				lastId, lastAt = unlocked.id, os.clock()
				showToast(text:t("ui.ach.unlocked.label", State.language, { title = text:t(unlocked.titleKey, State.language) }))
			end)
		end
	end)
	-- Événement en direct prêt (LiveReady, serveur) : défi du jour terminé / meilleur temps amélioré. Toast discret, dédoublonné.
	task.spawn(function()
		if not Names.LiveReady then
			return
		end
		local ok, remote = pcall(Remotes.get, Names.LiveReady)
		if ok then
			local lastAt = { daily = -1e9, weekly = -1e9 }
			(remote :: RemoteEvent).OnClientEvent:Connect(function(raw: any)
				local ready = LiveModel.normalizeReady(raw)
				if not ready then
					return
				end
				EventsScreen.invalidateLive()
				for _, kind in { "daily", "weekly" } do
					if ready[kind] and os.clock() - lastAt[kind] >= 3 then
						lastAt[kind] = os.clock()
						showToast(text:t("ui.live." .. kind .. "_ready.label", State.language))
					end
				end
			end)
		end
	end)
	task.spawn(function()
		local ok, remote = pcall(Remotes.get, Names.Notify)
		if ok then
			(remote :: RemoteEvent).OnClientEvent:Connect(function(key: any)
				if type(key) ~= "string" then
					return
				end
				local refusal = refusalText(key)
				if string.find(key, "%.error%.") then
					pendingJoin = nil -- demande refusée : le menu reste ouvert
				end
				if refusal then
					showToast(refusal, true)
				elseif Locale.Strings[key] then
					showToast(text:t(key, State.language))
				else
					-- clé absente : message générique plutôt que rien (la clé est journalisée pour la corriger)
					warn("[UI] clé Notify absente : " .. string.sub(key, 1, 80))
					showToast(text:t("notify.generic", State.language), true)
				end
			end)
		end
	end)
end

----------------------------------------------------------------------------------------------------
-- Entrées : menu (M / croix bas), onglets (Q-E / L1-R1), retour (B), détection de la plateforme
local function bindInputs()
	-- Start est réservé par Roblox (menu système) : un script ne le reçoit pas. « ; » : place de la touche M sur un clavier AZERTY (les
	-- KeyCode Roblox suivent la position QWERTY).
	ContextActionService:BindAction("SkiMenuToggle", function(_, state: Enum.UserInputState, input: InputObject)
		if state == Enum.UserInputState.Begin then
			-- croix bas : elle déplace la sélection dès qu'un élément est sélectionné ; elle n'ouvre le menu que depuis le jeu (B le ferme)
			if input.KeyCode == Enum.KeyCode.DPadDown and (menu.isOpen or GuiService.SelectedObject ~= nil) then
				return Enum.ContextActionResult.Pass
			end
			menu:toggle()
			if views then
				views.menu.focusCurrent()
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode[UI.Menu.OpenKeyboard], Enum.KeyCode.Semicolon, Enum.KeyCode.DPadDown)

	ContextActionService:BindAction("SkiMenuTabs", function(_, state: Enum.UserInputState, input: InputObject)
		if state ~= Enum.UserInputState.Begin or not menu.isOpen then
			return Enum.ContextActionResult.Pass
		end
		local key = input.KeyCode
		local delta = if key == Enum.KeyCode[UI.Menu.TabsKeyboard.next] or key == Enum.KeyCode.ButtonR1 then 1 else -1
		menu:step(delta)
		if views then
			views.menu.focusCurrent()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode[UI.Menu.TabsKeyboard.prev], Enum.KeyCode[UI.Menu.TabsKeyboard.next], Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)

	ContextActionService:BindAction("SkiMenuBack", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin and menu.isOpen then
			menu:back()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.ButtonB)

	UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
		local mapped = nil
		if inputType == Enum.UserInputType.Touch then
			mapped = "touch"
		elseif string.find(tostring(inputType), "Gamepad") then
			mapped = "pad"
		elseif inputType == Enum.UserInputType.Keyboard or string.find(tostring(inputType), "Mouse") then
			mapped = "kb"
		end
		if mapped and mapped ~= lastInput then
			lastInput = mapped
			State.platform = detectPlatform()
		end
	end)
end

-- Reconstruit l'interface si la plateforme, l'orientation ou la langue changent (vérifié 4 fois par seconde).
local function watchLayout()
	task.spawn(function()
		local candidate = nil
		while true do
			task.wait(0.25)
			State.platform = detectPlatform()
			local key = keyOf(buildCtx())
			if key == profileKey then
				candidate = nil
			elseif key ~= candidate then
				candidate = key -- anti-rebond : la nouvelle mise en page doit rester stable 0,25 s
			elseif not (menu.isOpen or replay.race or replay.battle or replay.freestyle) then
				candidate = nil
				rebuild() -- jamais en pleine course : le bandeau et le bouton Quitter restent intacts
			end
		end
	end)
end

-- Tutoriel : temps par étape + détection de « accélérer » sans service de contrôles (skis aux pieds seulement : la marche ne compte pas).
local accelerating = 0
local couldContinue = false
local function tutorialTick(dt: number)
	guide.tick(dt)
	if not tutorial or not tutorial:isVisible() then
		return
	end
	if views then
		-- la carte s'efface sous un récapitulatif, une épreuve ou son résultat, et revient ensuite à la même étape
		local busy = replay.race ~= nil or replay.battle ~= nil or replay.freestyle ~= nil
		views.tutorial.setSuppressed(busy or views.recap.isShown() or views.race.cardOpen())
	end
	if tutorial.status ~= "active" then
		return
	end
	tutorial:tick(dt, not menu.isOpen and (views == nil or views.tutorial.isShown()))
	if tutorial.status ~= "active" then
		return
	end
	-- « Suivant » apparaît après le délai de secours : la carte est redessinée à cet instant.
	local canContinue = tutorial:canContinue()
	if canContinue ~= couldContinue then
		couldContinue = canContinue
		if views then
			views.tutorial.refresh()
		end
	end
	local step = tutorial:step()
	if step.id == "accelerate" then
		if player:GetAttribute("Ski_Riding") == true and measuredSpeed() >= UI.Tutorial.AccelerateSpeedThreshold then
			accelerating += dt
			if accelerating >= UI.Tutorial.AccelerateHoldSeconds then
				accelerating = 0
				tutorial:notify("accelerate")
			end
		else
			accelerating = 0
		end
	end
end

----------------------------------------------------------------------------------------------------
-- API publique
UIController.Hud = {
	setMode = function(mode: string)
		return HudModel.setMode(hud, mode)
	end,
	setSpeed = function(studsPerSecond: number)
		HudModel.setSpeed(hud, studsPerSecond)
		if views then
			views.hud.markExternalSpeed()
		end
	end,
	-- Choix du joueur fait depuis la glisse (touches, manette, bouton tactile) : même chemin que le menu.
	setDiscipline = chooseDiscipline,
	startTimer = function()
		HudModel.startTimer(hud, os.clock())
	end,
	stopTimer = function()
		HudModel.stopTimer(hud, os.clock())
	end,
	resetTimer = function()
		HudModel.resetTimer(hud)
	end,
	setScore = function(score: number, combo: number)
		HudModel.setScore(hud, score, combo)
	end,
	setRank = function(position: number?, total: number?)
		HudModel.setRank(hud, position, total)
	end,
	setCheckpoint = function(index: number?, total: number?, distanceStuds: number?)
		HudModel.setCheckpoint(hud, index, total, distanceStuds)
	end,
	setVisible = function(visible: boolean)
		replay.hudVisible = visible
		if views then
			views.hud.setVisible(visible)
		end
	end,
}

-- Branche l'écran réel d'un service. renderer(container: Frame, ctx) -> cleanup? ; le service associé est déclaré disponible.
function UIController.registerScreen(id: string, renderer: (Instance, any) -> (() -> ())?): boolean
	for _, s in UI.Menu.Screens do
		if s.id == id then
			renderers[id] = renderer
			if s.needs then
				UIController.registerService(s.needs)
			end
			return true
		end
	end
	return false
end

function UIController.registerService(name: string)
	services[name] = true
	menu:registerService(name)
	if views then
		views.tutorial.refresh()
	end
end

function UIController.unregisterService(name: string)
	services[name] = nil
	menu:unregisterService(name)
end

-- Indice contextuel au premier usage d'une mécanique : id = "freestyle" | "lift" | "map" | "race" (UI.Hints.Defs).
-- Appelable par les autres systèmes (ex. la remontée à l'embarquement) ; sans effet si l'indice a déjà été vu cette session.
function UIController.hint(id: string): boolean
	return HintModel.trigger(hints, id)
end

function UIController.notifyAction(action: string): boolean
	if action == "start_run" then
		guide.markBoarded() -- parti d'une piste : le repère vers le tapis n'a plus d'objet
	end
	if (action == "turn" or action == "brake") and (menu.isOpen or not LessonZone.onPiste()) then
		return false -- leçons de glisse : sur la piste seulement ; menu ouvert, c'est le jeu qui freine
	end
	return tutorial ~= nil and tutorial:notify(action)
end

function UIController.openMenu(id: string?)
	menu:open(id)
	if views then
		views.menu.focusCurrent()
	end
end

function UIController.closeMenu()
	menu:close()
end

function UIController.getSetting(key: string): any
	return State.settings[key]
end

UIController.onSettingChanged = settingChanged -- :connect(function(key, value))

function UIController.text(key: string, params: { [string]: any }?): string
	return text:t(key, State.language, params)
end

function UIController.language(): string
	return State.language
end

function UIController.start()
	if started then
		return
	end
	started = true
	Theme.preload() -- images du kit en arrière-plan, sans bloquer
	State.platform = detectPlatform()
	SettingsApply.all(State.settings)
	-- Adaptation automatique de la qualité (Perf/AutoQuality) : message discret, jamais bloquant.
	player:GetAttributeChangedSignal("Ski_AutoQualityNotice"):Connect(function()
		local v = player:GetAttribute("Ski_AutoQualityNotice")
		if type(v) == "string" then
			showToast(text:t(if string.sub(v, 1, 4) == "down" then "ui.perf.auto_down.hint" else "ui.perf.auto_up.hint", State.language))
		end
	end)
	-- Snowpark (GlisseClient) : l'aide des touches se rallume et l'indice de figures donne les commandes du périphérique.
	player:GetAttributeChangedSignal("Ski_InPark"):Connect(function()
		help.inPark = player:GetAttribute("Ski_InPark") == true
		refreshHelp()
		if help.inPark then
			HintModel.trigger(hints, "freestyle")
		end
	end)
	player:SetAttribute("Ski_MenuOpen", false)
	publishLanguage()
	-- Indices déjà vus (persistés côté serveur, progression.hints) : restaurés avant tout affichage.
	task.spawn(function()
		local ok, seen = Net.invoke("RequestHints")
		if ok and type(seen) == "table" then
			for id, v in seen do
				if v == true and type(id) == "string" and UI.Hints.Defs[id] then
					hints.seen[id] = true
				end
			end
		end
	end)
	GlisseBridge.start({
		setSpeed = function(studsPerSecond: number)
			UIController.Hud.setSpeed(studsPerSecond)
		end,
		setDiscipline = function(discipline: string)
			-- discipline RÉELLEMENT chaussée : affichage seul. Écrite dans l'attribut ou la sauvegarde, elle effacerait un choix en attente
			-- de réception, ou le choix sauvegardé tout juste reçu.
			HudModel.setDiscipline(hud, discipline)
		end,
		startTimer = function()
			UIController.Hud.startTimer()
		end,
		finishTimer = function(seconds: number)
			HudModel.startTimer(hud, os.clock() - seconds)
			HudModel.stopTimer(hud, os.clock())
		end,
		notify = function(action: string)
			UIController.notifyAction(action)
		end,
		trick = function(trick: any)
			help:trick(trick)
			refreshHelp()
		end,
		isFreeMode = function(): boolean
			return hud.mode == "free" and replay.race == nil and replay.battle == nil and replay.freestyle == nil
		end,
	})
	-- Services serveur présents dans l'intégration (remotes déclarées) : leurs écrans deviennent actifs.
	if Names.RequestMissions and Names.ClaimMission then
		UIController.registerService("missions")
	end
	if Names.RaceJoin and Names.RaceLeave then
		UIController.registerService("play")
		UIController.registerService("competitions")
	end
	if Names.BattleJoin and Names.BattleLeave then
		UIController.registerService("snowbattle")
	end
	if Names.RequestRaceBoard and Names.RequestBattleBoard then
		UIController.registerService("leaderboards")
	end
	if Names.RequestEvents then
		UIController.registerService("events")
	end
	if Names.ShopBuyItem then
		UIController.registerService("shop")
	end
	if Names.EquipItem and Names.UnequipSlot then
		UIController.registerService("equipment")
	end
	if Names.SeasonPreview and Names.SeasonClaim then
		UIController.registerService("season")
	end
	-- Le HUD de prototype de la glisse ne masque ses doublons (vitesse, chrono, aide) qu'une fois le HUD officiel construit.
	local built = pcall(buildViews)
	if built then
		player:SetAttribute("Ski_OfficialHud", true)
	else
		warn("[UI] construction de l'interface échouée : le HUD de prototype reste visible")
	end
	bindInputs()
	bindRemotes()
	loadProfile()
	watchLayout()
	RunService.Heartbeat:Connect(tutorialTick)
	RunService.Heartbeat:Connect(function()
		if views then
			views.race.updateDistance(hud)
		end
	end)
	-- Si aucun profil n'arrive (Studio hors-ligne), le tutoriel est tout de même proposé.
	task.delay(45, createTutorial)
end

return UIController
