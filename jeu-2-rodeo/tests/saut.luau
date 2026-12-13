-- Tests Lune du SAUT (regle R6) : quand on saute, la monture s'arrete (plus de propulsion par l'ancienne animation, plus de
-- glissement) ; le cavalier garde sa vitesse horizontale d'avant-saut, DECROISSANTE (freinage progressif), dans une
-- direction coherente (vitesse laterale d'avant-saut conservee puis pilotee) ; le plongeon reste possible ; aucune poussee
-- vers l'avant parasite. Logique PURE (Flight) + controle textuel du serveur.
local fs = require("@lune/fs")
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")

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
local f = cfg.Flight
local animals = AnimalConfig.Animals

local function fly(speed, lat, ctx)
	local st = Flight.new({ X = 0, Z = 0, Y = 3, Speed = speed, LateralVel = lat, Distance = 0 }, cfg)
	local speeds, zs, xs = { st.Speed }, { st.Z }, { st.X }
	local n = 0
	while st.Phase == "air" and n < 600 do
		Flight.step(st, dt, ctx or { Dir = 0, Held = false, Specs = {}, Animals = animals }, cfg)
		table.insert(speeds, st.Speed)
		table.insert(zs, st.Z)
		table.insert(xs, st.X)
		n += 1
	end
	return st, speeds, zs, xs
end

-- 1. Vitesse d'avant-saut conservee puis decroissante (jamais d'acceleration)
do
	local st, speeds, zs = fly(40, 0)
	local mono, forward = true, true
	for i = 2, #speeds do
		mono = mono and speeds[i] <= speeds[i - 1] + 1e-9
		forward = forward and zs[i] <= zs[i - 1] + 1e-9 -- toujours vers l'avant (-Z), jamais de recul
	end
	check("depart du saut : vitesse = vitesse d'avant-saut (aucune poussee)", speeds[1] == 40)
	check("en l'air : la vitesse ne remonte jamais (aucune poussee parasite)", mono)
	-- retours v95 (R2) : AVANT « vitesse finale < 80 % » et « > 30 % » ; desormais decroissance jusqu'a 80 %, jamais sous 75 %
	check("en l'air : freinage progressif (vitesse finale < 100 % de l'initiale)", speeds[#speeds] < 40 - 1e-6)
	check("en l'air : freinage doux (vitesse finale >= 75 % de l'initiale)", speeds[#speeds] >= 40 * 0.75 - 1e-6)
	local floorOk = true
	for _, v in ipairs(speeds) do
		floorOk = floorOk and v >= 40 * f.AirMinFrac - 1e-6
	end
	check("R2 v95 : la vitesse en l'air ne tombe jamais sous 75 % de la vitesse d'avant-saut", floorOk)
	check("en l'air : toujours vers l'avant", forward)
	check("rate sans animal : issue missed", st.Result == "missed")
	-- distance reelle < distance a vitesse constante, et Flight.distance la predit
	local constant = 40 * (Flight.airTime(40, cfg) + f.Grace)
	check("distance de saut < distance a vitesse constante", -st.Z < constant)
	check(
		"Flight.distance = distance reelle de l'arc (a 2 % pres)",
		math.abs(Flight.distance(40, cfg) - -zs[math.floor(Flight.airTime(40, cfg) / dt) + 1]) < 0.02 * -st.Z + 1
	)
end

-- 2. Direction coherente : la vitesse laterale d'avant-saut est conservee (pas de cassure), puis pilotee
do
	local _, _, _, xs = fly(40, 10)
	check("vitesse laterale conservee au depart du saut", xs[2] - xs[1] > 0 and xs[2] - xs[1] <= 10 * dt + 1e-9)
	local st2 = Flight.new({ X = 0, Z = 0, Y = 3, Speed = 40, LateralVel = 500, Distance = 0 }, cfg)
	check("vitesse laterale bornee a AirSteer", math.abs(st2.LateralVel) <= f.AirSteer)
	local st3 = Flight.new({ X = 0, Z = 0, Y = 3, Speed = 40, LateralVel = 0 / 0, Distance = 0 }, cfg)
	check("vitesse laterale NaN : 0", st3.LateralVel == 0)
	-- commande opposee : la vitesse laterale s'inverse progressivement (pas de teleportation)
	local st4 = Flight.new({ X = 0, Z = 0, Y = 3, Speed = 40, LateralVel = f.AirSteer, Distance = 0 }, cfg)
	local maxStep = 0
	local prev = st4.X
	for _ = 1, 30 do
		Flight.step(st4, dt, { Dir = -1, Held = false, Specs = {}, Animals = animals }, cfg)
		maxStep = math.max(maxStep, math.abs(st4.X - prev))
		prev = st4.X
	end
	check("direction : inversion progressive", st4.LateralVel < 0 and maxStep <= f.AirSteer * dt + 1e-9)
end

-- 3. Plongeon vers un animal proche : toujours possible
do
	local target = { X = 2, Z = -14, Name = "Zebra" }
	local st = Flight.new({ X = 0, Z = 0, Y = 3, Speed = 40, LateralVel = 0, Distance = 0 }, cfg)
	local n = 0
	while st.Phase ~= "done" and n < 600 do
		Flight.step(st, dt, { Dir = 0, Held = true, Specs = { target }, Animals = animals, TargetY = 4 }, cfg)
		n += 1
	end
	check("plongeon vers un animal proche : capture", st.Result == "captured")
end

-- 4. Serveur : la monture s'arrete au saut (plus de course du fantome) et le saut part de la vitesse laterale
do
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("serveur : la monture quittee freine jusqu'a l'arret", server:find("MountStopDecel", 1, true) ~= nil)
	check(
		"serveur : monture quittee au repos (animation idle)",
		server:find('AnimalRig.setState, ghost, "idle"', 1, true) ~= nil
	)
	check("serveur : vitesse laterale d'avant-saut transmise", server:find("LateralVel = run.Vel", 1, true) ~= nil)
end

print(string.format("saut : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
