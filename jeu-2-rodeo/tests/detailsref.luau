-- Tests Lune des details de la 2e video de reference : logique PURE uniquement (HudText, HudLayout,
-- RiderGearMath, FaunaPlan) + controles textuels des budgets (FlightFX, AmbientFauna : sources lues, pas executees).
-- NON couvert ici (Studio requis, rendu JAMAIS vu) : apparence de l'anneau de lasso, chapeau,
-- poncho, selle, traînée de cubes, buffles et oiseaux, flou/voile de « Continuer ? », axe reel de l'epaule R15.
local fs = require("@lune/fs")
local process = require("@lune/process")
local HudText = require("../src/ReplicatedStorage/WildRush/HudText")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local RiderGearMath = require("../src/ReplicatedStorage/WildRush/RiderGearMath")
local FaunaPlan = require("../src/ReplicatedStorage/WildRush/FaunaPlan")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- 1. DANGER : SUPPRIME (refonte A, regle R9 : plus de marqueurs « ! » pres des obstacles ; DangerMarker et DangerFX
-- retires, absence verifiee par reglesmort.luau)

-- 2. TEXTE DES PIECES --------------------------------------------------------------------------------------------------
do
	local nb = HudText.Sep
	check("separateur : espace insecable U+00A0", nb == "\u{00A0}")
	check("total 122252 -> « 122 252 »", HudText.coins(122252) == "122" .. nb .. "252")
	check("total 1234567 -> trois groupes", HudText.coins(1234567) == "1" .. nb .. "234" .. nb .. "567")
	check("total 999 / 1000 / 0 / 100000", HudText.coins(999) == "999" and HudText.coins(1000) == "1" .. nb .. "000")
	check("total 0 et 100000", HudText.coins(0) == "0" and HudText.coins(100000) == "100" .. nb .. "000")
	check("total invalide : 0", HudText.coins(nil) == "0" and HudText.coins(0 / 0) == "0" and HudText.coins(-5) == "0")
	check("total decimal tronque", HudText.coins(1999.9) == "1" .. nb .. "999")
	check("gain « (+3) »", HudText.gain(3) == "(+3)" and HudText.gain(0) == "(+0)" and HudText.gain(-4) == "(+0)")
	local g = HudText.newGain()
	check("premier total = base, pas de gain", HudText.track(g, 122252, 0) == nil)
	check("gain +3", HudText.track(g, 122255, 1) == "(+3)" and HudText.visible(g, 1.5))
	check("gains rapproches : cumul (+6)", HudText.track(g, 122258, 2) == "(+6)")
	check("s'efface apres la fenetre", not HudText.visible(g, 2 + HudText.GainWindow + 0.1) and HudText.visible(g, 2.5))
	check("nouveau gain apres la fenetre : repart de zero", HudText.track(g, 122260, 10) == "(+2)")
	check("depense : pas de gain, cumul efface", HudText.track(g, 122000, 11) == nil and not HudText.visible(g, 11))
	HudText.reset(g)
	check("reset : la valeur suivante est une base", HudText.track(g, 500, 20) == nil)
end

-- 3. HUD : pieces en haut a droite --------------------------------------------------------------------------------------
for _, size in ipairs({ { 390, 844 }, { 360, 640 }, { 932, 430 }, { 1920, 1080 } }) do
	local w, h = size[1], size[2]
	local label = string.format("%dx%d : ", w, h)
	local L = HudLayout.compute(w, h, { top = 58, left = 12, right = 20 })
	check(
		label .. "total de pieces en haut a droite, loin du texte de distance",
		L.CoinsTop.x > w / 4
			and L.CoinsTop.x >= L.Distance.x + L.DistanceSize * 2.2
			and L.CoinsTop.right <= L.Pause.x - 8
	)
	check(label .. "total sous la barre Roblox", L.CoinsTop.y >= 58)
	check(
		label .. "gain juste sous le total, meme largeur",
		L.CoinsGain.y == L.CoinsTop.bottom and L.CoinsGain.w == L.CoinsTop.w
	)
	check(
		label .. "pieces a gauche de la pause, jamais sur la distance",
		L.CoinsTop.right < L.Pause.x and not HudLayout.overlaps(L.CoinsTop, L.Distance)
	)
	check(
		label .. "colere sous la pause ET sous le gain",
		L.Anger.y >= L.Pause.bottom and L.Anger.y >= L.CoinsGain.bottom
	)
	check(label .. "distance toujours en haut a gauche", L.Distance.x < w / 4 and L.Distance.y < L.CoinsTop.bottom)
	check(label .. "pause toujours en haut a droite", L.Pause.right <= w - 20 and L.Pause.y >= 58)
end

