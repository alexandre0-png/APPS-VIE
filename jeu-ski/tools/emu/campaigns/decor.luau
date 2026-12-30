--!nocheck
-- Campagne « decor » : InsertService:LoadAsset RÉUSSIT (le cas réel une fois les modèles possédés par l'expérience), le joueur
-- est déjà là pendant que DecorLoader charge les 61 modèles. Ce que le client finit par voir doit être fait des modèles, pas des
-- repères procéduraux posés avant leur arrivée.
local Kit = require("../kit")
local E, I, P = Kit.E, Kit.I, Kit.P

return {
	id = "decor",
	title = "Modèles de décor chargés pendant que le joueur est présent",
	boot = { loadAsset = "ok" },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		ctx:ready()
		ctx:section("foret", "forêt locale : les repères procéduraux sont remplacés quand les modèles arrivent", function()
			ctx:run(60)
			local lib = I.FindFirstChild(a.peer.services.ReplicatedStorage, "DecorModels")
			ctx:step("client : ReplicatedStorage.DecorModels reçu", lib ~= nil and #rawget(lib, "_ch") > 0, lib and tostring(#rawget(lib, "_ch")) or "absent")
			local f = I.FindFirstChild(a.peer.services.Workspace, "ForestLocal")
			local mesh, plain, where = 0, 0, {}
			if f then
				for _, block in rawget(f, "_ch") do
					local n = 0
					E.forDescendants(block, function(d)
						if rawget(d, "_c") == "MeshPart" then
							mesh += 1
						elseif E.isA(d, "BasePart") then
							plain += 1
							n += 1
						end
					end)
					if n > 0 then
						table.insert(where, P(block).Name .. "=" .. n)
					end
				end
			end
			ctx:step("forêt locale peuplée de modèles", mesh > 100, tostring(mesh))
			ctx:step("aucun repère procédural restant 60 s après l'arrivée des modèles", plain == 0, ("%d pièce(s) procédurale(s) : %s"):format(plain, table.concat(where, " ")))
		end)
		ctx:section("nuit", "éclairages de nuit : aucun élément invisible dans le quota, une seule lumière par lampadaire", function()
			local CS = ctx.server.services.CollectionService
			local ghosts, lamps = 0, 0
			for _, tag in { "NightWindow", "NightSign" } do
				for _, d in CS:GetTagged(tag) do
					if P(d).Transparency == 1 then
						ghosts += 1
					end
				end
			end
			for _, d in CS:GetTagged("NightLamp") do
				lamps += 1
				if P(d).Transparency == 1 and I.FindFirstChildWhichIsA(d, "Light") == nil then
					ghosts += 1
				end
			end
			ctx:step("aucun élément fantôme", ghosts == 0, ("%d fantômes, %d lampes, %d fenêtres"):format(ghosts, lamps, #CS:GetTagged("NightWindow")))
		end)
		ctx:section("echelle", "modèles réels (relevé d'un serveur Roblox, en centimètres) ramenés en studs et posés sur leurs repères", function()
			local lib = I.FindFirstChild(ctx.server.services.ServerStorage, "DecorModels")
			local worst, bad = 0, {}
			for _, m in lib and rawget(lib, "_ch") or {} do
				local s = m:GetExtentsSize()
				local big = math.max(s.X, s.Y, s.Z)
				worst = math.max(worst, big)
				-- équipement porté (casque, masque, botte…) : objets d'environ un stud
				local least = if string.sub(P(m).Name, 1, 6) == "Equip_" then 0.3 else 2
				if big > 90 or big < least or m:GetScale() ~= 1 then
					table.insert(bad, P(m).Name)
				end
			end
			ctx:step(
				"bibliothèque serveur en studs, échelle 1",
				lib ~= nil and #rawget(lib, "_ch") >= 70 and #bad == 0,
				("%d modèles, plus grand %.1f studs %s"):format(lib and #rawget(lib, "_ch") or 0, worst, table.concat(bad, " "))
			)
			local kept, swapped = {}, 0
			for _, inst in ctx.server.services.CollectionService:GetTagged("DecorPlaceholder") do
				if inst:GetAttribute("Swapped") then
					swapped += 1
				elseif string.sub(inst:GetAttribute("ModelName") or "", 1, 6) ~= "Pylon_" and string.sub(inst:GetAttribute("ModelName") or "", 1, 5) ~= "Tree_" then -- posés par le client
					kept[inst:GetAttribute("ModelName") or "?"] = (kept[inst:GetAttribute("ModelName") or "?"] or 0) + 1
				end
			end
			local rest = {}
			for n, c in kept do
				table.insert(rest, n .. "=" .. c)
			end
			-- salon VIP : la peau est posée, les murs intérieurs restent visibles, le toit plat s'efface sans perdre sa collision
			local village = I.FindFirstChild(ctx.server.services.Workspace, "Village")
			local lodge = village and I.FindFirstChild(I.FindFirstChild(village, "Buildings"), "lodge")
			local skin = lodge and I.FindFirstChild(lodge, "Salon_VIP")
			local roof, wall, view = lodge and I.FindFirstChild(lodge, "Roof"), lodge and I.FindFirstChild(lodge, "Lintel"), lodge and I.FindFirstChild(lodge, "PisteView")
			ctx:step(
				"salon VIP : extérieur posé, murs et baie visibles, toit plat invisible mais solide",
				skin ~= nil and P(roof).Transparency == 1 and P(roof).CanCollide and (P(wall).Transparency or 0) == 0 and P(view).Transparency < 0.5,
				skin
						and ("toit T=%s solide=%s, linteau T=%s, baie T=%s"):format(
							tostring(P(roof).Transparency),
							tostring(P(roof).CanCollide),
							tostring(P(wall).Transparency),
							tostring(P(view).Transparency)
						)
					or "peau absente"
			)
			ctx:step("tous les repères du serveur ont reçu leur modèle", swapped > 20 and #rest == 0, ("%d remplacés, restants : %s"):format(swapped, table.concat(rest, " ")))
		end)
		ctx:section("locaux", "autres décors locaux (piquets, porteurs de remontée, dameuses, canons) : inventaire modèles / repères", function()
			local rows = {}
			for _, root in rawget(a.peer.services.Workspace, "_ch") do
				local name = P(root).Name
				if string.sub(name, -5) == "Local" and name ~= "ForestLocal" then
					local mesh, plain = 0, 0
					E.forDescendants(root, function(d)
						if rawget(d, "_c") == "MeshPart" then
							mesh += 1
						elseif E.isA(d, "BasePart") then
							plain += 1
						end
					end)
					table.insert(rows, ("%s : %d MeshPart, %d pièce(s) simple(s)"):format(name, mesh, plain))
				end
			end
			local poles = I.FindFirstChild(a.peer.services.Workspace, "PolesLocal")
			local old = 0
			for _, p in poles and rawget(poles, "_ch") or {} do
				if P(p).Name == "LimitPole" then
					old += 1
				end
			end
			ctx:step("piquets de limite : tous au modèle", poles ~= nil and old == 0, old .. " repère(s) restant(s)")
			table.sort(rows)
			ctx:step("inventaire relevé", #rows > 0, table.concat(rows, " ; "))
			print("     [decor] " .. table.concat(rows, " ; "))
		end)
	end,
}
