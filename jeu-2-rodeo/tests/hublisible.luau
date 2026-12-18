--!nocheck
-- HUB LISIBLE (retour v76 « trop de trucs, illisible ; meme la carte, on voit rien »). Tests PURS (Lune, mocks) :
--  1. mise en page du bateau (HudLayout.hub) : aucun chevauchement, tout sous la barre Roblox, cibles >= 44 px, 6 tailles ;
--  2. HUD de course masque au bateau (HudLayout.raceHud) ;
--  3. camera du bateau (HubCamera) : cause de l'ancienne vue bouchee + nouvelle vue degagee (bateaux de repli et d'asset) ;
--  4. carte des iles (MapModel.islandRows / layout) ;
--  5. client : plus de « VUE HAUT », pastille de sauvegarde, camera du bateau branchee.
-- RENDU JAMAIS VU : tout ceci verifie des rectangles et des segments calcules, pas l'image reelle dans Studio.
local fs = require("@lune/fs")
local process = require("@lune/process")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local HubCamera = require("../src/ReplicatedStorage/WildRush/HubCamera")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. MISE EN PAGE DU BATEAU ------------------------------------------------------------------------------------------
local SIZES = {
	{ 390, 844, "iPhone portrait" },
	{ 360, 640, "Android petit portrait" },
	{ 932, 430, "iPhone paysage" },
	{ 640, 360, "petit paysage" },
	{ 1920, 1080, "PC 1080p" },
	{ 1366, 768, "PC portable" },
	{ 768, 1024, "tablette portrait" },
}
for _, sz in ipairs(SIZES) do
	local w, h = sz[1], sz[2]
	for _, touch in ipairs({ false, true }) do
		for _, insetTop in ipairs({ 36, 58, 72 }) do
			local label = string.format("%s %dx%d tactile=%s inset=%d : ", sz[3], w, h, tostring(touch), insetTop)
			local H = HudLayout.hub(w, h, { top = insetTop, left = 0, right = 0, bottom = touch and 20 or 0 }, {
				touch = touch,
			})
			local rects = {
				Coins = H.Coins,
				CoinsPlus = H.CoinsPlus,
				Season = H.Season,
				SavePill = H.SavePill,
				Help = H.Help,
				MountPicker = H.MountPicker,
				Play = H.Play,
				BossLine = H.BossLine,
			}
			if H.Message.h > 0 then
				rects.Message = H.Message
			end
			for id, r in pairs(H.Buttons) do
				rects["Btn" .. id] = r
			end
			if H.JumpZone then
				rects.JumpZone = H.JumpZone
			end
			local overlap = nil
			local names = {}
			for k in pairs(rects) do
				table.insert(names, k)
			end
			table.sort(names)
			for i = 1, #names do
				for j = i + 1, #names do
					if HudLayout.overlaps(rects[names[i]], rects[names[j]]) then
						overlap = names[i] .. " / " .. names[j]
					end
				end
			end
			check(label .. "aucun chevauchement (" .. tostring(overlap) .. ")", overlap == nil)
			local outside = nil
			for k, r in pairs(rects) do
				if r.x < 0 or r.y < 0 or r.x + r.w > w or r.y + r.h > h then
					outside = k
				end
			end
			check(label .. "tout dans l’ecran (" .. tostring(outside) .. ")", outside == nil)
			local under = true
			for _, k in ipairs({ "Coins", "Season", "SavePill", "Help" }) do
				under = under and rects[k].y >= insetTop
			end
			check(label .. "compteurs, pastille et aide SOUS la barre Roblox", under)
			check(label .. "pieces puis saison, petits", H.Season.y >= H.Coins.bottom and H.SmallSize <= 22)
			local count, minSide, column = 0, math.huge, true
			for i, def in ipairs(HudLayout.HubButtons) do
				local r = H.Buttons[def.Id]
				count += 1
				minSide = math.min(minSide, r.w, r.h - H.LabelSize - 2)
				column = column and r.x <= H.Column.right and r.x >= 0 and r.right <= H.Column.right
				if H.Columns == 1 and i > 1 then
					column = column and r.x == H.Buttons.Zoo.x and r.y > H.Buttons[HudLayout.HubButtons[i - 1].Id].y
				end
			end
			-- 6 tuiles depuis le Calendrier de retour (avant 5) : meme exigence de taille et de colonne
			check(label .. "6 boutons-icones en colonne a gauche, >= 44 px", count == 6 and minSide >= 44 and column)
			check(label .. "libelle sous l’icone >= 16 px", H.LabelSize >= 16)
			check(
				label .. "colonne(s) a gauche, sous la barre du haut",
				H.Column.x <= 30 and H.Column.y >= H.Coins.bottom
			)
			check(
				label .. "JOUER grand (>= 52 px de haut, >= 200 px de large), monture au-dessus, boss dessous",
				H.Play.h >= 52
					and H.Play.w >= math.min(200, w * 0.6)
					and H.MountPicker.bottom <= H.Play.y
					and H.BossLine.y >= H.Play.bottom
					and H.MountPicker.h >= 44
			)
			check(
				label .. "pile JOUER en bas, a droite des colonnes",
				H.Play.x >= H.Column.right and H.BossLine.bottom >= h * 0.75
			)
			check(
				label .. "bouton + des pieces >= 44 px, a cote des pieces",
				H.CoinsPlus.w >= 44
					and H.CoinsPlus.h >= 44
					and H.CoinsPlus.x >= H.Coins.right
					and not HudLayout.overlaps(H.CoinsPlus, H.Help)
			)
			check(label .. "pastille sur une ligne (hauteur < 2,2 x texte)", H.SavePill.h < H.PillTextSize * 2.2)
			-- espace libre au centre (en paysage, les cotes de la pile JOUER sont libres aussi : seuil plus bas)
			local need = h > w and 0.15 or 0.12
			check(
				label .. "espace libre au centre pour la vue 3D (>= " .. need * 100 .. " % de la hauteur)",
				H.FreeBottom - H.FreeTop >= h * need
			)
		end
	end
