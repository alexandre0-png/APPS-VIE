--!nocheck
-- POSE DU DECOR BLENDER (lot art3 : Assets.Props / Tiles / Buildings / Decor) sur le hub et sur la piste :
--  1. hub : arriere-plan du zoo (ZooDeck.backdropPlan) : batiments de l'ile la plus avancee sur des ilots flottants au-dela
--     de la proue, hors axe du canon, loin des dirigeables et des nuages, budgets ZooDeck (BackdropBudget, partBudget) ;
--     emprise reelle des modeles (manifest_decor.json) dans l'ilot ; repli procedural jamais plus lourd que le modele ;
--  2. BoatFactory sur le faux serveur (AssetLoader simule) : ilots poses, decor sans collision/requete/contact, repli
--     procedural quand aucun modele ne charge, scene <= PartBudget ;
--  3. piste : props et tuiles par biome (Scenery.assetFor) : ids approuves, garde-fou Decor a la hauteur de la recette,
--     modele jamais plus large que la place reservee par la recette, repli quand l'id manque ;
--  4. plans de segment : aucun decor dans un mur de falaise ni dans la zone de jeu, budget par segment, densite des props
--     raisonnable (mobile), determinisme (recyclage de l'anneau de segments / blocs TrackChunks) ;
--  5. sources : SceneryClient (assetFor, enfoncement des tuiles, decor sans collision), serveur (copie prop_ / tile_).
-- RENDU JAMAIS VU : aucun modele charge ici ; orientation, couleurs et lisibilite reelles a verifier dans Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local TrackChunks = require("../src/ReplicatedStorage/WildRush/TrackChunks")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local decor = serde.decode("json", fs.readFile("art/out/decor/manifest_decor.json"))
local ids = serde.decode("json", fs.readFile("art/out/decor/ids_decor.json"))
local byId = {}
for name, r in pairs(ids) do
	if r.moderation == "Approved" and r.assetId then
		byId[tonumber(r.assetId)] = name
	end
end
local GROUP_PREFIX = { Buildings = "bld_", Props = "prop_", Tiles = "tile_" }
-- Entree du manifest d'un modele (par son id approuve).
local function manifestOf(group, key)
	local id = type(Assets[group]) == "table" and Assets[group][key]
	local name = id and byId[id]
	return name and decor[name], name
end

local ZONES = { "Savanna", "Jungle", "Glacier", "Polar", "Antique", "Arctic", "Aquatic" }

-- 1. HUB : ARRIERE-PLAN DU ZOO ---------------------------------------------------------------------------------------------
do
	-- pieces declarees = manifest
	for key, n in pairs(ZooDeck.BackdropParts) do
		local m
		for _, g in ipairs({ "Tiles", "Buildings", "Decor" }) do
			if type(Assets[g]) == "table" and Assets[g][key] then
				m = manifestOf(g, key)
			end
		end
		check("BackdropParts." .. key .. " = manifest (" .. tostring(m and m.parts) .. ")", m ~= nil and m.parts == n)
	end
	check("ZooDeck.FallbackParts <= plus petit modele (3)", ZooDeck.FallbackParts <= 3)
	check("budget total au maximum <= 1200 (" .. ZooDeck.partBudget(24) .. ")", ZooDeck.partBudget(24) <= 1200)
	local clouds, ships = ZooDeck.skyAnchors(8, 7)
	for _, rows in ipairs({ 2, 5, 8 }) do
		local d = ZooDeck.deck(rows)
		for _, zone in ipairs(ZONES) do
			local tag = rows .. " rangees, " .. zone
			local plan, used = ZooDeck.backdropPlan(rows, zone)
			check(tag .. " : deux ilots", #plan == 2)
			check(tag .. " : <= BackdropBudget (" .. used .. ")", used <= ZooDeck.BackdropBudget)
			local half = ZooDeck.IsletSpan / 2
			local okIds, inside, clearBoat, clearSky, fallbackOk, noOverlap = true, true, true, true, true, true
			for _, islet in ipairs(plan) do
				local tm = manifestOf("Tiles", islet.Tile)
				okIds = okIds and tm ~= nil
				local tileH = ZooDeck.plinthTop(islet.Tile, ZooDeck.IsletSpan)
				-- ilot V6 (Assets.Islets) : plus profond que la tuile ; on garde la profondeur la plus grande
				local isle = Assets.Islets and Assets.Islets[islet.Tile]
				if isle then
					tileH = math.max(tileH, ZooDeck.isletArtTop(isle, ZooDeck.IsletSpan))
				end
				-- hors proue / canon / dirigeables : au-dela du bec, hors de l'axe du tir
				clearBoat = clearBoat
					and islet.z + half <= d.ProwTip - 3
					and math.abs(islet.x) - half >= ZooDeck.BackdropClearX
					and islet.Top < 0
				-- nuages bas (y <= -30, ~5 studs au-dessus de leur ancre) sous l'ilot ; nuages hauts et dirigeables lointains
				-- (|x| >= 80 / 110) a l'ecart
				for _, c in ipairs(clouds) do
					if c.y > 0 then
						clearSky = clearSky and math.abs(c.x) - c.w / 2 > math.abs(islet.x) + half
					else
						clearSky = clearSky and c.y + 5.5 < islet.Top - tileH - 2
					end
				end
				for _, sh in ipairs(ships) do
					clearSky = clearSky and math.abs(sh.x) - 10 > math.abs(islet.x) + half
				end
				local boxes = {}
				for _, it in ipairs(islet.Items) do
					local m = manifestOf(it.Group, it.Key)
					okIds = okIds and m ~= nil
					if m then
						local sx, sz = m.max[1] - m.min[1], m.max[2] - m.min[2]
						local k = it.Family == "Decor" and it.Target / m.height or it.Target / math.max(sx, sz)
						local hx, hz = sx * k / 2, sz * k / 2
						-- emprise reelle <= Half declaree, et dans l'ilot (marge 0,5)
						inside = inside
							and hx <= it.Half + 1e-6
							and hz <= it.Half + 1e-6
							and math.abs(it.dx) + it.Half <= half - 0.5
							and math.abs(it.dz) + it.Half <= half - 0.5
						for _, b in ipairs(boxes) do
							if math.abs(b.x - it.dx) < b.h + it.Half and math.abs(b.z - it.dz) < b.h + it.Half then
								noOverlap = false
							end
						end
						table.insert(boxes, { x = it.dx, z = it.dz, h = it.Half })
						fallbackOk = fallbackOk and #ZooDeck.itemFallback(islet, it) <= m.parts
					end
				end
				fallbackOk = fallbackOk and tm ~= nil and #ZooDeck.isletFallback(islet) <= tm.parts
			end
			check(tag .. " : ids approuves (manifest)", okIds)
			check(tag .. " : ilots au-dela de la proue, hors axe du canon, sous le pont", clearBoat)
			check(tag .. " : a l'ecart des nuages et dirigeables", clearSky)
			check(tag .. " : batiments dans l'ilot (emprise reelle)", inside)
			check(tag .. " : batiments sans chevauchement", noOverlap)
			check(tag .. " : repli procedural <= pieces du modele", fallbackOk)
			-- avec le decor du pont : budgets ZooDeck tenus
			local deckParts = 0
			for _, it in ipairs(ZooDeck.deckProps(rows, zone)) do
				local m = manifestOf(it.Group, it.Key)
				deckParts += m and m.parts or 99
			end
			check(tag .. " : decor du pont <= PropsBudget (" .. deckParts .. ")", deckParts <= ZooDeck.PropsBudget)
		end
	end
	-- batiments par ile la plus avancee
	local function keys(zone)
		local out = {}
		for _, islet in ipairs(ZooDeck.backdropPlan(5, zone)) do
			for _, it in ipairs(islet.Items) do
				out[it.Key] = true
			end
		end
		return out
	end
	local sv, aq, an, gl = keys("Savanna"), keys("Aquatic"), keys("Antique"), keys("Glacier")
	check("savane (ferme) : saloon et moulin", sv.saloon and sv.windmill)
	check("aquatique : phare", aq.lighthouse == true)
	check("antique : temple, arche, pyramide", an.temple and an.ruin_arch and an.pyramid)
	check("glacier : abri", gl.shelter == true)
	check("jungle : grange", keys("Jungle").barn == true)
	check("zone inconnue : savane", keys("Inconnue").saloon == true)
	check(
		"isletParts : socle (max tuile / ilot V6) + batiments",
		ZooDeck.isletParts(ZooDeck.BackdropOfZone.Savanna[1])
			== math.max(ZooDeck.BackdropParts.sand, ZooDeck.IsletArtParts.sand) + ZooDeck.BackdropParts.saloon
	)
end

-- 2. BOATFACTORY (faux serveur, AssetLoader simule) ------------------------------------------------------------------------
local function buildWith(available, zone)
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local BoatFactory = w.module("Services/BoatFactory")
	local Inst = w.Instance
	local allowed = {}
	for _, g in ipairs({ "Buildings", "Props", "Tiles", "Decor" }) do
		for _, id in pairs(Assets[g]) do
			allowed[id] = true
		end
	end
	local cloned = {}
	AssetLoader.clone = function(id)
		if not available or not allowed[id] then
			return nil
		end
		local m = Inst.new("Model")
		local p = Inst.new("Part")
		p.Name = "Corps__A7683F"
		p.Size = roblox.Vector3.new(1, 1, 1)
		p.CFrame = roblox.CFrame.new(0, 0.5, 0)
		p.CanCollide = true
		p.CanQuery = true
		p.CanTouch = true
		p.Parent = m
		m:SetAttribute("FakeId", id)
		table.insert(cloned, id)
		return m
	end
	AssetLoader.guard = function(model, family, opts)
		if not model then
			return nil, { Reason = "absent" }
		end
		local p = model:GetChildren()[1]
		local t = opts and opts.Target or 1
		p.Size = family == "Structure" and roblox.Vector3.new(t, t * 0.4, t * 0.98)
			or roblox.Vector3.new(t * 0.5, t, t * 0.5)
		p.CFrame = roblox.CFrame.new(0, p.Size.Y / 2, 0)
		return model, { Reason = "ok" }
	end
	local entries = {
		{ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 3 },
		{ Zone = zone, Species = "X", Captured = false, Level = 0 },
	}
	local origin = roblox.Vector3.new(0, 160, 0)
	return BoatFactory.build(origin, 2, entries), cloned, origin
end

local function allGhost(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and (d.CanCollide or d.CanQuery or d.CanTouch) then
			return false
		end
	end
	return true
end

do
	local boat, _, origin = buildWith(true, "Antique")
	local bd = boat:FindFirstChild("Backdrop")
	check("hub : arriere-plan cree", bd ~= nil and bd:GetAttribute("Islets") == 2)
	-- Antique : 2 tuiles + temple + arche + pyramide = 5 modeles
	check(
		"hub : tuiles et batiments approuves poses (" .. tostring(bd and bd:GetAttribute("Placed")) .. ")",
		bd:GetAttribute("Placed") == 5
	)
	local islet1 = bd:FindFirstChild("Islet1")
	check(
		"hub : ilot 1 = temple et arche",
		islet1:FindFirstChild("Bld_temple") ~= nil and islet1:FindFirstChild("Bld_ruin_arch") ~= nil
	)
	check("hub : ilot 2 = pyramide", bd:FindFirstChild("Islet2"):FindFirstChild("Bld_pyramid") ~= nil)
	check("hub : decor de l'arriere-plan sans collision / requete / contact", allGhost(bd))
	local plan = ZooDeck.backdropPlan(2, "Antique")
	local deckY = boat:GetAttribute("DeckY")
	local tpos = islet1:FindFirstChild("Bld_temple"):GetPivot().Position
	check(
		"hub : temple pose sur le dessus de l'ilot, a sa place",
		math.abs(tpos.Y - (deckY + plan[1].Top)) < 1e-3
			and math.abs(tpos.X - (origin.X + plan[1].x + plan[1].Items[1].dx)) < 1e-3
	)
	check(
		"hub : scene (arriere-plan compris) <= PartBudget",
		boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget")
	)
	-- retours 2 zoo : l'etiquette de variante de chaque animal est un BillboardGui (aucune piece en plus) et les pieces
	-- d'animaux sont comptees a part (AnimalParts <= AnimalBudget), hors du budget de la scene
	local labelled, labelParts = 0, 0
	for _, c in ipairs(boat:GetChildren()) do
		local g = c:GetAttribute("HubPen") and c:FindFirstChild("HerdLabel")
		if g then
			labelled += 1
			labelParts += g:IsA("BasePart") and 1 or 0
		end
	end
	check("hub : etiquette de variante par animal, sans piece", labelled >= 1 and labelParts == 0)
	check(
		"hub : pieces d'animaux comptees a part et dans leur budget",
		boat:GetAttribute("AnimalParts") > 0 and boat:GetAttribute("AnimalParts") <= boat:GetAttribute("AnimalBudget")
	)
end

do
	local boat = buildWith(false, "Aquatic")
	local bd = boat:FindFirstChild("Backdrop")
	local parts = 0
	for _, d in ipairs(bd:GetDescendants()) do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	local _, planned = ZooDeck.backdropPlan(2, "Aquatic")
	check("sans modele : aucun modele approuve pose", bd:GetAttribute("Placed") == 0)
	check("sans modele : repli procedural visible (ilots + maisonnettes)", parts == 8)
	check("sans modele : repli <= budget prevu (" .. parts .. "/" .. planned .. ")", parts <= planned)
	check("sans modele : repli sans collision / requete / contact", allGhost(bd))
	check("sans modele : scene <= PartBudget", boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget"))
end

-- 3. PISTE : PROPS ET TUILES PAR BIOME -------------------------------------------------------------------------------------
local RACE = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus", "GreatWall" }
local NEW_KINDS = {
	"TermiteSmall",
	"TermiteTall",
	"Cherry",
	"Barrels",
	"Crates",
	"Haybales",
	"Fence",
	"Sign",
	"Campfire",
	"Minecart",
	"Cart",
	"Flag",
	"GroundTile",
	-- lanterne sur poteau (prop_lantern) et props restants (tonneau, caisse, angle de cloture, voie)
	"Lantern",
	"Barrel",
	"Crate",
	"FenceCorner",
	"Rails",
}
local isNew = {}
for _, n in ipairs(NEW_KINDS) do
	isNew[n] = true
	local k = Scenery.Kinds[n]
	check(n .. " : type de plaine (plan 2), modele possible", k ~= nil and k.Plane == 2 and k.Asset == true)
	check(n .. " : repli procedural <= 3 pieces", k ~= nil and #k.Parts <= 3)
end
-- manifest d'un nom de WildRushDecor (cle Decor / prop_ / tile_)
local function manifestForAsset(name)
	if string.sub(name, 1, 5) == "prop_" then
		return manifestOf("Props", string.sub(name, 6))
	elseif string.sub(name, 1, 5) == "tile_" then
		return manifestOf("Tiles", string.sub(name, 6))
	end
	return manifestOf("Decor", name)
end
local mappedProps, mappedTiles = 0, 0
for zone, b in pairs(Scenery.Biomes) do
	for kindName, key in pairs(b.PropAssets or {}) do
		check(zone .. "." .. kindName .. " : prop " .. key .. " approuve", type(Assets.Props[key]) == "number")
	end
	if b.Tile then
		check(zone .. " : tuile " .. b.Tile .. " approuvee", type(Assets.Tiles[b.Tile]) == "number")
	end
	for _, plane in ipairs({ "Plane2", "Plane3" }) do
		for _, e in ipairs(b[plane] or {}) do
			local kind = Scenery.Kinds[e[1]]
			local name = Scenery.assetFor(zone, e[1])
			if isNew[e[1]] and table.find(RACE, zone) then
				check(zone .. "." .. e[1] .. " (" .. plane .. ") : modele approuve mappe", name ~= nil)
			end
			local m = name and manifestForAsset(name)
			if m and isNew[e[1]] then
				if string.sub(name, 1, 5) == "prop_" then
					mappedProps += 1
				elseif string.sub(name, 1, 5) == "tile_" then
					mappedTiles += 1
				end
				-- garde-fou Decor a la hauteur visee (comme SceneryClient), echelles extremes de la recette
				for _, scale in ipairs({ Scenery.PlainMinScale, kind.Scale[1] * 0.7, kind.Scale[1], kind.Scale[2] }) do
					local sx, sy, sz = m.max[1] - m.min[1], m.height, m.max[2] - m.min[2]
					local target, maxLen = Scenery.assetTarget(kind, scale), Scenery.assetMaxFoot(kind, scale)
					local f = AssetGauge.fitFactor(
						"Decor",
						{ X = sx, Y = sy, Z = sz },
						{ Target = target, MaxLen = maxLen }
					)
					local ok, why = AssetGauge.check(
						"Decor",
						{ X = sx * f, Y = sy * f, Z = sz * f },
						{ Target = target, MaxLen = maxLen, Parts = m.parts }
					)
					check(zone .. "." .. e[1] .. " x" .. scale .. " : garde-fou Decor (" .. tostring(why) .. ")", ok)
					-- le modele tient dans la place reservee par la recette (rayon Rx de l'objet)
					local reach = math.sqrt((sx * f) ^ 2 + (sz * f) ^ 2) / 2
					check(
						zone
							.. "."
							.. e[1]
							.. " x"
							.. scale
							.. " : modele dans l'emprise reservee ("
							.. string.format("%.2f <= %.2f", reach, kind.R * scale)
							.. ")",
						reach <= kind.R * scale + 0.05
					)
				end
				check(zone .. "." .. e[1] .. " : <= Scenery.MaxAssetParts", m.parts <= Scenery.MaxAssetParts)
			end
		end
	end
end
check("props mappes sur la piste (" .. mappedProps .. ")", mappedProps >= 8)
check("tuiles mappees sur la piste (" .. mappedTiles .. ")", mappedTiles >= 6)
-- tuile : enfoncee, seul le dessus depasse (0,3 a l'echelle), jamais une marche
local gt = Scenery.Kinds.GroundTile
check(
	"tuile : dessus du modele enfonce a 0,3 x echelle",
	math.abs(Scenery.assetTarget(gt, 1) - Scenery.assetSink(gt, 1) - 0.3) < 1e-9
)
check("types sans Sink : aucun enfoncement", Scenery.assetSink(Scenery.Kinds.Fence, 1) == 0)
check(
	"assetTarget sans AssetH = hauteur de recette",
	Scenery.assetTarget(Scenery.Kinds.Sign, 2) == Scenery.Kinds.Sign.H * 2
)
-- repli quand l'id manque : aucun nom => recette procedurale
do
	local fence = Assets.Props.fence
	Assets.Props.fence = nil
	check("id de prop absent => repli procedural (assetFor nil)", Scenery.assetFor("Savanna", "Fence") == nil)
	Assets.Props.fence = fence
	check("id de prop present => prop_fence", Scenery.assetFor("Savanna", "Fence") == "prop_fence")
	local sand = Assets.Tiles.sand
	Assets.Tiles.sand = nil
	check("id de tuile absent => repli procedural", Scenery.assetFor("Savanna", "GroundTile") == nil)
	Assets.Tiles.sand = sand
	check("tuile presente => tile_sand", Scenery.assetFor("Savanna", "GroundTile") == "tile_sand")
	local tt = Assets.Decor.termite_tall
	Assets.Decor.termite_tall = nil
	check("id de decor absent => repli procedural", Scenery.assetFor("Savanna", "TermiteTall") == nil)
	Assets.Decor.termite_tall = tt
	check("type sans modele (Tuft) => nil", Scenery.assetFor("Savanna", "Tuft") == nil)
	check(
		"zone ou type inconnu => nil",
		Scenery.assetFor("Inconnue", "Fence") == nil and Scenery.assetFor("Savanna", "Foo") == nil
	)
	check("prop non mappe dans la zone (cloture en jungle) => nil", Scenery.assetFor("Jungle", "Fence") == nil)
end

-- 3b. LANTERNE ET COUVERTURE DES MODELES -------------------------------------------------------------------------------------
do
	local function weightIn(list, name)
		for _, e in ipairs(list or {}) do
			if e[1] == name then
				return e[2]
			end
		end
		return 0
	end
	local lantern = manifestOf("Props", "lantern")
	check("prop_lantern approuve et au manifest", lantern ~= nil)
	check("prop_lantern : decor <= 8 pieces", lantern ~= nil and lantern.parts <= 8)
	local gl, po, gw = Scenery.Biomes.Glacier, Scenery.Biomes.Polar, Scenery.Biomes.GreatWall
	-- glacier : la lanterne remplace le feu de camp dans la plaine ; le feu de camp reste au sommet
	check("glacier : lanterne dans la plaine", weightIn(gl.Plane2, "Lantern") > 0)
	check("glacier : plus de feu de camp en guise de lanterne", weightIn(gl.Plane2, "Campfire") == 0)
	check("glacier : feu de camp garde au sommet", weightIn(gl.Plane3, "Campfire") > 0)
	check(
		"polaire : lanterne et feu de camp",
		weightIn(po.Plane2, "Lantern") > 0 and weightIn(po.Plane2, "Campfire") > 0
	)
	check("muraille : lanterne", weightIn(gw.Plane2, "Lantern") > 0)
	for _, z in ipairs({ "Glacier", "Polar", "GreatWall" }) do
		check(z .. " : Lantern -> prop_lantern", Scenery.assetFor(z, "Lantern") == "prop_lantern")
	end
	check("lanterne hors biome (savane) => nil", Scenery.assetFor("Savanna", "Lantern") == nil)
	-- voie : modele jamais sous AssetGauge.MinY (0,2), meme a l'echelle minimale
	check(
		"rails : hauteur visee >= MinY a PlainMinScale",
		Scenery.assetTarget(Scenery.Kinds.Rails, Scenery.PlainMinScale) >= AssetGauge.Families.Decor.MinY
	)
	-- chaque modele de Props / Buildings / Tiles est pose quelque part (piste des biomes de course, pont ou
	-- arriere-plan du zoo), sauf l'arche d'arrivee (ligne d'arrivee : code de course) et le pont (aucun cours d'eau
	-- dans la plaine a falaises)
	local RESERVED = { finish_arch = true, bridge = true }
	local used = { Props = {}, Buildings = {}, Tiles = {} }
	for _, zone in ipairs(RACE) do
		local b = Scenery.Biomes[zone]
		for _, plane in ipairs({ "Plane2", "Plane3" }) do
			for _, e in ipairs(b[plane] or {}) do
				local name = Scenery.assetFor(zone, e[1])
				if name and string.sub(name, 1, 5) == "prop_" then
					used.Props[string.sub(name, 6)] = true
				elseif name and string.sub(name, 1, 5) == "tile_" then
					used.Tiles[string.sub(name, 6)] = true
				end
			end
		end
	end
	for _, zone in ipairs(ZONES) do
		for _, it in ipairs(ZooDeck.deckProps(5, zone)) do
			used[it.Group][it.Key] = true
		end
		for _, islet in ipairs(ZooDeck.backdropPlan(5, zone)) do
			used.Tiles[islet.Tile] = true
			for _, it in ipairs(islet.Items) do
				if used[it.Group] then
					used[it.Group][it.Key] = true
				end
			end
		end
	end
	for _, g in ipairs({ "Props", "Buildings", "Tiles" }) do
		for key in pairs(Assets[g]) do
			if not RESERVED[key] then
				check("Assets." .. g .. "." .. key .. " pose (piste ou zoo)", used[g][key] == true)
			end
		end
	end
end

-- 4. PLANS DE SEGMENT : RIEN DANS LES MURS, BUDGETS, DENSITE, DETERMINISME ---------------------------------------------------
do
	local L = GameConfig.SegmentLength
	for _, quality in ipairs({ "High", "Low" }) do
		local inWall, inField, overBudget, newCount, segs, propsMax = 0, 0, 0, 0, 0, 0
		local summitOff, seen = 0, {}
		local maxParts = Scenery.segmentBudget(quality, GameConfig)
		for seed = 1, 10 do
			for index = 0, 40 do
				local s = seed * 7919
				local plan = Scenery.segmentPlan(s, index, GameConfig, { Quality = quality, Zones = RACE })
				local blocks = Canyon.segmentBlocks(s, index, GameConfig, quality, {})
				segs += 1
				local parts, props = 0, 0
				for _, it in ipairs(plan) do
					parts += Scenery.partsOf(it)
					if isNew[it.Kind] then
						newCount += 1
						props += 1
						seen[it.Kind] = true
						local d = -it.Z
						local inner = Canyon.innerOver(blocks, it.Side, d - it.Rx, d + it.Rx)
						if it.Plane == 2 then
							-- plaine : entre la zone de jeu et le pied de la falaise, emprise entiere
							if math.abs(it.X) + it.Rx > inner + Scenery.FootOverlap + 1e-6 then
								inWall += 1
							end
							if math.abs(it.X) - it.Rx < Scenery.Field - 1e-6 then
								inField += 1
							end
						elseif it.Plane == 3 then
							-- sommet : emprise entiere au-dela du bord interieur (sur la terrasse), jamais en surplomb de la plaine
							if math.abs(it.X) - it.Rx < inner then
								summitOff += 1
							end
						end
					end
				end
				propsMax = math.max(propsMax, props)
				if parts > maxParts then
					overBudget += 1
				end
			end
		end
		check(quality .. " : nouveaux decors poses (" .. newCount .. ")", newCount > 0)
		check(quality .. " : aucun decor du lot dans un mur de falaise (" .. inWall .. ")", inWall == 0)
		check(quality .. " : aucun decor du lot dans la zone de jeu / couloirs (" .. inField .. ")", inField == 0)
		check(quality .. " : decor de sommet sur la terrasse (" .. summitOff .. ")", summitOff == 0)
		check(quality .. " : budget de pieces par segment tenu (" .. overBudget .. ")", overBudget == 0)
		check(
			quality
				.. " : densite raisonnable ("
				.. string.format("%.2f", newCount / segs)
				.. " / segment, max "
				.. propsMax
				.. ")",
			newCount / segs <= 2.5 and propsMax <= 6
		)
		check(quality .. " : lanterne sur poteau posee", seen.Lantern == true)
		if quality == "High" then
			check("High : props du ranch poses (cloture, foin ou panneau)", seen.Fence or seen.Haybales or seen.Sign)
			check("High : tuiles de sol posees sur les terrasses", seen.GroundTile == true)
		end
	end
	-- recyclage : le plan d'un segment ne depend que de (graine, index, qualite), pas de l'ordre de construction de l'anneau
	-- ni du bloc d'obstacles TrackChunks tire pour ce segment
	local a = Scenery.segmentPlan(4242, 7, GameConfig, { Quality = "High", Zones = RACE })
	for i = 0, 12 do
		Scenery.segmentPlan(4242, i, GameConfig, { Quality = "High", Zones = RACE })
	end
	local b = Scenery.segmentPlan(4242, 7, GameConfig, { Quality = "High", Zones = RACE })
	local same = #a == #b
	for i = 1, math.min(#a, #b) do
		same = same and a[i].Kind == b[i].Kind and a[i].X == b[i].X and a[i].Z == b[i].Z and a[i].Scale == b[i].Scale
	end
	check("recyclage : segment reconstruit a l'identique", same)
	check(
		"TrackChunks : bloc deterministe (meme graine, meme index)",
		TrackChunks.pick(4242, 7) == TrackChunks.pick(4242, 7)
	)
end

-- 5. SOURCES -----------------------------------------------------------------------------------------------------------------
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/SceneryClient.lua")
	check(
		"SceneryClient : modele choisi par Scenery.assetFor",
		client:find("Scenery.assetFor(item.Zone, item.Kind)", 1, true) ~= nil
	)
	check(
		"SceneryClient : hauteur visee Scenery.assetTarget",
		client:find("Target = Scenery.assetTarget(kind, item.Scale)", 1, true) ~= nil
	)
	check(
		"SceneryClient : tuile enfoncee (assetSink)",
		client:find("Scenery.assetSink(kind, item.Scale)", 1, true) ~= nil
	)
	check(
		"SceneryClient : decor sans collision / requete / contact",
		client:find("d.CanCollide = false", 1, true) ~= nil
			and client:find("d.CanQuery = false", 1, true) ~= nil
			and client:find("d.CanTouch = false", 1, true) ~= nil
	)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : props et tuiles copies dans WildRushDecor (prop_ / tile_)",
		server:find("prop_ = Assets.Props, tile_ = Assets.Tiles", 1, true) ~= nil
	)
	local boat = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	check(
		"BoatFactory : arriere-plan compte dans PartCount",
		boat:find("DeckProps = true, Backdrop = true", 1, true) ~= nil
	)
	check("BoatFactory : decor de l'arriere-plan via asDecor", boat:find("AssetLoader.asDecor(tile)", 1, true) ~= nil)
	-- jamais une table Assets.X redeclaree
	local src = fs.readFile("src/ReplicatedStorage/WildRush/Assets.lua")
	for _, g in ipairs({ "Props", "Tiles", "Buildings", "Decor" }) do
		local _, n = string.gsub(src, "\nAssets%." .. g .. " = {", "")
		check("Assets." .. g .. " declaree une seule fois", n == 1)
	end
end

print(string.format("art_pose : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
