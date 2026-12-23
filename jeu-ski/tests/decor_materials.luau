-- Matériaux PBR des modèles (docs/REALISME.md) : chaque pièce de chaque FBX du jeu reçoit un matériau par règle de nom ; les variantes
-- citées existent au catalogue et dans le projet Rojo ; les ids des cartes viennent de assets/textures_pbr/ids.json.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local H = require("./lib/harness")
local DecorMaterials = require("../src/ReplicatedStorage/Shared/DecorMaterials")
local Materials = require("../src/ReplicatedStorage/Config/Materials")
local Terrain = require("../src/ReplicatedStorage/Config/Terrain")

-- Matériaux de base acceptés (noms d'Enum.Material existants).
local BASES = {
	Snow = true,
	Limestone = true,
	Glacier = true,
	Ice = true,
	Rock = true,
	Slate = true,
	Ground = true,
	WoodPlanks = true,
	Wood = true,
	Cobblestone = true,
	Concrete = true,
	Metal = true,
	LeafyGrass = true,
	Metal = true,
	SmoothPlastic = true,
	Rubber = true,
	Fabric = true,
	Glass = true,
}

H.test("catalogue : matériaux de base valides, tuiles plausibles, motifs réguliers jamais « organic »", function()
	local n = 0
	for name, v in pairs(Materials.Variants) do
		n += 1
		H.ok(string.sub(name, 1, 4) == "Ski_", name .. " : préfixe Ski_")
		H.ok(BASES[v.base], name .. " : matériau de base inconnu " .. tostring(v.base))
		H.ok(v.tile >= 2 and v.tile <= 32, name .. " : StudsPerTile hors bornes")
		H.ok(type(v.texture) == "string" and #v.texture > 0, name .. " : texture")
	end
	H.ok(n >= 20, "variantes : " .. n)
	for _, regular in ipairs({ "Ski_Damee", "Ski_DameeDure", "Ski_Bardage", "Ski_Rondins", "Ski_Bardeaux", "Ski_Pierre", "Ski_Lauze", "Ski_Tole" }) do
		H.eq(Materials.Variants[regular].organic, false, regular)
	end
end)

H.test("règles : cas types (chalet, hôtel, gare, pylône, cabine, arbre, rocher, piquet)", function()
	local function r(model: string, part: string): (string?, string?)
		local look = DecorMaterials.resolve(model, part)
		return if look then look.material else nil, if look then look.variant else nil
	end
	local m, v = r("Chalet_A", "Murs__D2B48C")
	H.eq(v, "Ski_Rondins", "murs de chalet en rondins")
	m, v = r("Hotel_A", "MursHaut__8A6A4A")
	H.eq(v, "Ski_Bardage", "étages d'hôtel en bardage")
	m, v = r("Hotel_A", "MursBas__A39C92")
	H.eq(v, "Ski_Crepi", "rez-de-chaussée enduit")
	m, v = r("Hotel_A", "Soubassement__8A857E")
	H.eq(v, "Ski_Pierre")
	m, v = r("Hotel_A", "Toit__4A4A52")
	H.eq(v, "Ski_Lauze", "toit gris : lauzes")
	m, v = r("Chalet_A", "Toit__5A4638")
	H.eq(v, "Ski_Bardeaux", "toit brun : tavaillons")
	m, v = r("Gondola_StationBottom", "Toit__4A4A52")
	H.eq(v, "Ski_Tole", "toit de gare : bac acier")
	m, v = r("Gondola_Cabin", "Toit__E9ECEF")
	H.eq(v, "Ski_Peinture")
	m, v = r("Hotel_A", "Neige__FAFAFA")
	H.eq(m, "Snow")
	H.eq(v, nil, "la neige des modèles prend la variante du terrain")
	m, v = r("Hotel_A", "Volets__7A2E22")
	H.eq(v, "Ski_BoisVieux")
	m, v = r("Pylon_Lift_A", "Mat__8D949C")
	H.eq(v, "Ski_Acier")
	m, v = r("Pylon_Lift_A", "Mat__C23127")
	H.eq(v, "Ski_Peinture", "bande rouge de balisage : laque")
	m, v = r("Pylon_Lift_A", "Galet__1C1C1E")
	H.eq(v, "Ski_Caoutchouc")
	m, v = r("Pylon_Lift_A", "Beton__A7A49C")
	H.eq(v, "Ski_Beton")
	m, v = r("Gondola_StationBottom", "Poteau__6B4A2E")
	H.eq(v, "Ski_BoisVieux")
	m, v = r("Gondola_StationBottom", "Lisse__D9A441")
	H.eq(v, "Ski_Peinture")
	m, v = r("Tree_Spruce_D", "Feuillage__2C5A44")
	H.eq(v, "Ski_Aiguilles")
	m, v = r("Tree_Spruce_D", "Pointe__3A6B4E")
	H.eq(v, "Ski_Aiguilles")
	m, v = r("Pole_Marker", "Pointe__E8701F")
	H.eq(v, "Ski_Peinture", "pointe de piquet : peinture, pas des aiguilles")
	m, v = r("Tree_Spruce_D", "Tronc__5A4636")
	H.eq(v, "Ski_Ecorce")
	m, v = r("Rocher_A", "Roche__6E6A66")
	H.eq(v, "Ski_RocheBloc")
	m, v = r("Chalet_A", "Murs__D2B48C__rondins")
	H.eq(v, "Ski_Rondins", "suffixe de matière accepté")
	m, v = r("Pylon_Lift_A", "Garde-corps__8D949C")
	H.eq(v, "Ski_Acier", "clé à tiret")
	m, v = r("Gondola_Cabin", "Pare-chocs__1C1C1E")
	H.eq(v, "Ski_Caoutchouc")
	m, v = r("Chalet_A", "Glace__CFE3F2")
	H.eq(v, "Ski_Glace", "stalactites de rive")
	H.eq(DecorMaterials.resolve("Hotel_A", "Murs__D2B48C__"), nil, "suffixe vide refusé")
	H.eq(DecorMaterials.resolve("Hotel_A", "Murs__D2B48C_x"), nil)
	m, v = r("Mazot_A", "Pied__8A857E")
	H.eq(v, "Ski_Pierre")
	m, v = r("Lampadaire", "Lueur__FFC96B")
	H.eq(m, nil, "les lueurs restent à NightLights")
	H.eq(DecorMaterials.resolve("Hotel_A", "SansCouleur"), nil, "nom hors convention : pièce inchangée")
	H.eq(DecorMaterials.resolve("Hotel_A", "Inconnu__112233"), nil, "clé inconnue : pièce inchangée")
end)

H.test("vitrages : verre sombre réfléchissant de jour (plus d'aplat orange), cabines transparentes", function()
	local w = DecorMaterials.resolve("Hotel_A", "Fenetres__FFC96B") :: any
	H.eq(w.material, "Glass")
	H.ok(w.color and w.color[1] < 90 and w.color[3] > w.color[1], "teinte sombre et froide")
	H.ok(w.reflectance >= 0.3 and w.reflectance <= 0.6)
	local c = DecorMaterials.resolve("Gondola_Cabin", "Vitre__9FC3D6") :: any
	H.eq(c.material, "Glass")
	H.ok(c.transparency >= 0.5 and c.transparency <= 0.75 and c.color[1] < 110, "verre fumé transparent")
	local g = DecorMaterials.resolve("Gondola_StationBottom", "Vitres__A9D3EA") :: any
	H.ok(g.color[1] < 90 and (g.transparency or 0) == 0, "baies de gare : verre sombre, comme les fenêtres")
end)

H.test("tous les FBX du jeu : chaque pièce nommée Clé__RRGGBB reçoit un matériau, variantes toutes au catalogue", function()
	local total, resolved, missing = 0, 0, {}
	local seen: { [string]: boolean } = {}
	for _, dir in ipairs({ "assets/fbx", "assets/fbx_v2", "assets/fbx_v3", "assets/fbx_v4" }) do
		for _, f in ipairs(fs.readDir(dir)) do
			if string.sub(f, -4) == ".fbx" then
				local model = string.gsub(string.sub(f, 1, -5), "_LOD%d$", "")
				local out = process.exec("strings", { dir .. "/" .. f }).stdout
				-- noms d'objets complets : clé (tirets admis), couleur, suffixe de matière facultatif
				for part in string.gmatch(out, "[%w_%-]+__%x%x%x%x%x%x[%w_%-]*") do
					local id = model .. "/" .. part
					if not seen[id] then
						seen[id] = true
						total += 1
						local look = DecorMaterials.resolve(model, part)
						local key = DecorMaterials.parse(part)
						if look then
							resolved += 1
							H.ok(BASES[look.material], id .. " : matériau " .. look.material)
							if look.variant then
								local v = Materials.Variants[look.variant]
								H.ok(v ~= nil, id .. " : variante hors catalogue " .. look.variant)
								H.eq(v.base, look.material, id .. " : base de la variante")
							end
						elseif key ~= "lueur" then
							table.insert(missing, id)
						end
					end
				end
			end
		end
	end
	H.ok(total > 600, "pièces lues dans les FBX : " .. total)
	H.eq(#missing, 0, "pièces sans matériau : " .. table.concat(missing, ", ", 1, math.min(#missing, 12)))
	print(("  pièces de modèles habillées : %d / %d"):format(resolved, total))
end)

H.test("teinte de forêt : bornée, déterministe, étalement conforme à la config", function()
	local cfg = Materials.ForestTint
	H.ok(cfg.spread > 0.05 and cfg.spread <= 0.25 and cfg.warm >= 0 and cfg.warm <= 0.1)
	local lo, hi = math.huge, -math.huge
	for i = 0, 99 do
		local r, g, b = DecorMaterials.forestTint(44, 90, 68, i / 100, (i * 37 % 100) / 100, cfg)
		H.ok(r >= 0 and r <= 255 and g >= 0 and g <= 255 and b >= 0 and b <= 255)
		H.ok(g > r and g > b, "le feuillage reste vert")
		lo, hi = math.min(lo, g), math.max(hi, g)
	end
	H.ok(hi - lo >= 90 * cfg.spread * 1.6, "variation visible : " .. lo .. " à " .. hi)
	local a1, a2, a3 = DecorMaterials.forestTint(44, 90, 68, 0.3, 0.7, cfg)
	local b1, b2, b3 = DecorMaterials.forestTint(44, 90, 68, 0.3, 0.7, cfg)
	H.ok(a1 == b1 and a2 == b2 and a3 == b3)
end)

H.test("patine : rouges vifs du matériel désaturés et assombris, teinte conservée, signalisation de piste intacte", function()
	local look = DecorMaterials.resolve("Pylon_Lift_A", "Mat__C23127") :: any
	H.eq(look.variant, "Ski_Peinture")
	local c = look.color
	H.ok(c ~= nil and c[1] < 0xC2 and c[1] > c[2] + 60 and c[2] > 0x31, "rouge patiné : " .. table.concat(c or {}, ","))
	H.ok(c[1] - math.min(c[2], c[3]) < 0xC2 - 0x27, "saturation réduite")
	local pole = DecorMaterials.resolve("Pole_Marker", "Pointe__E8701F") :: any
	H.eq(pole.color, nil, "piquet : couleur de sécurité intacte")
	local grey = DecorMaterials.resolve("Gondola_Cabin", "Toit__E9ECEF") :: any
	H.eq(grey.color, nil, "teinte peu saturée inchangée")
	local r, g, b = DecorMaterials.patina(200, 30, 30, DecorMaterials.Patina)
	H.ok(r > g and g == b and r <= 255 and g >= 0)
end)

H.test("indice de teinte : tirage uniforme (aucune teinte sous 15 % ni au-dessus de 35 % sur 4), déterministe", function()
	local n = { 0, 0, 0, 0 }
	for i = 1, 4000 do
		local x, z = 1200 + i * 7.37 + (i % 13) * 0.61, 2400 + i * 3.91 + (i % 7) * 1.3
		local t = DecorMaterials.tintIndex(x, z, 4)
		H.ok(t >= 0 and t <= 3 and t % 1 == 0)
		H.eq(t, DecorMaterials.tintIndex(x, z, 4))
		n[t + 1] += 1
	end
	for i = 1, 4 do
		H.ok(n[i] > 600 and n[i] < 1400, "teinte " .. i .. " : " .. n[i])
	end
end)

H.test("projet Rojo : chaque variante du catalogue est déclarée dans MaterialService avec ses cartes téléversées", function()
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local ms = project.tree.MaterialService
	H.ok(ms ~= nil and ms["$className"] == "MaterialService", "MaterialService absent du projet")
	local ids = serde.decode("json", fs.readFile("assets/textures_pbr/ids.json"))
	for name, v in pairs(Materials.Variants) do
		local node = ms[name]
		H.ok(node ~= nil and node["$className"] == "MaterialVariant", name .. " absent du projet")
		local p = node["$properties"]
		H.eq(p.BaseMaterial, v.base, name .. " : BaseMaterial")
		H.eq(p.StudsPerTile, v.tile, name .. " : StudsPerTile")
		H.eq(p.MaterialPattern, if v.organic then "Organic" else "Regular", name .. " : MaterialPattern")
		for map, suffix in pairs({ ColorMap = "albedo", NormalMap = "normal", RoughnessMap = "roughness" }) do
			local entry = ids[v.texture .. "_" .. suffix]
			H.ok(entry ~= nil and entry.id ~= nil, name .. " : carte non téléversée " .. v.texture .. "_" .. suffix)
			H.eq(p[map], "rbxassetid://" .. tostring(entry.id), name .. "." .. map)
		end
		if v.metal then
			H.eq(p.MetalnessMap, "rbxassetid://" .. tostring(ids[v.texture .. "_metalness"].id), name .. ".MetalnessMap")
		else
			H.eq(p.MetalnessMap, nil, name .. " : pas de carte de métal")
		end
	end
	for _, variant in pairs(Terrain.Variants) do
		H.ok(ms[variant] ~= nil, "variante de terrain absente du projet : " .. variant)
	end
	H.ok(not string.find(fs.readFile("default.project.json"), "x-api-key", 1, true), "aucune clé dans le projet")
end)

H.finish("decor_materials")
