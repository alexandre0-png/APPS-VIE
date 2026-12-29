--!nocheck
-- Campagne « equipement » : skis, planche, casque… en modèles Blender sur le personnage. Modèle pas encore chargé : pavé de même place ; à son
-- arrivée, le pavé est remplacé sans changement d'équipement. La couleur de boutique ne touche que la coque.
local Kit = require("../kit")
local B = require("../lib/boutique")
local E, I, P = Kit.E, Kit.I, Kit.P

return {
	id = "equipement",
	title = "Équipement du joueur : modèles, pavés de secours, arrivée tardive, teinte",
	boot = B.boot(),
	run = function(ctx)
		B.seed(ctx, 1001, { wallet = { coins = 30000 } })
		local a = ctx:join(1001, "Alice")
		B.ready(ctx)
		B.waitLoaded(ctx, a, 30)
		local GE = ctx:smod("ServerScriptService", "Glisse", "GlisseEquipment")
		local lib = I.FindFirstChild(ctx.server.services.ServerStorage, "DecorModels")
		local player = ctx.server.services.Players:GetPlayerByUserId(1001)
		local character = player.Character
		local function list(folderName, prefix)
			local f = I.FindFirstChild(character, folderName)
			local mesh, plain, tinted, low = 0, 0, {}, math.huge
			for _, p in f and rawget(f, "_ch") or {} do
				if string.sub(P(p).Name, 1, #prefix) == prefix then
					if rawget(p, "_c") == "MeshPart" then
						mesh += 1
					else
						plain += 1
					end
					if p:GetAttribute("EquipTeinte") then
						table.insert(tinted, p)
					end
					low = math.min(low, p.Position.Y - p.Size.Y / 2)
				end
			end
			return mesh, plain, tinted, low, f
		end
		for _, id in { "ski_allmountain", "helmet_bastion", "poles_lynx" } do
			B.invoke(ctx, a, "ShopBuyItem", id)
			ctx:run(0.7)
			B.invoke(ctx, a, "EquipItem", id)
		end
		ctx:run(1)
		-- Au village, le client redemande « à pied » toutes les 2 s : la discipline est posée juste après une de ces demandes.
		local function ride(discipline)
			character:SetAttribute("GlisseDiscipline", "ski")
			ctx:waitFor(function()
				return character:GetAttribute("GlisseDiscipline") == "none"
			end, 5)
			character:SetAttribute("GlisseDiscipline", discipline)
			ctx:onServer(function()
				GE.equip(character, discipline)
			end)
			ctx:run(0.4)
		end
		local hidden = {}
		ctx:section("repli", "modèles absents : pavés posés, marqués, puis remplacés à l'arrivée", function()
			for _, m in table.clone(rawget(lib, "_ch")) do
				if string.sub(P(m).Name, 1, 6) == "Equip_" then
					table.insert(hidden, m)
					m.Parent = nil
				end
			end
			ctx:step("9 modèles d'équipement chargés", #hidden == 9, #hidden)
			ride("ski")
			local mesh, plain, _, _, f = list("GlisseEquipment", "Ski")
			ctx:step("deux pavés de ski", mesh == 0 and plain == 2 and f:GetAttribute("EquipRepli") == true, ("%d / %d"):format(mesh, plain))
			local hm, hp = list("BoutiqueLook", "Casque")
			ctx:step("casque en pavé", hm == 0 and hp == 1, ("%d / %d"):format(hm, hp))
			local tint = character:GetAttribute("BoutiqueVehicleTint")
			for _, m in hidden do
				m.Parent = lib
			end
			ctx:run(0.9)
			local tinted, folder
			mesh, plain, tinted, _, folder = list("GlisseEquipment", "Ski")
			ctx:step("skis remplacés : 2 × 4 pièces, aucun pavé", mesh == 8 and plain == 0 and folder:GetAttribute("EquipRepli") == nil, ("%d / %d"):format(mesh, plain))
			ctx:step("seules les 2 coques prennent la couleur de l'objet", #tinted == 2 and typeof(tint) ~= "nil" and tinted[1].Color == tint, #tinted)
			hm, hp = list("BoutiqueLook", "Casque")
			local bm, bp = list("BoutiqueLook", "Baton")
			ctx:step("bâtons remplacés : 2 × 4 pièces", bm == 8 and bp == 0, ("%d / %d"):format(bm, bp))
			-- chez le client : bâton orienté d'après le corps, pointe vers le bas ou l'arrière, jamais vers l'avant
			local c = I.FindFirstChild(a.peer.services.Workspace, "Alice")
			local look = c and I.FindFirstChild(c, "BoutiqueLook")
			local seen = {}
			for _, side in { "BatonG", "BatonD" } do
				local main = look and I.FindFirstChild(look, side .. "_Coque")
				local weld = main and I.FindFirstChild(main, "PriseBaton")
				if weld then
					local root = I.FindFirstChild(c, "HumanoidRootPart")
					local dir = root.CFrame:VectorToObjectSpace((weld.Part0.CFrame * weld.C0 * weld.C1:Inverse()).UpVector * -1)
					table.insert(seen, dir)
				end
			end
			ctx:step(
				"client : bâtons pendus vers l'arrière",
				#seen == 2 and seen[1].Y < -0.3 and seen[2].Y < -0.3 and seen[1].Z > 0.3 and seen[2].Z > 0.3 and seen[1].X < 0 and seen[2].X > 0,
				if #seen == 2 then ("%.2f %.2f %.2f"):format(seen[1].X, seen[1].Y, seen[1].Z) else #seen
			)
			ctx:step("casque remplacé", hm == 3 and hp == 0, ("%d / %d"):format(hm, hp))
		end)
		ctx:section("planche", "changement de discipline : planche en modèle, skis retirés, aucun doublon", function()
			ride("snowboard")
			local mesh, plain = list("GlisseEquipment", "Planche")
			local skis = list("GlisseEquipment", "Ski")
			ctx:step("planche : 4 pièces", mesh == 4 and plain == 0 and skis == 0, ("%d / %d / %d"):format(mesh, plain, skis))
		end)
		ctx:section("client", "le client voit les pièces, aucune ancrée ni collidante", function()
			local c = I.FindFirstChild(a.peer.services.Workspace, "Alice")
			local n, bad = 0, 0
			E.forDescendants(c, function(d)
				if rawget(d, "_c") == "MeshPart" and P(rawget(d, "_par")).Name == "GlisseEquipment" then
					n += 1
					bad += if d.Anchored or d.CanCollide then 1 else 0
				end
			end)
			ctx:step("planche répliquée", n == 4 and bad == 0, ("%d, %d"):format(n, bad))
		end)
	end,
}
