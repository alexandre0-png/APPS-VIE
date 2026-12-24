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
			table.sort(rows)
			ctx:step("inventaire relevé", #rows > 0, table.concat(rows, " ; "))
			print("     [decor] " .. table.concat(rows, " ; "))
		end)
	end,
}
