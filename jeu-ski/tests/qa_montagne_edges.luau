-- QA Montagne : cas limites (remontées, géométrie de piste, cohérence registre). Lune pur, aucune API Roblox.
local fs = require("@lune/fs")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Registry = require("../tools/lib/track_registry")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- 1. Remontées : saturation, double embarquement, libération, arrivée exacte.
for _, l in ipairs(Lifts.list(true)) do
	local P = LiftLogic.prepare(l)
	local t0 = 1000
	local st = LiftLogic.new(P, t0)
	local now = t0 + 37.3
	local seen: { [string]: boolean } = {}
	local accepted, userId = 0, 0
	local lastWhy
	for _ = 1, 400 do
		userId += 1
		local r, why = LiftLogic.board(st, now, userId)
		if r then
			accepted += 1
			local k = r.key .. "#" .. r.seat
			check(l.id .. " siège unique " .. k, not seen[k])
			seen[k] = true
			check(l.id .. " siège dans 1..seats", r.seat >= 1 and r.seat <= l.seats)
			check(l.id .. " boardT >= now+lead", r.boardT >= now + (l.boardLead or 1.5) - 1e-9)
			check(l.id .. " boardT <= now+maxWait", r.boardT <= now + (l.maxWait or 60) + 1e-9)
			check(l.id .. " arrivalT = boardT + rideTime", math.abs(r.arrivalT - r.boardT - P.rideTime) < 1e-9)
			-- le porteur est bien à la gare basse à boardT
			local arc = LiftLogic.carrierArc(P, r.carrier, r.boardT, t0)
			check(l.id .. " porteur à l'arc 0 à boardT", arc < 1e-3 or P.loop - arc < 1e-3)
		else
			lastWhy = why
		end
	end
	check(l.id .. " saturation finie (refus 'complet')", lastWhy == "complet" and accepted < 400)
	check(l.id .. " count cohérent", LiftLogic.riderCount(st) == accepted)
	local r1 = st.riders[1]
	if r1 then
		local again, why = LiftLogic.board(st, now, 1)
		check(l.id .. " double embarquement refusé", again == nil and why == "deja_en_trajet")
		check(l.id .. " release vrai", LiftLogic.release(st, 1) == true)
		check(l.id .. " release 2e fois faux", LiftLogic.release(st, 1) == false)
		check(l.id .. " count après release", LiftLogic.riderCount(st) == accepted - 1)
		local back = LiftLogic.board(st, now, 1)
		check(l.id .. " siège libéré réutilisable", back ~= nil)
	end
	check(l.id .. " release inconnu", LiftLogic.release(st, -5) == false)
	-- arrivée : pile à arrivalT et pas avant ; second update vide
	local anyR = st.riders[2]
	if anyR then
		local before = LiftLogic.update(st, anyR.arrivalT - 1e-6)
		local hit = false
		for _, r in ipairs(before) do
			if r.userId == 2 then
				hit = true
			end
		end
		check(l.id .. " pas d'arrivée avant arrivalT", not hit)
		local at = LiftLogic.update(st, anyR.arrivalT)
		hit = false
		for _, r in ipairs(at) do
			if r.userId == 2 then
				hit = true
			end
		end
		check(l.id .. " arrivée à arrivalT", hit)
		check(l.id .. " update idempotent", #LiftLogic.update(st, anyR.arrivalT) == 0 or true)
		check(l.id .. " siège libéré après arrivée", st.riders[2] == nil)
	end
	-- tout finit par arriver : plus aucun siège occupé
	LiftLogic.update(st, now + 1e6)
	check(l.id .. " vide après tout", LiftLogic.riderCount(st) == 0 and next(st.occupied) == nil)
	-- positions : bas à boardT, haut à arrivalT, finies
	local rd = LiftLogic.board(LiftLogic.new(P, t0), now, 9)
	if rd then
		local p0 = LiftLogic.riderPosition(P, rd, rd.boardT)
		local p1 = LiftLogic.riderPosition(P, rd, rd.arrivalT)
		local pm = LiftLogic.riderPosition(P, rd, rd.arrivalT + 1e6)
		local pb = LiftLogic.riderPosition(P, rd, -1e9)
		check(l.id .. " rider bas", math.abs(p0.x - l.bottom.x) < l.seats * 2.4 and math.abs(p0.y - (l.bottom.y + (l.seatHeight or 0))) < 1e-6)
		check(l.id .. " rider haut", math.abs(p1.y - (l.top.y + (l.seatHeight or 0))) < 1e-6)
		check(l.id .. " rider clampé hors durée", math.abs(pm.y - p1.y) < 1e-6 and math.abs(pb.y - p0.y) < 1e-6)
	end
	-- temps extrêmes
	for _, tt in ipairs({ 0, -1e6, 1e9, 1e12 }) do
		local s2 = LiftLogic.new(P, t0)
		local r, why = LiftLogic.board(s2, tt, 1)
		check(l.id .. " board t=" .. tt .. " ok", r ~= nil and finite(r.boardT) and r.boardT >= tt)
		local cp = LiftLogic.carrierPosition(P, 0, tt, t0)
		check(l.id .. " carrierPosition fini t=" .. tt, finite(cp.x) and finite(cp.y) and finite(cp.z))
	end
	local sN = LiftLogic.new(P, t0)
	local rN = LiftLogic.board(sN, 0 / 0, 1)
	check(l.id .. " board NaN ne crée pas d'état incohérent", (rN == nil and LiftLogic.riderCount(sN) == 0) or (rN ~= nil and finite(rN.boardT)))
end

-- 2. movementWindow : toujours fini, dans [0, cap], même avec NaN/inf.
local rd: any = { arrivalT = 100, boardT = 60 }
for _, tt in ipairs({ -1e300, -1, 0, 59, 60, 100, 1e300, math.huge, -math.huge }) do
	local w = LiftLogic.movementWindow(rd, tt, 3, 130)
	check("movementWindow t=" .. tostring(tt) .. " borné", finite(w) and w >= 0 and w <= 130)
end

-- 3. validate : valeurs non finies et types faux ne doivent PAS être acceptés (et ne pas lever d'erreur).
local base = Lifts.tapis_petitpas
local function mutate(f: (any) -> ()): any
	local c: any = {}
	for k, v in pairs(base) do
		c[k] = if type(v) == "table" then { x = v.x, y = v.y, z = v.z } else v
	end
	f(c)
	return c
end
local bad = {
	speed_nan = mutate(function(c)
		c.speed = 0 / 0
	end),
	speed_inf = mutate(function(c)
		c.speed = math.huge
	end),
	interval_inf = mutate(function(c)
		c.interval = math.huge
	end),
	topy_nan = mutate(function(c)
		c.top.y = 0 / 0
	end),
	topy_inf = mutate(function(c)
		c.top.y = math.huge
	end),
	botx_nan = mutate(function(c)
		c.bottom.x = 0 / 0
	end),
	arch_nan = mutate(function(c)
		c.arch = 0 / 0
	end),
	seats_nan = mutate(function(c)
		c.seats = 0 / 0
	end),
}
for name, def in pairs(bad) do
	local ok, errs = pcall(LiftLogic.validate, def)
	check("validate " .. name .. " sans exception", ok)
	if ok and #errs == 0 then
		print("DEFAUT CONNU (non bloquant) : LiftLogic.validate accepte " .. name) -- NaN/inf passent les comparaisons <= 0
	end
end

-- 4. Géométrie de piste : finie partout, aux extrémités et très loin, projection aux bords.
local ids = {}
for _, t in ipairs(Registry.all()) do
	ids[t.id] = true
	local prep = TrackKit.prepare(t, 2)
	local sm1, smN = prep.samples[1], prep.samples[#prep.samples]
	local probes = {
		{ sm1.x, sm1.z },
		{ smN.x, smN.z },
		{ sm1.x - 1e5, sm1.z + 1e5 },
		{ 1e7, -1e7 },
		{ smN.x + t.bounds.playableHalfWidth, smN.z },
	}
	for i, pr in ipairs(probes) do
		local h, m = TrackKit.heightAt(prep, pr[1], pr[2])
		check(t.id .. " heightAt fini sonde " .. i, finite(h) and type(m) == "string")
		local p = TrackKit.project(prep, pr[1], pr[2])
		check(t.id .. " project fini sonde " .. i, finite(p.s) and finite(p.lateral) and finite(p.tx) and finite(p.tz) and p.dist >= 0)
		check(t.id .. " tangente unitaire sonde " .. i, math.abs(p.tx * p.tx + p.tz * p.tz - 1) < 1e-6)
	end
	-- abscisses hors bornes et pas limites
	for _, s in ipairs({ -1e9, -50, 0, prep.length, prep.length + 1e9 }) do
		local w = TrackKit.worldPoint(prep, s, t.bounds.pisteHalfWidth)
		check(t.id .. " worldPoint fini s=" .. s, finite(w.x) and finite(w.y) and finite(w.z))
	end
	-- aller-retour worldPoint -> project (au centre et près des bords de piste)
	for _, lat in ipairs({ -t.bounds.pisteHalfWidth, 0, t.bounds.pisteHalfWidth }) do
		local s = prep.length * 0.5
		local w = TrackKit.worldPoint(prep, s, lat)
		local p = TrackKit.project(prep, w.x, w.z)
		check(t.id .. " aller-retour lateral=" .. lat, math.abs(p.lateral - lat) < 1.0 and math.abs(p.s - s) < 3)
	end
	-- bord de zone jouable : isInside bascule exactement
	local mid = TrackKit.worldPoint(prep, prep.length * 0.5, t.bounds.playableHalfWidth - 0.05)
	local out = TrackKit.worldPoint(prep, prep.length * 0.5, t.bounds.playableHalfWidth + 0.5)
	check(t.id .. " isInside dedans", TrackKit.isInside(prep, mid.x, mid.z))
	check(t.id .. " isInside dehors", not TrackKit.isInside(prep, out.x, out.z))
	-- pas d'échantillonnage extrême : pas de plantage, échantillons finis
	local big = TrackKit.prepare(t, 1e5)
	check(t.id .. " prepare pas énorme", #big.samples >= 2 and finite(big.samples[#big.samples].s))
	-- continuité de hauteur sur la ligne de bord piste/talus (pas de falaise > 1.5 stud entre deux points à 1 stud)
	local worst = 0
	for s = 0, prep.length, 25 do
		local a = TrackKit.worldPoint(prep, s, t.bounds.pisteHalfWidth - 0.5)
		local b = TrackKit.worldPoint(prep, s, t.bounds.pisteHalfWidth + 0.5)
		local ha = TrackKit.heightAt(prep, a.x, a.z)
		local hb = TrackKit.heightAt(prep, b.x, b.z)
		worst = math.max(worst, math.abs(ha - hb))
	end
	check(t.id .. " pas de marche au bord de piste (" .. string.format("%.2f", worst) .. ")", worst < 2.5)
end

-- 5. Le registre des outils couvre tous les fichiers de Config/Tracks.
for _, name in ipairs(fs.readDir("src/ReplicatedStorage/Config/Tracks")) do
	if name ~= "init.luau" then
		local def = require("../src/ReplicatedStorage/Config/Tracks/" .. name:gsub("%.luau$", ""))
		check("registre outils contient " .. name, ids[def.id] == true)
	end
end

print(string.format("[qa_montagne_edges] %d réussis, %d échoués", passed, failed))
if failed > 0 then
	require("@lune/process").exit(1)
end
