-- Tests Lune : stabilite de la camera de course (retour Studio v80 : « la camera ne fait que trembler »).
-- Simulation PURE, sans Roblox : serveur a 60 Hz, replication des pieces ancrees a ~20 Hz avec gigue (latence variable,
-- paquets en retard, doublons), images client a dt irregulier, 10 s de course. On compare :
--   AVANT  = chaine v80 (copie figee ci-dessous) : RideSmooth a pente sur 2 points + racine ecrite APRES les rotations
--            cosmetiques (balancement de galop, tremblement de colere sin(Phase * 23)) + CameraRig.step d'origine
--            (suivi du 1er ordre et anticipation par DIFFERENCE FINIE de la cible) ;
--   APRES  = chaine actuelle : RideSmooth (pente des moindres carres, garde d'arret) -> RideFX.Focus (pose lissee, sans
--            cosmetique) -> CameraRig.step / CameraStabilizer (filtre critiquement amorti exact, anticipation relissee).
-- Mesures sur le point vise : RMS de l'ecart haute frequence (ecart a une moyenne glissante centree de 0,4 s), acceleration
-- et jerk maximaux (differences finies sur les dates reelles des images), depassement apres un changement de couloir.
-- NON couvert : le rendu reel dans Studio (ordre exact du moteur, vraie replication, ressenti sur telephone).
local process = require("@lune/process")
local RideSmooth = require("../src/ReplicatedStorage/WildRush/RideSmooth")
local CameraStabilizer = require("../src/ReplicatedStorage/WildRush/CameraStabilizer")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- CHAINE AVANT (v80, copie figee pour comparaison) ---------------------------------------------------------------------

local Legacy = {}
do
	local SNAP, MAXGAP, MAXEXT, SETTLE, FOLLOW, LEAD, EPS = 40, 0.3, 0.12, 0.1, 22, 0.04, 0.02
	local function dist(ax, ay, az, bx, by, bz)
		local dx, dy, dz = ax - bx, ay - by, az - bz
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end
	function Legacy.smoothNew()
		return { Has = false }
	end
	function Legacy.observe(s, x, y, z, now)
		if not s.Has then
			s.Has = true
			s.Sx, s.Sy, s.Sz, s.St = x, y, z, now
			s.Vx, s.Vy, s.Vz = 0, 0, 0
			s.Dx, s.Dy, s.Dz = x, y, z
			s.Wx, s.Wy, s.Wz = x, y, z
			return
		end
		if dist(x, y, z, s.Wx, s.Wy, s.Wz) <= EPS or dist(x, y, z, s.Sx, s.Sy, s.Sz) <= EPS then
			return
		end
		local dt = now - s.St
		if dist(x, y, z, s.Sx, s.Sy, s.Sz) > SNAP then
			s.Vx, s.Vy, s.Vz = 0, 0, 0
			s.Dx, s.Dy, s.Dz = x, y, z
		elseif dt >= 0.01 and dt <= MAXGAP then
			s.Vx = 0.5 * s.Vx + 0.5 * (x - s.Sx) / dt
			s.Vy = 0.5 * s.Vy + 0.5 * (y - s.Sy) / dt
			s.Vz = 0.5 * s.Vz + 0.5 * (z - s.Sz) / dt
		else
			s.Vx, s.Vy, s.Vz = 0, 0, 0
		end
		s.Sx, s.Sy, s.Sz, s.St = x, y, z, now
	end
	function Legacy.sample(s, now, dt)
		local e = math.max(now - s.St, 0)
		local ext = math.min(e + LEAD, MAXEXT)
		local fade = 1
		if e > MAXEXT then
			fade = math.max(0, 1 - (e - MAXEXT) / SETTLE)
		end
		local k = 1 - math.exp(-math.max(dt, 0) * FOLLOW)
		s.Dx += (s.Sx + s.Vx * ext * fade - s.Dx) * k
		s.Dy += (s.Sy + s.Vy * ext * fade - s.Dy) * k
		s.Dz += (s.Sz + s.Vz * ext * fade - s.Dz) * k
		s.Wx, s.Wy, s.Wz = s.Dx, s.Dy, s.Dz
		return s.Dx, s.Dy, s.Dz
	end
	function Legacy.mark(s, x, y, z)
		s.Wx, s.Wy, s.Wz = x, y, z
	end
	-- CameraRig.step v80 : suivi du 1er ordre (11 / 3.5), vitesse = difference finie lissee, anticipation 0,22 s / 0,12 s
	local function alpha(rate, dt)
		return 1 - math.exp(-rate * dt)
	end
	function Legacy.camNew()
		return { Focus = nil, Last = nil, Vx = 0, Vz = 0 }
	end
	function Legacy.camStep(state, tx, ty, tz, dt)
		dt = math.clamp(dt, 0, 0.1)
		if state.Focus == nil then
			state.Focus = { x = tx, y = ty, z = tz }
			state.Last = { x = tx, y = ty, z = tz }
		elseif dt > 0 then
			local dx, dz = tx - state.Last.x, tz - state.Last.z
			local a = alpha(8, dt)
			state.Vx += (dx / dt - state.Vx) * a
			state.Vz += (dz / dt - state.Vz) * a
			state.Last = { x = tx, y = ty, z = tz }
			local f = state.Focus
			f.x += (tx - f.x) * alpha(11, dt)
			f.z += (tz - f.z) * alpha(11, dt)
			f.y += (ty - f.y) * alpha(3.5, dt)
		end
		local f = state.Focus
		local lead = math.clamp(-state.Vz * 0.22, 0, 14)
		local side = math.clamp(state.Vx * 0.12, -3.5, 3.5)
		return { x = f.x + side, y = f.y, z = f.z - lead }
	end