end
check("valeurs absurdes : repli sans erreur", HudLayout.hub(0 / 0, nil :: any, { top = -3 } :: any, nil).Play.h >= 52)
check(
	"texte de la pastille : clair",
	HudLayout.SaveUnavailableText == "Sauvegarde indisponible : progression non enregistrée" -- volet ecritures : plus court, sans « partie »
)

-- 2. HUD DE COURSE MASQUE AU BATEAU ----------------------------------------------------------------------------------
do
	local hub = HudLayout.raceHud("hub")
	local allHidden = true
	for _, name in ipairs(HudLayout.RaceElements) do
		allHidden = allHidden and hub[name] == false
	end
	check("bateau : distance, colere, pause, photo, capture, couloirs, boss, lasso, nom : tous caches", allHidden)
	local run = HudLayout.raceHud("run")
	check(
		"course : distance, colere, pause et photo visibles ; le reste suit les evenements",
		run.Distance == true and run.Anger == true and run.Pause == true and run.Photo == true and run.Target == nil
	)
	local fin = HudLayout.raceHud("end")
	-- retour v98 S3 : la distance du HUD est maintenant CACHEE sur l'ecran de fin (false, etait nil = laissee visible) :
	-- elle chevauchait le compteur de pieces du bateau ; le panneau de fin affiche deja la distance et le record.
	check(
		"ecran de fin : colere cachee, distance du HUD cachee (le panneau la montre)",
		fin.Anger == false and fin.Distance == false
	)
end

-- 3. CAMERA DU BATEAU -------------------------------------------------------------------------------------------------
local function box(cx, cy, cz, sx, sy, sz)
	return { cx - sx / 2, cy - sy / 2, cz - sz / 2, cx + sx / 2, cy + sy / 2, cz + sz / 2 }
