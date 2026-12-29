--!nocheck
-- Campagne « endurance » : budget par comptage et recherche de FUITES sur plus de 10 minutes simulées, 1 joueur.
-- L'émulateur ne mesure ni les images par seconde ni la mémoire de Roblox : il COMPTE (tools/emu/perf.luau). Trois épreuves :
--   repos   : 4 min immobile au village. Tout ce qui croît sans que le joueur ne fasse rien est une fuite.
--   écrans  : chaque écran du menu ouvert et fermé 6 fois. Les compteurs doivent revenir à leur niveau de départ.
--   cycles  : 4 fois « Aller au départ » + descente + retour au village. Les compteurs relevés au même endroit ne doivent pas monter.
-- Puis le relevé général : croissance monotone de n'importe quelle métrique sur l'état stable (lanceur, « fuites »).
local Kit = require("../kit")
local E, I, P, M, Perf = Kit.E, Kit.I, Kit.P, Kit.M, Kit.Perf
local child = Kit.child

local WATCH = { "instances", "parts", "gui", "connLive", "connTree", "frameConns", "renderSteps", "tasks", "sounds", "emitters", "lights", "held" }

local function fmt(r)
	return ("inst=%d gui=%d conn=%d image=%d tâches=%d sons=%d émet=%d retenues=%d"):format(r.instances, r.gui, r.connLive, r.frameConns, r.tasks, r.sounds, r.emitters, r.held)
end

