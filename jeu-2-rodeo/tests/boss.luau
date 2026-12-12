-- Tests Lune du Buffle Alpha : machine a etats, determinisme, collision, esquive toujours possible.
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Boss = require("../src/ReplicatedStorage/WildRush/Boss")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local dt = 1 / 60

-- couloirs : 6 centres de -35 a 35 (couloirs de 14 studs, decor v3)
check(
	"centres des couloirs",
	Boss.laneCenter(1, cfg) == -35 and Boss.laneCenter(6, cfg) == 35 and Boss.laneCenter(3, cfg) == -7
)

-- inactif avant FirstDistance
local s = Boss.newState(cfg, 42)
for _ = 1, 100 do
	Boss.step(s, cfg.Boss.FirstDistance - 1, dt, cfg)
end
check("inactif avant la distance", s.Phase == "idle")
check("pas de collision hors charge", not Boss.hit(s, 0, cfg))

-- cycle complet : Start, 8 x (Telegraph, Charge, WaveCleared), Defeated
local log = {}
local distance = cfg.Boss.FirstDistance
local guard = 0
local sawCharge = false
repeat
	for _, e in ipairs(Boss.step(s, distance, dt, cfg)) do
		table.insert(log, e.type)
		if e.type == "Charge" then
			sawCharge = true
			check("collision dans un couloir vise", Boss.hit(s, Boss.laneCenter(e.Lanes[1], cfg), cfg))
			local freeLane
			for i = 1, cfg.LaneCount do
				if not table.find(e.Lanes, i) then
					freeLane = i
					break
				end
			end
			check("pas de collision dans un couloir libre", not Boss.hit(s, Boss.laneCenter(freeLane, cfg), cfg))
		end
	end
	guard += 1
until s.Phase == "idle" and #log > 1 or guard > 20000
local counts = {}
for _, t in ipairs(log) do
	counts[t] = (counts[t] or 0) + 1
end
check("1 Start", counts.Start == 1)
check(
	"8 Telegraph / 8 Charge / 8 WaveCleared",
	counts.Telegraph == 8 and counts.Charge == 8 and counts.WaveCleared == 8
)
check("1 Defeated", counts.Defeated == 1 and s.Wins == 1)
check("la charge a ete vue", sawCharge)
check("prochain boss apres Interval", s.NextAt == distance + cfg.Boss.Interval)
local total = cfg.Boss.IntroTime
	+ cfg.Boss.Waves * (cfg.Boss.TelegraphTime + cfg.Boss.ChargeTime)
	+ (cfg.Boss.Waves - 1) * cfg.Boss.GapTime
check("duree totale coherente", math.abs(guard * dt - total) < 0.2)

-- determinisme
local function lanesFor(seed)
	local st = Boss.newState(cfg, seed)
	local out = {}
	for w = 1, 8 do
		table.insert(out, table.concat(Boss.pickLanes(st, w, cfg), ","))
	end
	return table.concat(out, "|")
end
check("meme graine, memes charges", lanesFor(7) == lanesFor(7))
check("graines differentes, charges differentes", lanesFor(7) ~= lanesFor(8))

-- jamais plus de MaxLanes ; toujours >= 2 couloirs libres ; couloirs distincts et valides
local okLanes = true
for seed = 1, 200 do
	local st = Boss.newState(cfg, seed)
	for w = 1, cfg.Boss.Waves do
		local lanes = Boss.pickLanes(st, w, cfg)
		local seen = {}
		for _, l in ipairs(lanes) do
			if seen[l] or l < 1 or l > cfg.LaneCount then
				okLanes = false
			end
			seen[l] = true
		end
		if cfg.LaneCount - #lanes < 2 then
			okLanes = false
		end
		for i = 1, cfg.LaneCount - 2 do
			if seen[i] and seen[i + 1] and seen[i + 2] then
				okLanes = false -- 3 couloirs consecutifs : interdit
			end
		end
	end
end
check("couloirs valides, >= 2 libres, sur 200 graines", okLanes)
check("difficulte croissante", Boss.laneCount(1, cfg) == 2 and Boss.laneCount(8, cfg) == 4)

-- ESQUIVE TOUJOURS POSSIBLE : depuis n'importe quelle position, avec la physique laterale reelle (Rules.stepLateral),
-- le joueur qui part vers le bord libre le plus proche au debut de l'annonce n'est jamais touche.
local function dodgeWorks(lanes, startX): boolean
	-- cible : la position libre la plus proche (le bord de la zone dangereuse + marge d'un demi-stud)
	local probe = { Phase = "charge", Lanes = lanes }
	local best, bestDist = startX, math.huge
	for cx = -cfg.FieldHalf, cfg.FieldHalf, 0.25 do
		if not Boss.hit(probe, cx, cfg) and math.abs(cx - startX) < bestDist then
			best, bestDist = cx, math.abs(cx - startX)
		end
	end
	best = best + (best > startX and 0.5 or -0.5)
	best = math.clamp(best, -cfg.FieldHalf, cfg.FieldHalf)
	local x, vel, t = startX, 0, 0
	local st = { Phase = "charge", Lanes = lanes }
	-- 1,4 s d'annonce + marge de reaction humaine de 0,35 s
	local reaction = 0.35
	while t < cfg.Boss.TelegraphTime do
		local dir = 0
		if t >= reaction then
			dir = best > x + 0.5 and 1 or (best < x - 0.5 and -1 or 0)
		end
		x, vel = Rules.stepLateral(x, vel, dir, dt, cfg)
		t += dt
	end
	return not Boss.hit(st, x, cfg)
end
local allDodge, tested = true, 0
for seed = 1, 120 do
	local st = Boss.newState(cfg, seed)
	for w = 1, cfg.Boss.Waves do
		local lanes = Boss.pickLanes(st, w, cfg)
		for startX = -27.5, 27.5, 2.5 do
			tested += 1
			if not dodgeWorks(lanes, startX) then
				allDodge = false
				print(
					("  non esquivable : seed %d vague %d x=%.1f lanes=%s"):format(
						seed,
						w,
						startX,
						table.concat(lanes, ",")
					)
				)
			end
		end
	end
end
check("esquive possible (" .. tested .. " cas, reaction 0,35 s)", allDodge)

-- arguments invalides
local c = Boss.newState(cfg, 1)
c.Phase, c.Lanes = "charge", { 1 }
check("x NaN : pas de collision", not Boss.hit(c, 0 / 0, cfg))
check("x non numerique : pas de collision", not Boss.hit(c, "a" :: any, cfg))
check("seed invalide toleree", Boss.newState(cfg, nil).Rng >= 0 and Boss.newState(cfg, -5).Rng >= 0)

print(string.format("boss : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
