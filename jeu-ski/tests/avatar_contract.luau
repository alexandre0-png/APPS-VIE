-- Contrat Boutique <-> Glisse pour la teinte des skis / de la planche : lecture statique des deux sources (les modules
-- dépendent de Roblox et ne se chargent pas sous Lune). Si l'un des deux change, ce test casse avant le jeu.
local fs = require("@lune/fs")
local H = require("./lib/harness")

local renderer = fs.readFile("src/ServerScriptService/Boutique/AvatarRenderer.luau")
local equipment = fs.readFile("src/ServerScriptService/Glisse/GlisseEquipment.luau")

H.test("même nom d'attribut des deux côtés : BoutiqueVehicleTint", function()
	H.ok(string.find(renderer, '"BoutiqueVehicleTint"', 1, true), "écrit par AvatarRenderer")
	H.ok(string.find(equipment, '"BoutiqueVehicleTint"', 1, true), "lu par GlisseEquipment")
end)

H.test("Glisse : lecture gardée par typeof Color3, couleurs provisoires de repli conservées", function()
	H.ok(string.find(equipment, 'typeof(tint) == "Color3"', 1, true), "garde de type")
	H.ok(string.find(equipment, "SKI_COLOR", 1, true) and string.find(equipment, "BOARD_COLOR", 1, true), "repli")
	-- un seul écrivain de l'attribut dans tout le serveur
	local count = 0
	for _, dir in { "src/ServerScriptService", "src/StarterPlayer", "src/ReplicatedStorage" } do
		local function walk(d)
			for _, name in fs.readDir(d) do
				local p = d .. "/" .. name
				if fs.isDir(p) then
					walk(p)
				elseif string.match(name, "%.luau$") then
					if string.find(fs.readFile(p), 'SetAttribute("BoutiqueVehicleTint"', 1, true) then
						count += 1
					end
				end
			end
		end
		walk(dir)
	end
	H.eq(count, 1, "un seul écrivain de BoutiqueVehicleTint")
end)

H.test("teinte retirée : les pièces de Glisse sont reconstruites par GlisseEquipment.equip (un seul code pose les couleurs)", function()
	H.ok(string.find(renderer, "GlisseEquipment.equip(character, discipline)", 1, true), "appel à equip quand la teinte disparaît")
	H.ok(string.find(renderer, "hadTint", 1, true), "seulement si une teinte avait été posée")
	H.ok(string.find(equipment, "function GlisseEquipment.equip(character: Model, discipline: string)", 1, true), "signature d'equip")
	-- aucune couleur de Glisse dupliquée côté Boutique
	H.ok(not string.find(renderer, "200, 40, 45", 1, true) and not string.find(renderer, "30, 90, 170", 1, true), "pas de copie des couleurs de Glisse")
end)

H.test("traînée : mêmes attributs des deux côtés (serveur écrit, client lit), nettoyés au changement, émetteur détruit avec le personnage", function()
	local fx = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Boutique/TrailFx.client.luau")
	for _, name in { "BoutiqueTrailColor", "BoutiqueTrailRate" } do
		H.ok(string.find(renderer, '"' .. name .. '"', 1, true), name .. " écrit par AvatarRenderer")
		H.ok(string.find(fx, '"' .. name .. '"', 1, true), name .. " lu par TrailFx")
	end
	H.ok(string.find(renderer, "character:SetAttribute(TRAIL_COLOR, nil)", 1, true), "attribut retiré avant chaque rendu")
	H.ok(string.find(fx, "TrailKit.rate", 1, true) and string.find(fx, "AmbientKit.effectScale", 1, true), "plafond via réglages du joueur")
	H.ok(string.find(fx, "emitter.Parent = c.root", 1, true), "émetteur dans le personnage : détruit au respawn")
	H.ok(string.find(fx, "Players.PlayerRemoving:Connect(drop)", 1, true), "table purgée au départ du joueur")
end)

H.finish("avatar_contract")
