--!strict
-- Shared/SceneLayout : positions du décor de compétition (portillon et arche de départ, ligne d'arrivée, tableau des records,
-- arène de bataille, podium 3D). PUR (tables { x, y, z }), testé sous Lune ; le client (Battle/*Scenery) crée les Parts.
-- Tout est local au client (aucune réplication, aucune autorité). Budgets de Parts bornés (mobile) : voir Scene.Budget.

local Scene = {}

Scene.Budget = { ArenaPosts = 24, ArenaLampEvery = 3, StandRows = 3, StandsPerArena = 2, FlagsPerTeam = 1, GatePartsMax = 8, FinishPartsMax = 6, BoardPartsMax = 4, PodiumPartsMax = 6 }
Scene.Gate = { PostHeight = 9, PostWidth = 1.4, BarrierY = 1.4, BarrierOpenY = 9.5, ArchHeight = 11, ArchThickness = 1.2, CounterSize = { 14, 3 }, Setback = -6 } -- Setback < 0 : EN AMONT de la ligne de départ (les coureurs sont placés sur la ligne, jamais derrière)
Scene.Board = { Offset = 7, Size = { 9, 6 }, Height = 4, Setback = 6 }
Scene.Arena = { PostHeight = 3.2, PostSpacingMin = 20, StandLength = 56, StandDepth = 3, StandRowHeight = 1.6, StandOutset = 6 }
Scene.Podium = { Distance = 16, StepWidth = 5, StepDepth = 5, Heights = { 6, 4.5, 3 } } -- rang 1, 2, 3

local function norm(tx: number, tz: number): (number, number)
	local l = math.sqrt(tx * tx + tz * tz)
	if l < 1e-9 then
		return 0, -1
	end
	return tx / l, tz / l
end

local function pt(x: number, y: number, z: number)
	return { x = x, y = y, z = z }
end

-- Repère de piste : centre c = { x, y, z }, tangente (tx, tz) ; latéral = perpendiculaire (-tz, tx).
local function at(c: any, tx: number, tz: number, along: number, lateral: number, y: number?)
	return pt(c.x + tx * along - tz * lateral, y or c.y, c.z + tz * along + tx * lateral)
end

-- Niveau de détail du décor selon la qualité graphique du joueur (1..3, réglage Ski_Quality) : sous 2, ni tribunes, ni drapeaux, ni
-- chapeaux de piquets (piquets, lampes et tableaux restent : lisibilité et éclairage).
function Scene.detail(quality: any)
	local q = if type(quality) == "number" and quality == quality then quality else 3
	return { stands = q >= 2, flags = q >= 2, caps = q >= 2 }
end

-- Portillon + arche de départ à l'abscisse du départ. halfWidth = demi-largeur de la ligne de départ.
function Scene.startGate(c: any, tx: number, tz: number, halfWidth: number)
	tx, tz = norm(tx, tz)
	local g = Scene.Gate
	local base = Scene.Gate.Setback
	return {
		tangent = { x = tx, z = tz },
		posts = { at(c, tx, tz, base, -halfWidth - 1), at(c, tx, tz, base, halfWidth + 1) },
		width = halfWidth * 2,
		barrierClosed = at(c, tx, tz, base, 0, c.y + g.BarrierY),
		barrierOpen = at(c, tx, tz, base, 0, c.y + g.BarrierOpenY),
		arch = at(c, tx, tz, base, 0, c.y + g.ArchHeight),
		counter = at(c, tx, tz, base + 0.8, 0, c.y + g.ArchHeight - 1.2),
	}
end

-- Ligne d'arrivée : deux portiques et une bannière.
function Scene.finishLine(c: any, tx: number, tz: number, halfWidth: number)
	tx, tz = norm(tx, tz)
	local g = Scene.Gate
	return {
		tangent = { x = tx, z = tz },
		posts = { at(c, tx, tz, 0, -halfWidth - 1), at(c, tx, tz, 0, halfWidth + 1) },
		width = halfWidth * 2,
		banner = at(c, tx, tz, 0, 0, c.y + g.ArchHeight - 1),
		line = at(c, tx, tz, 0, 0, c.y + 0.1),
	}
end

-- Tableau des records : hors de la piste (au-delà de la bordure de neige), tourné vers elle.
function Scene.recordBoard(c: any, tx: number, tz: number, halfWidth: number, pisteHalfWidth: number?)
	tx, tz = norm(tx, tz)
	local b = Scene.Board
	local lateral = math.max(halfWidth, pisteHalfWidth or 0) + b.Offset
	return { center = at(c, tx, tz, -b.Setback, lateral, c.y + b.Height), facing = { x = tz, z = -tx }, lateral = lateral, size = b.Size }
end

-- Disque de jeu d'une arène (même formule que SnowBattle/Recovery.bounds : parité testée).
function Scene.arenaBounds(arena: any, margin: number)
	local pts = {}
	for _, s in arena.spawns or {} do
		table.insert(pts, s)
	end
	for _, list in arena.teamSpawns or {} do
		for _, s in list do
			table.insert(pts, s)
		end
	end
	if #pts == 0 then
		return nil
	end
	local sx, sz, minY = 0, 0, math.huge
	for _, s in pts do
		sx += s.X
		sz += s.Z
		minY = math.min(minY, s.Y)
	end
	local cx, cz = sx / #pts, sz / #pts
	local far = 0
	for _, s in pts do
		far = math.max(far, math.sqrt((s.X - cx) ^ 2 + (s.Z - cz) ^ 2))
	end
	for _, z in arena.zones or {} do
		if z.pos then
			far = math.max(far, math.sqrt((z.pos.X - cx) ^ 2 + (z.pos.Z - cz) ^ 2) + (z.radius or 0))
		end
	end
	return { cx = cx, cz = cz, radius = far + margin, y = minY }
end

-- Décor d'arène : piquets en anneau sur la limite de la zone logique, tribunes à deux angles opposés (hors de la zone), lampes
-- (1 piquet sur ArenaLampEvery), un drapeau par équipe au centre de ses points d'apparition.
function Scene.arena(arena: any, margin: number)
	local b = Scene.arenaBounds(arena, margin)
	if not b then
		return nil
	end
	local B, A = Scene.Budget, Scene.Arena
	local posts, lamps = {}, {}
	local n = math.max(8, math.min(B.ArenaPosts, math.floor(2 * math.pi * b.radius / A.PostSpacingMin)))
	for i = 1, n do
		local a = (i - 1) / n * 2 * math.pi
		local p = pt(b.cx + math.cos(a) * b.radius, b.y, b.cz + math.sin(a) * b.radius)
		table.insert(posts, p)
		if i % B.ArenaLampEvery == 0 then
			table.insert(lamps, p)
		end
	end
	-- tribunes : sur l'axe perpendiculaire à l'axe des équipes (leurs forts sont aux extrémités) ; rangées montantes vers l'extérieur
	local axis = 0
	local t1, t2 = arena.teamSpawns and arena.teamSpawns[1], arena.teamSpawns and arena.teamSpawns[2]
	if t1 and t2 and #t1 > 0 and #t2 > 0 then
		axis = math.atan2(t2[1].Z - t1[1].Z, t2[1].X - t1[1].X)
	end
	local stands = {}
	for k = 0, B.StandsPerArena - 1 do
		local a = axis + math.pi / 2 + k * math.pi
		local dx, dz = math.cos(a), math.sin(a)
		for row = 1, B.StandRows do
			local out = b.radius + A.StandOutset + (row - 1) * A.StandDepth
			table.insert(stands, {
				center = pt(b.cx + dx * out, b.y + (row - 0.5) * A.StandRowHeight, b.cz + dz * out),
				size = { A.StandLength, row * A.StandRowHeight, A.StandDepth },
				facing = { x = -dx, z = -dz },
				row = row,
			})
		end
	end
	local flags = {}
	for team, list in arena.teamSpawns or {} do
		if #list > 0 then
			local fx, fz, fy = 0, 0, 0
			for _, s in list do
				fx += s.X
				fz += s.Z
				fy += s.Y
			end
			table.insert(flags, { team = team, pos = pt(fx / #list, fy / #list, fz / #list) })
		end
	end
	table.sort(flags, function(x, y)
		return tostring(x.team) < tostring(y.team)
	end)
	return { bounds = b, posts = posts, lamps = lamps, stands = stands, flags = flags }
end

-- Podium 3D (3 marches : rang 2 à gauche, 1 au centre, 3 à droite) à `Distance` devant `origin`, orienté vers lui.
function Scene.podium(origin: any, fx: number, fz: number)
	fx, fz = norm(fx, fz)
	local P = Scene.Podium
	local center = pt(origin.x + fx * P.Distance, origin.y, origin.z + fz * P.Distance)
	local steps = {}
	local lateralOf = { [1] = 0, [2] = -P.StepWidth, [3] = P.StepWidth }
	for rank = 1, 3 do
		local h = P.Heights[rank]
		local l = lateralOf[rank]
		steps[rank] = {
			rank = rank,
			center = pt(center.x - fz * l, origin.y + h / 2, center.z + fx * l),
			size = { P.StepWidth, h, P.StepDepth },
			top = pt(center.x - fz * l, origin.y + h, center.z + fx * l),
			facing = { x = -fx, z = -fz },
		}
	end
	return { steps = steps, center = center }
end

-- Tag des lampes de nuit lu dans Config/Ambiences (Night.Tags.lamp) ; repli sur « NightLamp » si le champ manque.
function Scene.lampTag(ambiences: any): string
	local night = type(ambiences) == "table" and ambiences.Night
	local tags = type(night) == "table" and night.Tags
	local tag = type(tags) == "table" and tags.lamp
	return if type(tag) == "string" and tag ~= "" then tag else "NightLamp"
end

return Scene
