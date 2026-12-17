--!nocheck
-- Tests Lune : ANGLE DU BATEAU (retour v116 « L'ANGLE A CHANGER DU BATEAU »), voir
-- obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-ANGLE-BATEAU.md.
--  1. tableau unique HubCamera.Profile : elevation, lacet, champ, marge console, mouvement bornes ;
--  2. mise en page sur 6 ecrans (+ console) et 1 a 24 enclos, sur les vraies boites du plan (ZooDeck) et la vraie zone
--     libre de l'interface (HudLayout.hub / hubFree) : centre du bateau projete dans la zone libre ; toutes les parcelles,
--     la proue et le canon dans la zone libre ; coque a l'ecran ; elevation dans la plage ; vue degagee ; HubDiag sans
--     alerte (BOAT_HIDDEN, BOAT_GIANT, CAM_FAR) ;
--  3. zones de clic des enclos (centre de la boite du modele Pen) jamais sous un element d'interface ;
--  4. mouvement (roulis / tangage <= 1,5 degre, rotation lente <= 6, respiration) : continu, sans saut, et tout reste
--     a l'ecran pendant 80 s ;
--  5. sequence de depart (LaunchSeq) depuis la nouvelle vue : canon visible, trajet de camera hors des pieces ;
--  6. branchements (client, HubDiag, ZooHerd) et entrees invalides.
-- RENDU JAMAIS VU : projections calculees (meme convention que CameraRig.project), pas l'image de Studio.
local process = require("@lune/process")
local fs = require("@lune/fs")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local ZooHerd = require("../src/ReplicatedStorage/WildRush/ZooHerd")
local HubCamera = require("../src/ReplicatedStorage/WildRush/HubCamera")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local LaunchSeq = require("../src/ReplicatedStorage/WildRush/LaunchSeq")
local RenderDiag = require("../src/StarterPlayer/StarterPlayerScripts/RenderDiag")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local K = ZooDeck.DeckScale
local LANDSCAPE = { PhoneLandscape = true, Desktop = true, Console = true }

-- 1. PROFIL UNIQUE -----------------------------------------------------------------------------------------------------------
do
	for _, cls in ipairs({ "PhonePortrait", "TabletPortrait", "PhoneLandscape", "Desktop", "Console" }) do
		local p = HubCamera.Profile[cls]
		check("profil " .. cls .. " present", type(p) == "table")
		if p then
			if LANDSCAPE[cls] then
				-- paysage / PC / console : elevation moderee 30-35 (28-38 tolere), bateau en long : lacet de 20 a 30
				-- degres par rapport au flanc (cap 60-70)
				check(cls .. string.format(" : elevation %d dans [30, 35]", p.Pitch), p.Pitch >= 30 and p.Pitch <= 35)
				check(
					cls .. string.format(" : lacet %d degres du flanc dans [20, 30]", 90 - p.Yaw),
					90 - p.Yaw >= 20 and 90 - p.Yaw <= 30
				)
			else
				-- portrait : plus vertical mais toujours incline
				check(cls .. string.format(" : elevation %d dans [38, 45]", p.Pitch), p.Pitch >= 38 and p.Pitch <= 45)
				check(cls .. " : cap <= 30 (bateau dans la hauteur de l'ecran)", math.abs(p.Yaw) <= 30)
			end
			check(cls .. " : champ dans [35, 70]", p.Fov >= 35 and p.Fov <= 70)
			check(cls .. " : remplissage dans [0,8 ; 1]", p.Fill >= 0.8 and p.Fill <= 1)
			check(cls .. " : rotation lente <= 6 degres", p.Swing >= 0 and p.Swing <= HubCamera.MaxSwing)
			check(cls .. " : respiration <= 2 %", p.Breath >= 0 and p.Breath <= 0.02)
		end
	end
	check("console : zone sure 5 %", HubCamera.Profile.Console.Margin >= 0.05)
	check("roulis <= 1,5 degre", HubCamera.Motion.Roll <= 1.5 and HubCamera.MaxSway <= 1.5)
	check("tangage <= 1,5 degre", HubCamera.Motion.Tilt <= 1.5)
	check("roulis : periode ~6 s", HubCamera.Motion.RollPeriod >= 5 and HubCamera.Motion.RollPeriod <= 7.5)
	check(
		"classes d'ecran",
		HubCamera.screenClass(360, 640) == "PhonePortrait"
			and HubCamera.screenClass(768, 1024) == "TabletPortrait"
			and HubCamera.screenClass(844, 390) == "PhoneLandscape"
			and HubCamera.screenClass(1920, 1080) == "Desktop"
			and HubCamera.screenClass(1920, 1080, "Console") == "Console"
	)
	for slots = 1, 24 do
		local f = ZooDeck.frame(slots)
		check("rangees retrouvees depuis span (" .. slots .. ")", HubCamera.rowsFromSpan(f.span) == f.rows)
	end
end

-- boite AABB d'une spec (cylindres orientes, rotation Y : enveloppe prudente), comme tests/zoodeck.luau
local function boxOf(sp, ox, oy, oz)
	local sx, sy, sz = sp.S[1], sp.S[2], sp.S[3]
	if sp.Dir then
		local r = math.max(sy, sz) / 2
		local d = sp.Dir
		sx, sy, sz =
			2 * (math.abs(d[1]) * sx / 2 + r), 2 * (math.abs(d[2]) * sx / 2 + r), 2 * (math.abs(d[3]) * sx / 2 + r)
	elseif sp.Ry then
		local m = math.max(sx, sz) * 1.42
		sx, sz = m, m
	end
	local x, y, z = (ox or 0) + sp.P[1], (oy or 0) + sp.P[2], (oz or 0) + sp.P[3]
	return { x - sx / 2, y - sy / 2, z - sz / 2, x + sx / 2, y + sy / 2, z + sz / 2 }
end

local ORIGIN = { x = 400, y = HubScene.HubHeight, z = HubScene.HubOffsetZ }
local deckY = ORIGIN.y + 4
local function scene(n)
	local rows = ZooDeck.rows(n)
	local boxes = {}
	for _, sp in ipairs((ZooDeck.boatPlan(rows, 3))) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	for _, sp in ipairs((ZooDeck.cannonPlan(rows))) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	for _, sp in ipairs(ZooDeck.skyPlan(rows, 407)) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	local clicks = {}
	for i = 1, ZooDeck.slots(n) do
		local entry = i <= n and { Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 9 } or nil
		local side = ZooDeck.penSizeOf(entry)
		local px, pz = ZooDeck.penCenter(i)
		local ox, oz = ZooDeck.penOffset(side)
		for _, sp in ipairs((ZooDeck.penPlan(entry, true, side))) do
			table.insert(boxes, boxOf(sp, ORIGIN.x + px + ox, deckY, ORIGIN.z + pz + oz))
		end
		-- zone de clic (PenSelect) : boite du modele Pen ; on teste son centre et le centre de son sol
		table.insert(clicks, { x = ORIGIN.x + px + ox, y = deckY + 1.5, z = ORIGIN.z + pz + oz })
	end
	local pts = HubCamera.deckPoints(rows)
	local function world(list)
		local out = {}
		for _, p in ipairs(list) do
			table.insert(out, { x = ORIGIN.x + p.x, y = deckY + p.y, z = ORIGIN.z + p.z })
		end
		return out
	end
	local f = ZooDeck.frame(n)
	return {
		boxes = boxes,
		clicks = clicks,
		key = world(pts.Key),
		hull = world(pts.Hull),
		deck = pts.Deck,
		frame = f,
		center = { x = ORIGIN.x + f.cx, y = deckY + f.cy, z = ORIGIN.z + f.cz },
	}
end

local function inside(r, px, py, tol)
	tol = tol or 0
	return px >= r.x - tol and px <= r.x + r.w + tol and py >= r.y - tol and py <= r.y + r.h + tol
end

-- elements d'interface du bateau qui recoivent le clic (tuiles, barre du haut, pile JOUER, bandeaux)
local function uiRects(H)
	local out = {}
	for _, b in pairs(H.Buttons) do
		table.insert(out, b)
	end
	for _, k in ipairs({ "Coins", "CoinsPlus", "Chest", "Help", "Play", "MountPicker", "BossLine", "Tracker", "Weekly" }) do
		if H[k] then
			table.insert(out, H[k])
		end
	end
	return out
end

-- 2-4. MISE EN PAGE SUR 6 ECRANS + CONSOLE ---------------------------------------------------------------------------------
local SCREENS = {
	{ 360, 640 },
	{ 390, 844 },
	{ 844, 390 },
	{ 768, 1024 },
	{ 1920, 1080 },
	{ 1280, 720 },
	{ 1920, 1080, "Console" },
}
for _, sc in ipairs(SCREENS) do
	local w, h, dev = sc[1], sc[2], sc[3]
	local insets = { top = 58 }
	if dev == "Console" then
		-- zone sure TV : 5 % de chaque bord (DeviceProfile.safeInsets)
		insets = { top = 58 + 0.05 * h, left = 0.05 * w, right = 0.05 * w, bottom = 0.05 * h }
	end
	local H = HudLayout.hub(w, h, insets, { touch = false })
	local free = HudLayout.hubFree(H)
	check(string.format("%dx%d : zone libre calculee", w, h), free ~= nil)
	for _, n in ipairs({ 1, 6, 12, 18, 24 }) do
		local S = scene(n)
		local tag = string.format("%dx%d%s %d enclos", w, h, dev and (" " .. dev) or "", n)
		local pose = HubCamera.frameZoo(S.center, S.frame.span, S.boxes, w, h, { Slots = n, Free = free, Class = dev })
		local cls = pose.Class
		-- elevation reelle (de la pose)
		local rel = { pose.Position.x - pose.Look.x, pose.Position.y - pose.Look.y, pose.Position.z - pose.Look.z }
		local elev = math.deg(math.atan2(rel[2], math.sqrt(rel[1] ^ 2 + rel[3] ^ 2)))
		local lo, hi = 28, 38 + 8 -- paysage : 28-38, +8 si une piece oblige a monter (PitchRetry)
		if not LANDSCAPE[cls] then
			lo, hi = 38, 45 + 8
		end
		check(
			tag .. string.format(" : elevation %.1f dans [%d, %d]", elev, lo, hi),
			elev >= lo - 0.1 and elev <= hi + 0.1
		)
		check(
			tag .. string.format(" : elevation = profil (%.1f / %d)", elev, pose.PitchDeg),
			math.abs(elev - pose.PitchDeg) < 0.1
		)
		check(tag .. " : vue degagee ou <= 2 pieces translucides", pose.Clear == true or #pose.Blockers <= 2)
		check(
			tag .. string.format(" : recul %.0f dans [60, %d]", pose.Distance, HubCamera.ZooMaxDistance),
			pose.Distance >= 60 and pose.Distance <= HubCamera.ZooMaxDistance
		)
		-- centre du bateau (milieu proue - poupe, axe) projete dans la zone libre
		local bc = { x = ORIGIN.x, y = deckY, z = ORIGIN.z + (S.deck.ProwTip + S.deck.ZBack) / 2 }
		local bx, by = HubCamera.project(pose, w, h, bc)
		check(
			tag .. string.format(" : centre du bateau (%.0f, %.0f) dans la zone libre", (bx or -1) * w, (by or -1) * h),
			bx ~= nil and inside(free, bx * w, by * h)
		)
		-- parcelles, proue, canon : dans la zone libre (2 px de tolerance) ; coque : a l'ecran, a droite des tuiles
		local outKey, outHull = 0, 0
		for _, p in ipairs(S.key) do
			local x, y = HubCamera.project(pose, w, h, p)
			if not (x and inside(free, x * w, y * h, 2)) then
				outKey += 1
			end
		end
		check(tag .. string.format(" : parcelles + proue + canon dans la zone libre (%d dehors)", outKey), outKey == 0)
		for _, p in ipairs(S.hull) do
			local x, y = HubCamera.project(pose, w, h, p)
			if not (x and x >= 0 and x <= 1 and y >= 0 and y <= 1 and x * w >= free.x - 2) then
				outHull += 1
			end
		end
		check(tag .. string.format(" : coque a l'ecran, hors colonne de tuiles (%d dehors)", outHull), outHull == 0)
		-- meme projection que CameraRig.project (convention commune) quand il n'y a pas de roulis
		local ax, ay = CameraRig.project(pose, w / h, S.key[1])
		local bx2, by2 = HubCamera.project(pose, w, h, S.key[1])
		check(tag .. " : projection = CameraRig.project", math.abs(ax - bx2) < 1e-6 and math.abs(ay - by2) < 1e-6)
		-- 3. zones de clic des enclos : jamais sous l'interface
		local hidden = 0
		local ui = uiRects(H)
		for _, c in ipairs(S.clicks) do
			local x, y = HubCamera.project(pose, w, h, c)
			for _, r in ipairs(ui) do
				if x and inside(r, x * w, y * h) then
					hidden += 1
					break
				end
			end
		end
		check(tag .. string.format(" : zones de clic des enclos hors interface (%d cachees)", hidden), hidden == 0)
		-- HubDiag : verdicts du bateau a cette taille (distance camera -> centre de la coque, comme RenderDiag)
		local d = S.deck
		local verdict = RenderDiag.hubVerdict({
			BoatFound = true,
			BoatSize = { x = 2 * d.HalfX, z = d.Length + 20 * K },
			BoatVisible = 100,
			CamDist = math.sqrt(
				(pose.Position.x - ORIGIN.x) ^ 2
					+ (pose.Position.y - (deckY - 4)) ^ 2
					+ (pose.Position.z - (ORIGIN.z + (d.ProwTip + d.ZBack) / 2)) ^ 2
			),
			PenSize = { x = ZooDeck.PenSize + 0.4, z = ZooDeck.PenSize + 1.2 },
		})
		check(tag .. " : HubDiag sans alerte (" .. table.concat(verdict, ",") .. ")", #verdict == 0)
		-- 4. mouvement : 80 s a 2 Hz ; tout reste a l'ecran (parcelles, proue, canon) et dans la zone libre a 3 % pres
		if n == 1 or n == 24 then
			local worst, maxRoll, maxTilt, maxSwing, maxStep = 0, 0, 0, 0, 0
			local prev
			for t = 0, 80, 0.5 do
				local m = HubCamera.motion(t, cls)
				maxRoll = math.max(maxRoll, math.abs(m.Roll))
				maxTilt = math.max(maxTilt, math.abs(m.Tilt))
				maxSwing = math.max(maxSwing, math.abs(m.Swing))
				local a = HubCamera.animate(pose, m)
				for _, p in ipairs(S.key) do
					local x, y = HubCamera.project(a, w, h, p)
					if not x or x < 0 or x > 1 or y < 0 or y > 1 then
						worst = math.huge
					else
						local dx = math.max(free.x - x * w, x * w - free.right, 0) / w
						local dy = math.max(free.y - y * h, y * h - free.bottom, 0) / h
						worst = math.max(worst, dx, dy)
					end
				end
				if prev then
					maxStep = math.max(
						maxStep,
						math.abs(a.Position.x - prev.Position.x),
						math.abs(a.Position.y - prev.Position.y),
						math.abs(a.Position.z - prev.Position.z)
					)
				end
				prev = a
			end
			check(
				tag .. string.format(" : mouvement, tout reste a l'ecran (debord %.3f <= 0,03)", worst),
				worst <= 0.03
			)
			check(tag .. string.format(" : roulis %.2f <= 1,5", maxRoll), maxRoll <= 1.5)
			check(tag .. string.format(" : tangage %.2f <= 1,5", maxTilt), maxTilt <= 1.5)
			check(tag .. string.format(" : rotation lente %.2f <= 6", maxSwing), maxSwing <= 6)
			-- sans tremblement : en 0,5 s la camera bouge de moins de 1 % du recul
			check(
				tag .. string.format(" : mouvement lent (%.2f studs / 0,5 s)", maxStep),
				maxStep <= pose.Distance * 0.01
			)
		end
	end
end

-- mouvement : continu (pas de saut d'une image a l'autre a 60 images/s), deterministe, entrees invalides
do
	local maxJump = 0
	for t = 0, 60, 1 / 60 do
		local a, b = HubCamera.motion(t, "PhonePortrait"), HubCamera.motion(t + 1 / 60, "PhonePortrait")
		maxJump = math.max(maxJump, math.abs(a.Roll - b.Roll), math.abs(a.Tilt - b.Tilt), math.abs(a.Swing - b.Swing))
	end
	-- 0,03 degre par image (60 i/s) = 1,8 degre/s au plus : roulis 1,2 degre sur 6 s culmine a 1,26 degre/s
	check(string.format("mouvement continu (%.4f degre par image <= 0,03)", maxJump), maxJump <= 0.03)
	local m1, m2 = HubCamera.motion(12.3, "Desktop"), HubCamera.motion(12.3, "Desktop")
	check("mouvement deterministe", m1.Roll == m2.Roll and m1.Swing == m2.Swing)
	local bad = HubCamera.motion(0 / 0, nil)
	check("mouvement : NaN => 0", bad.Roll == 0 and bad.Swing == 0 and bad.Breath == bad.Breath)
	local z = HubCamera.frameZoo(nil, nil, nil, 0 / 0, -1, nil)
	check(
		"frameZoo : entrees invalides sans NaN",
		z ~= nil and z.Position.y == z.Position.y and z.Distance == z.Distance
	)
	local z2 = HubCamera.frameZoo(
		{ x = 0, y = 4, z = 0 },
		62,
		{},
		800,
		600,
		{ Free = { x = 0 / 0, y = 0, w = 10, h = 10 } }
	)
	check("frameZoo : zone libre invalide => ecran entier", z2 ~= nil and z2.Position.x == z2.Position.x)
	check("hubFree : entree invalide => nil", HudLayout.hubFree(nil) == nil)
	local anim = HubCamera.animate(z2, { Swing = 0, Tilt = 0, Roll = 0, Breath = 1 })
	check(
		"animate : mouvement nul = pose de base",
		math.abs(anim.Position.x - z2.Position.x) < 1e-6 and math.abs(anim.Position.y - z2.Position.y) < 1e-6
	)
end

-- 5. SEQUENCE DE DEPART DEPUIS LA NOUVELLE VUE ------------------------------------------------------------------------------
do
	for _, sc in ipairs({ { 1920, 1080 }, { 390, 844 } }) do
		local w, h = sc[1], sc[2]
		local S = scene(9)
		local H = HudLayout.hub(w, h, { top = 58 }, {})
		local pose =
			HubCamera.frameZoo(S.center, S.frame.span, S.boxes, w, h, { Slots = 9, Free = HudLayout.hubFree(H) })
		local _, info = ZooDeck.cannonPlan(ZooDeck.rows(9))
		local function wv(p)
			return { x = ORIGIN.x + p[1], y = deckY + p[2], z = ORIGIN.z + p[3] }
		end
		local c = {
			Pivot = wv(info.Pivot),
			Dir = { x = info.Dir[1], y = info.Dir[2], z = info.Dir[3] },
			Muzzle = wv(info.Muzzle),
		}
		local tag = string.format("depart %dx%d", w, h)
		-- comme LaunchCannon : From = camera courante (position, point 60 studs devant)
		local L = pose.Look
		local dx, dy, dz = L.x - pose.Position.x, L.y - pose.Position.y, L.z - pose.Position.z
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		local from = {
			Position = pose.Position,
			Look = {
				x = pose.Position.x + dx / len * 60,
				y = pose.Position.y + dy / len * 60,
				z = pose.Position.z + dz / len * 60,
			},
		}
		local p0 = LaunchSeq.cameraPose(0, c, from)
		check(tag .. " : la sequence part de la vue du zoo", math.abs(p0.Position.x - from.Position.x) < 1e-6)
		local mx, my = HubCamera.project(pose, w, h, c.Muzzle)
		check(tag .. " : canon visible dans la vue du zoo", mx ~= nil and mx > 0 and mx < 1 and my > 0 and my < 1)
		-- trajet de la camera (approche) : jamais DANS une piece du bateau
		local inPart = 0
		for t = 0, LaunchSeq.Starts.load, 0.02 do
			local p = LaunchSeq.cameraPose(t, c, from).Position
			for _, b in ipairs(S.boxes) do
				if p.x > b[1] and p.x < b[4] and p.y > b[2] and p.y < b[5] and p.z > b[3] and p.z < b[6] then
					inPart += 1
					break
				end
			end
		end
		check(tag .. string.format(" : approche hors des pieces (%d poses dedans)", inPart), inPart == 0)
		local pb = LaunchSeq.cameraPose(LaunchSeq.Starts.load + 0.1, c, from)
		check(
			tag .. " : derriere le canon, bouche visible",
			#HubCamera.blockers(c.Muzzle, pb.Position, S.boxes, 0.2) <= 3
		)
	end
end

-- 6. BRANCHEMENTS ------------------------------------------------------------------------------------------------------------
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		"client : cadrage dans la zone libre",
		client:find("Free = hubState.layout and HudLayout.hubFree(hubState.layout)", 1, true) ~= nil
	)
	check("client : parcelles du bateau transmises", client:find("Slots = hubState.slots", 1, true) ~= nil)
	check(
		"client : mouvement lent applique",
		client:find("HubCamera.animate(hubState.frame, HubCamera.motion(now", 1, true) ~= nil
	)
	check("client : roulis applique", client:find("CFrame.Angles(0, 0, fr.Roll or 0)", 1, true) ~= nil)
	check("client : classe d'appareil (console)", client:find("hubState.deviceClass()", 1, true) ~= nil)
	local diag = fs.readFile("src/StarterPlayer/StarterPlayerScripts/RenderDiag.lua")
	check(
		"HubDiag : classe et profil",
		diag:find('add("camClass"', 1, true) ~= nil and diag:find('"profile",', 1, true) ~= nil
	)
	local line = RenderDiag.hubFormat({
		BoatFound = true,
		CamClass = "Desktop",
		ProfPitch = 32,
		ProfYaw = 60,
		ProfFov = 42,
		ProfDist = 200,
		ShiftX = 1,
		ShiftY = -2,
	})
	check("HubDiag : ligne avec valeurs du profil", line:find("camClass=Desktop profile=32/60/42/200", 1, true) ~= nil)
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubZoo.lua")
	check("HubZoo : source du cadrage transmise au releve", zoo:find("Frame = state.FrameFn", 1, true) ~= nil)
	check("ZooHerd : cap des animaux articules = profil PC", ZooHerd.CameraYawDeg == HubCamera.Profile.Desktop.Yaw)
	local cp = ZooHerd.cameraPoint({ cx = 0, cz = 0, span = 100 })
	check("ZooHerd : point camera du cote +X +Z", cp.x > 0 and cp.z > 0)
end

print(string.format("angleBateau : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
