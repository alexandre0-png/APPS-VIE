-- Tests Recovery : joueur coincé / sorti de l'arène pendant une bataille (filet de sécurité serveur, sans pénalité).
local H = require("./lib/harness")
local Recovery = require("../src/ServerScriptService/SnowBattle/Recovery")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")

local cfg = Competitions.Battle.Recovery
local arena = { spawns = { { X = 0, Y = 50, Z = 0 }, { X = 100, Y = 52, Z = 0 } }, zones = { { id = "f", pos = { X = 50, Y = 50, Z = 80 }, radius = 20 } } }

H.test("zone de jeu : disque autour des spawns (zones comprises) et plancher sous le spawn le plus bas", function()
	local b = Recovery.bounds(arena, cfg)
	H.eq(b.cx, 50)
	H.eq(b.cz, 0)
	H.ok(b.radius >= 50 + cfg.Margin, "rayon >= écart des spawns + marge")
	H.ok(b.radius >= 80 + 20 + cfg.Margin - 1, "la zone de capture reste dans le terrain")
	H.eq(b.minY, 50 - cfg.FallDepth)
	H.eq(Recovery.bounds({ spawns = {} }, cfg), nil, "arène sans spawn : pas de filet")
end)

H.test("hors zone pendant Seconds : remis ; retour dans la zone annule ; délai de grâce entre deux remises", function()
	local r = Recovery.new(Recovery.bounds(arena, cfg), cfg)
	local out = { X = 5000, Y = 50, Z = 0 }
	local inside = { X = 50, Y = 50, Z = 0 }
	H.ok(not r:step("a", out, 0), "dès la première seconde : pas encore")
	H.ok(not r:step("a", inside, 1), "retour dans la zone")
	H.ok(not r:step("a", out, 2))
	H.ok(not r:step("a", out, 2 + cfg.Seconds - 0.1), "compteur reparti de zéro")
	H.ok(r:step("a", out, 2 + cfg.Seconds + 0.1), "remis")
	-- encore dehors juste après : délai de grâce
	local last = 2 + cfg.Seconds + 0.1
	H.ok(cfg.Cooldown > cfg.Seconds + 0.5, "config : le délai de grâce dépasse le délai de détection")
	H.ok(not r:step("a", out, last + 0.2))
	H.ok(not r:step("a", out, last + cfg.Seconds + 0.3), "grâce respectée")
	H.ok(r:step("a", out, last + cfg.Cooldown + 0.1), "puis nouvelle remise si toujours coincé")
	-- chute sous le plancher
	local r2 = Recovery.new(Recovery.bounds(arena, cfg), cfg)
	local fallen = { X = 50, Y = -500, Z = 0 }
	H.ok(not r2:step("b", fallen, 0))
	H.ok(r2:step("b", fallen, cfg.Seconds + 0.1))
	-- joueurs indépendants, oubli
	H.ok(not r2:step("c", out, cfg.Seconds + 0.1))
	r2:forget("c")
	H.eq(r2.since["c"], nil)
	H.ok(not r2:step("d", nil, 0), "position inconnue : rien")
end)

H.test("arènes réelles : spawns et zones de capture toujours à l'intérieur de la zone de jeu", function()
	for _, a in Arenas do
		local b = Recovery.bounds(a, cfg)
		H.ok(b ~= nil, tostring(a.id))
		local r = Recovery.new(b, cfg)
		for _, s in a.spawns or {} do
			H.ok(not r:step("x", s, 0) and r.since["x"] == nil, "spawn hors zone : " .. tostring(a.id))
		end
		for _, list in a.teamSpawns or {} do
			for _, s in list do
				H.ok(r.since["x"] == nil and not r:step("x", s, 0) and r.since["x"] == nil, "spawn d'équipe hors zone : " .. tostring(a.id))
			end
		end
		for _, z in a.zones or {} do
			H.ok(not r:step("y", z.pos, 0) and r.since["y"] == nil, "zone hors zone de jeu : " .. tostring(z.id))
		end
	end
end)

H.finish("battle_recovery")
