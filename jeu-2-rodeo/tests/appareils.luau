-- Tests Lune : parite par appareil (DeviceProfile, selecteur unique). Telephone portrait / paysage, tablette, PC
-- clavier-souris, manette (PC et console). Verifie : classification, consignes par appareil, tolerance de visee BORNEE,
-- parite des regles (aucune regle de jeu ne lit DeviceProfile), mise en page sans debordement sur 6 ecrans, camera par
-- orientation, qualite graphique par appareil, cablage des sources (pause clavier / manette, PadNav, bascule d'appareil).
-- Calcul pur et lecture de sources : le rendu reel, une vraie manette et un vrai telephone ne sont PAS vus ici.
local fs = require("@lune/fs")
local process = require("@lune/process")
local DeviceProfile = require("../src/ReplicatedStorage/WildRush/DeviceProfile")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Guide = require("../src/ReplicatedStorage/WildRush/Guide")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local LightingProfiles = require("../src/ReplicatedStorage/WildRush/LightingProfiles")
local IslandFx = require("../src/ReplicatedStorage/WildRush/IslandFx")
local AnimLod = require("../src/ReplicatedStorage/WildRush/AnimLod")
local TouchGesture = require("../src/ReplicatedStorage/WildRush/TouchGesture")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function read(path)
	local ok, src = pcall(fs.readFile, path)
	return ok and src or ""
end

-- 1. CLASSIFICATION (9 appareils simules) ---------------------------------------------------------------------------------
local DEVICES = {
	{
		"Android 360x640",
		{ Touch = true, ViewW = 360, ViewH = 640, Last = "Enum.UserInputType.Touch" },
		"PhonePortrait",
		"Touch",
		"Low",
	},
	{
		"iPhone 390x844",
		{ Touch = true, ViewW = 390, ViewH = 844, Last = "Enum.UserInputType.Touch" },
		"PhonePortrait",
		"Touch",
		"Low",
	},
	{
		"iPhone couche 844x390",
		{ Touch = true, ViewW = 844, ViewH = 390, Last = "Enum.UserInputType.Touch" },
		"PhoneLandscape",
		"Touch",
		"Low",
	},
	{ "iPad 768x1024", { Touch = true, ViewW = 768, ViewH = 1024 }, "Tablet", "Touch", "Low" },
	{ "iPad couche 1180x820", { Touch = true, ViewW = 1180, ViewH = 820 }, "Tablet", "Touch", "Low" },
	{
		"PC 1920x1080",
		{ Keyboard = true, ViewW = 1920, ViewH = 1080, Last = "Enum.UserInputType.MouseMovement" },
		"Desktop",
		"Pc",
		"High",
	},
	{
		"PC + manette 1920x1080",
		{ Keyboard = true, Gamepad = true, ViewW = 1920, ViewH = 1080, Last = "Enum.UserInputType.Gamepad1" },
		"Desktop",
		"Pad",
		"High",
	},
	{
		"Console TV 1920x1080",
		{ Gamepad = true, TenFoot = true, ViewW = 1920, ViewH = 1080, Last = "Enum.UserInputType.Gamepad1" },
		"Console",
		"Pad",
		"High",
	},
	{
		"Portable tactile + clavier (dernier toucher)",
		{ Touch = true, Keyboard = true, ViewW = 1366, ViewH = 768, Last = "Enum.UserInputType.Touch" },
		"Desktop",
		"Touch",
		"High",
	},
}
for _, d in ipairs(DEVICES) do
	local name, caps, class, input, quality = d[1], d[2], d[3], d[4], d[5]
	local p = DeviceProfile.classify(caps)
	check(name .. " : classe " .. class .. " (lu " .. tostring(p.Class) .. ")", p.Class == class)
	check(name .. " : support " .. input .. " (lu " .. tostring(p.Input) .. ")", p.Input == input)
	check(name .. " : qualite " .. quality, p.Quality == quality and p.Settings == DeviceProfile.QUALITY[quality])
	check(name .. " : marge TV seulement sur console", (p.SafeMargin > 0) == (p.Class == "Console"))
	check(name .. " : orientation", p.Orientation == ((caps.ViewW < caps.ViewH) and "Portrait" or "Landscape"))
	check(
		name .. " : Mobile = tactile sans clavier (= Scenery.isMobile)",
		p.Mobile == Scenery.isMobile(caps.Touch, caps.Keyboard)
	)
end
-- manette seule, TenFoot illisible : console quand meme
check("manette seule sans TenFoot = Console", DeviceProfile.classify({ Gamepad = true }).Class == "Console")
-- entrees inconnues ou absentes : profil PC sur, jamais d'erreur
local junk = DeviceProfile.classify({ ViewW = 0 / 0, ViewH = math.huge, Last = "Enum.UserInputType.Focus" })
check("caps invalides : profil PC 1280x720", junk.Class == "Desktop" and junk.ViewW == 1280 and junk.Input == "Pc")
check("caps nil : pas d'erreur", DeviceProfile.classify(nil).Class == "Desktop")
-- dernier type d'entree
check("Last Touch", DeviceProfile.inputFromLast("Enum.UserInputType.Touch") == "Touch")
check("Last Gamepad3", DeviceProfile.inputFromLast("Enum.UserInputType.Gamepad3") == "Pad")
check("Last MouseButton1", DeviceProfile.inputFromLast("Enum.UserInputType.MouseButton1") == "Pc")
check("Last Keyboard", DeviceProfile.inputFromLast("Enum.UserInputType.Keyboard") == "Pc")
check("Last Focus = inconnu", DeviceProfile.inputFromLast("Enum.UserInputType.Focus") == nil)
check(
	"bascule dynamique : un PC passe a la manette puis revient au clavier",
	DeviceProfile.inputKind("Enum.UserInputType.Gamepad1", { Keyboard = true }) == "Pad"
		and DeviceProfile.inputKind("Enum.UserInputType.Keyboard", { Keyboard = true }) == "Pc"
)
-- lecture des services (faux objets) : un service qui leve ne casse rien
local fakeUis = {
	TouchEnabled = true,
	KeyboardEnabled = false,
	GamepadEnabled = false,
	GetLastInputType = function()
		return "Enum.UserInputType.Touch"
	end,
}
local fakeGs = {
	IsTenFootInterface = function()
		return false
	end,
	GetGuiInset = function()
		return { X = 0, Y = 58 }
	end,
}
local fakeCam = { ViewportSize = { X = 390, Y = 844 } }
local fp = DeviceProfile.fromServices(fakeUis, fakeGs, fakeCam)
check("fromServices : iPhone portrait lu des services", fp.Class == "PhonePortrait" and fp.InsetTop == 58)
local brokenUis = setmetatable({}, {
	__index = function()
		error("service indisponible")
	end,
})
check(
	"fromServices : services qui levent = profil PC",
	DeviceProfile.fromServices(brokenUis, nil, nil).Class == "Desktop"
)

-- 2. CONSIGNES PAR APPAREIL -----------------------------------------------------------------------------------------------
local WORD = {
	Pc = { "Espace", "P", "Échap", "A / D", "Clique" },
	Touch = { "Touche", "TOUCHE", "Glisse", "II" },
	Pad = { "A", "B", "X", "Stick", "Menu" },
}
for key, entry in pairs(DeviceProfile.TEXT) do
	for _, kind in ipairs(DeviceProfile.KINDS) do
		local t = DeviceProfile.text(key, kind)
		check(
			key .. "/" .. kind .. " : texte present et court (<= 40)",
			type(t) == "string" and #t > 0 and utf8.len(t) <= 40
		)
		local found = false
		for _, w in ipairs(WORD[kind]) do
			if t and t:find(w, 1, true) then
				found = true
			end
		end
		check(key .. "/" .. kind .. " : nomme une commande de cet appareil (" .. tostring(t) .. ")", found)
	end
	check(
		key .. " : trois textes differents",
		entry.Pc ~= entry.Touch and entry.Touch ~= entry.Pad and entry.Pc ~= entry.Pad
	)
	check(key .. " : le texte tactile ne cite jamais une touche clavier", not (entry.Touch:find("Espace", 1, true)))
end
check("texte inconnu = nil", DeviceProfile.text("Inexistant", "Pc") == nil)
check("support inconnu = texte PC", DeviceProfile.text("Jump", "Wii") == DeviceProfile.TEXT.Jump.Pc)
-- coherence avec l'aide de course et le tutoriel (Guide.HELP, etapes)
check("HELP Pc : Espace", Guide.HELP.Pc:find("Espace", 1, true) ~= nil)
check(
	"HELP Touch : Glisse, jamais Espace",
	Guide.HELP.Touch:find("Glisse", 1, true) ~= nil and not Guide.HELP.Touch:find("Espace", 1, true)
)
check("HELP Pad : A et X", Guide.HELP.Pad:find("A :", 1, true) ~= nil and Guide.HELP.Pad:find("X", 1, true) ~= nil)
for _, step in ipairs(Guide.STEPS) do
	if step.Text then
		local pc, touch, pad = Guide.text(step, "Pc"), Guide.text(step, "Touch"), Guide.text(step, "Pad")
		check("tutoriel " .. step.Id .. " : trois textes", pc ~= touch and touch ~= pad)
		check(
			"tutoriel " .. step.Id .. " : tactile sans touche clavier",
			not touch:find("Espace", 1, true) and not touch:find("A / D", 1, true)
		)
		check("tutoriel " .. step.Id .. " : manette sans Espace", not pad:find("Espace", 1, true))
	end
end
-- le plongeon cite par le texte de manette (X) est bien gere par Controls ; le saut Pad (A) aussi
local controls = read("src/StarterPlayer/StarterPlayerScripts/Controls.lua")
check("Controls : X manette = plongeon (lasso)", controls:find("K.ButtonX", 1, true) ~= nil)
check(
	"Controls : A / R2 manette = saut",
	controls:find("K.ButtonA", 1, true) ~= nil and controls:find("K.ButtonR2", 1, true) ~= nil
)
-- retour v122 : bouton SAUT tactile separe de la zone de deplacement
check("Controls : bouton SAUT tactile construit", controls:find("function Controls:BuildJumpButton", 1, true) ~= nil)
check(
	"Controls : bouton SAUT visible seulement en course sur appareil tactile",
	controls:find('self:Active() and Controls.inputKind() == "Touch"', 1, true) ~= nil
)
check(
	"Controls : bouton SAUT = saut en selle, plongeon en l'air",
	controls:find("self:SetHold(true) -- plongeon", 1, true) ~= nil and controls:find("self:Jump()", 1, true) ~= nil
)
check("Controls : P = pause", controls:find("K.P then", 1, true) ~= nil)
check("Controls : menu Roblox ouvert = pause", controls:find("MenuOpened", 1, true) ~= nil)
check(
	"Controls : bascule d'appareil -> serveur",
	controls:find("LastInputTypeChanged", 1, true) ~= nil and controls:find('FireServer("Input"', 1, true) ~= nil
)
check(
	"Controls : support lu par DeviceProfile (plus de test disperse)",
	controls:find("DeviceProfile.inputKind", 1, true) ~= nil and not controls:find('name:find("Gamepad")', 1, true)
)
local tutorial = read("src/StarterPlayer/StarterPlayerScripts/TutorialUI.lua")
check(
	"TutorialUI : support lu par DeviceProfile",
	tutorial:find("DeviceProfile.inputKind", 1, true) ~= nil and not tutorial:find('name:find("Gamepad")', 1, true)
)
check("TutorialUI : bulle reecrite si l'appareil change", tutorial:find("LastInputTypeChanged", 1, true) ~= nil)
local client = read("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
check(
	"client : consigne de cible par appareil (plus de « TOUCHE » en dur)",
	not client:find('"CIBLE : TOUCHE POUR PLONGER"', 1, true) and client:find('Controls.text("Target"', 1, true) ~= nil
)
check("client : aide reecrite si l'appareil change", client:find("LastInputTypeChanged", 1, true) ~= nil)
check("client : PadNav couvre la pause (A = REPRENDRE)", client:find('return "pause", pauseUI.Resume', 1, true) ~= nil)
check(
	"client : PadNav couvre l'accueil des menus (A = Suivant)",
	client:find('return "guide", hubState.guide.next', 1, true) ~= nil
)
check("client : B pendant la pause = reprise", client:find('context == "pause"', 1, true) ~= nil)
local pause = read("src/StarterPlayer/StarterPlayerScripts/PauseUI.lua")
check("PauseUI : consigne de reprise par appareil", pause:find('DeviceProfile.text("Resume"', 1, true) ~= nil)

-- 3. TOLERANCE DE VISEE BORNEE --------------------------------------------------------------------------------------------
check("AIM_MAX = Flight.AIM_MULT_MAX", DeviceProfile.AIM_MAX == Flight.AIM_MULT_MAX)
check("AIM_MAX raisonnable (<= 1,2)", DeviceProfile.AIM_MAX > 1 and DeviceProfile.AIM_MAX <= 1.2)
for _, kind in ipairs(DeviceProfile.KINDS) do
	local m = DeviceProfile.aimMult(kind)
	check("visee " .. kind .. " dans [1, AIM_MAX]", m >= 1 and m <= DeviceProfile.AIM_MAX)
end
check("visee clavier = 1 (reference)", DeviceProfile.aimMult("Pc") == 1)
check(
	"tactile >= manette >= clavier",
	DeviceProfile.aimMult("Touch") >= DeviceProfile.aimMult("Pad") and DeviceProfile.aimMult("Pad") >= 1
)
for _, bad in ipairs({ "Hack", 42, {}, true }) do
	check(
		"support forge (" .. tostring(bad) .. ") = aucune tolerance en plus",
		DeviceProfile.aimMult(bad) == 1 and DeviceProfile.sanitizeInput(bad) == "Pc"
	)
end
check("support nil = aucune tolerance en plus", DeviceProfile.aimMult(nil) == 1)
local start = { X = 0, Z = 0, Y = 6, Speed = 38, LateralVel = 0, Distance = 800 }
local pc = Flight.new(start, GameConfig, { AimMult = 1 })
local touch = Flight.new(start, GameConfig, { AimMult = DeviceProfile.aimMult("Touch") })
local forged = Flight.new(start, GameConfig, { AimMult = 50 })
local nan = Flight.new(start, GameConfig, { AimMult = 0 / 0 })
check("tactile : portee du plongeon x1,15", math.abs(touch.DiveRange / pc.DiveRange - 1.15) < 1e-6)
check("AimMult force (50) borne a AIM_MULT_MAX", math.abs(forged.DiveRange / pc.DiveRange - Flight.AIM_MULT_MAX) < 1e-6)
check("AimMult NaN = 1", nan.DiveRange == pc.DiveRange)
check(
	"PARITE : zone d'atterrissage (regle de mort) identique",
	touch.Radius == pc.Radius and forged.Radius == pc.Radius
)
check(
	"PARITE : duree, hauteur et vitesse du saut identiques",
	touch.Duration == pc.Duration and touch.Peak == pc.Peak and touch.Speed == pc.Speed
)
check(
	"difficulte conservee : la portee tactile retrecit avec la distance",
	Flight.new({ X = 0, Z = 0, Y = 6, Speed = 38, Distance = 3000 }, GameConfig, { AimMult = 1.15 }).DiveRange
		< touch.DiveRange
)
local maxed = Flight.new(start, GameConfig, { RangeMult = Flight.RANGE_MULT_MAX, AimMult = 1.15 })
local maxedPc = Flight.new(start, GameConfig, { RangeMult = Flight.RANGE_MULT_MAX })
check("cumul avec les avantages d'habitat plafonne a RANGE_MULT_MAX", maxed.DiveRange == maxedPc.DiveRange)
local mid = Flight.new(start, GameConfig, { RangeMult = 1.4, AimMult = 1.15 })
check(
	"cumul partiel : jamais au-dela de RANGE_MULT_MAX",
	mid.DiveRange <= Flight.diveRange(GameConfig, 800) * Flight.RANGE_MULT_MAX + 1e-9
)
-- jamais d'auto-capture : sans maintien (Held), un animal dans la portee du plongeon mais hors de la zone d'atterrissage
-- n'est jamais cible par la corde
do
	local f = Flight.new(start, GameConfig, { AimMult = 1.15 })
	-- a cote du couloir : toujours hors de la zone d'atterrissage (ecart lateral > Radius), mais dans la portee du plongeon
	-- (equilibrage v112 : DiveRange 16 -> 14, l'animal de test passe de (Radius + 3, -10) a (Radius + 1, -9) pour rester
	-- dans la portee tactile ; meme controle)
	local spec = { X = f.Radius + 1, Z = -9, Name = "Buffalo" }
	check("animal de test dans la portee tactile", math.sqrt(spec.X ^ 2 + 81) <= f.DiveRange)
	local ropes = 0
	for _ = 1, 30 do
		for _, e in ipairs(Flight.step(f, 0.02, { Dir = 0, Held = false, Specs = { spec }, Animals = {} }, GameConfig)) do
			if e.type == "Rope" then
				ropes += 1
			end
		end
	end
	check(
		"aucune corde sans geste (Held = false) sur un animal hors zone d'atterrissage",
		ropes == 0 and f.Target == nil
	)
end
-- controle positif : le meme animal est bien atteint AVEC le geste (le test ci-dessus n'est pas vide)
do
	local f = Flight.new(start, GameConfig, { AimMult = 1.15 })
	local spec = { X = f.Radius + 1, Z = -9, Name = "Buffalo" }
	local ropes = 0
	for _ = 1, 30 do
		for _, e in ipairs(Flight.step(f, 0.02, { Dir = 0, Held = true, Specs = { spec }, Animals = {} }, GameConfig)) do
			if e.type == "Rope" then
				ropes += 1
			end
		end
	end
	check("controle : avec le geste (Held), la corde part vers ce meme animal", ropes >= 1)
end
-- anti-rebond
for _, kind in ipairs(DeviceProfile.KINDS) do
	local d = DeviceProfile.DEBOUNCE[kind]
	check("anti-rebond " .. kind .. " dans [0,1 ; 0,5] s", type(d) == "number" and d >= 0.1 and d <= 0.5)
end
check(
	"Controls : repetition du saut au glisser = DEBOUNCE.Touch",
	controls:find("DeviceProfile.DEBOUNCE.Touch", 1, true) ~= nil
)
check(
	"tactile : un pouce immobile ne saute jamais",
	TouchGesture.classify(0, 0) == nil and TouchGesture.holdTime("Touch", false) == math.huge
)
check("tactile : seuil de saut au glisser >= 44 px (pas de geste ambigu)", TouchGesture.Config.SwipeUp >= 44)

-- 4. PARITE DES REGLES : aucune regle de jeu ne lit DeviceProfile ----------------------------------------------------------
local RULE_FILES = {
	"Rules",
	"GameConfig",
	"Flight",
	"Spawner",
	"Segments",
	"PauseRules",
	"Missions",
	"MissionCycle",
	"LevelRewards",
	"ProgressionTables",
	"AngerProfiles",
	"LionBoss",
	"PerkRuntime",
	"HabitatPerks",
	"TutorialCourse",
	"Purchases",
}
for _, name in ipairs(RULE_FILES) do
	local src = read("src/ReplicatedStorage/WildRush/" .. name .. ".lua")
	check(
		name .. " : ne lit ni DeviceProfile ni le support d’entree",
		src ~= ""
			and not src:find("DeviceProfile", 1, true)
			and not src:find("WRInput", 1, true)
			and not src:find("TouchEnabled", 1, true)
	)
end
for _, path in ipairs({
	"src/ServerScriptService/Services/Track.lua",
	"src/ServerScriptService/Services/Progress.lua",
	"src/ServerScriptService/Services/DataService.lua",
}) do
	local src = read(path)
	check(
		path .. " : ne lit pas DeviceProfile",
		src ~= "" and not src:find("DeviceProfile", 1, true) and not src:find("WRInput", 1, true)
	)
end
local server = read("src/ServerScriptService/WildRushServer.server.lua")
do
	local uses = {}
	for call in server:gmatch("DeviceProfile%.([%w_]+)") do
		uses[call] = true
	end
	local allowed = { aimMult = true, sanitizeInput = true }
	local extra = {}
	for k in pairs(uses) do
		if not allowed[k] then
			table.insert(extra, k)
		end
	end
	check(
		"serveur : DeviceProfile utilise SEULEMENT pour la visee (" .. table.concat(extra, ",") .. ")",
		#extra == 0 and uses.aimMult == true
	)
	local n = 0
	for _ in server:gmatch("WRInput") do
		n += 1
	end
	check("serveur : WRInput lu une fois (AimMult) et ecrit une fois (action Input)", n == 2)
	check(
		"serveur : AimMult passe a Flight.new (portee du plongeon)",
		server:find("o.AimMult = DeviceProfile.aimMult", 1, true) ~= nil
	)
	check(
		"serveur : aucune lecture des capacites d'appareil",
		not server:find("TouchEnabled", 1, true) and not server:find("GamepadEnabled", 1, true)
	)
end
local flightSrc = read("src/ReplicatedStorage/WildRush/Flight.lua")
check(
	"Flight : AimMult n'agrandit pas Radius",
	flightSrc:find("Radius = Flight.radius(start.Distance or 0, cfg) * rangeMult", 1, true) ~= nil
)

-- 5. MISE EN PAGE SANS DEBORDEMENT (6 ecrans) ------------------------------------------------------------------------------
local SCREENS = {
	{ "360x640", { Touch = true, ViewW = 360, ViewH = 640 }, { top = 58, left = 0, right = 0, bottom = 0 } },
	{ "390x844", { Touch = true, ViewW = 390, ViewH = 844 }, { top = 58, left = 0, right = 0, bottom = 20 } },
	{ "844x390", { Touch = true, ViewW = 844, ViewH = 390 }, { top = 58, left = 44, right = 44, bottom = 20 } },
	{ "768x1024", { Touch = true, ViewW = 768, ViewH = 1024 }, { top = 58, left = 0, right = 0, bottom = 20 } },
	{ "1920x1080", { Keyboard = true, ViewW = 1920, ViewH = 1080 }, { top = 58, left = 0, right = 0, bottom = 0 } },
	{
		"1920x1080 manette (console)",
		{ Gamepad = true, TenFoot = true, ViewW = 1920, ViewH = 1080 },
		{ top = 58, left = 0, right = 0, bottom = 0 },
	},
}
local function inside(r, w, h, ins)
	return r.x >= (ins.left or 0) - 0.5
		and r.y >= 0
		and r.x + r.w <= w - (ins.right or 0) + 0.5
		and r.y + r.h <= h - (ins.bottom or 0) + 0.5
end
for _, sc in ipairs(SCREENS) do
	local name, caps, base = sc[1], sc[2], sc[3]
	local p = DeviceProfile.classify(caps)
	local w, h = p.ViewW, p.ViewH
	local ins = DeviceProfile.safeInsets(base, w, h, p)
	check(
		name .. " : insets jamais reduits",
		ins.top >= base.top and ins.left >= base.left and ins.bottom >= base.bottom
	)
	if p.Class == "Console" then
		check(
			name .. " : marge TV 5 % par bord",
			ins.left >= math.floor(w * 0.05) and ins.top >= math.floor(h * 0.05) and ins.bottom >= math.floor(h * 0.05)
		)
	else
		check(
			name .. " : hors console, insets Roblox inchanges",
			ins.left == base.left and ins.bottom == base.bottom and ins.top == base.top
		)
	end
	-- HUD de course
	local L = HudLayout.compute(w, h, ins)
	for _, key in ipairs({
		"Distance",
		"Coins",
		"Pause",
		"CoinsTop",
		"CoinsGain",
		"Objective",
		"Anger",
		"Photo",
		"Message",
		"Animal",
	}) do
		check(
			name .. " : HUD " .. key .. " dans l'ecran et la zone sure",
			inside(L[key], w, h, ins) and L[key].y >= ins.top
		)
	end
	check(
		name .. " : pause >= cible minimale (" .. p.MinTarget .. ")",
		L.Pause.w >= math.max(p.MinTarget, HudLayout.MinTouch) and L.Pause.h >= HudLayout.MinTouch
	)
	check(
		name .. " : textes HUD >= minimum de l’appareil (" .. p.MinText .. ")",
		L.SmallSize >= p.MinText and L.DistanceSize >= p.MinText
	)
	check(name .. " : distance et total de pieces sans chevauchement", not HudLayout.overlaps(L.Distance, L.CoinsTop))
	local skip = HudLayout.skip(L)
	check(name .. " : PASSER dans l’ecran", inside(skip, w, h, ins))
	-- bateau
	local H = HudLayout.hub(w, h, ins, { touch = false })
	for id, r in pairs(H.Buttons) do
		check(name .. " : bouton du bateau " .. id .. " dans la zone sure", inside(r, w, h, ins) and r.y >= ins.top)
	end
	check(name .. " : icones du bateau >= 44 px", H.IconSize >= HudLayout.MinTouch)
	for _, key in ipairs({ "Play", "MountPicker", "BossLine", "Help", "Coins", "CoinsPlus" }) do
		check(name .. " : bateau " .. key .. " dans la zone sure", inside(H[key], w, h, ins))
	end
	check(name .. " : JOUER >= cible minimale", H.Play.h >= math.max(p.MinTarget, 44))
	check(name .. " : JOUER ne touche pas la colonne", not HudLayout.overlaps(H.Play, H.Column))
	-- panneau central (missions, boutique, album, fin de course)
	for _, opts in ipairs({
		{ frac = 0.62, maxW = 760, maxH = 640 },
		{ frac = 0.96, maxW = 980, maxH = 640, minH = 300 },
	}) do
		local P = HudLayout.panel(w, h, ins, opts)
		check(name .. " : panneau dans la zone sure", P.y >= ins.top and inside(P, w, h, ins))
		check(
			name .. " : croix et boutons >= cible minimale",
			P.Close.w >= math.max(p.MinTarget, 44) and P.ButtonH >= math.max(p.MinTarget, 44)
		)
		check(
			name .. " : texte des panneaux >= minimum de l’appareil",
			P.BodySize >= p.MinText and P.TitleSize >= p.MinText
		)
		check(name .. " : croix dans le panneau", P.Close.x + P.Close.w <= P.w and P.Close.x >= 0)
	end
	-- feuille du bas (zoo)
	local S = HudLayout.bottomSheet(w, h, ins, 0.5)
	check(
		name .. " : feuille du zoo dans l’ecran, sous la barre",
		S.y >= ins.top and S.x >= 0 and S.x + S.w <= w and S.y + S.h <= h
	)
	-- bulle du tutoriel
	local b = Guide.bubbleBox(w, h, 40)
	check(name .. " : bulle du tutoriel jamais plus large que l’ecran", b.w <= w and b.textSize >= 14)
	-- camera par orientation
	local rig = CameraRig.rig(w, h)
	check(name .. " : camera " .. p.Orientation, rig.Portrait == (p.Orientation == "Portrait"))
	check(name .. " : camera, sol visible devant >= MinSeeAhead", rig.SeeAhead >= CameraRig.Profile.MinSeeAhead - 0.5)
end
check(
	"profils camera portrait et paysage separes",
	CameraRig.Profile.Fov ~= nil
		and CameraRig.Profile.LandscapeFov ~= nil
		and CameraRig.Profile.PitchDeg ~= nil
		and CameraRig.Profile.LandscapePitchDeg ~= nil
)
local uikit = read("src/StarterPlayer/StarterPlayerScripts/UiKit.lua")
check(
	"UiKit.insets applique la marge TV (une seule lecture pour HUD et panneaux)",
	uikit:find("DeviceProfile.safeInsets", 1, true) ~= nil
)
check(
	"client : aide des commandes au-dessus de la zone sure du bas",
	client:find("readInsets().bottom", 1, true) ~= nil
)

-- 6. QUALITE PAR APPAREIL -------------------------------------------------------------------------------------------------
local low, high = DeviceProfile.QUALITY.Low, DeviceProfile.QUALITY.High
check("qualite basse = budget Scenery Low (180 pieces)", Scenery.Budgets[low.Scenery].Parts == 180)
check("qualite haute = budget Scenery High (600 pieces)", Scenery.Budgets[high.Scenery].Parts == 600)
check(
	"particules mobiles = IslandFx Low RateScale",
	low.Particles == IslandFx.Budgets.Low.RateScale and high.Particles == IslandFx.Budgets.High.RateScale
)
check(
	"rigs animes : mobile = AnimLod.MaxFullMobile, PC = MaxFullDesktop",
	low.AnimMaxFull == AnimLod.MaxFullMobile and high.AnimMaxFull == AnimLod.MaxFullDesktop
)
check("ombres douces coupees sur mobile, gardees sur PC", not low.SoftShadows and high.SoftShadows)
local zone = next(LightingProfiles.Zones)
local lp = LightingProfiles.Zones[zone]
check(
	"LightingProfiles.forQuality mobile : ShadowSoftness 0",
	LightingProfiles.forQuality(lp, true).ShadowSoftness == 0
)
check(
	"LightingProfiles.forQuality PC : ombres douces inchangees",
	LightingProfiles.forQuality(lp, false).ShadowSoftness == lp.ShadowSoftness
)
check("mobile : ni Bloom, ni SunRays, ni nuages", not low.Bloom and not low.SunRays and not low.Clouds)
for _, path in ipairs({ "SceneryClient", "BiomeLighting", "AnimalAnimator", "LaunchCannon" }) do
	local src = read("src/StarterPlayer/StarterPlayerScripts/" .. path .. ".lua")
	check(
		path .. " : qualite lue par DeviceProfile (selecteur unique)",
		src:find("DeviceProfile.fromServices", 1, true) ~= nil
	)
	check(path .. " : plus de test TouchEnabled disperse", not src:find("TouchEnabled", 1, true))
end
for _, t in ipairs({ true, false }) do
	for _, k in ipairs({ true, false }) do
		check(
			"isMobile identique (" .. tostring(t) .. "," .. tostring(k) .. ")",
			DeviceProfile.isMobile({ Touch = t, Keyboard = k }) == Scenery.isMobile(t, k)
		)
	end
end

print(string.format("appareils : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
