-- Tests SceneLayout : décor de compétition (portillon, arrivée, tableau, arène, podium) — pur ; budgets de Parts, hors piste, parité Recovery.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Scene = require("../src/ReplicatedStorage/Shared/SceneLayout")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Recovery = require("../src/ServerScriptService/SnowBattle/Recovery")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")

local function dist(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

H.test("portillon : deux portiques de part et d'autre de la ligne, barrière entre eux, ouverture vers le haut", function()
	local g = Scene.startGate({ x = 100, y = 50, z = 200 }, 0, 5, 16) -- piste vers +Z (tangente non normalisée)
	H.eq(g.tangent.z, 1)
	H.ok(g.barrierClosed.z < 200, "portillon en amont (piste vers +Z)")
	H.ok(math.abs(dist(g.posts[1], g.posts[2]) - (16 * 2 + 2)) < 1e-6, "écart des portiques = largeur + 2")
	H.ok(math.abs((g.posts[1].x + g.posts[2].x) / 2 - 100) < 1e-6, "centrés sur la piste")
	H.ok(g.barrierOpen.y > g.barrierClosed.y + 5, "la barrière monte")
	H.ok(g.arch.y > g.barrierOpen.y, "l'arche est au-dessus de la barrière ouverte")
	H.ok(g.counter.y < g.arch.y and g.counter.y > g.barrierOpen.y, "compteur sous l'arche")
	local f = Scene.finishLine({ x = 0, y = 0, z = 0 }, 1, 0, 22)
	H.ok(math.abs(dist(f.posts[1], f.posts[2]) - 46) < 1e-6)
	H.ok(f.banner.y > f.line.y)
	local flat = Scene.startGate({ x = 0, y = 0, z = 0 }, 0, 0, 10) -- tangente nulle : repli sans NaN
	H.ok(flat.tangent.x == flat.tangent.x and flat.tangent.z == flat.tangent.z)
end)

H.test("pistes réelles : tableau des records hors de la piste, toutes les pistes à trace", function()
	local dir = "src/ReplicatedStorage/Config/Tracks"
	local n = 0
	for _, f in fs.readDir(dir) do
		if f ~= "init.luau" and string.match(f, "%.luau$") then
			local track = require("../" .. dir .. "/" .. string.gsub(f, "%.luau$", ""))
			if type(track) == "table" and track.trace and #track.trace >= 2 and track.start then
				n += 1
				local prep = TrackKit.prepare(track)
				local c = TrackKit.pointAt(prep, 0)
				local hw = (track.start and track.start.halfWidth) or 16
				local pisteHw = (track.bounds and track.bounds.pisteHalfWidth) or hw
				local b = Scene.recordBoard({ x = c.x, y = c.y, z = c.z }, c.tx, c.tz, hw, pisteHw)
				local board = b.center
				-- distance latérale réelle du tableau à l'axe de la piste (projection TrackKit) : au-delà de la bordure de piste
				local proj = TrackKit.project(prep, board.x, board.z)
				H.ok(proj.dist >= pisteHw + 1, "tableau hors piste : " .. tostring(track.id))
			end
		end
	end
	H.ok(n >= 5, "pistes examinées : " .. n)
end)

H.test("arène : anneau de piquets sur la limite logique, tribunes à l'extérieur, lampes bornées, un drapeau par équipe", function()
	local count = 0
	for _, a in Arenas do
		count += 1
		local d = Scene.arena(a, Competitions.Battle.Recovery.Margin)
		H.ok(d ~= nil, a.id)
		H.ok(#d.posts >= 8 and #d.posts <= Scene.Budget.ArenaPosts)
		for _, p in d.posts do
			H.ok(math.abs(dist(p, { x = d.bounds.cx, z = d.bounds.cz }) - d.bounds.radius) < 1e-6, "piquet sur la limite")
		end
		H.ok(#d.lamps >= 1 and #d.lamps <= #d.posts)
		H.eq(#d.stands, Scene.Budget.StandsPerArena * Scene.Budget.StandRows)
		for _, s in d.stands do
			H.ok(dist(s.center, { x = d.bounds.cx, z = d.bounds.cz }) > d.bounds.radius, "tribune hors de la zone de jeu")
		end
		H.eq(#d.flags, 2)
		local total = #d.posts + #d.stands + #d.flags * 2
		H.ok(total <= 70, "budget de Parts de l'arène : " .. total)
		-- parité avec le filet anti-coincé : même disque de jeu
		local rb = Recovery.bounds(a, Competitions.Battle.Recovery)
		H.ok(math.abs(rb.radius - d.bounds.radius) < 1e-9 and math.abs(rb.cx - d.bounds.cx) < 1e-9, "parité Recovery.bounds")
	end
	H.ok(count >= 1)
	H.eq(Scene.arena({ spawns = {} }, 90), nil)
end)

H.test("podium : trois marches (2 | 1 | 3), hauteurs décroissantes par rang, devant le joueur", function()
	local p = Scene.podium({ x = 0, y = 10, z = 0 }, 0, -3)
	H.ok(p.steps[1].size[2] > p.steps[2].size[2] and p.steps[2].size[2] > p.steps[3].size[2])
	H.ok(math.abs(p.center.z + Scene.Podium.Distance) < 1e-6, "devant (direction -Z)")
	H.ok(p.steps[2].center.x ~= p.steps[3].center.x and p.steps[1].center.x == p.center.x or math.abs(p.steps[1].center.x - p.center.x) < 1e-6)
	H.ok(math.abs(p.steps[2].center.x + p.steps[3].center.x - 2 * p.center.x) < 1e-6, "2 et 3 symétriques autour du 1")
	for r = 1, 3 do
		H.ok(math.abs(p.steps[r].top.y - (10 + Scene.Podium.Heights[r])) < 1e-6)
	end
end)

H.test("détail selon la qualité : sous 2, ni tribunes ni drapeaux ni chapeaux ; valeur absente = plein détail", function()
	H.ok(not Scene.detail(1).stands and not Scene.detail(1).flags and not Scene.detail(1).caps)
	H.ok(Scene.detail(2).stands and Scene.detail(3).flags)
	H.ok(Scene.detail(nil).stands and Scene.detail("x").flags and Scene.detail(0 / 0).caps)
end)

H.test("portillon en amont de la ligne : aucun point de placement des coureurs à moins de 3 studs du portillon ni des portiques", function()
	local TrackRaceAdapter = require("../src/ServerScriptService/Competitions/TrackRaceAdapter")
	local RaceController = require("../src/ServerScriptService/Competitions/RaceController")
	local dir = "src/ReplicatedStorage/Config/Tracks"
	local n = 0
	for _, f in fs.readDir(dir) do
		if f ~= "init.luau" and string.match(f, "%.luau$") then
			local track = require("../" .. dir .. "/" .. string.gsub(f, "%.luau$", ""))
			if type(track) == "table" and track.trace and #track.trace >= 2 and track.start then
				local race = TrackRaceAdapter.toRace(track, TrackKit, Competitions.Race)
				if race then
					n += 1
					local prep = TrackKit.prepare(track)
					local c = TrackKit.pointAt(prep, 0)
					local hw = track.start.halfWidth
					local cp1 = race.checkpoints[1] and race.checkpoints[1].pos or race.finish.pos
					local g = Scene.startGate({ x = c.x, y = c.y, z = c.z }, cp1.X - c.x, cp1.Z - c.z, hw)
					local slots = RaceController.startSlots({ track = { race = race } }, 12)
					for i, s in slots do
						-- distance au segment de barrière (de portique à portique) et aux portiques
						local a, b = g.posts[1], g.posts[2]
						local abx, abz = b.x - a.x, b.z - a.z
						local t = math.clamp(((s.X - a.x) * abx + (s.Z - a.z) * abz) / (abx * abx + abz * abz), 0, 1)
						local d = math.sqrt((s.X - (a.x + abx * t)) ^ 2 + (s.Z - (a.z + abz * t)) ^ 2)
						H.ok(d >= 3, string.format("%s emplacement %d à %.1f studs du portillon", track.id, i, d))
					end
					-- en amont : le portillon est derrière la ligne (sens inverse de la tangente)
					local back = (g.barrierClosed.x - c.x) * g.tangent.x + (g.barrierClosed.z - c.z) * g.tangent.z
					H.ok(back <= -5.5, "portillon en amont de la ligne : " .. track.id)
				end
			end
		end
	end
	H.ok(n >= 5, "pistes examinées : " .. n)
end)

H.test("lectures de config des scènes clientes : tag de lampe réel, clés BattleHud / Battle / Feed / Scene réellement présentes", function()
	local Ambiences = require("../src/ReplicatedStorage/Config/Ambiences")
	local Feed = require("../src/ReplicatedStorage/Shared/UI/CompetitionFeedModel")
	H.eq(Scene.lampTag(Ambiences), Ambiences.Night.Tags.lamp, "tag lu = tag de NightLights")
	H.eq(Scene.lampTag(Ambiences), "NightLamp")
	H.eq(Scene.lampTag({}), "NightLamp", "repli si le champ manque")
	H.eq(Scene.lampTag(nil), "NightLamp")
	H.eq(Scene.lampTag({ Night = { Tags = { lamp = "" } } }), "NightLamp")
	local dir = "src/StarterPlayer/StarterPlayerScripts/Battle/"
	local checked = 0
	for _, f in fs.readDir(dir) do
		local src = fs.readFile(dir .. f)
		-- config BattleHud / Battle lues par les clients
		for key in string.gmatch(src, "hudCfg%.([%w_]+)") do
			checked += 1
			H.ok(Competitions.BattleHud[key] ~= nil, f .. " : BattleHud." .. key .. " absent")
		end
		for key in string.gmatch(src, "[^%w_]cfg%.([%w_]+)") do
			checked += 1
			H.ok(Competitions.Battle[key] ~= nil, f .. " : Battle." .. key .. " absent")
		end
		for key in string.gmatch(src, "Competitions%.Battle%.([%w_]+)") do
			checked += 1
			H.ok(Competitions.Battle[key] ~= nil, f .. " : Competitions.Battle." .. key .. " absent")
		end
		for key in string.gmatch(src, "Competitions%.BattleHud%.([%w_]+)") do
			checked += 1
			H.ok(Competitions.BattleHud[key] ~= nil, f .. " : Competitions.BattleHud." .. key .. " absent")
		end
		for key in string.gmatch(src, "Names%.([%w_]+)") do
			checked += 1
			H.ok(Definitions.Names[key] ~= nil, f .. " : Names." .. key .. " absent")
		end
		-- fonctions de modèles partagés appelées par les clients
		for key in string.gmatch(src, "Feed%.([%w_]+)") do
			checked += 1
			H.ok(Feed[key] ~= nil, f .. " : Feed." .. key .. " absent")
		end
		for key in string.gmatch(src, "[^%w_]Scene%.([%w_]+)") do
			checked += 1
			H.ok(Scene[key] ~= nil, f .. " : Scene." .. key .. " absent")
		end
	end
	H.ok(checked > 40, "lectures contrôlées : " .. checked)
end)

H.finish("scene_layout")
