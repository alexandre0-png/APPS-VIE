-- DeviceProfile : SELECTEUR UNIQUE du profil d'appareil (logique PURE, testee sous Lune : tests/appareils.luau).
-- Remplace les tests disperses (Controls.inputKind, TutorialUI.device, Scenery.isMobile, AnimLod.maxFull...) :
--   * classify(caps) : classe d'ecran, support d'entree actuel, qualite graphique, zone sure, tolerance de visee ;
--   * inputKind(last, caps) : « Pc » (clavier-souris), « Touch » (tactile) ou « Pad » (manette), d'apres le DERNIER type
--     d'entree (LastInputType), repli sur les capacites de l'appareil ;
--   * text(cle, support) : consignes par appareil (« Espace » / « Glisse vers le haut » / « A ») ;
--   * safeInsets(insets, w, h, profil) : marge TV (console) ajoutee aux insets Roblox ;
--   * aimMult(support) : tolerance de VISEE du plongeon (lasso), bornee, seule difference de jeu par appareil.
-- PARITE DES REGLES (exigence utilisateur, 2026-12-14) : aucune regle de mort, de vitesse, de difficulte, de score ni de
-- recompense ne lit ce module. Seules varient : la tolerance d'entree (portee du plongeon x AIM_MAX au plus, jamais la zone
-- d'atterrissage, jamais de capture sans geste) et l'affichage (mise en page, textes, qualite graphique).
-- fromServices(uis, gs, camera) lit les services Roblox (injectes : testable avec des faux objets).
local DeviceProfile = {}

DeviceProfile.CLASSES = { "PhonePortrait", "PhoneLandscape", "Tablet", "Desktop", "Console" }
DeviceProfile.KINDS = { "Pc", "Touch", "Pad" }
-- Petit cote (pixels logiques Roblox : points iOS / dp Android) en dessous duquel un ecran tactile est un telephone.
-- iPhone 390x844, Android 360x640 ; tablettes : iPad 768x1024, 820x1180.
DeviceProfile.PHONE_MAX_SIDE = 600
-- Console / TV (IsTenFootInterface) : marge de securite par bord (5 % de chaque cote = 10 % de chaque dimension), car
-- certains televiseurs rognent les bords (guide Roblox « console guidelines » : zones TV-unsafe).
DeviceProfile.TV_SAFE = 0.05
-- Texte minimal (px) par forme d'ecran : a ~3 m d'une TV, 18 px au moins.
DeviceProfile.MIN_TEXT = { Phone = 14, Tablet = 14, Desktop = 14, TV = 18 }
-- Cible tactile minimale (px) : 44 (recommandation iOS / Android) ; TV : 48 (selection a la manette, focus visible).
DeviceProfile.MIN_TARGET = { Phone = 44, Tablet = 44, Desktop = 32, TV = 48 }

-- Tolerance de VISEE du plongeon (portee DiveRange) par support d'entree. Le doigt cache la cible et le geste est moins
-- precis qu'une touche : tactile +15 %, manette +10 %. Jamais au-dela de AIM_MAX (= Flight.AIM_MULT_MAX, verifie par test).
-- N'agrandit JAMAIS la zone d'atterrissage (regle de mort « rater un animal » identique partout) ni ne capture sans geste.
DeviceProfile.AIM = { Pc = 1.0, Touch = 1.15, Pad = 1.1 }
DeviceProfile.AIM_MAX = 1.15
-- Anti-rebond des gestes de saut (s) : deux sauts au glisser jamais plus rapproches (le serveur impose deja
-- GameConfig.Flight.Cooldown apres un atterrissage). Clavier / manette : InputBegan ne se repete pas tout seul.
DeviceProfile.DEBOUNCE = { Pc = 0.12, Touch = 0.35, Pad = 0.12 }

