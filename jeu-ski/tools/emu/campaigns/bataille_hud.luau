--!nocheck
-- Campagne « bataille_hud » : l'interface de bataille chez le client, avec les vrais scripts serveur ET client.
--   file quittée par le bouton, bataille d'équipes (téléphone tactile, avatar R6), bandeau « Partez ! », scores des camps, repère
--   des alliés, tirs aux pieds / genoux / buste / tête avec le vrai raycast de décor, doigt qui glisse sur « Lancer », abandon,
--   fin de match : rien ne reste à l'écran.
local Kit = require("../kit")
local C = require("../lib/competitions")
local J = require("../lib/joueur")
local E, I, P = Kit.E, Kit.I, Kit.P
local Vector3 = C.Vector3

return {
	id = "bataille_hud",
	title = "Bataille : interface client (équipes, bandeau, abandon, fin), tirs de la tête aux pieds, bouton tactile",
	boot = { virtualClock = true },
	run = function(ctx)
		local a = ctx:join(1001, "Alice", J.PROFILES.tel_paysage.copts)
		local b = ctx:join(1002, "Bruno", { rig = "R6" })
		local c = ctx:join(1003, "Chloé")
		local d = ctx:join(1004, "David", J.PROFILES.tel_portrait.copts)
		local all = { a, b, c, d }
		ctx:ready()

		local Cfg = ctx:smod("ReplicatedStorage", "Config", "Competitions").Battle
		local Ballistics = ctx:smod("ServerScriptService", "SnowBattle", "Ballistics")
		local Battle = ctx:smod("ServerScriptService", "SnowBattle")
		local sb = Cfg.Snowball
		local center = { X = 3800, Z = 3600 }
		local logs = {}
		for _, pl in all do
			logs[pl] = C.listenAll(ctx, pl, { "BattleState", "BattleEvent", "Notify" })
		end
		local function stats()
			return table.clone(Battle.stats())
		end
		local function isPhase(phase)
			return function(p)
				return type(p) == "table" and p.phase == phase
			end
		end
		local function isType(kind, extra)
			return function(p)
				return type(p) == "table" and p.type == kind and (extra == nil or extra(p))
			end
		end
		-- interface réellement affichée chez un joueur
		local function screen(pl, name)
			return I.FindFirstChild(ctx:gui(pl), name)
		end
		local function hudOn(pl)
			local g = screen(pl, "BattleHud")
			return g ~= nil and P(g).Enabled == true
		end
		local function shownIn(pl, name)
			local g = screen(pl, "SkiRace")
			local x = g and I.FindFirstChild(g, name)
			return x ~= nil and P(x).Visible == true
		end
		local function hudText(pl, name)
			local g = screen(pl, "BattleHud")
			local l = g and I.FindFirstChild(g, name)
			return l and tostring(P(l).Text) or ""
		end
		local function bannerText(pl)
			local out = ""
			local g = screen(pl, "SkiRace")
			local x = g and I.FindFirstChild(g, "Banner")
			if x then
				E.forDescendants(x, function(i)
					if out == "" and E.isA(i, "TextLabel") and P(i).Text ~= "" then
						out = P(i).Text
					end
				end)
			end
			return out
		end
		local function screenState(pl)
			return ("HUD %s, bandeau %s « %s », bouton Abandonner %s"):format(tostring(hudOn(pl)), tostring(shownIn(pl, "Banner")), bannerText(pl), tostring(shownIn(pl, "Leave")))
		end
		local function allyMarks(pl)
			local out = {}
			E.forDescendants(ctx:gui(pl), function(i)
				if P(i).Name == "BattleAlly" then
					table.insert(out, i)
				end
			end)
			return out
		end
		local function button(pl, name)
			local g = screen(pl, "BattleHud")
			local found = g and I.FindFirstChild(g, name)
			if not found and g then
				E.forDescendants(g, function(i)
					if not found and E.isA(i, "TextButton") then
						found = i
					end
				end)
			end
			return found
		end

		ctx:section("file", "file quittée par le bouton de l'interface : bandeau et bouton disparaissent", function()
			ctx:fire(a, "BattleJoin", "teams")
			ctx:run(1.5)
			ctx:step("Alice en file : bandeau et bouton affichés", shownIn(a, "Banner") and shownIn(a, "Leave"), screenState(a))
			ctx:step("bouton Abandonner touché", J.press(ctx, a, I.FindFirstChild(screen(a, "SkiRace"), "Leave")))
			ctx:run(1)
			ctx:step("serveur : activité libérée", C.activityOf(ctx, a) == nil)
			ctx:step("Alice : interface rendue", not shownIn(a, "Banner") and not shownIn(a, "Leave") and not hudOn(a), screenState(a))
		end)

		local team, from, goT = {}, {}, nil
		ctx:section("equipes", "bataille d'équipes : bandeau, scores des camps, mon camp, repère des alliés", function()
			ctx:run(Cfg.ActionCooldown + 0.2)
			for _, pl in all do
				from[pl] = { state = #logs[pl].BattleState + 1, ev = #logs[pl].BattleEvent + 1 }
				ctx:fire(pl, "BattleJoin", "teams")
			end
			for _, pl in all do
				local e = C.await(ctx, logs[pl].BattleState, isPhase("countdown"), Cfg.LobbySeconds + 6, from[pl].state)
				team[pl] = e and e.args[1].team
			end
			for _, pl in all do
				local e = C.await(ctx, logs[pl].BattleEvent, isType("go"), Cfg.CountdownSeconds + 2, from[pl].ev)
				goT = goT or (e and e.t)
			end
			ctx:step("4 joueurs, 2 par camp, signal reçu", goT ~= nil and team[a] ~= nil, ("camps %s %s %s %s"):format(tostring(team[a]), tostring(team[b]), tostring(team[c]), tostring(team[d])))
			ctx:run(0.3)
			ctx:step("bandeau « Partez ! » au signal", shownIn(a, "Banner"), screenState(a))
			ctx:run(2)
			for _, pl in all do
				ctx:step(pl.name .. " : bandeau masqué, HUD et bouton Abandonner présents", not shownIn(pl, "Banner") and hudOn(pl) and shownIn(pl, "Leave"), screenState(pl))
				local text, mine = hudText(pl, "Score"), hudText(pl, "MyTeam")
				local symbol = if team[pl] == 1 then "●" else "▲"
				ctx:step(
					pl.name .. " : scores des deux camps, limite et camp du joueur lisibles",
					string.find(text, "0 – 0", 1, true) ~= nil and string.find(text, "/ 15", 1, true) ~= nil and string.find(mine, symbol, 1, true) ~= nil,
					text .. " | " .. mine
				)
				local marks = allyMarks(pl)
				local mate = nil
				for _, o in all do
					if o ~= pl and team[o] == team[pl] then
						mate = o
					end
				end
				local adornee = marks[1] and P(marks[1]).Adornee
				local char = mate and pl.client.map[ctx:character(mate)]
				ctx:step(
					pl.name .. " : un seul repère, sur la tête du coéquipier, masqué par le décor",
					#marks == 1 and adornee ~= nil and rawget(adornee, "_par") == char and P(marks[1]).AlwaysOnTop == false,
					("%d repère(s)"):format(#marks)
				)
			end
		end)

		local foe = { [a] = nil }
		local shooter = {}
		for _, victim in { b, c, d } do
			for _, pl in { d, c, b } do
				if pl ~= victim and team[pl] ~= team[victim] then
					shooter[victim] = pl
				end
			end
		end
		ctx:section("corps", "tirs réels de la tête aux pieds (raycast de décor du moteur) sur un avatar R6 et un avatar R15", function()
			local r15 = if shooter[b] == c then c else d
			local post = { [a] = { dx = 0, dz = -14 }, [b] = { dx = -14, dz = 0 }, [c] = { dx = 0, dz = 14 }, [d] = { dx = 14, dz = 0 } }
			local moves = {}
			for _, pl in all do
				table.insert(moves, { pl = pl, x = center.X + post[pl].dx, z = center.Z + post[pl].dz })
			end
			ctx:step("les 4 joueurs à leur poste", C.walkAll(ctx, moves, 16, 14))
			ctx:run(math.max(0, Cfg.Respawn.ProtectionSeconds - (ctx.w.now - goT)) + 0.5)
			local function shootAt(from_, to, offset, side)
				local pf, pt = ctx:pos(from_), ctx:pos(to)
				local dx, dz = pt.X - pf.X, pt.Z - pf.Z
				local len = math.sqrt(dx * dx + dz * dz)
				local target = { X = pt.X - dz / len * side, Y = pt.Y + offset, Z = pt.Z + dx / len * side }
				local dir = Ballistics.solveAim({ X = pf.X, Y = pf.Y + sb.SpawnHeight, Z = pf.Z }, target, sb.MaxSpeed, sb)
				local mark = #logs[to].BattleEvent + 1
				ctx:fire(from_, "ThrowSnowball", Vector3.new(dir.X, dir.Y, dir.Z), 1)
				ctx:run(sb.FireCooldown + 0.15)
				local hit = C.find(
					logs[to].BattleEvent,
					isType("hit", function(p)
						return p.victim == C.key(to)
					end),
					mark
				)
				local impact = C.find(logs[to].BattleEvent, isType("impact"), mark)
				return hit ~= nil, impact and impact.args[1].reason or "aucun impact"
			end
			for _, victim in { b, r15 } do
				local by = shooter[victim]
				local rig = if victim == b then "R6" else "R15"
				for _, miss in { { "au-dessus de la tête", 5, 0 }, { "à côté", 0, 3.7 } } do
					local hit, why = shootAt(by, victim, miss[2], miss[3])
					ctx:step(("%s (%s) : tir %s manqué"):format(victim.name, rig, miss[1]), not hit, why)
				end
				for _, part in { { "pieds", -2.7 }, { "genoux", -1.7 }, { "buste", 0 }, { "crâne", 1.5 } } do
					local hit, why = shootAt(by, victim, part[2], 0)
					ctx:step(("%s (%s) : tir visant %s = touche"):format(victim.name, rig, part[1]), hit, why)
				end
				ctx:run(3)
			end
		end)

		ctx:section("tactile", "bouton Lancer : un doigt qui glisse ne tire pas, un appui relâché hors du bouton tire", function()
			for _, pl in { a, d } do
				local seen = {}
				for _, x in { button(pl, "Throw"), I.FindFirstChild(screen(pl, "SkiRace"), "Leave") } do
					local x0, y0, w, h = J.center(x)
					local top = E.guiAt(pl.peer, x0, y0)
					table.insert(seen, if top == x and w >= 44 and h >= 44 then "ok" else ("%s recouvert par %s"):format(P(x).Name, top and E.fullName(top) or "rien"))
				end
				ctx:step(pl.name .. " : boutons Lancer et Abandonner atteignables au doigt", seen[1] == "ok" and seen[2] == "ok", table.concat(seen, ", "))
			end
			local Input = E.Input
			local btn = button(a, "Throw")
			local x, y = J.center(btn)
			local s0 = stats()
			local slide = Input.touchBegin(a.peer, x - 260, y - 120)
			ctx:run(0.1)
			Input.touchMove(a.peer, slide, x, y)
			btn.InputBegan:_fire(slide.obj) -- Roblox signale l'entrée du doigt sur le bouton par InputBegan, état Change
			ctx:run(0.3)
			btn.InputEnded:_fire(slide.obj)
			Input.touchEnd(a.peer, slide)
			ctx:run(0.8)
			local s1 = stats()
			ctx:step("doigt glissé : aucun tir demandé", s1.throws == s0.throws and s1.rejectedThrows == s0.rejectedThrows, C.show(s1))
			local press = Input.touchBegin(a.peer, x, y)
			ctx:run(0.3)
			Input.touchMove(a.peer, press, x - 200, y - 100)
			ctx:run(0.2)
			ctx:step("doigt sorti du bouton mais posé : pas encore de tir", stats().throws == s1.throws)
			Input.touchEnd(a.peer, press)
			ctx:run(0.8)
			ctx:step("levée du doigt : un tir accepté", stats().throws == s1.throws + 1, C.show(stats()))
		end)

		ctx:section("abandon", "abandon en plein match : tout se ferme chez le partant, plus aucun message ; fin de match : tout se ferme chez les autres", function()
			-- Alice abandonne avec le doigt posé (charge en cours)
			local x, y = J.center(button(a, "Throw"))
			local held = E.Input.touchBegin(a.peer, x, y)
			ctx:run(0.3)
			local mark = #logs[a].BattleState + 1
			ctx:step("bouton Abandonner touché", J.press(ctx, a, I.FindFirstChild(screen(a, "SkiRace"), "Leave")))
			ctx:run(1)
			ctx:step("Alice : réponse `left` du serveur", C.find(logs[a].BattleState, isPhase("left"), mark) ~= nil)
			ctx:step("Alice : HUD, bandeau, bouton et repères disparus", not hudOn(a) and not shownIn(a, "Banner") and not shownIn(a, "Leave") and #allyMarks(a) == 0, screenState(a))
			local s0 = stats()
			E.Input.touchEnd(a.peer, held)
			ctx:run(0.5)
			ctx:step("doigt levé après l'abandon : aucun tir demandé", stats().throws == s0.throws and stats().rejectedThrows == s0.rejectedThrows)
			local quiet = #logs[a].BattleEvent
			ctx:fire(b, "ThrowSnowball", Vector3.new(0, 1, 0), 0.5)
			ctx:run(1)
			ctx:step("Alice ne reçoit plus rien du match (tir de Bruno)", stats().throws > s0.throws and #logs[a].BattleEvent == quiet, ("%d message(s)"):format(#logs[a].BattleEvent - quiet))
			local mate = nil
			for _, pl in { b, c, d } do
				if team[pl] == team[a] then
					mate = pl
				end
			end
			-- le dernier du camp d'Alice part : match interrompu, les deux autres restent jusqu'à la fin
			ctx:fire(mate, "BattleLeave")
			ctx:run(2)
			for _, pl in { b, c, d } do
				if pl ~= mate then
					ctx:step(
						pl.name .. " : fin reçue, HUD fermé, bouton rendu, fiche affichée",
						not hudOn(pl) and not shownIn(pl, "Leave") and not shownIn(pl, "Banner") and shownIn(pl, "Result"),
						screenState(pl)
					)
				end
			end
			ctx:step("Alice : pas de fiche de résultat d'un match quitté", not shownIn(a, "Result"))
			ctx:run(3)
			ctx:step("toujours fermé 3 s plus tard", not hudOn(a) and not hudOn(b) and not hudOn(c) and not hudOn(d))
		end)
	end,
}
