-- Tests Lune du garde-fou UNIQUE des modeles importes (audit final E : AssetGauge + AssetLoader.guard).
-- Faux modeles uniquement : le pivot reel, l'orientation reelle et le rendu des FBX ne sont PAS verifies ici (Studio).
local fs = require("@lune/fs")
local process = require("@lune/process")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local SeatPose = require("../src/ReplicatedStorage/WildRush/SeatPose")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a, b, eps)
	return math.abs(a - b) <= (eps or 1e-3)
end

-- FAUX CFRAME (injecte dans deps) : position + lacet seulement.
local FakeCF = {}
local cfMeta = {}
cfMeta.__mul = function(a, b)
	return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z, yaw = a.yaw + b.yaw }, cfMeta)
end
function FakeCF.new(x, y, z)
	return setmetatable({ x = x or 0, y = y or 0, z = z or 0, yaw = 0 }, cfMeta)
end
function FakeCF.Angles(_, yaw, _)
	return setmetatable({ x = 0, y = 0, z = 0, yaw = yaw or 0 }, cfMeta)
end
local FakeEnum = { ModelStreamingMode = { Atomic = "Atomic" } }

-- FAUX MODELE : pieces = boites ; ScaleTo agrandit autour du pivot (WorldPivot), comme Model:ScaleTo.
local function fakePart(cx, cy, cz, sx, sy, sz, name)
	local p = { c = { cx, cy, cz }, Name = name or "Part", attrs = {} }
	p.Size = { X = sx, Y = sy, Z = sz }
	p.IsA = function(_, class)
		return class == "BasePart"
	end
	p.SetAttribute = function(self, k, v)
		self.attrs[k] = v
	end
	setmetatable(p, {
		__index = function(t, k)
			if k == "CFrame" then
				return {
					GetComponents = function()
						return t.c[1], t.c[2], t.c[3], 1, 0, 0, 0, 1, 0, 0, 0, 1
					end,
				}
			end
			return nil
		end,
	})
	return p
end
local function fakeModel(parts, opts)
	opts = opts or {}
	local m = { parts = parts, scale = 1, pivot = opts.pivot or { 0, 0, 0 }, yaw = 0, attrs = {}, destroyed = false }
	m.IsA = function(_, class)
		return class == "Model"
	end
	m.GetDescendants = function()
		return m.parts
	end
	m.GetAttribute = function(_, k)
		return m.attrs[k]
	end
	m.SetAttribute = function(_, k, v)
		m.attrs[k] = v
	end
	m.GetPivot = function()
		return { Position = { X = m.pivot[1], Y = m.pivot[2], Z = m.pivot[3] } }
	end
	m.Destroy = function()
		m.destroyed = true
	end
	if opts.scalable ~= false then
		m.GetScale = function()
			return m.scale
		end
		m.ScaleTo = function(_, s)
			local k = s / m.scale
			for _, p in ipairs(m.parts) do
				for i = 1, 3 do
					p.c[i] = m.pivot[i] + (p.c[i] - m.pivot[i]) * k
				end
				p.Size = { X = p.Size.X * k, Y = p.Size.Y * k, Z = p.Size.Z * k }
			end
			m.scale = s
		end
	end
	return setmetatable(m, {
		__newindex = function(t, k, v)
			if k == "WorldPivot" then
				rawset(t, "pivot", { v.x, v.y, v.z })
				rawset(t, "yaw", v.yaw)
			end
			rawset(t, "_" .. k, v)
		end,
	})
end
local logs, warns = {}, {}
local function deps(diag)
	return {
		CFrame = FakeCF,
		Enum = FakeEnum,
		warn = function(m)
			table.insert(warns, m)
		end,
		print = function(m)
			table.insert(logs, m)
		end,
		Diag = diag ~= false,
	}
end
local function bounds(m)
	return HubScene.boundsOf(m.parts)
end

