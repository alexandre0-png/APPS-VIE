--!nocheck
-- Campagne « mobile » : allègement des appareils faibles (docs/PERF.md, 2026-12-30), par les vrais scripts, sur un téléphone simulé et un second
-- joueur habillé : sapins plantés posés localement, détails et mobilier masqués au loin puis rétablis, équipement des autres joueurs, figurants,
-- textes, pièces de façade détruites, rapport de performance. L'émulateur ne rend aucune image : il vérifie ce que les scripts font, pas les fps.
local Kit = require("../kit")
local J = require("../lib/joueur")
local E, I, P = Kit.E, Kit.I, Kit.P

return {
	id = "mobile",
	title = "Allègement mobile : décor, équipement, figurants, textes, rapport",
	boot = { loadAsset = "ok", clockSansCpu = true },
	run = function(ctx)
		local a = ctx:join(3101, "Tel", table.clone(J.PROFILES.tel_paysage.copts))
		local b = ctx:join(3102, "Voisin", {})
		ctx:ready()
		ctx:run(10)
		local cws, sws = a.peer.services.Workspace, ctx.server.services.Workspace
		local CCS, SCS = a.peer.services.CollectionService, ctx.server.services.CollectionService
		local me = a.peer.localPlayer
		local function quality(q: number)
			ctx:onClient(a, function()
				me:SetAttribute("Ski_DecorCap", q)
				me:SetAttribute("Ski_Quality", q)
			end)
			ctx:run(3)
		end
		local function hiddenIn(list): (number, number)
			local n, h = 0, 0
			for _, d in list do
				n += 1
				h += if (P(d).LocalTransparencyModifier or 0) >= 1 then 1 else 0
			end
			return n, h
		end

		ctx:section("sapins", "sapins plantés : posés par le client, variantes légères en qualité 1, complets en qualité 3", function()
			local names = function()
				local folder, lod, full = I.FindFirstChild(cws, "PlantingsLocal"), 0, 0
				for _, m in folder and rawget(folder, "_ch") or {} do
					if string.find(P(m).Name, "_LOD", 1, true) then
						lod += 1
					else
						full += 1
					end
				end
				return lod, full
			end
			quality(1)
			local lod, full = names()
			ctx:step("qualité 1 : 11 sapins, la plupart en variante légère", lod + full == 11 and lod >= 9, lod .. " légers, " .. full .. " complets")
			quality(3)
			lod, full = names()
			ctx:step("qualité 3 : 11 sapins complets", lod == 0 and full == 11, lod .. " légers, " .. full .. " complets")
			local village = I.FindFirstChild(sws, "Village")
			local onServer, solid = 0, 0
			for _, d in rawget(I.FindFirstChild(village, "Plantings"), "_ch") do
				onServer += if rawget(d, "_c") == "Model" then 1 else 0
				solid += if string.sub(P(d).Name, 1, 5) == "Tree_" and P(d).CanCollide then 1 else 0
			end
			ctx:step("serveur : aucun modèle de sapin, 11 troncs solides", onServer == 0 and solid == 11, onServer .. " / " .. solid)
		end)

		ctx:section("details", "façades et mobilier : masqués au loin en qualité 1 et 2, rétablis en qualité 3, rien d'utile masqué", function()
			quality(1)
			local tagged = CCS:GetTagged("DecorDetail")
			local n, h = hiddenIn(tagged)
			ctx:step("qualité 1 : une partie des détails masquée", n > 300 and h > 100 and h < n, ("%d masqués sur %d"):format(h, n))
			local bad = {}
			for _, d in tagged do
				local name = P(d).Name
				if P(d).CanCollide or string.find(name, "^Fenetres") or string.find(name, "^Lueur") or CCS:HasTag(d, "NightWindow") or CCS:HasTag(d, "NightLamp") then
					table.insert(bad, name)
				end
			end
			ctx:step("ni pièce solide, ni vitrage, ni lampe", #bad == 0, table.concat(bad, " "))
			local cam = cws.CurrentCamera.CFrame.Position
			local wrong = 0
			for _, d in tagged do
				local far = (d.CFrame.Position - cam).Magnitude
				wrong += if (P(d).LocalTransparencyModifier or 0) >= 1 and far < 80 then 1 else 0
			end
			ctx:step("aucun détail proche masqué", wrong == 0, tostring(wrong))
			quality(3)
			local _, after = hiddenIn(CCS:GetTagged("DecorDetail"))
			ctx:step("qualité 3 : tout est rétabli", after == 0, tostring(after))
			quality(2)
			local _, again = hiddenIn(CCS:GetTagged("DecorDetail"))
			ctx:step("qualité 2 : masqués de nouveau", again == h, again .. " / " .. h)
			-- flux : une pièce masquée sort puis revient
			local gone = nil
			for _, d in CCS:GetTagged("DecorDetail") do
				if (P(d).LocalTransparencyModifier or 0) >= 1 then
					gone = d
					break
				end
			end
			local parent = gone.Parent
			ctx:onClient(a, function()
				gone.Parent = nil
			end)
			ctx:run(0.2)
			local released = (P(gone).LocalTransparencyModifier or 0) == 0
			ctx:onClient(a, function()
				gone.Parent = parent
			end)
			ctx:run(1)
			ctx:step(
				"streaming : rendue à la sortie, masquée au retour",
				released and P(gone).LocalTransparencyModifier == 1,
				("rendue %s, puis %s"):format(tostring(released), tostring(P(gone).LocalTransparencyModifier))
			)
		end)

		ctx:section("equipement", "équipement des autres joueurs : petites pièces masquées au-delà de 90 studs, casque et skis gardés", function()
			local function gear(pl)
				ctx:onServer(function()
					local char = P(pl.sp).Character
					local new = ctx.server.globals.Instance.new
					folder = new("Folder")
					folder.Name = "BoutiqueLook"
					for _, n in { "Casque_Coque", "Masque_Coque", "Sac_Coque", "BatonG_Coque", "BatonD", "Accessoire_Coque", "FixationG_Coque", "BotteG" } do
						local p = new("Part")
						p.Name = n
						p.Anchored = true
						p.CanCollide = false
						p.Parent = folder
					end
					local old = I.FindFirstChild(char, "BoutiqueLook")
					if old then
						old:Destroy()
					end
					folder.Parent = char
				end)
			end
			local function seen(pl): string
				local char = I.FindFirstChild(cws, pl.name)
				local folder = char and I.FindFirstChild(char, "BoutiqueLook")
				local out = {}
				for _, p in folder and rawget(folder, "_ch") or {} do
					if (P(p).LocalTransparencyModifier or 0) >= 1 then
						table.insert(out, P(p).Name)
					end
				end
				table.sort(out)
				return (if folder then "" else "dossier absent ") .. table.concat(out, " ")
			end
			gear(a)
			gear(b)
			ctx:placeOnGround(b, 3200, 3645)
			ctx:placeOnGround(a, 3200, 3655)
			quality(2)
			ctx:step("proche : tout est affiché", seen(b) == "", seen(b))
			ctx:placeOnGround(b, 3200, 3500)
			ctx:run(2)
			ctx:step("à 155 studs : six petites pièces masquées, casque et botte affichés", seen(b) == "Accessoire_Coque BatonD BatonG_Coque FixationG_Coque Masque_Coque Sac_Coque", seen(b))
			ctx:step("joueur local : jamais touché", seen(a) == "", seen(a))
			quality(3)
			ctx:step("qualité 3 : tout est rétabli", seen(b) == "", seen(b))
		end)

		ctx:section("facades", "pièces de façade inutiles détruites côté serveur, corps et cheminées gardés", function()
			local spent, bodies, smoke = 0, 0, 0
			E.forDescendants(I.FindFirstChild(sws, "Village"), function(d)
				if E.isA(d, "BasePart") and I.GetAttribute(d, "PlaceholderBuilding") then
					if P(d).Name == "Chimney" then
						smoke += if I.FindFirstChildWhichIsA(d, "ParticleEmitter", true) then 1 else 0
					elseif P(d).Name == "Body" then
						bodies += if P(d).CanCollide then 1 else 0
					elseif P(d).Transparency == 1 and not P(d).CanCollide and #SCS:GetTags(d) == 0 then
						spent += 1
					end
				end
			end)
			ctx:step("plus aucune porte, fenêtre ou enseigne invisible", spent == 0, tostring(spent))
			ctx:step("corps solides et fumées intacts", bodies >= 30 and smoke >= 10, bodies .. " corps, " .. smoke .. " cheminées")
		end)

		ctx:section("figurants", "piétons : ils avancent à chaque image, en qualité 1 comme en qualité 3 ; transparence stable", function()
			ctx:onClient(a, function()
				a.peer.services.Lighting.ClockTime = 12
			end)
			for _, q in { 1, 3 } do
				quality(q)
				ctx:run(2)
				local folder = I.FindFirstChild(cws, "PedestriansLocal")
				local people = folder and table.clone(rawget(folder, "_ch")) or {}
				local moved, frames, broken = 0, 0, 0
				local last = {}
				for _ = 1, 120 do
					ctx:run(ctx.w.dt)
					for _, m in people do
						local body = I.FindFirstChildWhichIsA(m, "BasePart")
						local head = I.FindFirstChild(m, "Head")
						if body and m.Parent then
							local at = body.CFrame.Position
							if last[m] then
								frames += 1
								moved += if (at - last[m]).Magnitude > 1e-4 then 1 else 0
							end
							last[m] = at
							if head and (head.CFrame.Position - at).Magnitude > 6 then
								broken += 1
							end
						end
					end
				end
				ctx:step(
					("qualité %d : figurants présents, en mouvement et d'un seul tenant"):format(q),
					#people > 0 and moved > 0 and broken == 0,
					("%d figurants, %d/%d images en mouvement, %d disloqués"):format(#people, moved, frames, broken)
				)
			end
		end)

		ctx:section("rapport", "rapport de performance : envoyé après le chargement, groupé par tactile × qualité", function()
			local mark = ctx:mark()
			ctx:run(130)
			local snap
			ctx:onServer(function()
				snap = E.require(ctx.server, Kit.child(ctx.server.services.ServerScriptService, "Analytics")).snapshot()
			end)
			local keys = {}
			for k, g in snap and snap.clientGroups or {} do
				table.insert(keys, ("%s n=%d fps=%d p10=%d mem=%d décor=%d"):format(k, g.n, g.fps, g.p10, g.memory, g.decor))
			end
			table.sort(keys)
			local all = table.concat(keys, " ; ")
			ctx:step("groupes tactile et pc reçus", string.find(all, "tactile q", 1, true) ~= nil and string.find(all, "pc q", 1, true) ~= nil, all)
			ctx:step("ligne [Perf] clients imprimée", #ctx:printsSince(mark, "[Perf] clients") > 0)
		end)
	end,
}
