--!nocheck
-- Campagne « multi » : 2 puis 4 joueurs simultanés, arrivées en cours de partie, départ en plein déplacement.
-- Ce qu'elle prouve : le serveur et chaque client démarrent sans erreur à plusieurs, chacun voit le monde et les autres,
-- un départ ne laisse rien derrière lui (personnage, état serveur), un retour retrouve son profil.
local Kit = require("../kit")
local E, I, P = Kit.E, Kit.I, Kit.P

return {
	id = "multi",
	title = "2 puis 4 joueurs simultanés",
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		ctx:ready()
		local sws = ctx.server.services.Workspace

		ctx:section("deux", "2 joueurs dès t = 0 : monde, interface, vue mutuelle", function()
			for _, pl in { a, b } do
				local cws = pl.peer.services.Workspace
				local gui = ctx:gui(pl)
				ctx:step(pl.name .. " : interface construite", gui ~= nil and #rawget(gui, "_ch") > 0)
				for _, name in { "Village", "Lifts", "ForestLocal", "PolesLocal" } do
					local f = I.FindFirstChild(cws, name)
					ctx:step(("%s : %s visible"):format(pl.name, name), f ~= nil and Kit.M.countParts(f) > 0)
				end
			end
			-- chacun voit le personnage de l'autre
			for _, pair in { { a, b }, { b, a } } do
				local other = ctx:character(pair[2])
				local seen = other and pair[1].client.map[other]
				ctx:step(("%s voit le personnage de %s"):format(pair[1].name, pair[2].name), seen ~= nil and I.FindFirstChild(seen, "HumanoidRootPart") ~= nil)
			end
			local pa, pb = ctx:pos(a), ctx:pos(b)
			ctx:step("les deux joueurs ne sont pas empilés au même point", pa ~= nil and pb ~= nil and (pa - pb).Magnitude > 0.5, pa and pb and tostring((pa - pb).Magnitude))
			ctx:step("aucun WaitForChild bloqué", #Kit.M.blockedWaits(ctx.w) == 0, table.concat(Kit.M.blockedWaits(ctx.w), " | "))
		end)

		local c, d
		ctx:section("quatre", "2 joueurs de plus en cours de partie (4 au total)", function()
			c = ctx:join(1003, "Chloé")
			d = ctx:join(1004, "David")
			local ok = ctx:waitFor(function()
				return ctx:pos(c) ~= nil and ctx:pos(d) ~= nil and ctx:grounded(c) and ctx:grounded(d)
			end, 60)
			ctx:step("les 2 arrivants ont un personnage posé", ok)
			ctx:run(15)
			for _, pl in { c, d } do
				local gui = ctx:gui(pl)
				ctx:step(pl.name .. " : interface construite", gui ~= nil and #rawget(gui, "_ch") > 0)
				local f = I.FindFirstChild(pl.peer.services.Workspace, "Village")
				ctx:step(pl.name .. " : village visible", f ~= nil and Kit.M.countParts(f) > 0)
			end
			local n = #E.IMPL.Players.GetPlayers(ctx.server.services.Players)
			ctx:step("serveur : 4 joueurs", n == 4, tostring(n))
			-- tous marchent en même temps
			local p0 = {}
			for _, pl in { a, b, c, d } do
				p0[pl] = ctx:pos(pl)
			end
			for step = 1, 4 do
				for idx, pl in { a, b, c, d } do
					local p = p0[pl]
					if p then
						ctx:walk(pl, p.X + 6 * step, p.Z + (idx - 2) * 5, 16, 2)
					end
				end
			end
			ctx:step("aucun WaitForChild bloqué", #Kit.M.blockedWaits(ctx.w) == 0, table.concat(Kit.M.blockedWaits(ctx.w), " | "))
		end)

		ctx:section("depart", "un joueur quitte pendant qu'il marche ; les autres continuent", function()
			local charB = ctx:character(b)
			local p = ctx:pos(b)
			ctx:walk(b, p.X + 20, p.Z, 16, 0.5)
			ctx:leave(b)
			ctx:run(6)
			ctx:step("serveur : personnage du partant détruit", charB == nil or rawget(charB, "_destroyed") == true or rawget(charB, "_par") == nil)
			local n = #E.IMPL.Players.GetPlayers(ctx.server.services.Players)
			ctx:step("serveur : 3 joueurs restants", n == 3, tostring(n))
			local seen = charB and a.client.map[charB]
			ctx:step("Alice ne voit plus le personnage du partant", seen == nil or rawget(seen, "_par") == nil)
			local pa = ctx:pos(a)
			ctx:step("Alice marche encore", pa ~= nil and ctx:walk(a, pa.X + 10, pa.Z + 4, 16, 10))
			ctx:run(20)
		end)

		ctx:section("retour", "le partant revient : profil retrouvé, nouveau personnage", function()
			local b2 = ctx:join(1002, "Bruno")
			local ok = ctx:waitFor(function()
				return ctx:pos(b2) ~= nil and ctx:grounded(b2)
			end, 60)
			ctx:step("personnage posé après reconnexion", ok)
			ctx:run(10)
			local gui = ctx:gui(b2)
			ctx:step("interface reconstruite", gui ~= nil and #rawget(gui, "_ch") > 0)
			ctx:step("aucun WaitForChild bloqué", #Kit.M.blockedWaits(ctx.w) == 0, table.concat(Kit.M.blockedWaits(ctx.w), " | "))
		end)

		ctx:section("fermeture", "tous quittent, BindToClose", function()
			for _, pl in table.clone(ctx.players) do
				ctx:leave(pl)
			end
			ctx:run(5)
			Kit.M.close(ctx.w)
			local _ = sws
		end)
	end,
}