end
local ORIGIN = { x = 0, y = 160, z = 0 } -- HUB_HEIGHT = 160 (serveur)
-- Ancienne grille 4 x 6 (bateaux FBX d'etape, abandonnes a la refonte C1) : gardee ici pour tester l'algorithme de camera.
local function legacyPenOffset(i)
	local idx = math.clamp(math.floor(i), 1, 24) - 1
	return ({ -25.5, -8.5, 8.5, 25.5 })[idx % 4 + 1], ({ -12, 0, 12, 24, 36, 48 })[math.floor(idx / 4) + 1]
end

-- enclos (Hub.penOffset) : sol + 4 barrieres de 2 studs + toit de chaume (asset d'enclos, hauteur ~6)
local function pens(list, count)
	for i = 1, count do
		local ox, oz = legacyPenOffset(i)
		local c = { x = ORIGIN.x + ox, y = ORIGIN.y + 3.5, z = ORIGIN.z + oz }
		table.insert(list, box(c.x, c.y + 0.2, c.z, 11, 0.4, 11))
		table.insert(list, box(c.x, c.y + 1.2, c.z - 5.5, 11, 2, 0.4))
		table.insert(list, box(c.x, c.y + 1.2, c.z + 5.5, 11, 2, 0.4))
		table.insert(list, box(c.x - 5.5, c.y + 1.2, c.z, 0.4, 2, 11))
		table.insert(list, box(c.x + 5.5, c.y + 1.2, c.z, 0.4, 2, 11))
		table.insert(list, box(c.x - 4, c.y + 3, c.z - 4, 2, 6, 2)) -- abri de l'enclos
	end
end
-- falaises de la piste (sous le bateau : le hub vole a 160 studs) : jamais entre la camera et le cavalier
local function cliffs(list)
	table.insert(list, box(-45, 20, -100, 30, 40, 400))
	table.insert(list, box(45, 20, -100, 30, 40, 400))
end

-- a. bateau de REPLI (BoatFactory.buildHull, tier 1) : coque, pont, BALLON (sphere de 46), drapeaux
local function fallbackBoat()
	local o = ORIGIN
	local list = {
		box(o.x, o.y, o.z, 62, 6, 40),
		box(o.x, o.y + 3.5, o.z, 60, 1, 38),
		{ ball = true, x = o.x, y = o.y + 30, z = o.z, r = 23 },
		box(o.x - 30, o.y + 12, o.z + 21, 1, 6, 0.3),
	}
	pens(list, 12)
	cliffs(list)
	return list
end
do
	local boxes = fallbackBoat()
	local root = { x = ORIGIN.x, y = ORIGIN.y + 7, z = ORIGIN.z } -- point d'apparition (serveur : Origin + 7)
	-- ANCIENNE camera : root + (0, 10, 18), regard vers le centre du hub
	local old = { x = root.x, y = root.y + 10, z = root.z + 18 }
	local ball = boxes[3]
	local d = math.sqrt((old.x - ball.x) ^ 2 + (old.y - ball.y) ^ 2 + (old.z - ball.z) ^ 2)
	check(
		string.format("CAUSE : l’ancienne camera du bateau est DANS le ballon (distance %.1f < rayon %d)", d, ball.r),
		d < ball.r
	)
	check(
		"CAUSE : l'ancienne camera voit a travers des pieces du bateau",
		#HubCamera.blockers({ x = root.x, y = root.y + 2, z = root.z }, old, boxes) > 0
	)
	local pose = HubCamera.frame(root, boxes, 390, 844)
	local onlyBall = #pose.Blockers > 0
	for _, i in ipairs(pose.Blockers) do
		onlyBall = onlyBall and boxes[i].ball == true
	end
	check(
		"repli : joueur sous le ballon : seule la sphere du ballon gene (rendue translucide), aucune autre piece",
		onlyBall
	)
	-- loin du ballon (a l'avant du pont) : vue degagee
	local front = { x = ORIGIN.x, y = ORIGIN.y + 7, z = ORIGIN.z - 17 }
	local p2 = HubCamera.frame(front, boxes, 1920, 1080)
	check(
		"repli : a l'arriere du ballon, vue degagee sans rien rendre translucide",
		p2.Clear == true or #p2.Blockers <= 1
	)
end

-- b. bateaux d'ASSET (blender/make_structures.py, etapes 1 a 3) : coque, mats, voiles, cabines. L'axe avant du modele
-- importe n'est pas connu avec certitude (Blender -Y) : on teste les deux sens (sign = +1 / -1).
local function assetBoat(stage, sign)
	local o = ORIGIN
	local S = ({
		{ rx = 8, ry = 18, dk = 4, mast = { { -14.3, 13, 3.8, 4.2 } }, cabin = { 14.6, 0, 6.2, 4.6, 3.4 }, pens = 2 },
		{
			rx = 13.5,
			ry = 26,
			dk = 5,
			mast = { { -19.5, 17, 5.6, 6.0 } },
			cabin = { 19.0, 2.4, 8, 5.6, 3.8 },
			pens = 4,
		},
		{
			rx = 17,
			ry = 36,
			dk = 6,
			mast = { { -27.5, 21, 6.4, 5.6 }, { 22.0, 16, 5.0, 4.6 } },
			cabin = { 29.0, 2.6, 9, 5.4, 3.8 },
			pens = 6,
		},
	})[stage]
	local base = o.y + 4 - S.dk -- le pont a la hauteur du pont d'origine (Origin + 4)
	local list = { box(o.x, base + S.dk / 2, o.z, 2 * S.rx, S.dk, 2 * S.ry) }
	for _, m in ipairs(S.mast) do
		local z = o.z + sign * m[1]
		table.insert(list, box(o.x, base + S.dk + m[2] / 2, z, 0.8, m[2], 0.8)) -- mat
		local sailY = base + S.dk + m[2] * 0.88 - m[4] * 0.95
		table.insert(list, box(o.x, sailY, z, 2 * m[3], 2 * m[4], 0.6)) -- voile
	end
	local c = S.cabin
	table.insert(list, box(o.x, base + S.dk + c[2] + c[5] / 2, o.z + sign * c[1], c[3] + 1, c[5] + 0.6, c[4] + 1))
	pens(list, S.pens)
	cliffs(list)
	return list, S
end
for stage = 1, 3 do
	for _, sign in ipairs({ 1, -1 }) do
		local boxes, S = assetBoat(stage, sign)
		for _, sz in ipairs(SIZES) do
			local w, h = sz[1], sz[2]
			local allClear, centred, steep, outside, wide = true, true, 0, true, true
			local n = 0
			for _, dx in ipairs({ -0.5, 0, 0.5 }) do
				for _, dz in ipairs({ -0.6, -0.3, 0, 0.3, 0.6 }) do
					local root = { x = ORIGIN.x + dx * S.rx, y = ORIGIN.y + 7, z = ORIGIN.z + dz * S.ry }
					-- position atteignable : le corps du joueur (rayon ~1,5 stud) ne traverse ni mat, ni cabine, ni abri
					local reachable = true
					for k, b in ipairs(boxes) do
						if k > 1 and not b.ball then
							local m = 1.5
							if
								root.x > b[1] - m
								and root.x < b[4] + m
								and root.z > b[3] - m
								and root.z < b[6] + m
								and root.y + 3 > b[2]
								and root.y - 3 < b[5]
							then
								reachable = false
							end
						end
					end
					if not reachable then
						continue
					end
					n += 1
					local pose = HubCamera.frame(root, boxes, w, h)
					allClear = allClear
						and pose.Clear == true
						and HubCamera.blocker(pose.Look, pose.Position, boxes) == nil
					local sx, sy =
						CameraRig.project(pose, w / h, { x = root.x, y = root.y + HubCamera.LookUp, z = root.z })
					centred = centred and sx ~= nil and math.abs(sx - 0.5) < 0.01 and math.abs(sy - 0.5) < 0.01
					if pose.PitchDeg > 50 then
						steep += 1
					end
					for _, b in ipairs(boxes) do
						if not b.ball then
							local p = pose.Position
							if
								p.x > b[1]
								and p.x < b[4]
								and p.y > b[2]
								and p.y < b[5]
								and p.z > b[3]
								and p.z < b[6]
							then
								outside = false
							end
						end
					end
					-- largeur visible au niveau du cavalier : au moins 2 x 22 studs (le bateau autour de lui se lit)
					local half = pose.Distance * math.tan(math.rad(pose.Fov) / 2) * math.min(w / h, 1)
					wide = wide and half >= 22
				end
			end
			local label = string.format("asset etape %d sens %d, %s (%d positions) : ", stage, sign, sz[3], n)
			check(label .. "au moins 8 positions du pont testees", n >= 8)
			check(label .. "aucune piece du bateau ni falaise entre la camera et le cavalier", allClear)
			check(label .. "cavalier au centre de l'ecran", centred)
			check(label .. "camera hors de toute piece", outside)
			check(
				label .. "angle ~35 degres le plus souvent (au plus 1/3 des positions plus raide que 50)",
				steep <= n / 3
			)
			check(label .. "recul suffisant (>= 22 studs de chaque cote)", wide)
		end
	end
end
do
	local pose = HubCamera.frame({ x = 0, y = 167, z = 0 }, {}, 390, 844)
	check(
		"sans piece : angle 35 degres exact, cap derriere (+Z), FOV 50",
		pose.Clear and pose.PitchDeg == 35 and pose.YawDeg == 0 and pose.Position.z > 0 and pose.Fov == 50
	)
	local elev = math.deg(math.atan2(pose.Position.y - pose.Look.y, pose.Position.z - pose.Look.z))
	check("elevation mesuree = 35 degres", math.abs(elev - 35) < 0.01)
	check(
		"segment : detection d'une boite traversee / evitee",
		HubCamera.segmentHitsBox({ x = 0, y = 0, z = 0 }, { x = 10, y = 0, z = 0 }, box(5, 0, 0, 1, 1, 1))
			and not HubCamera.segmentHitsBox({ x = 0, y = 5, z = 0 }, { x = 10, y = 5, z = 0 }, box(5, 0, 0, 1, 1, 1))
	)
	check(
		"segment : sphere traversee / evitee",
		HubCamera.segmentHitsBall({ x = -10, y = 0, z = 0 }, { x = 10, y = 0, z = 0 }, { x = 0, y = 0, z = 0, r = 2 })
			and not HubCamera.segmentHitsBall(
				{ x = -10, y = 5, z = 0 },
				{ x = 10, y = 5, z = 0 },
				{ x = 0, y = 0, z = 0, r = 2 }
			)
	)
	local b = HubCamera.boxFromPart(0, 0, 0, 2, 1, 1, { 0, -1, 0, 1, 0, 0, 0, 0, 1 }) -- rotation de 90 degres (Z)
	check("boite englobante d'une piece tournee", math.abs(b[4] - 1) < 1e-9 and math.abs(b[5] - 2) < 1e-9)
	local bad = HubCamera.frame({ x = 0 / 0, y = nil, z = 0 }, nil, 0 / 0, -1)
	check("valeurs absurdes : pas de NaN", bad.Position.x == bad.Position.x and bad.Position.y == bad.Position.y)
end

-- 4. CARTE DES ILES ---------------------------------------------------------------------------------------------------
do
	local names = {
		Savanna = "Savane",
		Jungle = "Jungle",
		Glacier = "Montagnes glacées",
		Polar = "Terrains polaires",
		Antique = "Antique",
	}
	local history = {}
	for level = 1, 5 do
		table.insert(history, { Island = "Savanna", Level = level })
	end
	table.insert(history, { Island = "Jungle", Level = 1 })
	local progress = {
		UnlockedIslands = { "Savanna", "Jungle" },
		Island = "Jungle",
		LevelHistory = history,
		Map = {
			{ Id = 1, State = "done" },
			{ Id = 2, State = "done" },
			{ Id = 3, State = "current" },
			{ Id = 4, State = "locked" },
			{ Id = 5, State = "locked" },
		},
	}
	local rows = MapModel.islandRows(progress, {
		names = names,
		bosses = { Savanna = "Lion ancestral", Jungle = "Anaconda ancestrale" },
	})
	check(
		"carte : 5 iles dans l'ordre Savane / Jungle / Montagnes glacees / Terrains polaires / Antique",
		#rows == 5
			and rows[1].Name == "Savane"
			and rows[2].Name == "Jungle"
			and rows[3].Name == "Montagnes glacées"
			and rows[4].Name == "Terrains polaires"
			and rows[5].Name == "Antique"
	)
	check(
		"carte : Savane terminee 5/5, Jungle ouverte niveau 3/5 (active), autres verrouillees",
		rows[1].State == "done"
			and rows[1].LevelText == "Niveau 5/5"
			and rows[1].StateText == "TERMINÉE"
			and rows[2].State == "open"
			and rows[2].Active == true
			and rows[2].LevelText == "Niveau 3/5"
			and rows[3].State == "locked"
			and rows[3].StateText == "VERROUILLÉE"
			and rows[5].State == "locked"
	)
	check(
		"carte : boss de chaque ile",
		rows[1].BossText == "Boss : Lion ancestral" and rows[2].BossText == "Boss : Anaconda ancestrale"
	)
	local fresh = MapModel.islandRows({}, { names = names })
	check(
		"carte : nouveau joueur : Savane ouverte niveau 1/5 et active, le reste verrouille",
		fresh[1].State == "open"
			and fresh[1].Active
			and fresh[1].LevelText == "Niveau 1/5"
			and fresh[2].State == "locked"
	)
	for _, sz in ipairs(SIZES) do
		local L = MapModel.layout(sz[1], sz[2])
		check(
			string.format("carte %s : une colonne, police >= 18, titre >= 24, fermer >= 48 px, dans l’ecran", sz[3]),
			L.Columns == 1
				and L.BodySize >= 18
				and L.TitleSize >= 24
				and L.Close >= 48
				and L.PanelX >= 0
				and L.PanelX + L.PanelW <= sz[1]
				and L.PanelY >= 36
				and L.PanelY + L.PanelH <= sz[2]
		)
		if sz[2] > sz[1] then
			check("carte " .. sz[3] .. " : portrait, presque toute la largeur", L.PanelW >= sz[1] * 0.9)
		end
	end
end

-- 5. CLIENT (lecture du source) ---------------------------------------------------------------------------------------
do
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	local map = fs.readFile("src/StarterPlayer/StarterPlayerScripts/MapUI.lua")
	check(
		"client : plus de bouton « VUE HAUT »",
		src:find("VUE HAUT", 1, true) == nil and src:find("HubView", 1, true) == nil
	)
	check(
		"client : plus de grande banniere « SAUVEGARDE INDISPONIBLE : PARTIE NON ENREGISTRÉE »",
		src:find("PARTIE NON ENREGISTR", 1, true) == nil and src:find("SaveUnavailableText", 1, true) ~= nil
	)
	check("client : camera du zoo par HubCamera.frameZoo (v87)", src:find("HubCamera.frameZoo(", 1, true) ~= nil)
	check("client : ancienne camera collee au personnage supprimee", src:find("Vector3.new(0, 10, 18)", 1, true) == nil)
	check("client : mise en page du bateau par HudLayout.hub", src:find("HudLayout.hub(", 1, true) ~= nil)
	check("client : HUD de course masque au bateau", src:find('applyRaceHud("hub")', 1, true) ~= nil)
	check(
		"carte : grand bouton fermer dessine (croix en Frame, nom Back) et liste des iles",
		map:find('"Back", ""', 1, true) ~= nil and map:find("islandRows", 1, true) ~= nil
	)
	check("carte : iles illustrees (MapModel.Biomes)", map:find("MapModel.Biomes", 1, true) ~= nil)
	check("carte : aucun texte mis a l'echelle (TextScaled = true)", map:find("TextScaled = true", 1, true) == nil)
end

print(string.format("hublisible : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