-- Reglages graphiques par niveau de qualite (lus par SceneryClient, BiomeLighting, AnimalAnimator, LaunchCannon).
-- Scenery = cle de Scenery.Budgets (Low : 180 pieces, High : 600) ; AnimMaxFull = AnimLod.MaxFullMobile / Desktop.
DeviceProfile.QUALITY = {
	Low = {
		Scenery = "Low",
		AnimMaxFull = 6, -- fluidite (C) : AnimLod.MaxFullMobile 8 -> 6
		Particles = 0.4, -- debit des emetteurs x0,4 (= IslandFx.Budgets.Low.RateScale)
		SoftShadows = false, -- ShadowSoftness 0 (LightingProfiles.forQuality)
		Bloom = false,
		SunRays = false,
		Clouds = false,
		GrassSway = false, -- graphismes 2 : herbes immobiles (aucune mise a jour de CFrame)
		Birds = false, -- graphismes 2 : pas d'oiseaux en vol (Scenery.Budgets.Low.Birds = 0)
	},
	High = {
		Scenery = "High",
		AnimMaxFull = 14, -- fluidite (C) : AnimLod.MaxFullDesktop 16 -> 14
		Particles = 1,
		SoftShadows = true,
		Bloom = true,
		SunRays = true,
		Clouds = true,
		GrassSway = true,
		Birds = true,
	},
}

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Support d'entree d'apres le dernier type d'entree (Enum.UserInputType ou son nom) ; nil si inconnu (Focus, None...).
function DeviceProfile.inputFromLast(last: any): string?
	if last == nil then
		return nil
	end
	local name = tostring(last)
	if name:find("Touch") then
		return "Touch"
	end
	if name:find("Gamepad") then
		return "Pad"
	end
	if name:find("Keyboard") or name:find("Mouse") then
		return "Pc"
	end
	return nil
end

-- Support par defaut d'apres les capacites : tactile sans clavier = Touch ; manette sans clavier ni tactile, ou TV = Pad.
function DeviceProfile.inputFromCaps(caps: any): string
	caps = type(caps) == "table" and caps or {}
	if caps.TenFoot == true then
		return "Pad"
	end
	if caps.Touch == true and caps.Keyboard ~= true then
		return "Touch"
	end
	if caps.Gamepad == true and caps.Keyboard ~= true then
		return "Pad"
	end
	return "Pc"
end

-- Support utilise EN CE MOMENT : dernier type d'entree, sinon capacites.
function DeviceProfile.inputKind(last: any, caps: any): string
	return DeviceProfile.inputFromLast(last) or DeviceProfile.inputFromCaps(caps)
end

-- Support valide (texte recu du client) : « Pc » | « Touch » | « Pad », sinon « Pc » (aucune tolerance en plus).
function DeviceProfile.sanitizeInput(kind: any): string
	if kind == "Touch" or kind == "Pad" then
		return kind
	end
	return "Pc"
end

-- Multiplicateur de visee du plongeon pour un support (borne [1, AIM_MAX]).
function DeviceProfile.aimMult(kind: any): number
	local m = DeviceProfile.AIM[DeviceProfile.sanitizeInput(kind)] or 1
	return math.clamp(m, 1, DeviceProfile.AIM_MAX)
end

-- Mobile (qualite basse) : ecran tactile sans clavier (meme regle que Scenery.isMobile).
function DeviceProfile.isMobile(caps: any): boolean
	return type(caps) == "table" and caps.Touch == true and caps.Keyboard ~= true
end

-- caps = { Touch, Keyboard, Gamepad, TenFoot (GuiService:IsTenFootInterface), ViewW, ViewH, InsetTop, Last }.
-- Retour : { Class, Form ("Phone"|"Tablet"|"Desktop"|"TV"), Orientation ("Portrait"|"Landscape"), Input, Mobile,
--            Quality ("Low"|"High"), Settings (QUALITY[Quality]), SafeMargin (part par bord), MinText, MinTarget,
--            AimMult, Debounce, ViewW, ViewH, InsetTop }.
function DeviceProfile.classify(caps: any)
	caps = type(caps) == "table" and caps or {}
	local w = finite(caps.ViewW, 1280)
	local h = finite(caps.ViewH, 720)
	if w < 100 or h < 100 then
		w, h = 1280, 720
	end
	local portrait = w < h
	local mobile = DeviceProfile.isMobile(caps)
	local class, form
	if caps.TenFoot == true then
		class, form = "Console", "TV"
	elseif mobile then
		if math.min(w, h) < DeviceProfile.PHONE_MAX_SIDE then
			class, form = portrait and "PhonePortrait" or "PhoneLandscape", "Phone"
		else
			class, form = "Tablet", "Tablet"
		end
	elseif caps.Gamepad == true and caps.Keyboard ~= true and caps.Touch ~= true then
		class, form = "Console", "TV" -- manette seule, sans clavier ni tactile : console meme si TenFoot est illisible
	else
		class, form = "Desktop", "Desktop"
	end
	local input = DeviceProfile.inputKind(caps.Last, caps)
	local quality = (form == "Phone" or form == "Tablet") and "Low" or "High"
	return {
		Class = class,
		Form = form,
		Orientation = portrait and "Portrait" or "Landscape",
		Input = input,
		Mobile = mobile,
		Quality = quality,
		Settings = DeviceProfile.QUALITY[quality],
		SafeMargin = form == "TV" and DeviceProfile.TV_SAFE or 0,
		MinText = DeviceProfile.MIN_TEXT[form],
		MinTarget = DeviceProfile.MIN_TARGET[form],
		AimMult = DeviceProfile.aimMult(input),
		Debounce = DeviceProfile.DEBOUNCE[input],
		ViewW = w,
		ViewH = h,
		InsetTop = math.max(finite(caps.InsetTop, 0), 0),
	}
