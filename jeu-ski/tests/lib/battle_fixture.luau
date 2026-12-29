-- Fixture bataille : fabrique BattleCore avec ses dépendances, décor simulé (sol y = 0, mur z = 20 optionnel).
local Geometry = require("../../src/ServerScriptService/Competitions/Geometry")
local Pool = require("../../src/ServerScriptService/SnowBattle/ProjectilePool")
local Ballistics = require("../../src/ServerScriptService/SnowBattle/Ballistics")
local Zones = require("../../src/ServerScriptService/SnowBattle/ZoneControl")
local Matchmaker = require("../../src/ServerScriptService/SnowBattle/Matchmaker")
local Battle = require("../../src/ServerScriptService/SnowBattle/BattleCore")
local Competitions = require("../../src/ReplicatedStorage/Config/Competitions")

local B = {}
B.cfg = Competitions.Battle
B.Geometry = Geometry
B.Pool = Pool
B.Ballistics = Ballistics
B.Matchmaker = Matchmaker
B.Zones = Zones

local function v(x, y, z)
	return { X = x, Y = y, Z = z }
end
B.v = v

-- Décor : sol à y = 0 ; mur infini à z = wallZ (si défini).
function B.raycaster(wallZ)
	return function(a, b)
		if a.Y > 0 and b.Y <= 0 then
			local s = a.Y / (a.Y - b.Y)
			return v(a.X + (b.X - a.X) * s, 0, a.Z + (b.Z - a.Z) * s)
		end
		if wallZ and a.Z < wallZ and b.Z >= wallZ then
			local s = (wallZ - a.Z) / (b.Z - a.Z)
			return v(a.X + (b.X - a.X) * s, a.Y + (b.Y - a.Y) * s, wallZ)
		end
		return nil
	end
end

function B.new(mode, opts)
	opts = opts or {}
	local cfg = opts.cfg or B.cfg
	local pool = Pool.new(opts.poolSize or cfg.Pool.Size, cfg.Pool.MaxActivePerPlayer)
	local m, err = Battle.new({
		geo = Geometry,
		cfg = cfg,
		mode = mode,
		pool = pool,
		ballistics = Ballistics,
		zonesModule = Zones,
		matchmaker = Matchmaker,
		arena = opts.arena,
		raycast = opts.raycast or B.raycaster(opts.wallZ),
		matchId = opts.matchId or "M1",
	})
	assert(m, tostring(err))
	return m, pool
end

-- Ajoute des joueurs (clé, niveau, position) puis lance et amène le match en phase « running » sans protection.
function B.running(mode, players, opts)
	local m, pool = B.new(mode, opts)
	for _, p in players do
		assert(m:addPlayer(p.key, p.level or 1, 0))
		m:setPosition(p.key, p.pos or v(0, 3, 0))
	end
	local ok, goAt = m:start(0)
	assert(ok, tostring(goAt))
	local t = 0
	while t < goAt + m.cfg.Respawn.ProtectionSeconds + 0.2 do
		t += 0.1
		m:update(t)
	end
	return m, pool, t
end

-- Avance de `from` à `to` par pas de dt (positions inchangées). Retourne les événements et le temps final.
function B.run(m, from, to, dt)
	local all = {}
	local t = from
	while t < to - 1e-9 do
		t = math.min(to, t + (dt or 0.05))
		for _, e in m:update(t) do
			table.insert(all, e)
		end
	end
	return all, t
end

function B.count(events, kind)
	local n = 0
	for _, e in events do
		if e.type == kind then
			n += 1
		end
	end
	return n
end

function B.find(events, kind)
	local out = {}
	for _, e in events do
		if e.type == kind then
			table.insert(out, e)
		end
	end
	return out
end

-- Morphologie Roblox (R6 et R15 standard), en studs depuis la HumanoidRootPart : mesures du PERSONNAGE, volontairement séparées des
-- constantes du volume de touche (viser avec les constantes testées masquait un volume placé 2,7 studs trop haut).
B.ROOT_HEIGHT = 3 -- hauteur de la HumanoidRootPart au-dessus du sol
B.BODY = { feet = -2.7, knees = -1.7, hips = -0.9, torso = 0, head = 1.5 }

-- Direction unitaire du tireur vers le corps de la cible (`offset` studs au-dessus de sa HumanoidRootPart, buste par défaut).
function B.aim(from, to, speed, offset)
	local sb = B.cfg.Snowball
	local origin = v(from.X, from.Y + sb.SpawnHeight, from.Z)
	local dir = B.Ballistics.solveAim(origin, v(to.X, to.Y + (offset or B.BODY.torso), to.Z), speed or sb.MaxSpeed, sb)
	assert(dir, "cible hors de portée de visée")
	return dir
end

return B
