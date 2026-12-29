-- Équipement du joueur en modèles Blender : emprise dans le repère du pavé remplacé (relevé d'un vrai serveur Roblox), budget de pièces et de
-- triangles, matériaux, teinte limitée à la coque, repli. Rien n'est vu à l'écran ici.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Equipment = require("../src/ReplicatedStorage/Config/Equipment") :: any
local DecorAssets = require("../src/ReplicatedStorage/Config/DecorAssets") :: any
local DecorSizes = require("../src/ReplicatedStorage/Config/DecorSizes") :: any
local DecorMaterials = require("../src/ReplicatedStorage/Shared/DecorMaterials") :: any
local AvatarLook = require("../src/ReplicatedStorage/Shared/AvatarLook") :: any
local Items = require("../src/ReplicatedStorage/Config/Items") :: any
local Colors = require("../src/ReplicatedStorage/Config/Colors") :: any
local GlisseLink = require("../src/ReplicatedStorage/Config/GlisseLink") :: any
local Parts = require("./data/model_parts") :: any
local Real = require("../tools/emu/data/decor_reel") :: any

local MAX_TRIS = { Equip_Ski = 1200, Equip_Casque = 2000 }

-- Boîte d'un modèle posé, dans le repère de son pavé : { min = {x,y,z}, max = {x,y,z} } en studs.
local function box(name: string)
	local bits = string.split(Real[name], ";")
	local k = DecorSizes[name][2] / tonumber(string.split(bits[1], ",")[2]) :: number
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for i = 2, #bits do
		local f = string.split(bits[i], ",")
		for a = 1, 3 do
			local c, s = tonumber(f[1 + a]) :: number * k + Equipment.Models[name].offset[a], tonumber(f[4 + a]) :: number * k
			lo[a], hi[a] = math.min(lo[a], c - s / 2), math.max(hi[a], c + s / 2)
		end
	end
	return { min = lo, max = hi }
end
local function near(a: number, b: number, tol: number, msg: string)
	H.ok(math.abs(a - b) <= tol, ("%s : %.3f au lieu de %.3f"):format(msg, a, b))
end

H.test("budget : 5 pièces au plus, triangles bornés, une seule coque, modèle téléversé", function()
	for name in Equipment.Models do
		H.ok(DecorAssets[name] ~= nil and DecorSizes[name] ~= nil and Real[name] ~= nil, name .. " : téléversé et relevé")
		local tris, shell = 0, 0
		for _, p in Parts[name] do
			tris += p[5]
			shell += if string.match(p[1], "^Coque__") then 1 else 0
			H.ok(DecorMaterials.resolve(name, p[1]) ~= nil, name .. " : matériau de " .. p[1])
		end
		H.ok(#Parts[name] <= Equipment.MaxParts, name .. " : pièces")
		H.ok(tris <= (MAX_TRIS[name] or 2000), name .. " : " .. tris .. " triangles")
		H.eq(shell, 1, name .. " : une coque teintée")
	end
end)

H.test("skis et planche : semelle exactement au niveau du pavé, longueur et centre inchangés", function()
	local ski = box("Equip_Ski") -- pavé 0,5 × 0,12 × 6,2
	near(ski.min[2], -GlisseLink.ik.ski.drop / 2, 0.005, "semelle")
	near(ski.min[3], -GlisseLink.ik.ski.half, 0.01, "spatule")
	near(ski.max[3], GlisseLink.ik.ski.half, 0.01, "talon")
	near(ski.min[1] + ski.max[1], 0, 0.01, "centré")
	local board = box("Equip_Snowboard") -- pavé 6,4 × 0,18 × 1,9
	near(board.min[2], -GlisseLink.ik.board.top / 2, 0.005, "semelle")
	near(board.max[1] - board.min[1], 6.4, 0.01, "longueur")
	near(board.max[3] - board.min[3], 1.9, 0.02, "largeur")
end)

H.test("autres pièces : ancrage du pavé conservé", function()
	near(box("Equip_Baton").min[2], -1.6, 0.01, "pointe du bâton = bas du pavé")
	H.ok(box("Equip_Baton").max[2] <= 1.6, "pas plus haut que le pavé")
	local h = box("Equip_Casque") -- pavé 1,3 × 0,55 × 1,3 : sommet à +0,275
	near(h.max[2], 0.275, 0.05, "sommet du casque")
	H.ok(h.max[1] - h.min[1] <= 1.45, "largeur du casque")
	for name, size in { Equip_Sac = { 1.2, 1.4, 0.6 }, Equip_Cou = { 1.1, 0.35, 0.9 }, Equip_Fixation = { 0.9, 0.18, 1.1 }, Equip_Botte = { 1.05, 0.55, 1.15 } } do
		local b = box(name)
		for a = 1, 3 do
			H.ok(b.min[a] >= -size[a] / 2 - 0.16 and b.max[a] <= size[a] / 2 + 0.21, name .. " : emprise, axe " .. a)
		end
	end
	H.ok(box("Equip_Fixation").min[2] >= -0.09, "la plaque ne passe pas sous le pavé")
end)

H.test("matériaux : coque laquée et réfléchissante, carres en métal, écran en verre, sac et tour de cou en tissu", function()
	local shell = DecorMaterials.resolve("Equip_Casque", "Coque__C8282D")
	H.eq(shell.material, "SmoothPlastic")
	H.eq(shell.variant, "Ski_Peinture")
	H.ok(shell.reflectance >= 0.08 and shell.reflectance <= 0.15, "vernis")
	local edge = DecorMaterials.resolve("Equip_Ski", "Carre__B9BEC4")
	H.ok(edge.material == "Metal" and edge.variant == "Ski_Acier" and edge.reflectance > 0, "carre")
	local lens = DecorMaterials.resolve("Equip_Masque", "Ecran__2B3440")
	H.ok(lens.material == "Glass" and lens.reflectance >= 0.3, "écran")
	H.eq(DecorMaterials.resolve("Equip_Sac", "Coque__C8282D").material, "Fabric")
	H.eq(DecorMaterials.resolve("Equip_Ski", "Inconnu__000000"), nil)
end)

H.test("AvatarLook : chaque pièce désigne un modèle connu, pavé de secours toujours décrit", function()
	local eq = {}
	for _, it in Items.List do
		if it.source ~= "starter" then
			for _, key in Items.Slots[it.slot].keys do
				eq[key] = it.id
			end
		end
	end
	local seen = {}
	local saved = AvatarLook.MaxParts
	AvatarLook.MaxParts = 99
	for _, rig in { "R15", "R6" } do
		for _, disc in { "ski", "snowboard" } do
			for _, p in AvatarLook.compute(Items, Colors, eq, {}, disc, rig).parts do
				H.ok(Equipment.Models[p.model] ~= nil, p.name .. " : modèle")
				H.ok(#p.size == 3 and #p.offset == 3 and p.shape ~= nil, p.name .. " : pavé")
				seen[p.model] = true
			end
		end
	end
	AvatarLook.MaxParts = saved
	for name in Equipment.Models do
		H.ok(seen[name] or name == "Equip_Ski" or name == "Equip_Snowboard", name .. " : posé quelque part")
	end
end)

H.test("contrats du code serveur : repli, arrivée tardive, teinte de la coque seulement", function()
	local models = fs.readFile("src/ServerScriptService/Glisse/EquipmentModels.luau")
	local glisse = fs.readFile("src/ServerScriptService/Glisse/GlisseEquipment.luau")
	local renderer = fs.readFile("src/ServerScriptService/Boutique/AvatarRenderer.luau")
	for _, line in { "part.Anchored = false", "part.CanCollide = false", "part.CanQuery = false", "part.Massless = true" } do
		H.ok(string.find(models, line, 1, true), line)
	end
	for _, src in { glisse, renderer } do
		H.ok(string.find(src, "SetAttribute(Equipment.FallbackAttribute, true)", 1, true), "pavé marqué")
		H.ok(string.find(src, "EquipmentModels.onArrival(", 1, true), "refait à l'arrivée du modèle")
	end
	H.ok(string.find(renderer, "GetAttribute(Equipment.TintAttribute)", 1, true), "recolorVehicle ne touche que la coque")
end)

H.finish("equipement")
