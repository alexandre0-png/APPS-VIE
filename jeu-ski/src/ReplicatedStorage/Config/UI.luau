-- Config/UI : valeurs de l'interface (HUD, menu, tutoriel, paramètres, carte). Aucune valeur économique ici.
-- Les textes sont dans Config/Locale (clés « ui.* ») ; ici seulement des clés, des identifiants et des constantes d'affichage.
-- Les modèles purs (src/shared/UI) reçoivent ces tables en paramètre : ils ne font aucun require de Config.

local UI = {}

----------------------------------------------------------------------------------------------------
-- Langues : noms natifs (jamais traduits)
UI.LanguageNames = {
	fr = "Français",
	en = "English",
	es = "Español",
	de = "Deutsch",
	pt = "Português",
	it = "Italiano",
}

----------------------------------------------------------------------------------------------------
-- Longueurs maximales (caractères) selon le suffixe de la clé « ui.* » ; vérifiées par tests/ui_locale.luau pour 6 langues.
UI.LengthLimits = {
	btn = 22,
	tag = 14,
	title = 26,
	label = 36,
	hint = 70,
	body = 150,
}

----------------------------------------------------------------------------------------------------
-- Mise en page : tailles de base en pixels pour une fenêtre de 1280 x 720 (mise à l'échelle par Layout).
UI.Layout = {
	ReferenceSize = { x = 1280, y = 720 },
	MinScale = 0.6,
	MaxScale = 1.6,
	MinTouchSize = 56, -- côté minimal d'une cible tactile (px réels) ; appliqué après mise à l'échelle
	MinPointerSize = 44, -- cible >= 44 px sur tous les appareils (ordre central)
	CompactWidth = 900, -- en dessous : menu compact (liste étroite)
	ShortHeight = 480, -- en dessous, en paysage (téléphone couché) : colonnes côte à côte, jamais empilées
	NavButtonHeight = 64,
	NavListWidth = 280,
	NavListWidthCompact = 200,
	NavListMaxPortrait = 120, -- px réels, téléphone debout : la liste ne grossit pas avec la taille du texte, l'écran affiché garde la largeur
	NavListMinLandscape = 138, -- px réels, téléphone couché : « Équipement », « Classements » tiennent sans être coupés au milieu du mot
	Gap = 8,
	MinFont = 14, -- px réels minimum
}

----------------------------------------------------------------------------------------------------
-- Thème : couleurs en RGB 0..255 (converties côté client). Contraste texte/fond >= 4.5:1 (vérifié par tests/ui_models.luau).
UI.Theme = {
	Background = { 18, 26, 38 },
	Panel = { 28, 40, 58 },
	PanelAlt = { 38, 54, 78 },
	Text = { 240, 246, 252 },
	TextDim = { 170, 186, 206 },
	Accent = { 74, 168, 255 },
	AccentText = { 8, 18, 30 },
	Disabled = { 70, 82, 100 },
	DisabledText = { 190, 200, 214 },
	Danger = { 255, 120, 110 },
	Focus = { 255, 214, 74 },
}

-- Pistes : couleur + forme (le daltonisme ne doit pas être le seul indice).
UI.Difficulty = {
	green = { color = { 70, 190, 90 }, glyph = "●" },
	blue = { color = { 60, 130, 235 }, glyph = "■" },
	red = { color = { 230, 70, 70 }, glyph = "◆" },
	black = { color = { 40, 40, 46 }, glyph = "◆◆" },
	freeride = { color = { 240, 150, 40 }, glyph = "▲" },
	night = { color = { 150, 100, 220 }, glyph = "☾" },
	snowpark = { color = { 40, 200, 190 }, glyph = "★" },
}

UI.DifficultyOrder = { "green", "blue", "red", "black", "freeride", "night", "snowpark" }

UI.LiftTypes = { "chairlift", "gondola", "tbar", "carpet" }
UI.PoiTypes = { "village", "viewpoint", "lodge", "park" }

----------------------------------------------------------------------------------------------------
-- Couleurs personnalisées (section « Couleurs » de l'écran Tenues, passe Station VIP). Actif : le rendu existe côté personnage
-- (Boutique/AvatarRenderer) ; false masquerait la section et supprimerait les appels ColorsState / SetColor.
UI.Colors = { Enabled = true }

----------------------------------------------------------------------------------------------------
-- Unités du HUD
UI.Hud = {
	SpeedUnitLabel = "km/h",
	StudToMeter = 0.28, -- échelle Roblox standard
	MsToKmh = 3.6,
	MaxSpeedShown = 400,
	MaxTimeShown = 5999.99, -- 99:59.99
	-- Widgets visibles par mode (HUD épuré : uniquement ce qui sert dans le mode).
	Modes = {
		free = { "speed", "discipline", "timer" },
		race = { "speed", "discipline", "timer", "rank", "checkpoint" },
		freestyle = { "speed", "discipline", "timer", "score", "combo" },
		battle = { "discipline" },
	},
	CheckpointMaxDistanceShown = 9999,
}

----------------------------------------------------------------------------------------------------
-- Menu principal : ordre d'affichage. needs = service requis pour que l'écran soit actif (nil = intégré à l'interface).
-- Un écran dont le service n'est pas enregistré affiche l'état « bientôt » (aucun bouton d'action).
UI.Menu = {
	Screens = {
		{ id = "play", needs = "play", icon = "icon_arrow" },
		{ id = "map", needs = nil, icon = "icon_map" },
		{ id = "equipment", needs = "equipment", icon = "icon_board" },
		{ id = "shop", needs = "shop", icon = "icon_bag" },
		{ id = "missions", needs = "missions", icon = "icon_check" },
		{ id = "events", needs = "events", icon = "icon_star" },
		{ id = "season", needs = "season", icon = "icon_crown" },
		{ id = "leaderboards", needs = "leaderboards", icon = "icon_trophy" },
		{ id = "profile", needs = nil, icon = "icon_snowball" },
		{ id = "settings", needs = nil, icon = "icon_gear" },
	},
	OpenKeyboard = "M", -- touche d'ouverture/fermeture du menu (clavier)
	TabsKeyboard = { prev = "Q", next = "E" },
}

----------------------------------------------------------------------------------------------------
-- Commandes affichées dans le tutoriel. À CALER avec la session Glisse (touches réelles).
-- Valeur commençant par « @ » = clé de Locale (texte traduit) ; sinon glyphe de touche, jamais traduit.
UI.Controls = {
	accelerate = { kb = "W / ↑", pad = "RT", touch = "@ui.input.touch_accelerate.label" },
	turn = { kb = "A / D / ← / →", pad = "LS", touch = "@ui.input.touch_turn.label" },
	brake = { kb = "S / ↓", pad = "LT", touch = "@ui.input.touch_brake.label" },
	jump = { kb = "@ui.input.key_space.label", pad = "A", touch = "@ui.input.touch_jump.label" },
	menu = { kb = "M", pad = "✚ ↓", touch = "@ui.menu.open.btn" },
}

----------------------------------------------------------------------------------------------------
-- Tutoriel : 12 étapes. Ordre : le village, puis une vraie première descente au Petit Pas (piste verte, aucun niveau requis), puis le reste.
-- action = événement qui valide l'étape (nil = bouton « Suivant »). needs = service requis ; absent => étape informative (Suivant seulement).
-- fallbackAfter = secondes avant « Suivant » sur une étape à action (le joueur n'est jamais bloqué). passedBy, resumeAt : voir
-- Shared/UI/Tutorial. minShow = secondes d'affichage minimal d'une leçon de la première descente (elle dure une dizaine de secondes).
-- try = course proposée par la carte (même demande que l'écran Jouer, le serveur décide). Le nombre d'étapes ne change pas : une étape sauvegardée avec l'ancien ordre reste valide côté serveur.
UI.Tutorial = {
	Steps = {
		{ id = "village", passedBy = { "board_lift", "start_run" } },
		{ id = "discipline", action = "choose_discipline", fallbackAfter = 20, passedBy = { "board_lift", "start_run" } },
		{ id = "go_lift", action = "near_lift", fallbackAfter = 30, passedBy = { "board_lift", "start_run" } },
		{ id = "ride_lift", action = "board_lift", fallbackAfter = 20, passedBy = { "start_run" }, resumeAt = "go_lift" },
		{ id = "accelerate", action = "accelerate", fallbackAfter = 20, hint = "accelerate", passedBy = { "finish_run" }, resumeAt = "go_lift" },
		{ id = "turn", action = "turn", fallbackAfter = 10, minShow = 2.5, hint = "turn", passedBy = { "finish_run" }, resumeAt = "go_lift" },
		{ id = "brake", action = "brake", fallbackAfter = 10, minShow = 2.5, hint = "brake", passedBy = { "finish_run" }, resumeAt = "go_lift" },
		{ id = "finish_run", action = "finish_run", fallbackAfter = 30, minShow = 2.5, resumeAt = "go_lift" },
		{ id = "jump", action = "jump", fallbackAfter = 10, hint = "jump" },
		{ id = "compete", needs = "competitions", passedBy = { "join_race" }, try = { track = "verte_prairie", mode = "time_trial" } },
		{ id = "map", action = "open_map", fallbackAfter = 10, hint = "menu" },
		{ id = "missions_shop", needs = "missions" },
	},
	GuideUntil = "ride_lift", -- le repère vers le tapis s'affiche jusqu'à cette étape comprise
	AccelerateSpeedThreshold = 8, -- studs/s : détection côté client de « accélérer », seulement skis aux pieds (attribut Ski_Riding)
	AccelerateHoldSeconds = 1,
}

----------------------------------------------------------------------------------------------------
-- Paramètres joueur. kind : slider | toggle | choice. Sauvegardés par le serveur (voir INTERFACES : SetSetting).
UI.Settings = {
	Order = {
		"volume_sfx",
		"volume_ambience",
		"camera_sensitivity",
		"assist",
		"reduce_effects",
		"reduce_camera_motion",
		"turn_assist",
		"camera_shake",
		"text_scale",
		"goal_line",
		"graphics_quality",
		"weather_frost",
	},
	Groups = {
		{
			id = "audio",
			-- Musique, voix et annonceur n'ont AUCUN son dans le jeu : leurs curseurs ne sont pas affichés. Leur entrée de Spec reste
			-- (valeurs déjà sauvegardées acceptées et relues) : remettre la clé ici et dans Order suffit quand ces sons existeront.
			keys = { "volume_sfx", "volume_ambience" },
		},
		{ id = "controls", keys = { "camera_sensitivity", "assist" } },
		{ id = "accessibility", keys = { "text_scale", "goal_line", "turn_assist", "camera_shake", "reduce_effects", "reduce_camera_motion" } },
		{ id = "graphics", keys = { "graphics_quality", "weather_frost" } },
	},
	Spec = {
		volume_music = { kind = "slider", min = 0, max = 1, step = 0.05, default = 0.6 },
		volume_sfx = { kind = "slider", min = 0, max = 1, step = 0.05, default = 0.8 },
		volume_ambience = { kind = "slider", min = 0, max = 1, step = 0.05, default = 0.7 },
		volume_voice = { kind = "slider", min = 0, max = 1, step = 0.05, default = 1 },
		volume_announcer = { kind = "slider", min = 0, max = 1, step = 0.05, default = 0.8 },
		camera_sensitivity = { kind = "slider", min = 0.25, max = 2, step = 0.05, default = 1 },
		assist = { kind = "choice", options = { "off", "light", "strong" }, default = "light" },
		text_scale = { kind = "slider", min = 0.85, max = 1.3, step = 0.05, default = 1 }, -- taille du texte (curseur Interface), validée et bornée par PlayerSettings
		goal_line = { kind = "toggle", default = true }, -- ligne d'objectif du HUD (UIController/GoalLine)
		reduce_effects = { kind = "toggle", default = false },
		reduce_camera_motion = { kind = "toggle", default = false },
		turn_assist = { kind = "toggle", default = false }, -- aide au virage : braquage borné et lissé (lu par la glisse : Ski_TurnAssist)
		camera_shake = { kind = "toggle", default = true }, -- secousses de caméra ; faux = aucune secousse (lu par la glisse : Ski_CameraShake)
		graphics_quality = { kind = "choice", options = { 1, 2, 3, 4 }, default = 3 },
		-- Discipline choisie (boutons de l'Équipement, du tutoriel, du HUD, touches) : pas une ligne de l'écran Paramètres, et jamais
		-- touchée par « Par défaut » (keepOnReset).
		discipline = { kind = "choice", options = { "ski", "snowboard" }, default = "ski", keepOnReset = true },
		weather_frost = { kind = "toggle", default = true }, -- givre d'écran en tempête (AmbienceController/FrostOverlay)
	},
	QualityNames = { "low", "medium", "high", "ultra" }, -- indices 1..4 -> clés ui.settings.quality_<nom>.btn
	-- Niveau par défaut selon la plateforme (le joueur peut le changer).
	QualityDefaultByPlatform = { touch = 2, pad = 3, kb = 3 },
	-- Groupes de sons (SoundService) pilotés par les volumes ; l'Audio route ses sons dans ces groupes.
	SoundGroups = {
		volume_music = "Music",
		volume_sfx = "Effects",
		volume_ambience = "Ambience",
		volume_voice = "Voice",
		volume_announcer = "Announcer",
	},
}

-- Profils de qualité graphique (4 niveaux). renderLevel = QualityLevel Roblox (1..10) tenté en pcall.
UI.Quality = {
	[1] = { renderLevel = 2, shadows = false, postEffects = false, particleScale = 0.25 },
	[2] = { renderLevel = 4, shadows = false, postEffects = false, particleScale = 0.5 },
	[3] = { renderLevel = 7, shadows = true, postEffects = true, particleScale = 0.8 },
	[4] = { renderLevel = 10, shadows = true, postEffects = true, particleScale = 1 },
}
-- « Réduire les effets » : multiplicateur appliqué à particleScale et coupe les effets de post-traitement.
UI.ReduceEffectsParticleFactor = 0.3

----------------------------------------------------------------------------------------------------
-- Animations (secondes) ; ramenées à 0 si « réduire les effets ».
----------------------------------------------------------------------------------------------------
-- Typographie (docs/TYPOGRAPHIE.md) : styles de texte centralisés. Tailles en px à 1x ; couleurs RGB 0..255.
-- gradient = { haut, bas } (UIGradient vertical) ; stroke = contour marine (px) ; shadow = décalage vertical de l'ombre marine à 50 % (px).
UI.Typography = {
	UnitRatio = 0.8, -- unités (pièces, pts, m) à 80 % du chiffre
	StrokeRatio = 0.09, -- contour ≈ 9 % du corps quand le style n'impose rien
	BrandName = "SKI & SNOW BATTLE", -- nom propre du jeu (repli du logo), jamais traduit
	LogoMinWidth = 240, -- le logo n'est jamais affiché en dessous (px)
	LogoAspect = 1495 / 628,
	TitleEnter = { rise = 8, seconds = 0.18 },
	CounterBounce = 1.12,
	Styles = {
		title = { size = 44, font = "title", gradient = { { 250, 253, 255 }, { 186, 224, 255 } }, stroke = 4, shadow = 4, lineHeight = 1.1 },
		heading = { size = 30, font = "title", stroke = 3, shadow = 2, lineHeight = 1.1 },
		section = { size = 22, font = "extrabold", stroke = 2, upper = true, lineHeight = 1.1 },
		button = { size = 26, font = "title", stroke = 3 },
		price = { size = 26, font = "title", gradient = { { 255, 214, 80 }, { 255, 176, 40 } }, stroke = 3, shadow = 2 },
		body = { size = 20, font = "body", stroke = 2, lineHeight = 1.25 },
		bodyDark = { size = 20, font = "body", dark = true, lineHeight = 1.25 },
		caption = { size = 16, font = "body", stroke = 2, alpha = 0.2, lineHeight = 1.25 },
		numberBig = { size = 56, font = "number", gradient = { { 250, 253, 255 }, { 186, 224, 255 } }, stroke = 5, shadow = 5 },
	},
}

----------------------------------------------------------------------------------------------------
-- Écran de chargement (ReplicatedFirst/LoadingScreen) : durées, poids de la progression, palettes par ambiance (Config/Ambiences).
UI.Loading = {
	MaxSeconds = 15, -- borne des images et du profil (une fois le monde prêt)
	WorldMaxSeconds = 185, -- borne du monde (TerrainReady) : sans lui, l'écran levé montrerait le vide ; sortie forcée ensuite, aucun yield infini
	MinSeconds = 1.2, -- évite un flash illisible quand tout est déjà en cache
	FadeSeconds = 0.5,
	TipSeconds = 4,
	TipFadeSeconds = 0.3,
	Weights = { assets = 0.6, world = 0.1, profile = 0.3 }, -- somme = 1
	WorldAttribute = "TerrainReady", -- attribut Workspace posé par le serveur (MountainBootstrap) quand terrain, pistes et arènes sont construits
	ProfileAttribute = "Ski_ProfileLoaded", -- posé sur le joueur par UIController quand le profil serveur est reçu
	DefaultAmbience = "day",
	TipKeys = {
		"ui.loading.tip_1.hint",
		"ui.loading.tip_2.hint",
		"ui.loading.tip_3.hint",
		"ui.loading.tip_4.hint",
		"ui.loading.tip_5.hint",
		"ui.loading.tip_6.hint",
		"ui.loading.tip_7.hint",
		"ui.loading.tip_8.hint",
		"ui.loading.tip_9.hint",
		"ui.loading.tip_10.hint",
		"ui.loading.tip_11.hint",
	},
	-- Dégradé du ciel (haut, bas) et couleur des sommets (loin, près) selon l'ambiance publiée par le serveur (Ski_Ambience).
	Palettes = {
		day = { top = { 70, 150, 230 }, bottom = { 196, 228, 250 }, farPeak = { 150, 190, 228 }, nearPeak = { 226, 240, 252 } },
		high_altitude = { top = { 30, 90, 190 }, bottom = { 150, 200, 245 }, farPeak = { 120, 165, 215 }, nearPeak = { 235, 245, 255 } },
		snowfall = { top = { 120, 140, 165 }, bottom = { 205, 214, 226 }, farPeak = { 165, 180, 200 }, nearPeak = { 238, 242, 248 } },
		sunset = { top = { 70, 80, 150 }, bottom = { 255, 175, 120 }, farPeak = { 150, 110, 150 }, nearPeak = { 250, 215, 205 } },
		night = { top = { 8, 18, 48 }, bottom = { 40, 70, 130 }, farPeak = { 30, 50, 100 }, nearPeak = { 120, 150, 205 } },
		fog = { top = { 150, 165, 185 }, bottom = { 220, 226, 234 }, farPeak = { 185, 195, 210 }, nearPeak = { 238, 241, 246 } },
	},
	-- Sommets stylisés derrière le logo (x = centre en fraction de largeur, size = côté en fraction de la hauteur, near = plan proche).
	Peaks = {
		{ x = 0.12, size = 0.55, near = false },
		{ x = 0.38, size = 0.7, near = false },
		{ x = 0.72, size = 0.62, near = false },
		{ x = 0.95, size = 0.5, near = false },
		{ x = 0.0, size = 0.42, near = true },
		{ x = 0.55, size = 0.36, near = true },
		{ x = 1.0, size = 0.44, near = true },
	},
}

----------------------------------------------------------------------------------------------------
-- Indices contextuels au premier usage d'une mécanique (une fois par session ; persistés côté serveur : Progression.hints, remotes RequestHints et MarkHint).
-- keys = texte propre au périphérique utilisé (commandes réelles : voir Glisse/Controls et GlisseHud) ; key = repli.
-- inMenu = affichable menu ouvert ; les autres attendent la fermeture du menu et la fin du tutoriel.
UI.Hints = {
	ShowSeconds = 7,
	MinGapSeconds = 3,
	MaxQueue = 3,
	Defs = {
		freestyle = {
			key = "ui.hint.freestyle.body",
			keys = { kb = "ui.hint.freestyle_kb.body", pad = "ui.hint.freestyle_pad.body", touch = "ui.hint.freestyle_touch.body" },
			icon = "icon_star",
		},
		lift = { key = "ui.hint.lift.body", icon = "icon_lift" },
		map = { key = "ui.hint.map.body", icon = "icon_map", inMenu = true },
		race = { key = "ui.hint.race.body", icon = "icon_clock" },
	},
}

-- Aide des touches de glisse (GlisseHud, attribut Ski_KeyHelp ; règles : Shared/UI/HelpModel) : pendant les premières descentes du joueur,
-- puis dans un snowpark jusqu'à ses premières figures réussies.
UI.HelpDescents = 3
UI.HelpTricks = 3

-- Ligne d'objectif (Shared/UI/GoalModel) : pistes proposées en premier, avant l'ordre des niveaux requis.
UI.Goal = { FirstTracks = { "verte_prairie" } }

UI.Anim = { Fast = 0.12, Normal = 0.2, Open = 0.16, Counter = 0.5, ToastSeconds = 3.5 }

-- Messages courts (Shared/UI/ToastQueue) : 2 à la fois ; les autres attendent, puis sont abandonnés plutôt qu'affichés trop tard.
UI.Toast = {
	MaxVisible = 2,
	MaxQueue = 5,
	StaleSeconds = 10, -- attente maximale en file
	MinShownSeconds = 1, -- un message chassé par une erreur avant ce délai retourne en file
	OpenedSeconds = 60, -- après « Pistes bleues ouvertes ! », pas de « Encore N XP » pendant ce temps
}

return UI