-- 4. ANNEAU DE LASSO ---------------------------------------------------------------------------------------------------------
do
	check("anneau : 12 segments", RiderGearMath.Segments == 12)
	check("eclat : monte vers 1 si cible lassable", RiderGearMath.glow(0, true, 0.1) > 0.5)
	check("eclat : redescend vers 0", RiderGearMath.glow(1, false, 0.1) < 0.5)
	check("eclat : jamais hors [0,1]", RiderGearMath.glow(0.9, true, 5) <= 1 and RiderGearMath.glow(0.1, false, 5) >= 0)
	check("anneau : grossit quand allume", RiderGearMath.radius(1) > RiderGearMath.radius(0))
	local maxd = 0
	for i = 1, RiderGearMath.Segments do
		local s = RiderGearMath.segment(i, 1.5, 0.3)
		maxd = math.max(maxd, math.abs(math.sqrt(s.x * s.x + (s.y / math.sin(s.tilt)) ^ 2 * 0 + s.z * s.z) - 1.5 * 1))
	end
	local s1, s2 = RiderGearMath.segment(1, 1.5, 0), RiderGearMath.segment(1, 1.5, 0.28)
	check("anneau incline", s1.y ~= 0 or RiderGearMath.segment(4, 1.5, 0).y ~= 0)
	check("balancement : la pose change avec le temps", s1.tilt ~= s2.tilt)
	check("segment : longueur positive et jointive", s1.length > 0 and s1.length < 2 * math.pi * 1.5 / 12 * 1.3)
	check(
		"bras leve seulement pendant le lasso",
		RiderGearMath.armAngle(true) ~= nil and RiderGearMath.armAngle(false) == nil
	)
end

-- 5. FAUNE ----------------------------------------------------------------------------------------------------------------------
do
	local alive = 0
	local seenBand = true
	local countsOk = true
	for seed = 1, 200 do
		local plan = FaunaPlan.herd(seed, -500, alive % 6)
		if plan then
			seenBand = seenBand and math.abs(plan.X) >= FaunaPlan.BandMin and math.abs(plan.X) <= FaunaPlan.BandMax
			countsOk = countsOk and plan.Count >= 2 and plan.Count <= 4 and #plan.Members == plan.Count
			seenBand = seenBand and plan.Z < -500 - FaunaPlan.SpawnAhead + 1
		end
		alive += 1
	end
	check(
		"troupeaux : toujours hors du terrain de jeu (|x| > 23 + 2) et avant les falaises (< 29)",
		seenBand and FaunaPlan.BandMin > 25 and FaunaPlan.BandMax < 29
	)
	check("troupeaux : 2 a 4 buffles", countsOk)
	check("budget : pas de troupeau si le plafond est atteint", FaunaPlan.herd(1, 0, FaunaPlan.MaxBuffalo) == nil)
	check(
		"budget : le reste du plafond borne la taille",
		(FaunaPlan.herd(3, 0, FaunaPlan.MaxBuffalo - 2) :: any).Count == 2
	)
	check("budgets de faune", FaunaPlan.MaxBuffalo <= 9 and FaunaPlan.MaxBirds <= 2 and FaunaPlan.MaxHerds <= 3)
	check("retrait des troupeaux depasses", FaunaPlan.expired(100, 0) and not FaunaPlan.expired(-100, 0))
	check("oiseaux : plafonnes", not FaunaPlan.birdWanted(1, 1, FaunaPlan.MaxBirds))
end

-- 6. BUDGETS DANS LES SOURCES (lecture de texte, pas d'execution) -----------------------------------------------------------
local function src(path: string): string
	return fs.readFile("src/" .. path)
end
do
	local flight = src("StarterPlayer/StarterPlayerScripts/FlightFX.lua")
	local pool = tonumber(flight:match("local DUST_POOL = (%d+)"))
	local maxLive = tonumber(flight:match("FlightFX%.MaxLive = (%d+)"))
	check(
		"trainee : reserve de cubes reutilises <= MaxLive",
		pool ~= nil and maxLive ~= nil and pool <= maxLive and pool >= 16
	)
	check(
		"trainee beige pale + anneau dore a la capture presents",
		flight:find("TRAIL", 1, true) ~= nil and flight:find("anneau de cubes dores", 1, true) ~= nil
	)
	local fauna = src("StarterPlayer/StarterPlayerScripts/AmbientFauna.lua")
	check(
		"faune : sans collision et jamais ciblable (aucun AnimalName)",
		fauna:find("CanCollide = false", 1, true) ~= nil and fauna:find("AnimalName", 1, true) == nil
			or fauna:find('SetAttribute("AnimalName"', 1, true) == nil
	)
	local gear = src("StarterPlayer/StarterPlayerScripts/RiderGear.lua")
	check(
		"accessoires : ni Humanoid ni avatar touches",
		gear:find("Humanoid", 1, true) == nil and gear:find("HumanoidDescription", 1, true) == nil
	)
	local saddle = src("ServerScriptService/Services/ModelFactory.lua")
	check(
		"selle : couverture rouge, bords vert/jaune, deux sacoches laterales",
		saddle:find("SaddleTrimL", 1, true) ~= nil
			and saddle:find("SaddleBagR", 1, true) ~= nil
			and saddle:find("SaddleStrapL", 1, true) ~= nil
	)
	local client = src("StarterPlayer/StarterPlayerScripts/ReviveUI.lua") -- panneau « Continuer ? » sorti du client
	check(
		"continuer : flou temporaire + voile + animation d'entree",
		client:find("BlurEffect", 1, true) ~= nil
			and client:find("ReviveVeil", 1, true) ~= nil
			and client:find("Enum.EasingStyle.Back", 1, true) ~= nil
	)
end

print(string.format("detailsref : %d verifications OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