-- Instances hors arbre encore référencées : ce qui a augmenté entre deux relevés, par script créateur et classe.
local function heldDiff(a, b, minGrow: number): string
	local out = {}
	for k, v in b.heldBy do
		local d = v - (a.heldBy[k] or 0)
		if d >= minGrow then
			table.insert(out, { k = k, d = d })
		end
	end
	table.sort(out, function(x, y)
		return x.d > y.d
	end)
	local parts = {}
	for i = 1, math.min(#out, 12) do
		table.insert(parts, ("+%d %s"):format(out[i].d, out[i].k))
	end
	return ("retenues %d → %d : %s"):format(a.held, b.held, table.concat(parts, " ; "))
end

-- Connexions vivantes : ce qui a augmenté entre deux relevés, par script et signal.
local function connDiff(a, b, minGrow: number): string
	local out = {}
	for k, v in b.connBy do
		local d = v - (a.connBy[k] or 0)
		if d >= minGrow then
			table.insert(out, { k = k, d = d })
		end
	end
	table.sort(out, function(x, y)
		return x.d > y.d
	end)
	local parts = {}
	for i = 1, math.min(#out, 14) do
		table.insert(parts, ("+%d %s"):format(out[i].d, out[i].k))
	end
	return "connexions : " .. table.concat(parts, " ; ")
end

-- Compare deux relevés pris dans la même situation : retourne la liste des métriques qui ont monté de plus de tol (absolu) et 2 %.
local function grew(a, b, tol: number)
	local out = {}
	for _, k in WATCH do
		local d = b[k] - a[k]
		if d > tol and d > a[k] * 0.02 then
			table.insert(out, ("%s %d → %d"):format(k, a[k], b[k]))
		end
	end
	-- racines : localise
	for k, v in b.roots do
		local d = v - (a.roots[k] or 0)
		-- 6 % : la forêt et les piquets locaux dépendent du sens d'arrivée (hystérésis des blocs), pas une fuite
		-- skieurs figurants : 0 à 12 selon l'heure du serveur, 6 poupées habillées au plus × ~40 pièces (AnimConfig.Npc, Shared/GearDress)
		local figurants = string.find(k, "NpcSkiersLocal", 1, true) ~= nil and v <= 300
		-- passants : la foule présente autour du joueur change avec l'heure ; plafonnée (WorldLife.Pedestrians.maxActive), casque compris
		figurants = figurants or (string.find(k, "PedestriansLocal", 1, true) ~= nil and v <= 300)
		if d > tol and d > (a.roots[k] or 0) * 0.06 and not figurants then
			table.insert(out, ("racine %s %d → %d"):format(k, a.roots[k] or 0, v))
		end
	end
	return out
end

return {
	id = "endurance",
	title = "Comptage et fuites sur 10 minutes simulées",
	boot = { perfEvery = 10 },
	leakCheck = { settle = 20, minAbs = 12, minRel = 0.03 },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		ctx:ready()
		local server = ctx.server
		local function sample(peer)
			local mod = child(peer.services.ReplicatedStorage, "Config", "PerfBudget")
			local st = mod and peer.required[mod]
			return Perf.count(E, peer, st and st.state == "done" and st.value or nil)
		end
		local home = ctx:pos(a)

		ctx:section("repos", "4 min immobile au village : rien ne doit croître", function()
			ctx:run(40) -- fin des chargements différés (images, forêt, PNJ)
			local c0, s0 = sample(a.peer), sample(server)
			ctx:run(100)
			local c1, s1 = sample(a.peer), sample(server)
			ctx:run(100)
			local c2, s2 = sample(a.peer), sample(server)
			local g1, g2 = grew(c0, c1, 10), grew(c1, c2, 10)
			-- fuite = monte sur les DEUX intervalles (un chargement tardif ne monte qu'une fois)
			local both = {}
			for _, x in g2 do
				local key = string.match(x, "^(.-) %d")
				for _, y in g1 do
					-- objets retenus : LiftVisuals garde au plus deux corps par porteur (détail / lointain), cache borné rempli au fil du circuit
					local cache = key == "held" and (c2.held or 0) - (c0.held or 0) <= 60
					if string.match(y, "^(.-) %d") == key and not cache then
						table.insert(both, y .. " puis " .. x)
					end
				end
			end
			ctx:step(
				"client : aucune métrique ne monte sur deux intervalles de 100 s",
				#both == 0,
				table.concat(both, " ; ") .. " | " .. fmt(c0) .. " → " .. fmt(c2) .. " | " .. heldDiff(c0, c2, 3) .. " | " .. connDiff(c0, c2, 3)
			)
			local sg1, sg2 = grew(s0, s1, 10), grew(s1, s2, 10)
			local sboth = {}
			for _, x in sg2 do
				local key = string.match(x, "^(.-) %d")
				for _, y in sg1 do
					-- objets retenus : LiftVisuals garde au plus deux corps par porteur (détail / lointain), cache borné rempli au fil du circuit
					local cache = key == "held" and (c2.held or 0) - (c0.held or 0) <= 60
					if string.match(y, "^(.-) %d") == key and not cache then
						table.insert(sboth, y .. " puis " .. x)
					end
				end
			end
			ctx:step("serveur : aucune métrique ne monte sur deux intervalles de 100 s", #sboth == 0, table.concat(sboth, " ; ") .. " | " .. fmt(s0) .. " → " .. fmt(s2))
		end)

		ctx:section("ecrans", "chaque écran ouvert et fermé 6 fois : retour au niveau de départ", function()
			local UIC = ctx:cmod(a, "PlayerScripts", "UIController")
			local UI = ctx:cmod(a, "ReplicatedStorage", "Config", "UI")
			-- un premier tour construit les écrans (création paresseuse) : il sert de référence
			local function tour()
				for _, entry in UI.Menu.Screens do
					ctx:onClient(a, function()
						UIC.openMenu(entry.id)
					end)
					ctx:run(0.5)
					ctx:onClient(a, function()
						UIC.closeMenu()
					end)
					ctx:run(0.4)
				end
			end
			tour()
			ctx:run(3)
			local c0 = sample(a.peer)
			for _ = 1, 5 do
				tour()
			end
			ctx:run(3)
			local c1 = sample(a.peer)
			local g = grew(c0, c1, 6)
			-- animations terminées mais pas encore ramassées (Lune ne permet pas de forcer le ramasse-miettes) : on laisse du temps et on
			-- recompte, trois fois au plus. Une vraie fuite ne redescend jamais.
			for _ = 1, 3 do
				if #g == 0 then
					break
				end
				ctx:run(15)
				c1 = sample(a.peer)
				g = grew(c0, c1, 6)
			end
			-- « retenues » dépend du moment où le ramasse-miettes passe : seul un écart net compte (≥ 60 = plus d'un écran entier retenu)
			for i = #g, 1, -1 do
				if string.sub(g[i], 1, 4) == "held" and c1.held - c0.held < 60 then
					table.remove(g, i)
				end
			end
			ctx:step(
				"client : compteurs revenus au niveau de départ après 5 tours d'écrans",
				#g == 0,
				table.concat(g, " ; ") .. " | " .. fmt(c0) .. " → " .. fmt(c1) .. " | " .. heldDiff(c0, c1, 5) .. " | " .. connDiff(c0, c1, 3)
			)
		end)

		ctx:section("cycles", "4 descentes avec retour au village : compteurs stables au même endroit", function()
			local Tracks = ctx:smod("ReplicatedStorage", "Config", "Tracks")
			local list = Tracks.list(false)
			local results = ctx:listen(a, "GoToStartResult")
			local Lifts = ctx:smod("ReplicatedStorage", "Config", "Lifts").list(false)
			local G = ctx:smod("ReplicatedStorage", "Shared", "GoToStart")
			local GCfg = ctx:smod("ReplicatedStorage", "Config", "GoToStart")
			-- deux pistes accessibles à un débutant : « Aller au départ » n'est accepté qu'à l'arrivée d'une remontée qui dessert le départ
			local picks, refused = {}, {}
			for _, def in list do
				local s0 = def.trace and def.trace[1]
				if s0 and not def.park and def.loadAtStart then
					for _, lift in Lifts do
						if G.liftServes(lift, s0, GCfg) then
							table.insert(picks, { def = def, top = lift.top })
							break
						end
					end
				end
			end
			-- ne garde que celles que le serveur accepte réellement (licence)
			local accepted = {}
			table.sort(picks, function(x, y)
				return (string.sub(x.def.id, 1, 5) == "verte" and 0 or 1) < (string.sub(y.def.id, 1, 5) == "verte" and 0 or 1)
			end)
			for _, pk in picks do
				if #accepted >= 2 then
					break
				end
				ctx:place(a, pk.top.x + 3, pk.top.y + 4, pk.top.z + 3, "lift_board")
				ctx:run(2)
				local n = #results
				ctx:fire(a, "RequestGoToStart", pk.def.id)
				ctx:run(4)
				local r = results[n + 1]
				if r and r.args[1] == true then
					table.insert(accepted, pk)
				else
					table.insert(refused, pk.def.id .. "=" .. tostring(r and r.args[2]))
				end
				ctx:run(9) -- la remote est limitée à 1 / 8 s
			end
			picks = accepted
			ctx:step("au moins une piste acceptée par « Aller au départ »", #picks > 0, table.concat(refused, ", "))
			if #picks == 0 then
				return
			end
			local refs = {}
			for cycle = 1, 4 do
				local pk = picks[(cycle - 1) % #picks + 1]
				local def = pk.def
				ctx:place(a, pk.top.x + 3, pk.top.y + 4, pk.top.z + 3, "lift_board")
				ctx:run(2)
				ctx:fire(a, "RequestGoToStart", def.id)
				ctx:run(4)
				local p0 = ctx:pos(a)
				local s = def.trace[1]
				local atStart = p0 ~= nil and Kit.dist2(p0, Kit.Vector3.new(s.x, 0, s.z)) < 80
				ctx:step(("cycle %d : au départ de %s"):format(cycle, def.id), atStart, p0 and tostring(p0) or "")
				if atStart then
					local b = def.trace[2]
					local ax, az = b.x - s.x, b.z - s.z
					local an = math.max(math.sqrt(ax * ax + az * az), 1e-3)
					ctx:walk(a, p0.X + ax / an * 60, p0.Z + az / an * 60, 16, 6)
					ctx:key(a, "W", true)
					ctx:run(35)
					ctx:key(a, "W", false)
					ctx:run(2)
				end
				-- retour au village par le contrat du serveur, puis repos : relevé toujours au même endroit
				ctx:place(a, home.X, home.Y + 1, home.Z, "lift_board")
				ctx:run(25)
				refs[cycle] = { c = sample(a.peer), s = sample(server) }
				ctx:run(9) -- délai de « Aller au départ » (1 / 8 s)
			end
			-- le 1er cycle charge ce qui est paresseux : on compare 2 → 4
			local g = grew(refs[2].c, refs[4].c, 8)
			ctx:step(
				"client : compteurs stables entre le 2e et le 4e retour au village",
				#g == 0,
				table.concat(g, " ; ") .. " | " .. fmt(refs[2].c) .. " → " .. fmt(refs[4].c) .. " | " .. heldDiff(refs[2].c, refs[4].c, 3) .. " | " .. connDiff(refs[2].c, refs[4].c, 3)
			)
			local gs = grew(refs[2].s, refs[4].s, 8)
			ctx:step("serveur : compteurs stables entre le 2e et le 4e retour au village", #gs == 0, table.concat(gs, " ; ") .. " | " .. fmt(refs[2].s) .. " → " .. fmt(refs[4].s))
		end)

		ctx:section("depart", "départ du joueur : le serveur revient à son niveau à vide", function()
			local before = sample(server)
			ctx:leave(a)
			ctx:run(10)
			local after = sample(server)
			ctx:step("serveur : moins de connexions et de tâches qu'avec le joueur", after.connLive <= before.connLive and after.tasks <= before.tasks, fmt(before) .. " → " .. fmt(after))
			M.close(ctx.w)
			local _ = I, P
		end)
	end,
}