-- Puma importe a ~100x, pivot au CENTRE de la boite (cas courant d'un Model sans PrimaryPart) : corps 48 x 100 x 246.
local function puma(scale)
	local k = scale or 100
	return fakeModel({
		fakePart(0, 0, 0, 0.48 * k, 0.6 * k, 1.6 * k, "Corps__aa8866"),
		fakePart(0, 0.2 * k, -1.0 * k, 0.4 * k, 0.6 * k, 0.46 * k, "Tete__aa8866"),
		fakePart(0, -0.3 * k, 0.4 * k, 0.2 * k, 0.4 * k, 0.4 * k, "Patte__553322"),
	}, { pivot = { 3, 0, 0 } })
end

-- 1. FAMILLES ET DECISION PURE ---------------------------------------------------------------------------------------
do
	for _, name in ipairs({ "Animal", "Boss", "Decor", "Structure", "Visitor", "Icon" }) do
		local f = AssetGauge.Families[name]
		check(
			name .. " : famille definie (mesure, bornes, physique)",
			f ~= nil and f.Measure ~= nil and f.MaxParts ~= nil
		)
	end
	check("Animal : longueur max 11,5", AssetGauge.Families.Animal.MaxLen == 11.5)
	check("Animal : hauteur mini visee 2,8 (> obstacles sautables 2,5)", AssetGauge.Families.Animal.MinTarget == 2.8)
	check("Boss : hauteur max 14", AssetGauge.Families.Boss.MaxY == 14)
	check("Animal et Boss : streaming Atomic", AssetGauge.Families.Animal.Atomic and AssetGauge.Families.Boss.Atomic)
	check("Decor : jamais Atomic (statique)", not AssetGauge.Families.Decor.Atomic)
	-- facteur relatif
	local f, capped = AssetGauge.fitFactor("Animal", { X = 48, Y = 100, Z = 246 }, { Target = 5.2 })
	check("fitFactor : plafonne par la longueur (246 x f = 11,5)", capped and near(246 * f, 11.5))
	local f2 = AssetGauge.fitFactor("Animal", { X = 30, Y = 100, Z = 100 }, { Target = 5 })
	check("fitFactor : hauteur visee sans plafond", near(f2, 0.05))
	local f3 = AssetGauge.fitFactor("Animal", { X = 3, Y = 1, Z = 3 }, { Target = 2 })
	check("fitFactor : hauteur relevee a 2,8 (MinTarget)", near(f3, 2.8))
	check(
		"fitFactor : tailles invalides => 1",
		AssetGauge.fitFactor("Animal", { X = 0 / 0, Y = 1, Z = 1 }, { Target = 5 }) == 1
			and AssetGauge.fitFactor("Animal", { X = 1, Y = 0, Z = 1 }, { Target = 5 }) == 1
	)
	check(
		"fitFactor : Structure (XZ) vers la cible",
		near(AssetGauge.fitFactor("Structure", { X = 1200, Y = 300, Z = 900 }, { Target = 12 }), 0.01)
	)
	check(
		"fitFactor : facteur impose (ellipse du bateau)",
		AssetGauge.fitFactor("Structure", { X = 1, Y = 1, Z = 1 }, { Factor = 0.3 }) == 0.3
	)
	-- decisions
	check("check : animal conforme", AssetGauge.check("Animal", { X = 2, Y = 5, Z = 11 }, { Target = 5 }))
	local ok, why = AssetGauge.check("Animal", { X = 2, Y = 5, Z = 14.2 }, { Target = 5 })
	check("check : animal de 14,2 de long refuse (emprise)", not ok and why == "emprise")
	ok, why = AssetGauge.check("Animal", { X = 2, Y = 30, Z = 4 }, { Target = 5 })
	check("check : animal trop haut refuse", not ok and why == "trop_haut")
	ok, why = AssetGauge.check("Animal", { X = 2, Y = 5, Z = 4 }, { Target = 5, Parts = 200 })
	check("check : trop de pieces refuse", not ok and why == "trop_de_pieces")
	ok, why = AssetGauge.check("Animal", { X = 2, Y = 5, Z = 4 }, { Target = 5, Largest = 60 })
	check("check : piece geante refusee", not ok and why == "piece_geante")
	ok, why = AssetGauge.check("Structure", { X = 30, Y = 3, Z = 9 }, { Target = 12, Gauge = { 6, 15.6 } })
	check("check : canon hors gabarit refuse", not ok and why == "longueur_hors_gabarit")
	check(
		"check : canon dans le gabarit",
		AssetGauge.check("Structure", { X = 12, Y = 6, Z = 7 }, { Gauge = { 6, 15.6 } })
	)
	ok, why = AssetGauge.check("Visitor", { X = 9, Y = 5, Z = 3 }, { Target = 5 })
	check("check : visiteur de 9 de large refuse (audit E11 : gabarit enfin effectif)", not ok and why == "emprise")
	check("check : valeurs invalides refusees", not AssetGauge.check("Decor", { X = 0 / 0, Y = 1, Z = 1 }, {}))
	check("check : famille inconnue refusee", not AssetGauge.check("Xyz", { X = 1, Y = 1, Z = 1 }, {}))
	-- Scenery.assetSizeOk passe par AssetGauge (meme decision qu'avant)
	local acacia = Scenery.Kinds.AcaciaA
	check(
		"decor : Scenery.assetSizeOk delegue a AssetGauge.check(Decor) avec l'emprise de la recette",
		Scenery.assetSizeOk(acacia, 1, acacia.R * 2, acacia.H, acacia.R * 2)
			and not Scenery.assetSizeOk(acacia, 1, Scenery.assetMaxFoot(acacia, 1) + 1, acacia.H, 1)
	)
end

-- 2. GUARD : pivot, echelle relative, mesure, physique, streaming, avertissement unique, ligne de diagnostic --------------
do
	AssetGauge.resetWarnings()
	logs, warns = {}, {}
	local m = puma(100)
	local b0 = bounds(m)
	local ok, info = AssetGauge.guard(m, "Animal", { Id = 82281703840955, Target = 4.6 }, deps(true))
	local b = bounds(m)
	check("guard : puma 100x accepte", ok and info.Reason == "ok")
	check("guard : longueur <= 11,5 apres mise a l'echelle", math.max(b.sx, b.sz) <= 11.5 + 1e-6)
	check("guard : hauteur >= 2,8 et <= 10", b.sy >= 2.8 and b.sy <= 10)
	check(
		"guard : pivot normalise au CENTRE-BAS de la boite d'origine",
		near(m.pivot[1], b0.cx) and near(m.pivot[2], b0[2]) and near(m.pivot[3], b0.cz)
	)
	check("guard : le bas du modele reste au pivot (pose au sol par PivotTo)", near(b[2], m.pivot[2]))
	check(
		"guard : decalage du pivot d'origine releve (x = 3, y = +moitie de hauteur)",
		info.Pivot ~= nil and near(info.Pivot[1], 3) and info.Pivot[2] > 0
	)
	check("guard : orientation par defaut -Z (aucun lacet)", m.yaw == 0 and info.Front == "-Z")
	check("guard : tete reperee cote -Z (heuristique, journal seulement)", info.Head == "-Z")
	-- physique : creature
	local query, collide, anchored = 0, 0, 0
	for _, p in ipairs(m.parts) do
		query += p.CanQuery and 1 or 0
		collide += p.CanCollide and 1 or 0
		anchored += p.Anchored and 1 or 0
	end
	check("physique : une seule piece requetable (ciblage)", query == 1)
	check("physique : aucune collision (monture comprise), tout ancre", collide == 0 and anchored == #m.parts)
	check("physique : piece de ciblage = la plus grosse, attribut WRTarget", m.parts[1].attrs.WRTarget == true)
	check("streaming : Atomic pour un modele articule", rawget(m, "_ModelStreamingMode") == "Atomic")
	check("attribut AssetGauge = ok", type(m.attrs.AssetGauge) == "string" and m.attrs.AssetGauge:sub(1, 2) == "ok")
	check(
		"diagnostic : une ligne [AssetGauge] id=... size=... fit=... pivot=...",
		#logs == 1
			and logs[1]:find("[AssetGauge] id=82281703840955", 1, true) ~= nil
			and logs[1]:find("size=", 1, true) ~= nil
			and logs[1]:find("fit=x", 1, true) ~= nil
			and logs[1]:find("pivot=", 1, true) ~= nil
	)
	-- echelle RELATIVE : un deuxieme passage (clone repris d'un cache) ne change plus rien
	local before = bounds(m)
	local ok2, info2 = AssetGauge.guard(m, "Animal", { Id = 82281703840955, Target = 4.6 }, deps(true))
	local after = bounds(m)
	check("guard : idempotent (facteur relatif ~1)", ok2 and near(info2.Factor, 1, 1e-6) and near(after.sy, before.sy))
	check("diagnostic : une seule ligne par id", #logs == 1)
	-- sans DIAGNOSTICS : aucune ligne
	logs = {}
	AssetGauge.guard(puma(100), "Animal", { Id = "autre", Target = 4.6 }, deps(false))
	check("diagnostic : coupe sans le drapeau Launch DIAGNOSTICS", #logs == 0)
	-- decor : fantome complet, pas Atomic
	local d = fakeModel({ fakePart(0, 50, 0, 100, 100, 100, "Rocher") })
	AssetGauge.guard(d, "Decor", { Id = "rock_a", Target = 3, MaxLen = 12 }, deps(false))
	check("decor : aucune piece requetable", d.parts[1].CanQuery == false and d.parts[1].CanCollide == false)
	check("decor : pas de streaming Atomic", rawget(d, "_ModelStreamingMode") == nil)
end

-- 3. REFUS : un seul warn par id, repli procedural ---------------------------------------------------------------------
do
	AssetGauge.resetWarnings()
	warns = {}
	-- decor plat : hauteur minuscule => facteur enorme => emprise geante
	local function flat()
		return fakeModel({ fakePart(0, 0, 0, 400, 0.01, 400, "Sol") })
	end
	local ok1, info1 = AssetGauge.guard(flat(), "Decor", { Id = "acacia_a", Target = 9, MaxLen = 40 }, deps(false))
	local ok2 = AssetGauge.guard(flat(), "Decor", { Id = "acacia_a", Target = 9, MaxLen = 40 }, deps(false))
	check(
		"refus : decor plat refuse (longueur plafonnee => trop bas)",
		not ok1 and not ok2 and (info1.Reason == "trop_bas" or info1.Reason == "emprise")
	)
	check("refus : UN seul warn pour le meme id", #warns == 1 and warns[1]:find("acacia_a", 1, true) ~= nil)
	-- sans ScaleTo (asset publie sans Model racine)
	local raw = fakeModel({ fakePart(0, 0, 0, 1, 1, 1) }, { scalable = false })
	local okRaw, infoRaw = AssetGauge.guard(raw, "Animal", { Id = 1, Target = 5 }, deps(false))
	check("refus : modele sans ScaleTo", not okRaw and infoRaw.Reason == "echelle_impossible")
	local okEmpty, infoEmpty = AssetGauge.guard(fakeModel({}), "Animal", { Id = 2, Target = 5 }, deps(false))
	check("refus : modele sans piece", not okEmpty and infoEmpty.Reason == "aucune_piece")
	check("refus : attribut AssetGauge = fallback:<raison>", raw.attrs.AssetGauge == "fallback:echelle_impossible")
	-- pieces trop nombreuses
	local many = {}
	for i = 1, 120 do
		table.insert(many, fakePart(0, i * 0.01, 0, 1, 1, 3))
	end
	local okMany, infoMany = AssetGauge.guard(fakeModel(many), "Animal", { Id = 3, Target = 5 }, deps(false))
	check("refus : 120 pieces pour un animal", not okMany and infoMany.Reason == "trop_de_pieces")
end

-- 4. ORIENTATION : -Z = avant ------------------------------------------------------------------------------------------
do
	check(
		"frontYaw : -Z 0, +Z pi, +X -pi/2, -X pi/2, inconnu 0",
		AssetGauge.frontYaw("-Z") == 0
			and near(AssetGauge.frontYaw("+Z"), math.pi)
			and near(AssetGauge.frontYaw("+X"), -math.pi / 2)
			and near(AssetGauge.frontYaw("-X"), math.pi / 2)
			and AssetGauge.frontYaw("bizarre") == 0
	)
	-- rotation d'un vecteur avant (0,0,-1) par le lacet : (-sin a, 0, -cos a) doit donner l'axe avant declare
	local function forward(a)
		return -math.sin(a), -math.cos(a)
	end
	local fx, fz = forward(AssetGauge.frontYaw("+X"))
	check("frontYaw(+X) : le -Z du pivot pointe vers +X du modele", near(fx, 1) and near(fz, 0))
	fx, fz = forward(AssetGauge.frontYaw("+Z"))
	check("frontYaw(+Z) : le -Z du pivot pointe vers +Z du modele", near(fx, 0) and near(fz, 1))
	local m = puma(100)
	m.attrs.FrontAxis = "+Z"
	AssetGauge.guard(m, "Animal", { Id = 77, Target = 4.6 }, deps(false))
	check("orientation : attribut FrontAxis = +Z => pivot tourne d'un demi-tour", near(m.yaw, math.pi))
	AssetGauge.FrontAxis[78] = "-X"
	local m2 = puma(100)
	AssetGauge.guard(m2, "Animal", { Id = 78, Target = 4.6 }, deps(false))
	check("orientation : table FrontAxis par id", near(m2.yaw, math.pi / 2))
	AssetGauge.FrontAxis[78] = nil
	check("orientation : table FrontAxis vide par defaut (convention -Z)", next(AssetGauge.FrontAxis) == nil)
end

-- 5. STRUCTURES (canon, enclos, bateau) et VISITEURS : memes cibles qu'avant ---------------------------------------------
do
	local cannon = fakeModel({
		fakePart(0, 50, 0, 920, 100, 700, "Plateforme"),
		fakePart(0, 200, -100, 300, 300, 700, "Tube"),
	})
	local ok, info =
		AssetGauge.guard(cannon, "Structure", { Id = "cannon", Target = 12, Gauge = { 6, 15.6 } }, deps(false))
	check(
		"canon 100x : ramene a 12 studs (CANNON_TARGET inchange)",
		ok and near(math.max(info.Size.X, info.Size.Z), 12)
	)
	local pen = fakeModel({ fakePart(0, 20, 0, 1040, 40, 1040, "Sol"), fakePart(-500, 140, -500, 44, 200, 44) })
	local okPen, infoPen = AssetGauge.guard(
		pen,
		"Structure",
		{ Id = "pen", Target = HubScene.PenTarget, Gauge = HubScene.PenGauge },
		deps(false)
	)
	check(
		"enclos 100x : ramene a PenTarget (11)",
		okPen and near(math.max(infoPen.Size.X, infoPen.Size.Z), HubScene.PenTarget)
	)
	local boat = fakeModel({ fakePart(0, 0, 0, 6200, 500, 4000, "Coque") })
	local okBoat, infoBoat =
		AssetGauge.guard(boat, "Structure", { Id = "boat", Factor = 0.015, Gauge = HubScene.BoatGauge }, deps(false))
	check("bateau : facteur d'ellipse impose, gabarit BoatGauge", okBoat and near(infoBoat.Size.X, 93))
	local visitor = fakeModel({ fakePart(0, 0, 0, 600, 500, 200, "Famille") })
	local okV, infoV = AssetGauge.guard(visitor, "Visitor", { Id = "family1" }, deps(false))
	check("visiteur : hauteur 5, emprise 6 (<= 7)", okV and near(infoV.Size.Y, 5) and infoV.Size.X <= 7)
end

-- 6. ANIMAUX SAUVAGES : hauteur >= 2,8, longueur <= 11,5 (manifestes des modeles approuves) ---------------------------------
do
	local low = {}
	for species, h in pairs(Assets.AnimalHeight) do
		if h < Assets.MinAnimalHeight then
			table.insert(low, species)
		end
	end
	check("hauteur minimale 2,8 pour toutes les especes (" .. table.concat(low, ",") .. ")", #low == 0)
	check("plancher commun : Assets.MinAnimalHeight == Families.Animal.MinTarget", Assets.MinAnimalHeight == 2.8)
	local key = {
		hippopotamus = "Hippo",
		snowpanther = "SnowPanther",
		arcticfox = "ArcticFox",
		kingpenguin = "KingPenguin",
		emperorpenguin = "EmperorPenguin",
		muskox = "MuskOx",
		snowowl = "SnowOwl",
		polarbear = "PolarBear",
		chinesedragon = "ChineseDragon",
	}
	local tooLong, gaugeBad, seen = {}, {}, 0
	-- Lots ART BIBLE V3 (art/out/<lot>/manifest_<lot>.json) d'abord : ils remplacent les modeles v1/v4 de la meme espece.
	local dirs, done = {}, {}
	for _, sub in ipairs(fs.readDir("art/out")) do
		if sub ~= "models" and sub ~= "models_iles" and sub ~= "preview" and fs.isDir("art/out/" .. sub) then
			table.insert(dirs, "art/out/" .. sub)
		end
	end
	table.sort(dirs)
	table.insert(dirs, "art/out/models_iles")
	table.insert(dirs, "art/out/models")
	for _, dir in ipairs(dirs) do
		for _, file in ipairs(fs.readDir(dir)) do
			if file:match("^manifest_.*%.json$") then
				local serde = require("@lune/serde")
				local data = serde.decode("json", fs.readFile(dir .. "/" .. file))
				for name, v in pairs(data) do
					local short = name:gsub("^animal_", "")
					local species = key[short] or (short:sub(1, 1):upper() .. short:sub(2))
					local h = not done[species] and Assets.AnimalHeight[species]
					if h and name:match("^animal_") then
						done[species] = true
						seen += 1
						local len = (v.max[2] - v.min[2]) / v.height
						local wid = (v.max[1] - v.min[1]) / v.height
						if len * h > 11.5 + 0.05 then
							table.insert(tooLong, string.format("%s %.1f", species, len * h))
						end
						-- le garde-fou, applique a la taille normalisee (hauteur 1), respecte toujours la longueur max
						local f = AssetGauge.fitFactor("Animal", { X = wid, Y = 1, Z = len }, { Target = h })
						local ok = AssetGauge.check(
							"Animal",
							{ X = wid * f, Y = f, Z = len * f },
							{ Target = h, Parts = v.parts }
						)
						if not ok or len * f > 11.5 + 1e-6 or (f < 2.8 and len * f < 8) then
							table.insert(gaugeBad, species)
						end
					end
				end
			end
		end
	end
	check("manifestes lus (>= 45 especes)", seen >= 45)
	check(
		"longueur <= 11,5 a la hauteur de jeu (panthere, jaguar, puma, hippo reduits) : " .. table.concat(tooLong, ", "),
		#tooLong == 0
	)
	check(
		"garde-fou : toutes les especes des manifestes passent (" .. table.concat(gaugeBad, ",") .. ")",
		#gaugeBad == 0
	)
	check(
		"troupeaux : meme couloir => ecart >= longueur max (Spawner.SameLaneSpacing)",
		require("../src/ReplicatedStorage/WildRush/Spawner").CONFIG.SameLaneSpacing >= AssetGauge.Families.Animal.MaxLen
	)
	check(
		"animal le plus bas (2,8) plus haut que l'obstacle sautable le plus haut",
		(function()
			local maxLow = 0
			for _, zone in pairs(GameConfig.Obstacles) do
				for _, kind in pairs(zone) do
					if type(kind) == "table" and kind.Jumpable and type(kind.H) == "number" then
						maxLow = math.max(maxLow, kind.H)
					end
				end
			end
			return Assets.MinAnimalHeight > math.max(maxLow, 2.5)
		end)()
	)
end

-- 7. BOSS : taille bornee, face au cavalier, LionAncestral dimensionne -----------------------------------------------------
do
	check(
		"bossTarget : 9 -> 9, 11 -> 11, 21 -> 14, nil -> 9",
		AssetGauge.bossTarget(9) == 9
			and AssetGauge.bossTarget(11) == 11
			and AssetGauge.bossTarget(21) == 14
			and AssetGauge.bossTarget(nil) == 9
	)
	local a = AssetGauge.FACE_PLAYER_YAW
	-- avant du modele (0,0,-1) apres lacet a : (-sin a, -cos a) ; le cavalier est en +Z du boss
	check(
		"boss : tourne vers le cavalier (+Z), plus de charge a reculons",
		near(-math.cos(a), 1) and near(-math.sin(a), 0)
	)
	check("LionAncestral : AnimalHeight defini (9)", Assets.AnimalHeight.LionAncestral == 9)
	-- repli procedural de l'elephant ancestral (H 11) : plus de x2,2 (21 studs) ; mesure puis cible
	local elephant = fakeModel({
		fakePart(0, 4, 0, 4.6, 4, 7, "Body"),
		fakePart(0, 5, -4.4, 2.6, 3, 2.4, "Head"),
		fakePart(0, 1.3, -2, 1.2, 2.6, 1.2, "Leg"),
	}, { pivot = { 0, 0, 0 } })
	local okE, infoE = AssetGauge.guard(
		elephant,
		"Boss",
		{ Id = "proc:Elephant", Target = AssetGauge.bossTarget(11), Keep = true },
		deps(false)
	)
	check(
		"boss de repli : hauteur = cible (11), <= 14, longueur <= 16",
		okE and near(infoE.Size.Y, 11) and infoE.Size.Y <= 14 and math.max(infoE.Size.X, infoE.Size.Z) <= 16
	)
	local big = fakeModel({ fakePart(0, 0, 0, 3, 100, 30, "Corps") })
	local okB, infoB = AssetGauge.guard(big, "Boss", { Id = "huge", Target = AssetGauge.bossTarget(30) }, deps(false))
	check("boss approuve : 100 de haut ramene a 14", okB and near(infoB.Size.Y, 14))
end

-- 8. FORMES DE REPLI PAR ARCHETYPE et PROMENADE DU ZOO -----------------------------------------------------------------
do
	local shapes = {
		Buffalo = true,
		Zebra = true,
		Elephant = true,
		Giraffe = true,
		Gorilla = true,
		Crocodile = true,
		Tiger = true,
		Rhino = true,
		Bird = true,
	}
	local function has(n)
		return shapes[n] == true
	end
	local function shape(s)
		return AssetGauge.shapeFor(s, SeatPose.archetypeOf(s), has)
	end
	check("repli : espece avec forme propre gardee", shape("Elephant") == "Elephant" and shape("Rhino") == "Rhino")
	check("repli : chevre -> zebre (quadrupede)", shape("Goat") == "Zebra")
	check(
		"repli : autruche, manchot, faucon -> oiseau",
		shape("Ostrich") == "Bird" and shape("KingPenguin") == "Bird" and shape("Falcon") == "Bird"
	)
	check("repli : ours -> lourd (buffle)", shape("Bear") == "Buffalo")
	check(
		"repli : varan -> crocodile ; singe -> gorille",
		shape("Monitor") == "Crocodile" and shape("Monkey") == "Gorilla"
	)
	check("repli : jaguar -> tigre (felin)", shape("Jaguar") == "Tiger")
	check("repli : espece inconnue -> tigre", shape("Inconnu") == "Tiger")
	local tigers = 0
	for species in pairs(Assets.AnimalHeight) do
		if not has(species) and shape(species) == "Tiger" and SeatPose.archetypeOf(species) ~= "Feline" then
			tigers += 1
		end
	end
	check("repli : plus aucune espece non feline affichee en tigre", tigers == 0)
	local src = fs.readFile("src/ServerScriptService/Services/ModelFactory.lua")
	check("ModelFactory : forme d'oiseau generique", src:find("Bird = {", 1, true) ~= nil)
	-- promenade bornee a l'enclos
	local wElephant = HubScene.wanderHalfFor(4.5)
	check("promenade : elephant (demi-longueur 4,5) reste dans la cloture", 4.5 + wElephant <= HubScene.PenHalf - 0.29)
	check("promenade : petit animal garde 3,2", HubScene.wanderHalfFor(1) == HubScene.WanderHalf)
	check("promenade : animal trop long => immobile", HubScene.wanderHalfFor(6) == 0)
	local inside = true
	for t = 0, 200, 0.5 do
		local dx, dz = HubScene.wander(t, 3, wElephant)
		if math.abs(dx) + 4.5 > HubScene.PenHalf or math.abs(dz) + 4.5 > HubScene.PenHalf then
			inside = false
		end
	end
	check("promenade : trajet de l'elephant toujours dans l'enclos", inside)
end

-- 9. LES CINQ CONTROLES AD HOC PASSENT PAR LE GARDE-FOU (lecture du code) --------------------------------------------------
do
	local function src(p)
		return fs.readFile("src/" .. p)
	end
	local track = src("ServerScriptService/Services/Track.lua")
	check(
		"Track : canon par AssetLoader.guard(Structure), cible CANNON_TARGET 12 inchangee",
		track:find('AssetLoader.guard(AssetLoader.clone(Assets.Cannon), "Structure"', 1, true) ~= nil
			and track:find("local CANNON_TARGET = 12", 1, true) ~= nil
			and track:find("CANNON_TARGET * 1.3 or longest", 1, true) == nil
	)
	check(
		"Track : animaux sauvages par le garde-fou Animal (plus de ScaleTo ad hoc)",
		track:find('AssetLoader.guard(AssetLoader.clone(approvedId), "Animal"', 1, true) ~= nil
			and track:find("ScaleTo", 1, true) == nil
	)
	local server = src("ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : montures et boss par le garde-fou (plus de ScaleTo, plus de facteur 2,2)",
		server:find('AssetLoader.clone(id), "Animal"', 1, true) ~= nil
			and server:find('AssetLoader.clone(id), "Boss"', 1, true) ~= nil
			and server:find("ScaleTo", 1, true) == nil
			and server:find("2.2 *", 1, true) == nil
	)
	check("serveur : boss tourne vers le cavalier", select(2, server:gsub("AssetGauge.FACE_PLAYER_YAW", "")) >= 2)
	check(
		"serveur : cle d'asset du boss = son id, sinon son espece",
		server:find("Assets.Animals[config.Id] or Assets.Animals[config.Species]", 1, true) ~= nil
	)
	local boat = src("ServerScriptService/Services/BoatFactory.lua")
	check(
		"BoatFactory : animaux et visiteurs par le garde-fou (bateau et enclos proceduraux depuis la refonte C1)",
		boat:find("fitLongest", 1, true) == nil
			and select(2, boat:gsub("AssetLoader.guard%(", "")) >= 2
			and boat:find('"Visitor"', 1, true) ~= nil
	)
	check(
		"BoatFactory : zoo en modele approuve ou repli par archetype",
		-- retour v95 R9 : l'enclos recoit aussi la variante possedee ; retours 2 zoo : le premier animal est la premiere
		-- variante de l'enclos (BoatFactory.herdIds), les autres sont ajoutees par growHerds (meme zooAnimal, meme repli)
		boat:find("BoatFactory.zooAnimal(entry.Species, Variants.get(ids[1]))", 1, true) ~= nil
			and boat:find("pcall(BoatFactory.zooAnimal, species, Variants.get(h.Ids[j]))", 1, true) ~= nil
			and boat:find("AssetGauge.shapeFor(species, SeatPose.archetypeOf(species)", 1, true) ~= nil
	)
	local scenery = src("StarterPlayer/StarterPlayerScripts/SceneryClient.lua")
	check(
		"SceneryClient : decor par AssetGauge.guard(Decor) (plus d'assetSizeOk ni de ScaleTo ad hoc)",
		scenery:find('AssetGauge.guard(model, "Decor"', 1, true) ~= nil
			and scenery:find("ScaleTo", 1, true) == nil
			and scenery:find("assetSizeOk", 1, true) == nil
	)
	local loader = src("ServerScriptService/Services/AssetLoader.lua")
	check(
		"AssetLoader.guard : unique, journal sous Launch DIAGNOSTICS",
		loader:find("function AssetLoader.guard(", 1, true) ~= nil
			and loader:find('Launch.on("DIAGNOSTICS")', 1, true) ~= nil
	)
	check(
		"AssetGauge : WorldPivot normalise",
		src("ReplicatedStorage/WildRush/AssetGauge.lua"):find("WorldPivot", 1, true) ~= nil
	)
	check(
		"AnimalRig : seule la piece de ciblage reste requetable",
		src("ServerScriptService/Services/AnimalRig.lua"):find('GetAttribute("WRTarget")', 1, true) ~= nil
	)
	local race = src("StarterPlayer/StarterPlayerScripts/RaceFX.lua")
	check(
		"CaptureAnnounce : CanQuery et CanTouch a false (audit E14)",
		race:find("anchor.CanQuery = false", 1, true) ~= nil and race:find("anchor.CanTouch = false", 1, true) ~= nil
	)
	check(
		"HubZoo : promenade bornee par animal (HubWanderHalf)",
		src("StarterPlayer/StarterPlayerScripts/HubZoo.lua"):find("HubWanderHalf", 1, true) ~= nil
	)
end

-- 10. ACACIAS DE LA SAVANE : diametre <= place disponible, frequence minimale ----------------------------------------------
do
	local acacias, segs = 0, 0
	for seed = 1, 10 do
		for index = 0, 20 do
			segs += 1
			for _, it in
				ipairs(Scenery.segmentPlan(seed * 7919, index, GameConfig, { Quality = "High", Zones = { "Savanna" } }))
			do
				if it.Plane == 2 and (it.Kind == "AcaciaA" or it.Kind == "AcaciaB") then
					acacias += 1
					if math.abs(it.X) - it.Rx < Scenery.Field - 1e-6 then
						acacias = -1e9 -- un acacia dans la zone de jeu
					end
				end
			end
		end
	end
	-- Refonte B (R51 prime : jamais d'arbre dans un mur) : FootOverlap = 0, les acacias de plaine sont reduits a la bande libre
	-- (echelle mini 0,3) et l'essentiel des arbres est desormais SUR LA PISTE (obstacle Tree des blocs TrackChunks).
	local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
	local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
	local trees, tsegs = 0, 0
	for seed = 1, 10 do
		local gen = Segments.newGenerator(seed * 7919, AnimalConfig.Animals, GameConfig)
		for _ = 1, 10 do
			local seg = gen:Next()
			tsegs += 1
			for _, o in ipairs(seg.Obstacles) do
				if o.Kind == "Tree" then
					trees += 1
				end
			end
		end
	end
	check(
		string.format(
			"acacias : >= 2 par segment de savane en moyenne (decor %.2f + piste %.2f), hors zone de jeu",
			acacias / segs,
			trees / tsegs
		),
		acacias >= 0 and acacias / segs + trees / tsegs >= 2
	)
	check("acacias : echelle mini de reduction 0,3 (bande libre avant la falaise)", Scenery.PlainMinScale == 0.3)
	check("acacias : aucun empietement sur la falaise (FootOverlap = 0)", Scenery.FootOverlap == 0)
end

print(string.format("assetgauge : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