end

-- SIMULATION ------------------------------------------------------------------------------------------------------------

local SPEED = 45 -- studs/s
local SEAT = 5.5 -- hauteur de la racine au-dessus du sol (bras de levier des rotations cosmetiques)
local rngState = 1
local function rnd()
	rngState = (rngState * 1103515245 + 12345) % 2147483648
	return rngState / 2147483648
end

-- position laterale serveur : couloir 0 -> 6 studs en 0,4 s, tenu 0,6 s, retour (si lanes) ; sinon tout droit
local function laneX(t, lanes)
	if not lanes then
		return 0
	end
	local lt = t % 3
	if lt > 1 and lt < 1.4 then
		return 6 * (lt - 1) / 0.4
	elseif lt >= 1.4 and lt < 2 then
		return 6
	elseif lt >= 2 and lt < 2.4 then
		return 6 - 6 * (lt - 2) / 0.4
	end
	return 0
end

-- paquets repliques : 1 image serveur sur 3, latence 80-120 ms, 8 % en retard (+60 ms, l'ordre est conserve), 5 % de doublons
local function makePackets(seed, lanes)
	rngState = seed
	local packets, lastArrive, srvT, frame = {}, 0, 0, 0
	while srvT < 11 do
		srvT += 1 / 60
		frame += 1
		if frame % 3 == 0 then
			local dist = SPEED * srvT
			local x, y, z = laneX(srvT, lanes), SEAT + math.abs(math.sin(dist * 0.22)) * 0.35, -dist
			local lat = 0.08 + rnd() * 0.04
			if rnd() < 0.08 then
				lat += 0.06
			end
			local arrive = math.max(lastArrive, srvT + lat)
			lastArrive = arrive
			table.insert(packets, { arrive, x, y, z })
			if rnd() < 0.05 then
				table.insert(packets, { arrive + 0.01, x, y, z })
			end
		end
	end
	return packets
end

-- mode "avant" | "apres" ; anger : tremblement de colere v80 actif (jauge haute)
local function run(mode, opts)
	local packets = makePackets(opts.seed or 4242, opts.lanes)
	rngState = (opts.seed or 4242) + 99
	local rig = CameraRig.rig(390, 844)
	local smooth = mode == "avant" and Legacy.smoothNew() or RideSmooth.new()
	local camLegacy = Legacy.camNew()
	local camState = CameraRig.newState()
	local t, pi, phase = 0, 1, 0
	local engine = nil -- valeur que le moteur montre (dernier paquet arrive, ou ce que le client a ecrit)
	local out = {}
	while t < 10.6 do
		local dt = (1 / 60) * (0.7 + rnd() * 0.6)
		if rnd() < 0.03 then
			dt = 1 / 30 -- image lente
		end
		t += dt
		local pkt = nil
		while packets[pi] and packets[pi][1] <= t do
			pkt = packets[pi]
			pi += 1
		end
		if pkt then
			engine = { pkt[2], pkt[3], pkt[4] }
		end
		if engine then
			local look
			if mode == "avant" then
				Legacy.observe(smooth, engine[1], engine[2], engine[3], t)
				local sx, sy, sz = Legacy.sample(smooth, t, dt)
				-- rotations cosmetiques v80 (RideAnim) appliquees au bras de levier de la selle, puis camera sur la racine ecrite
				phase += dt * (5 + 9 * 0.8)
				local pitch = math.sin(phase * 2) * 0.05 * 0.8
				local roll = math.sin(phase) * 0.06 * 0.8 + (opts.anger and math.sin(phase * 23) * 0.05 or 0)
				local h = SEAT - 1
				local wx = sx - h * math.sin(roll)
				local wy = sy - SEAT + h * math.cos(roll) * math.cos(pitch)
				local wz = sz + h * math.cos(roll) * math.sin(pitch)
				Legacy.mark(smooth, wx, wy, wz)
				engine = { wx, wy, wz }
				look = Legacy.camStep(camLegacy, wx, wy, wz, dt)
			else
				RideSmooth.observe(smooth, engine[1], engine[2], engine[3], t)
				local sx, sy, sz = RideSmooth.sample(smooth, t, dt)
				-- le cavalier est ecrit avec ses rotations cosmetiques, mais la camera suit la pose lissee (RideFX.Focus)
				RideSmooth.mark(smooth, sx + 0.2, sy, sz)
				engine = { sx + 0.2, sy, sz }
				local pose = CameraRig.step(camState, { x = sx, y = sy, z = sz }, dt, rig)
				look = { x = pose.Look.x, y = pose.Look.y, z = pose.Look.z + rig.Ahead }
			end
			if t > 1 then
				table.insert(out, { t = t, x = look.x, y = look.y, z = look.z + SPEED * t })
			end
		end
	end
	return out
end

local function metrics(out)
	local hf, n, amax, jmax, over = 0, 0, 0, 0, -math.huge
	for i = 1, #out do
		over = math.max(over, out[i].x - 6)
		if out[i].t > 1.25 and out[i].t < 10.35 then
			local sx, sz, c = 0, 0, 0
			for j = math.max(1, i - 40), math.min(#out, i + 40) do
				if math.abs(out[j].t - out[i].t) <= 0.2 then
					sx += out[j].x
					sz += out[j].z
					c += 1
				end
			end
			local ex, ez = out[i].x - sx / c, out[i].z - sz / c
			hf += ex * ex + ez * ez
			n += 1
		end
	end
	for i = 4, #out do
		for _, f in ipairs({ "x", "z" }) do
			local function vel(k)
				return (out[k][f] - out[k - 1][f]) / (out[k].t - out[k - 1].t)
			end
			local a1 = (vel(i) - vel(i - 1)) / (out[i].t - out[i - 1].t)
			local a0 = (vel(i - 1) - vel(i - 2)) / (out[i - 1].t - out[i - 2].t)
			amax = math.max(amax, math.abs(a1))
			jmax = math.max(jmax, math.abs((a1 - a0) / (out[i].t - out[i - 1].t)))
		end
	end
	return { Hf = math.sqrt(hf / math.max(n, 1)), Acc = amax, Jerk = jmax, Over = over }
end

local function fmt(name, m)
	return string.format(
		"  %-28s HF rms %.3f stud | acc max %8.0f | jerk max %10.0f | depassement %.3f",
		name,
		m.Hf,
		m.Acc,
		m.Jerk,
		m.Over
	)
end

-- 1. LIGNE DROITE, 20 Hz AVEC GIGUE : avant / apres ------------------------------------------------------------------------
local HF_MAX, ACC_MAX, JERK_MAX = 0.25, 400, 20000 -- seuils APRES (studs, studs/s^2, studs/s^3, point vise)
do
	local worstAfter = { Hf = 0, Acc = 0, Jerk = 0 }
	local worstRatio = math.huge
	for _, seed in ipairs({ 4242, 1234, 98765 }) do
		local before = metrics(run("avant", { seed = seed }))
		local beforeAngry = metrics(run("avant", { seed = seed, anger = true }))
		local after = metrics(run("apres", { seed = seed }))
		print(string.format("ligne droite, graine %d :", seed))
		print(fmt("avant (v80)", before))
		print(fmt("avant (v80, colere haute)", beforeAngry))
		print(fmt("apres", after))
		worstAfter.Hf = math.max(worstAfter.Hf, after.Hf)
		worstAfter.Acc = math.max(worstAfter.Acc, after.Acc)
		worstAfter.Jerk = math.max(worstAfter.Jerk, after.Jerk)
		worstRatio = math.min(worstRatio, before.Hf / after.Hf)
		check("avant : le tremblement est bien reproduit (HF > 0,8 stud)", before.Hf > 0.8 and beforeAngry.Hf > 0.8)
		check("apres : jerk au moins 20 fois plus faible qu'avant", after.Jerk * 20 < before.Jerk)
		check("apres : acceleration au moins 10 fois plus faible qu'avant", after.Acc * 10 < before.Acc)
	end
	check("apres : RMS haute frequence < " .. HF_MAX .. " stud (3 graines)", worstAfter.Hf < HF_MAX)
	check("apres : acceleration max < " .. ACC_MAX .. " studs/s2", worstAfter.Acc < ACC_MAX)
	check("apres : jerk max < " .. JERK_MAX .. " studs/s3", worstAfter.Jerk < JERK_MAX)
	check("apres : tremblement divise par au moins 4 (RMS HF)", worstRatio > 4)
end

-- 2. CHANGEMENTS DE COULOIR : aucun depassement, aucune oscillation ----------------------------------------------------------
do
	local before = metrics(run("avant", { lanes = true }))
	local after = metrics(run("apres", { lanes = true }))
	print("changements de couloir (0 -> 6 studs en 0,4 s) :")
	print(fmt("avant (v80)", before))
	print(fmt("apres", after))
	check("couloir : depassement avant v80 visible (> 1 stud)", before.Over > 1)
	check("couloir : aucun depassement apres (< 0,05 stud)", after.Over < 0.05)
	check("couloir : RMS HF apres < avant / 3", after.Hf * 3 < before.Hf)
end

-- 3. FILTRE CRITIQUE : exact, independant du dt, sans depassement ni oscillation ---------------------------------------------
do
	local function settle(hz, seconds)
		local s = CameraStabilizer.new()
		CameraStabilizer.step(s, 0, 0, 0, 1 / hz)
		local look, mono, prev = nil, true, -1
		for _ = 1, math.floor(hz * seconds + 0.5) do
			look = CameraStabilizer.step(s, 10, 0, 0, 1 / hz)
			if look.x < prev - 1e-12 or look.x > 10 + 1e-9 then
				mono = false
			end
			prev = look.x
		end
		return look.x, mono
	end
	local x30, m30 = settle(30, 0.5)
	local x144, m144 = settle(144, 0.5)
	local x60, m60 = settle(60, 0.5)
	check(
		"filtre : meme position a 30, 60 et 144 Hz (solution exacte)",
		math.abs(x30 - x144) < 1e-6 and math.abs(x60 - x144) < 1e-6
	)
	check("filtre : approche monotone, jamais au-dela de la cible", m30 and m60 and m144)
	-- dt irregulier : meme resultat que des pas reguliers vers une cible fixe
	local s = CameraStabilizer.new()
	CameraStabilizer.step(s, 0, 0, 0, 0.01)
	local acc, xs = 0, nil
	rngState = 7
	while acc < 0.5 - 1e-9 do
		local dt = math.min(0.004 + rnd() * 0.03, 0.5 - acc)
		acc += dt
		xs = CameraStabilizer.step(s, 10, 0, 0, dt).x
	end
	check("filtre : dt irregulier = meme position (constante de temps fixe)", math.abs(xs - x144) < 1e-6)
	-- robustesse : NaN, dt nul, teleportation
	local r = CameraStabilizer.new()
	CameraStabilizer.step(r, 0, 4, 0, 1 / 60)
	local l1 = CameraStabilizer.step(r, 0 / 0, 4, 1 / 0, 0)
	check("filtre : entrees invalides sans NaN", l1.x == l1.x and l1.z == l1.z)
	local l2 = CameraStabilizer.step(r, 0, 4, -9000, 1 / 60)
	check("filtre : teleportation = recalage immediat", l2.z == -9000)
end

-- 4. SECOUSSE VOLONTAIRE (colere pleine) : courte, douce, amortie, puis exactement zero ----------------------------------------
do
	local s = CameraStabilizer.new()
	local ox0, oy0 = CameraStabilizer.shakeOffset(s, 1 / 60)
	check("sans secousse : decalage nul (aucun tremblement permanent)", ox0 == 0 and oy0 == 0)
	CameraStabilizer.shake(s, 0.3, 0.5)
	local peak, t, lastNonZero, early, late = 0, 0, 0, 0, 0
	for _ = 1, 120 do
		local ox, oy = CameraStabilizer.shakeOffset(s, 1 / 60)
		t += 1 / 60
		local a = math.sqrt(ox * ox + oy * oy)
		peak = math.max(peak, a)
		if a > 0 then
			lastNonZero = t
		end
		if t < 0.15 then
			early = math.max(early, a)
		elseif t > 0.3 then
			late = math.max(late, a)
		end
	end
	check("secousse : amplitude douce (<= 0,35 stud)", peak > 0.05 and peak <= 0.35)
	check("secousse : courte (finie en <= 0,5 s)", lastNonZero <= 0.5 + 1e-6)
	check("secousse : amortie (fin 3 fois plus faible que le debut)", late * 3 < early)
	local ox1, oy1 = CameraStabilizer.shakeOffset(s, 1 / 60)
	check("apres la secousse : decalage exactement nul", ox1 == 0 and oy1 == 0)
end

-- 5. DECALAGE MONTURE / RACINE : un paquet decale d'une image ne fait pas sauter la monture -----------------------------------
do
	local o = RideSmooth.newOffset()
	for _ = 1, 10 do
		RideSmooth.offset(o, 0, -5.5, 0, 1 / 60)
	end
	local _, y1, z1 = RideSmooth.offset(o, 0, -5.5, 1.5, 1 / 60) -- monture arrivee une image avant la racine
	local _, y2, z2 = RideSmooth.offset(o, 0, -5.5, 0, 1 / 60)
	check("decalage : mesure aberrante d'une image rejetee (mediane)", math.abs(z1) < 1e-9 and math.abs(z2) < 1e-9)
	check("decalage : hauteur de selle conservee", math.abs(y1 + 5.5) < 1e-9 and math.abs(y2 + 5.5) < 1e-9)
	local _, _, zt = RideSmooth.offset(o, 0, -5.5, 500, 1 / 60)
	_, _, zt = RideSmooth.offset(o, 0, -5.5, 500, 1 / 60)
	check("decalage : changement durable > SnapDist = recalage", zt == 500)
	local xn = RideSmooth.offset(o, 0 / 0, 0, 0, 1 / 60)
	check("decalage : NaN ignore", xn == xn)
end

print(string.format("camerastab : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