end

-- Insets de la zone sure, marge TV comprise : chaque bord recoit au moins SafeMargin x la dimension (jamais moins que
-- l'inset Roblox deja mesure). Copie ; l'entree n'est pas modifiee.
function DeviceProfile.safeInsets(insets: any, viewW: number, viewH: number, profile: any)
	insets = type(insets) == "table" and insets or {}
	local w, h = finite(viewW, 1280), finite(viewH, 720)
	local margin = type(profile) == "table" and finite(profile.SafeMargin, 0) or 0
	margin = math.clamp(margin, 0, 0.1)
	local mx, my = math.floor(w * margin), math.floor(h * margin)
	return {
		top = math.max(finite(insets.top, 0), my),
		left = math.max(finite(insets.left, 0), mx),
		right = math.max(finite(insets.right, 0), mx),
		bottom = math.max(finite(insets.bottom, 0), my),
	}
end

-- CONSIGNES PAR APPAREIL (une seule table ; Guide.HELP et les etapes du tutoriel restent la reference des courses).
-- Les commandes citees sont celles que Controls gere reellement.
DeviceProfile.TEXT = {
	Jump = { Pc = "Espace : sauter", Touch = "Glisse en haut ou SAUT : sauter", Pad = "A : sauter" },
	Steer = {
		Pc = "A / D ou flèches : esquiver",
		Touch = "Glisse à gauche / droite",
		Pad = "Stick ou croix : esquiver",
	},
	Dive = {
		Pc = "Espace en l’air : plonger",
		Touch = "Touche en l’air : plonger",
		Pad = "X en l’air : plonger",
	},
	Target = {
		Pc = "CIBLE : ESPACE POUR PLONGER",
		Touch = "CIBLE : TOUCHE POUR PLONGER",
		Pad = "CIBLE : X POUR PLONGER",
	},
	Pause = { Pc = "P : pause", Touch = "II : pause", Pad = "Menu : pause" },
	Resume = { Pc = "P ou Entrée : reprendre", Touch = "Touche REPRENDRE", Pad = "A : reprendre" },
	Back = { Pc = "Échap : fermer", Touch = "Touche X pour fermer", Pad = "B : fermer" },
	GuideNav = { Pc = "Clique sur Suivant", Touch = "Touche Suivant", Pad = "A : suivant · B : passer" },
}

function DeviceProfile.text(key: string, kind: any): string?
	local entry = DeviceProfile.TEXT[key]
	if entry == nil then
		return nil
	end
	return entry[DeviceProfile.sanitizeInput(kind)] or entry.Pc
end

-- Lecture des services Roblox (tout est protege : un service absent donne un profil de PC 1280x720).
-- uis = UserInputService, gs = GuiService, camera = workspace.CurrentCamera (facultatifs).
function DeviceProfile.capsFrom(uis: any, gs: any, camera: any)
	local caps = {}
	if uis then
		pcall(function()
			caps.Touch = uis.TouchEnabled == true
			caps.Keyboard = uis.KeyboardEnabled == true
			caps.Gamepad = uis.GamepadEnabled == true
		end)
		pcall(function()
			caps.Last = uis:GetLastInputType()
		end)
	end
	if gs then
		pcall(function()
			caps.TenFoot = gs:IsTenFootInterface() == true
		end)
		pcall(function()
			local topLeft = gs:GetGuiInset()
			caps.InsetTop = topLeft.Y
		end)
	end
	if camera then
		pcall(function()
			local vs = camera.ViewportSize
			caps.ViewW, caps.ViewH = vs.X, vs.Y
		end)
	end
	return caps
end

function DeviceProfile.fromServices(uis: any, gs: any, camera: any)
	return DeviceProfile.classify(DeviceProfile.capsFrom(uis, gs, camera))
end

return DeviceProfile
