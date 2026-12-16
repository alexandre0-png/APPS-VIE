--!strict
-- ArenaKit : validation et géométrie des arènes de bataille (Config/Arenas). Module PUR (testé sous Lune).
local ArenaKit = {}

local MARGIN = 4 -- distance minimale entre un abri/point et le bord du plateau
local CLEAR = 3 -- dégagement minimal entre un abri et un point d'apparition ou le centre d'une zone

function ArenaKit.find(arenas: any, id: string): any?
	for _, a in ipairs(arenas) do
		if a.id == id then
			return a
		end
	end
	return nil
end

local function plainOf(world: any, id: string): any?
	for _, p in ipairs(world.plains) do
		if p.id == id then
			return p
		end
	end
	return nil
end

local function inPlain(plain: any, x: number, z: number, margin: number): boolean
	return math.abs(x - plain.cx) <= plain.halfX - margin and math.abs(z - plain.cz) <= plain.halfZ - margin
end

local function insideWall(plain: any, w: any, x: number, z: number, pad: number): boolean
	return math.abs(x - (plain.cx + w.dx)) <= w.sx / 2 + pad and math.abs(z - (plain.cz + w.dz)) <= w.sz / 2 + pad
end

-- competitions = Config/Competitions (modes, nombre d'équipes). Retourne la liste des erreurs.
function ArenaKit.validate(arena: any, world: any, competitions: any): { string }
	local errs: { string } = {}
	local function err(m: string)
		table.insert(errs, tostring(arena.id) .. " : " .. m)
	end
	local plain = plainOf(world, arena.plain)
	if not plain then
		err("plateau inconnu : " .. tostring(arena.plain))
		return errs
	end
	if type(arena.nameKey) ~= "string" then
		err("nameKey requis")
	end
	local rules = competitions.Battle.ModeRules
	for _, m in ipairs(arena.modes) do
		if not rules[m] then
			err("mode inconnu : " .. m)
		end
	end
	local needTeams, needZones = false, false
	for _, m in ipairs(arena.modes) do
		local r = rules[m]
		if r and r.teams > 0 then
			needTeams = true
		end
		if r and r.zoneScoring then
			needZones = true
		end
	end
	local function checkPos(label: string, p: any)
		if not (type(p) == "table" and type(p.X) == "number" and type(p.Y) == "number" and type(p.Z) == "number") then
			err(label .. " : position {X,Y,Z} invalide")
			return false
		end
		if not inPlain(plain, p.X, p.Z, MARGIN) then
			err(label .. " : hors du plateau")
		end
		if math.abs(p.Y - plain.y) > 6 then
			err(label .. " : altitude éloignée du plateau")
		end
		return true
	end
	-- apparitions
	if #arena.spawns < 8 then
		err("au moins 8 points d'apparition (mêlée)")
	end
	for i, p in ipairs(arena.spawns) do
		checkPos("spawns[" .. i .. "]", p)
	end
	if needTeams then
		for t = 1, 2 do
			local list = arena.teamSpawns and arena.teamSpawns[t]
			if not list or #list < 4 then
				err("teamSpawns[" .. t .. "] : au moins 4 points")
			else
				for i, p in ipairs(list) do
					checkPos("teamSpawns[" .. t .. "][" .. i .. "]", p)
				end
			end
		end
		-- équité : les deux camps sont miroirs l'un de l'autre (X → 2·cx − X) et à >= 120 studs de distance
		local a, b = arena.teamSpawns[1], arena.teamSpawns[2]
		if a and b and #a == #b then
			for i = 1, #a do
				if math.abs((2 * plain.cx - a[i].X) - b[i].X) > 0.01 or math.abs(a[i].Z - b[i].Z) > 0.01 then
					err("teamSpawns non symétriques à l'indice " .. i)
				end
			end
			if math.abs(a[1].X - b[1].X) < 120 then
				err("camps trop proches (< 120 studs)")
			end
		elseif a and b then
			err("les deux camps n'ont pas le même nombre d'apparitions")
		end
	end
	-- zones
	local zones = arena.zones or {}
	if needZones and #zones < 1 then
		err("au moins une zone (modes à zones)")
	end
	local seen: { [string]: boolean } = {}
	for i, z in ipairs(zones) do
		if seen[z.id] then
			err("zone dupliquée " .. tostring(z.id))
		end
		seen[z.id] = true
		checkPos("zones[" .. i .. "]", z.pos)
		local r = z.radius or competitions.Battle.Zones.DefaultRadius
		if z.pos and not inPlain(plain, z.pos.X, z.pos.Z, r + MARGIN) then
			err(z.id .. " : zone qui déborde du plateau")
		end
		if z.initialOwner ~= nil and not (z.initialOwner == 1 or z.initialOwner == 2) then
			err(z.id .. " : initialOwner doit être 1 ou 2")
		end
		for j = 1, i - 1 do
			local o = zones[j]
			local d = math.sqrt((z.pos.X - o.pos.X) ^ 2 + (z.pos.Z - o.pos.Z) ^ 2)
			if d < r + (o.radius or competitions.Battle.Zones.DefaultRadius) then
				err(z.id .. " chevauche " .. o.id)
			end
		end
	end
	-- les forts appartiennent chacun à un camp opposé (si deux zones à propriétaire initial)
	local owners = {}
	for _, z in ipairs(zones) do
		if z.initialOwner then
			owners[z.initialOwner] = (owners[z.initialOwner] or 0) + 1
		end
	end
	if owners[1] ~= owners[2] then
		err("forts déséquilibrés (propriétaires initiaux)")
	end
	-- abris
	local walls = arena.walls or {}
	for _, w in ipairs(walls) do
		local x0, x1 = plain.cx + w.dx - w.sx / 2, plain.cx + w.dx + w.sx / 2
		local z0, z1 = plain.cz + w.dz - w.sz / 2, plain.cz + w.dz + w.sz / 2
		if x0 < plain.cx - plain.halfX + MARGIN or x1 > plain.cx + plain.halfX - MARGIN or z0 < plain.cz - plain.halfZ + MARGIN or z1 > plain.cz + plain.halfZ - MARGIN then
			err(w.id .. " : abri hors du plateau")
		end
		if not (w.sy >= 2 and w.sy <= 8) then
			err(w.id .. " : hauteur d'abri hors [2, 8]")
		end
		local lists = { arena.spawns }
		for _, l in pairs(arena.teamSpawns or {}) do
			table.insert(lists, l)
		end
		for _, l in ipairs(lists) do
			for _, p in ipairs(l) do
				if insideWall(plain, w, p.X, p.Z, CLEAR) then
					err(w.id .. " : couvre un point d'apparition")
				end
			end
		end
		for _, z in ipairs(zones) do
			if insideWall(plain, w, z.pos.X, z.pos.Z, CLEAR) then
				err(w.id .. " : couvre le centre de la zone " .. z.id)
			end
		end
	end
	for i = 1, #walls do
		for j = i + 1, #walls do
			local a, b = walls[i], walls[j]
			if math.abs(a.dx - b.dx) < (a.sx + b.sx) / 2 and math.abs(a.dz - b.dz) < (a.sz + b.sz) / 2 then
				err(a.id .. " chevauche " .. b.id)
			end
		end
	end
	-- équité des abris : chaque abri a son miroir (dx → -dx, mêmes dimensions)
	for _, w in ipairs(walls) do
		local found = false
		for _, o in ipairs(walls) do
			if math.abs(o.dx + w.dx) < 0.01 and math.abs(o.dz - w.dz) < 0.01 and o.sx == w.sx and o.sy == w.sy and o.sz == w.sz then
				found = true
			end
		end
		if not found then
			err(w.id .. " : pas de miroir (équité)")
		end
	end
	return errs
end

return ArenaKit
