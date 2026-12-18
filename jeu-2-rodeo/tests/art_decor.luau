-- Tests Lune du lot Art V3 « decor » (blender/v5_decor.py, blender/v5_pens.py) : manifestes, limites AssetGauge,
-- nommage Nom__RRGGBB, enclos 11 x 11 a centre libre, ids de Assets.lua presents et « Approved » dans ids_decor.json,
-- decors de course compatibles avec Scenery (garde-fou Decor a la hauteur de la recette).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DIR = "art/out/decor"
local function load(file)
	local ok, data = pcall(function()
		return serde.decode("json", fs.readFile(DIR .. "/" .. file))
	end)
	return ok and data or nil
end
local decor = load("manifest_decor.json")
local pens = load("manifest_pens.json")
local ids = load("ids_decor.json")
check("manifest_decor.json lisible", decor ~= nil)
check("manifest_pens.json lisible", pens ~= nil)
check("ids_decor.json lisible", ids ~= nil)
decor = decor or {}
pens = pens or {}
ids = ids or {}

-- 1. limites AssetGauge et nommage -------------------------------------------------------------------------------------
local MAXTRIS = { Decor = 1500, Structure = 12000 }
local count = 0
for _, man in ipairs({ decor, pens }) do
	for id, v in pairs(man) do
		if id ~= "kinds" then
			count += 1
			local fam = AssetGauge.Families[v.family]
			check(id .. " : famille connue", fam ~= nil)
			if fam then
				check(id .. " : " .. v.parts .. " pieces <= " .. fam.MaxParts, v.parts >= 1 and v.parts <= fam.MaxParts)
				check(id .. " : " .. v.tris .. " triangles", v.tris <= MAXTRIS[v.family])
			end
			check(id .. " : une piece par nom", #v.names == v.parts)
			for _, n in ipairs(v.names) do
				check(id .. " : nom " .. n .. " = Nom__RRGGBB", string.match(n, "^%a+__%x%x%x%x%x%x$") ~= nil)
			end
			-- pivot centre-bas
			check(id .. " : pieds a z = 0", math.abs(v.min[3]) < 0.02)
			check(
				id .. " : centre en x = y = 0",
				math.abs(v.min[1] + v.max[1]) < 0.05 and math.abs(v.min[2] + v.max[2]) < 0.05
			)
		end
	end
end
check("au moins 70 modeles (decor + enclos), vu " .. count, count >= 70)

-- 2. enclos : 12 biomes x 3 niveaux, 11 x 11, centre libre, gabarit PenGauge --------------------------------------------
local BIOMES = {
	"savanna",
	"arctic",
	"jungle",
	"desert",
	"mountain",
	"ruins",
	"farm",
	"lake",
	"taiga",
	"plains",
	"cherry",
	"meadow",
}
for _, b in ipairs(BIOMES) do
	for lv = 1, 3 do
		local id = string.format("pen_%s_%d", b, lv)
		local v = pens[id]
		check(id .. " present", v ~= nil)
		if v then
			local sx, sz = v.max[1] - v.min[1], v.max[2] - v.min[2]
			check(
				id .. string.format(" : emprise 11 x 11 (%.2f x %.2f)", sx, sz),
				sx <= 11.3 and sz <= 11.3 and sx >= 10.9
			)
			check(id .. " : centre libre pour l'animal", v.center_blocked == 0)
			check(id .. " : niveau " .. lv, v.level == lv)
			local f = AssetGauge.fitFactor(
				"Structure",
				{ X = sx, Y = v.height, Z = sz },
				{ Target = HubScene.PenTarget }
			)
			local ok = AssetGauge.check(
				"Structure",
				{ X = sx * f, Y = v.height * f, Z = sz * f },
				{ Target = HubScene.PenTarget, Gauge = HubScene.PenGauge, Parts = v.parts }
			)
			check(id .. " : passe le garde-fou Structure (PenGauge)", ok)
		end
	end
	-- le niveau 3 est plus riche que le niveau 1
	local a, c = pens["pen_" .. b .. "_1"], pens["pen_" .. b .. "_3"]
	if a and c then
		check(b .. " : niveau 3 plus riche que niveau 1", c.tris > a.tris)
	end
end

-- 3. ids de Assets.lua : presents et Approved dans ids_decor.json -------------------------------------------------------
local byId = {}
for name, r in pairs(ids) do
	if r.moderation == "Approved" and r.assetId then
		byId[tonumber(r.assetId)] = name
	end
end
-- lot graphismes2 (5 decors de course, blender/v5_graphismes2.py) : memes exigences (Approved dans le fichier d'ids du lot)
for name, r in pairs(serde.decode("json", fs.readFile("art/out/graphismes2/ids_graphismes2.json"))) do
	if r.moderation == "Approved" and r.assetId then
		byId[tonumber(r.assetId)] = name
	end
end
local legacy = {}
for _, v in pairs(Assets.Legacy.Decor) do
	legacy[v] = true
end
for _, v in ipairs(Assets.Legacy.Pen) do
	legacy[v] = true
end
local function approved(label, id)
	check(label .. " (" .. tostring(id) .. ") Approved dans ids_decor.json ou ancien id", byId[id] ~= nil or legacy[id])
end
for k, id in pairs(Assets.Decor) do
	approved("Assets.Decor." .. k, id)
end
for _, group in ipairs({ "Props", "Tiles", "Buildings" }) do
	for k, id in pairs(Assets[group]) do
		approved("Assets." .. group .. "." .. k, id)
		check(
			"Assets." .. group .. "." .. k .. " : nom du modele",
			byId[id] ~= nil and string.find(byId[id], k, 1, true) ~= nil
		)
	end
end
local nb = 0
for biome, set in pairs(Assets.PenBiome) do
	nb += 1
	check("PenBiome." .. biome .. " : 3 apparences", #set == 3)
	for lv, id in ipairs(set) do
		approved("PenBiome." .. biome .. "[" .. lv .. "]", id)
		check(
			"PenBiome." .. biome .. "[" .. lv .. "] = pen_" .. string.lower(biome) .. "_" .. lv,
			byId[id] == "pen_" .. string.lower(biome) .. "_" .. lv
		)
	end
end
check("au moins 6 biomes d'enclos branches, vu " .. nb, nb >= 6)
check("Assets.Pen : 3 niveaux (compatibilite BoatFactory)", #Assets.Pen == 3)
for i, id in ipairs(Assets.Pen) do
	approved("Assets.Pen[" .. i .. "]", id)
end

-- 4. Assets.penFor : niveaux 1-9 regroupes en 3 apparences, repli generique ---------------------------------------------
check("penTier 1..3 -> 1", Assets.penTier(1) == 1 and Assets.penTier(3) == 1)
check("penTier 4..6 -> 2", Assets.penTier(4) == 2 and Assets.penTier(6) == 2)
check("penTier 7..9 -> 3", Assets.penTier(7) == 3 and Assets.penTier(9) == 3 and Assets.penTier(12) == 3)
check("penTier nil -> 1", Assets.penTier(nil) == 1)
local anyBiome = next(Assets.PenBiome)
if anyBiome then
	check("penFor(biome, 5) = PenBiome[biome][2]", Assets.penFor(anyBiome, 5) == Assets.PenBiome[anyBiome][2])
end
check("penFor(biome inconnu, 8) = Assets.Pen[3]", Assets.penFor("Inconnu", 8) == Assets.Pen[3])

-- 5. decors de course : chaque cle Scenery mappee passe le garde-fou Decor a la hauteur de sa recette ------------------
check("table kinds dans manifest_decor.json", type(decor.kinds) == "table")
for zone, b in pairs(Scenery.Biomes) do
	for kindName, key in pairs(b.Assets or {}) do
		local kind = Scenery.Kinds[kindName]
		local id = Assets.Decor[key]
		local model = id and byId[id]
		local v = model and decor[model]
		if v then -- un ancien id (Legacy) n'a pas d'entree au manifest : deja verifie en Studio
			local sx, sy, sz = v.max[1] - v.min[1], v.height, v.max[2] - v.min[2]
			local target, maxLen = kind.H, Scenery.assetMaxFoot(kind, 1)
			local f = AssetGauge.fitFactor("Decor", { X = sx, Y = sy, Z = sz }, { Target = target, MaxLen = maxLen })
			local ok, why = AssetGauge.check(
				"Decor",
				{ X = sx * f, Y = sy * f, Z = sz * f },
				{ Target = target, MaxLen = maxLen, Parts = v.parts }
			)
			check(
				zone .. "." .. kindName .. " -> " .. model .. " passe le garde-fou Decor (" .. tostring(why) .. ")",
				ok
			)
			check(zone .. "." .. kindName .. " : <= Scenery.MaxAssetParts", v.parts <= Scenery.MaxAssetParts)
		end
	end
end

-- 5. PARCELLES SANS ANIMAL (retours v98 S14) : pen_locked (???) et pen_free (LIBRE), meme gabarit que les dioramas -------
do
	check(
		"Assets.PenState : Locked et Free",
		type(Assets.PenState) == "table" and Assets.PenState.Locked and Assets.PenState.Free
	)
	for key, model in pairs({ Locked = "pen_locked", Free = "pen_free" }) do
		local id = Assets.PenState and Assets.PenState[key]
		check("PenState." .. key .. " = " .. model .. " Approved", id ~= nil and byId[id] == model)
		local v = pens[model]
		check(model .. " au manifeste", v ~= nil)
		if v then
			local sx, sz = v.max[1] - v.min[1], v.max[2] - v.min[2]
			check(
				model .. string.format(" : emprise 11 x 11 (%.2f x %.2f)", sx, sz),
				sx <= 11.2 and sz <= 11.2 and sx >= 10.9 and sz >= 10.9
			)
			check(model .. " : <= ZooDeck.PenBudget - 2 (panneau)", v.parts <= ZooDeck.PenBudget - 2)
			local f = AssetGauge.fitFactor(
				"Structure",
				{ X = sx, Y = v.height, Z = sz },
				{ Target = HubScene.PenTarget }
			)
			check(
				model .. " : passe le garde-fou Structure (PenGauge)",
				AssetGauge.check(
					"Structure",
					{ X = sx * f, Y = v.height * f, Z = sz * f },
					{ Target = HubScene.PenTarget, Gauge = HubScene.PenGauge, Parts = v.parts }
				)
			)
		end
	end
	-- sols textures : chaque diorama porte la bordure usee et les grains (ground_detail)
	for _, b in ipairs(BIOMES) do
		local v = pens["pen_" .. b .. "_1"]
		local grains = 0
		for _, n in ipairs(v and v.names or {}) do
			if n:match("^Bordure__") or n:match("^Grain__") then
				grains += 1
			end
		end
		check("pen_" .. b .. "_1 : sol texture (bordure + grains)", grains >= 2)
	end
end

print(string.format("art_decor : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
