-- Tests Lune de la « vue v3 » (camera de dessus, HUD minimal, panneau Continuer ?) : modules PURS uniquement.
-- NON couvert ici (Studio requis, rendu JAMAIS vu) : impression reelle de la camera, lisibilite du HUD sur telephone,
-- insets reels (barre Roblox, encoche), rendu des effets FlightFX (cubes, ombre, poussiere, Highlight).
local process = require("@lune/process")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local ReviveView = require("../src/ReplicatedStorage/WildRush/ReviveView")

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

-- 1. CAMERA : cadrage statique ---------------------------------------------------------------------------------------
for _, size in ipairs({ { 390, 844 }, { 430, 932 }, { 820, 1180 }, { 1920, 1080 }, { 1366, 768 } }) do
	local w, h = size[1], size[2]
	local rig = CameraRig.rig(w, h)
	local state = CameraRig.newState()
	local pose = CameraRig.step(state, { x = 5, y = 4, z = -200 }, 1 / 60, rig)
	local label = string.format("%dx%d : ", w, h)
	-- derriere (+Z) et au-dessus, elevation = PitchDeg, cap -Z (pas de rotation libre)
	local dz = pose.Position.z - pose.Look.z
	local dy = pose.Position.y - pose.Look.y
	check(label .. "camera derriere le point vise", dz > 0 and near(pose.Position.x, pose.Look.x, 1e-9))
	-- retours v98 (S5) : elevation 52 -> 40 degres, plage recentree sur les mesures des images de reference (axe ~37-40,
	-- IMPL-RETOURS2-CAMERA) : 40 +/- 6 (avant : 45 +/- 8, estimation d'une seule mesure video)
	check(label .. "elevation = PitchDeg du profil", near(math.deg(math.atan2(dy, dz)), rig.PitchDeg, 0.01))
	check(label .. "elevation dans la plage de reference 40 +/- 6 degres", rig.PitchDeg >= 34 and rig.PitchDeg <= 46)
	-- champ vertical etroit (reference ~25-35 degres, perspective faible) : 30-45 avec la marge de confort Roblox
	check(label .. "champ vertical etroit (30-45 degres)", rig.Fov >= 30 and rig.Fov <= 45)
	-- rayon vers le sol sous le cavalier : ~42 degres sur les images (anneau d'atterrissage aplati a ~0,67) ; avant ~57
	do
		local gdz = pose.Position.z - -200
		local gdy = pose.Position.y - 0
		local e = math.deg(math.atan2(gdy, gdz))
		check(label .. string.format("rayon vers le sol du cavalier a 38-49 degres (%.1f)", e), e >= 38 and e <= 49)
	end
	-- sol visible devant >= MinSeeAhead (saut + plongeon visibles), derriere un peu (reference ~1/4 de l'avant)
	check(
		label .. string.format("sol visible devant >= MinSeeAhead (%.0f studs)", rig.SeeAhead),
		rig.SeeAhead >= CameraRig.Profile.MinSeeAhead - 0.5 and rig.SeeBehind > 15 and rig.SeeBehind < rig.SeeAhead
	)
	-- le cavalier est dans le tiers inferieur, a RiderScreenY
	local sx, sy = CameraRig.project(pose, rig.Aspect, { x = 5, y = 4, z = -200 })
	-- retours v98 (S5) : racine du cavalier (hanches) a 0,60 de la hauteur (images : hanches 0,58-0,62, sol sous la monture
	-- ~0,66 ; v95 visait 0,55, mesure de la tete/du torse ; avant 0,68)
	check(
		label .. "cavalier a RiderScreenY (y ecran 0.60)",
		sx ~= nil and sy ~= nil and near(sy, CameraRig.RiderScreenY, 0.01) and near(CameraRig.RiderScreenY, 0.60, 1e-9)
	)
	check(label .. "cavalier centre en largeur", sx ~= nil and near(sx, 0.5, 0.01))
	check(label .. "distance bornee", rig.Distance >= CameraRig.MinDistance and rig.Distance <= CameraRig.MaxDistance)
	-- largeur visible au niveau du cavalier : VisibleWidth (66) studs en portrait = 2 * d * tan(FOV/2) * aspect * profondeur
	local half = CameraRig.VisibleWidth / 2
	local lx = CameraRig.project(pose, rig.Aspect, { x = 5 - half, y = 4, z = -200 })
	local rx = CameraRig.project(pose, rig.Aspect, { x = 5 + half, y = 4, z = -200 })
	if rig.Portrait then
		check(
			label .. "portrait : 66 studs de large tiennent a l’ecran",
			lx ~= nil and rx ~= nil and lx >= -0.01 and rx <= 1.01
		)
		check(
			label .. "portrait : plaine pas trop zoomee (66 studs ~ toute la largeur)",
			rx ~= nil and lx ~= nil and (rx - lx) > 0.9
		)
		-- lisibilite : la monture + lasso (5,5 studs) fait au moins ~1/12 de la largeur d'ecran
		local ax = CameraRig.project(pose, rig.Aspect, { x = 5 - 2.75, y = 4, z = -200 })
		local bx = CameraRig.project(pose, rig.Aspect, { x = 5 + 2.75, y = 4, z = -200 })
		check(
			-- refonte A (R11) : camera reculee de 12 % : le cavalier fait 1/12 / 1,12 de la largeur (~1/13,4)
			label .. "portrait : cavalier >= 1/12 de la largeur d’ecran (/ RaceZoomOut)",
			ax ~= nil and bx ~= nil and bx - ax >= 1 / 12 / CameraRig.RaceZoomOut - 0.005
		)
	else
		check(
			label .. "paysage : au moins 52 studs de profondeur visibles",
			rig.Distance >= CameraRig.MinVisibleDepth / (2 * math.tan(math.rad(rig.Fov) / 2)) - 1e-6
		)
	end
	-- FALAISES TOUJOURS A L'ECRAN : le pied des falaises (au plus etroit, |x| = WallMin, autour du cavalier centre) se projette
	-- dans l'ecran des deux cotes, quelle que soit la taille d'ecran (portrait mobile comme paysage PC) ; et le bord le plus
	-- recule (WallMax) n'est pas projete loin hors ecran (le haut des strates reste visible).
	local C = Canyon.CONFIG
	for _, dz in ipairs({ 0, -20, 20 }) do
		local fl = CameraRig.project(pose, rig.Aspect, { x = 5 - C.WallMin, y = 0, z = -200 + dz })
		local fr = CameraRig.project(pose, rig.Aspect, { x = 5 + C.WallMin, y = 0, z = -200 + dz })
		check(
			label .. "pied des falaises (WallMin) a l’ecran des deux cotes (dz " .. dz .. ")",
			fl ~= nil and fr ~= nil and fl > 0 and fl < 0.5 and fr > 0.5 and fr < 1
		)
	end
	local gl = CameraRig.project(pose, rig.Aspect, { x = 5 - C.WallMax, y = 0, z = -200 })
	local gr = CameraRig.project(pose, rig.Aspect, { x = 5 + C.WallMax, y = 0, z = -200 })
	check(
		label .. "bord le plus recule (WallMax) a l’ecran aussi",
		gl ~= nil and gr ~= nil and gl > -0.02 and gr < 1.02
	)
	-- l'avant de la piste (30 studs devant) est bien visible, dans la moitie haute
	-- refonte A (R11) : camera reculee de 12 % : le meme point d'ecran est 30 x 1,12 studs devant
	local _, ay = CameraRig.project(pose, rig.Aspect, { x = 5, y = 4, z = -200 - 30 * CameraRig.RaceZoomOut })
	check(
		label .. "30 studs (x RaceZoomOut) devant le cavalier : visible, en haut de l’ecran",
		ay ~= nil and ay > 0 and ay < 0.5
	)
end
check("portrait detecte", CameraRig.rig(390, 844).Portrait == true and CameraRig.rig(1920, 1080).Portrait == false)
check(
	"valeurs absurdes : repli sans erreur",
	CameraRig.rig(0 / 0, -5).Distance > 0
		and CameraRig.rig(nil :: any, nil :: any).Fov == CameraRig.Profile.LandscapeFov
)
-- elan du saut : elargissement du champ faible et borne (v98 S5 : +1..3 degres ; avant +3,2..8,8 sur 55)
check(
	"saut : champ elargi de 1 a 3 degres seulement",
	near(CameraRig.leapFov(0) - CameraRig.BaseFov, CameraRig.Profile.LeapFovMin, 1e-9)
		and near(CameraRig.leapFov(1000) - CameraRig.BaseFov, CameraRig.Profile.LeapFovMax, 1e-9)
		and CameraRig.Profile.LeapFovMax <= 3
)
-- profil modifiable a chaud : une retouche de CameraRig.Profile change le prochain rig (un seul tableau a retoucher)
do
	local Pr = CameraRig.Profile
	local old = Pr.PitchDeg
	Pr.PitchDeg = old + 5
	local changed = CameraRig.rig(390, 844).PitchDeg == old + 5
	Pr.PitchDeg = old
	check("profil : retouche de CameraRig.Profile prise en compte", changed and CameraRig.rig(390, 844).PitchDeg == old)
end

-- 2. CAMERA : suivi lisse et anticipation ------------------------------------------------------------------------------
do
	local rig = CameraRig.rig(390, 844)
	local state = CameraRig.newState()
	local pose = CameraRig.step(state, { x = 0, y = 4, z = 0 }, 1 / 60, rig)
	local startLook = pose.Look.z
	-- le cavalier court a 40 studs/s vers -Z pendant 3 s : la camera le suit sans decrochage
	local z = 0
	for _ = 1, 180 do
		z -= 40 / 60
		pose = CameraRig.step(state, { x = 0, y = 4, z = z }, 1 / 60, rig)
	end
	local _, sy = CameraRig.project(pose, rig.Aspect, { x = 0, y = 4, z = z })
	check(
		-- retours v95 (R10) : plage recentree sur RiderScreenY 0,55 (avant 0,6-0,78 autour de 0,68) ; meme largeur
		"suivi : apres 3 s de course le cavalier reste pres de RiderScreenY (0.47-0.65)",
		sy ~= nil and sy > CameraRig.RiderScreenY - 0.08 and sy < CameraRig.RiderScreenY + 0.10
	)
	check("suivi : la camera a avance", pose.Look.z < startLook - 100)
	-- anticipation : le point vise est plus en avant que sans vitesse, borne
	local rest = CameraRig.step(CameraRig.newState(), { x = 0, y = 4, z = z }, 1 / 60, rig)
	local lead = rest.Look.z - pose.Look.z
	check(
		"anticipation : point vise plus loin en avant quand on court (0 < lead <= 14 studs)",
		lead > 1 and lead <= CameraRig.LookAheadMax + 1
	)
	-- independant du taux d'images : 1 s a 30 Hz ~ 1 s a 144 Hz vers une cible fixe
	local function settle(hz)
		local s2 = CameraRig.newState()
		CameraRig.step(s2, { x = 0, y = 0, z = 0 }, 1 / hz, rig)
		local last
		for _ = 1, hz do
			last = CameraRig.step(s2, { x = 20, y = 0, z = 0 }, 1 / hz, rig)
		end
		return last.Look.x
	end
	check("lissage independant du taux d'images (30 Hz vs 144 Hz)", near(settle(30), settle(144), 0.4))
	-- saut : le suivi vertical est mou (le cavalier monte a l'ecran) puis revient
	local s3 = CameraRig.newState()
	CameraRig.step(s3, { x = 0, y = 4, z = 0 }, 1 / 60, rig)
	local p3 = CameraRig.step(s3, { x = 0, y = 12, z = 0 }, 1 / 60, rig)
	local _, jy = CameraRig.project(p3, rig.Aspect, { x = 0, y = 12, z = 0 })
	local _, gy = CameraRig.project(p3, rig.Aspect, { x = 0, y = 4, z = 0 })
	check("saut : le cavalier monte a l'ecran, l'ombre au sol reste plus bas", jy ~= nil and gy ~= nil and jy < gy)
	-- recalage et robustesse
	CameraRig.snap(s3)
	local p4 = CameraRig.step(s3, { x = 100, y = 4, z = -500 }, 1 / 60, rig)
	check(
		"snap : recalage immediat sans glissement",
		near(p4.Look.x, 100, 4) and near(p4.Look.z, -500 - rig.Ahead, 0.01)
	)
	local p5 = CameraRig.step(s3, { x = 0 / 0, y = 4, z = -500 }, 0, rig)
	check("valeurs invalides et dt = 0 : pas de NaN", p5.Position.x == p5.Position.x and p5.Position.y == p5.Position.y)
	local p6 = CameraRig.step(s3, { x = 100, y = 4, z = -9000 }, 1 / 60, rig)
	check("teleportation : la camera suit d'un coup", near(p6.Look.z, -9000 - rig.Ahead, 0.01))
end

-- 3. HUD : mise en page sous les insets ----------------------------------------------------------------------------------
for _, size in ipairs({ { 390, 844 }, { 360, 640 }, { 932, 430 }, { 1920, 1080 } }) do
	local w, h = size[1], size[2]
	local label = string.format("%dx%d : ", w, h)
	for _, insetTop in ipairs({ 0, 36, 58, 90 }) do
		local L = HudLayout.compute(w, h, { top = insetTop, left = 0, right = 0 })
		check(label .. "inset " .. insetTop .. " : distance sous la barre", L.Distance.y >= insetTop)
		check(label .. "inset " .. insetTop .. " : pause sous la barre", L.Pause.y >= insetTop)
	end
	local L = HudLayout.compute(w, h, { top = 58, left = 12, right = 20 })
	check(label .. "distance en haut a gauche", L.Distance.x >= 12 and L.Distance.right < w / 2)
	check(label .. "pause en haut a droite, dans l'ecran", L.Pause.right <= w - 20 and L.Pause.x > w / 2)
	check(
		label .. "pieces puis saison sous la distance, petites",
		L.Coins.y >= L.Distance.bottom
			and L.Season.y >= L.Coins.bottom
			and L.SmallSize <= 22
			and L.SmallSize < L.DistanceSize
	)
	check(label .. "distance en gros", L.DistanceSize >= 26)
	check(label .. "aide « ? » a gauche de la pause sans chevauchement", L.Help.right < L.Pause.x)
	check(label .. "colere sous la pause", L.Anger.y >= L.Pause.bottom and L.Anger.right <= w)
	check(
		label .. "message dans l'ecran, sous tous les compteurs",
		L.Message.x >= 0 and L.Message.right <= w and L.Message.y >= L.HudBottom and L.Message.y >= L.Photo.bottom
	)
	check(label .. "bulle du tutoriel sous le HUD", L.TutorialTop >= L.HudBottom and L.TutorialTop >= L.Anger.bottom)
	check(label .. "boutons du bateau sous les compteurs", L.HubRowY >= L.HudBottom + 10)
	check(label .. "rien ne depasse en bas (la bulle + message tiennent)", L.Lanes.bottom < h)
end
check("insets absurdes : repli sans erreur", HudLayout.compute(nil :: any, 0 / 0, { top = -5 } :: any).Distance.y >= 0)
check(
	"texte de distance",
	HudLayout.distanceText(447) == "447\u{00A0}m"
		and HudLayout.distanceText(-3) == "0\u{00A0}m"
		and HudLayout.distanceText(12.9) == "12\u{00A0}m"
		and HudLayout.distanceText(nil) == "0\u{00A0}m"
)

-- 4. BULLE DU TUTORIEL : jamais coupee, y compris en portrait etroit ---------------------------------------------------
do
	local long = 200 -- caracteres
	for _, size in ipairs({ { 360, 640 }, { 390, 844 }, { 1920, 1080 } }) do
		for _, hasButton in ipairs({ false, true }) do
			local availW = math.min(size[1] - 2 * 10, 560)
			local b = HudLayout.bubble(size[2], availW, long, hasButton)
			local perLine = math.floor((hasButton and 0.68 or 0.94) * b.w / (b.textSize * 0.56))
			local needed = 20 + math.floor(b.textSize * 1.25) * math.ceil(long / perLine) + 12
			check(
				string.format(
					"bulle %dx%d bouton=%s : hauteur suffisante pour tout le texte",
					size[1],
					size[2],
					tostring(hasButton)
				),
				b.h >= needed and b.h <= size[2] * 0.3 + 1 and b.w <= size[1]
			)
		end
	end
	local short = HudLayout.bubble(844, 370, 30, false)
	check("bulle courte : compacte (une ou deux lignes)", short.h <= 90 and short.textSize >= 13)
end

-- 5. PANNEAU « Continuer ? » ----------------------------------------------------------------------------------------------
do
	local m = ReviveView.model(
		{ ProductId = 99, Price = 45, CoinCost = 900, CoinAvailable = true, Seconds = 7, Max = 3, Left = 3 },
		7
	)
	check("revive : titre et grand chiffre", m.Title == "Continuer ?" and m.CountText == "7" and m.Count == 7)
	check("revive : bouton Robux a gauche avec le prix", m.Buy.Visible == true and m.Buy.Text == "45\u{00A0}R$")
	check(
		"revive : bouton pieces avec le prix, actif",
		m.Coins.Visible == true and m.Coins.Text == "900" and m.Coins.Enabled == true
	)
	check(
		-- refonte A (R30) : la reapparition se fait desormais 40 m en arriere (Revive.BACK)
		"revive : ligne d’info reprise 40 m et compteur de revive 1/3",
		m.Sub:find("40\u{00A0}m") ~= nil and m.Sub:find("1/3") ~= nil
	)
	local poor =
		ReviveView.model({ ProductId = 99, Price = 45, CoinCost = 900, CoinAvailable = false, Max = 3, Left = 2 }, 4)
	check(
		"revive : solde insuffisant = bouton pieces inactif, revive 2/3",
		poor.Coins.Enabled == false and poor.Sub:find("2/3") ~= nil
	)
	local noCoins = ReviveView.model({ ProductId = 99, Price = 45, Max = 3, Left = 1 }, 10)
	check(
		"revive : sans offre en pieces, bouton masque",
		noCoins.Coins.Visible == false and noCoins.Buy.Visible == true
	)
	local noBuy = ReviveView.model({ CoinCost = 500, CoinAvailable = true }, 10)
	check("revive : sans produit, bouton Robux masque", noBuy.Buy.Visible == false and noBuy.Coins.Visible == true)
	check(
		"revive : urgence sous 3 s",
		ReviveView.model({}, 3).Urgent == true and ReviveView.model({}, 4).Urgent == false
	)
	check(
		"revive : compte a rebours (plafonne a 0, arrondi au superieur)",
		ReviveView.remaining(10, 7.2) == 3 and ReviveView.remaining(10, 12) == 0 and ReviveView.remaining(10, 9.99) == 1
	)
	check("revive : modele vide sans erreur", ReviveView.model(nil :: any, 0 / 0).CountText ~= nil)
	for _, size in ipairs({ { 360, 640 }, { 390, 844 }, { 1920, 1080 } }) do
		local v = ReviveView.layout(size[1], size[2])
		check(
			string.format("revive %dx%d : panneau dans l’ecran, boutons tactiles >= 48 px", size[1], size[2]),
			v.Panel.w <= size[1] and v.Panel.h <= size[2] * 0.7 and v.ButtonH >= 48 and v.CountSize >= 40
		)
	end
end

print(string.format("vuev3 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
