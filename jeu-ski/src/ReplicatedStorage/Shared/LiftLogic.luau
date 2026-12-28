--!strict
-- LiftLogic : logique PURE des remontées (testée sous Lune). Aucune API Roblox.
-- Principe : mouvement déterministe en fonction du temps (t = Workspace:GetServerTimeNow()). Boucle de longueur 2L :
-- les porteurs montent sur [0, L] puis redescendent (voie de retour décalée) sur [L, 2L]. Aucune physique par siège.
-- Embarquement : le serveur réserve un siège dans le prochain porteur qui passe à la gare basse (arc 0) ; arrivée = boardT + L/vitesse.

export type Vec = { x: number, y: number, z: number }
export type Prepared = {
	lift: any,
	length: number, -- longueur de la voie montante (polyligne, arche comprise)
	carriers: number,
	spacing: number, -- pas réel entre porteurs (studs)
	loop: number, -- 2 * length
	speed: number,
	points: { Vec },
	cum: { number },
	dirX: number,
	dirZ: number, -- direction horizontale bas → haut (normalisée)
	rideTime: number,
}
export type Rider = { userId: number, key: string, carrier: number, seat: number, boardT: number, arrivalT: number }
export type State = {
	P: Prepared,
	t0: number,
	riders: { [number]: Rider },
	occupied: { [string]: { [number]: number } }, -- clé porteur+passage → siège → userId
	count: number,
}

local LiftLogic = {}

local TYPES = { gondola = true, chair = true, drag = true, carpet = true }
LiftLogic.RETURN_OFFSET = 8 -- décalage latéral de la voie de retour (studs, visuel)
LiftLogic.SEAT_SPREAD = 2.4 -- écart latéral entre sièges d'un même porteur

local SEGMENTS = 64

function LiftLogic.prepare(lift: any): Prepared
	local a, b = lift.bottom, lift.top
	local points: { Vec } = {}
	local cum: { number } = { 0 }
	for i = 0, SEGMENTS do
		local u = i / SEGMENTS
		points[i + 1] = {
			x = a.x + (b.x - a.x) * u,
			y = a.y + (b.y - a.y) * u + (lift.arch or 0) * 4 * u * (1 - u),
			z = a.z + (b.z - a.z) * u,
		}
		if i > 0 then
			local p, q = points[i], points[i + 1]
			cum[i + 1] = cum[i] + math.sqrt((q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 + (q.z - p.z) ^ 2)
		end
	end
	local length = cum[#cum]
	local loop = length * 2
	local rawSpacing = lift.speed * lift.interval
	local n = math.max(2, math.floor(loop / rawSpacing))
	local dx, dz = b.x - a.x, b.z - a.z
	local dl = math.sqrt(dx * dx + dz * dz)
	return {
		lift = lift,
		length = length,
		carriers = n,
		spacing = loop / n,
		loop = loop,
		speed = lift.speed,
		points = points,
		cum = cum,
		dirX = if dl > 0 then dx / dl else 0,
		dirZ = if dl > 0 then dz / dl else 1,
		rideTime = length / lift.speed,
	}
end

-- Point de la voie montante à l'abscisse a ∈ [0, L] (interpolé).
local function upPoint(P: Prepared, a: number): Vec
	local cum, pts = P.cum, P.points
	local ac = math.clamp(a, 0, P.length)
	local lo, hi = 1, #cum
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if cum[mid] <= ac then
			lo = mid
		else
			hi = mid
		end
	end
	local span = cum[hi] - cum[lo]
	local u = if span > 0 then (ac - cum[lo]) / span else 0
	local p, q = pts[lo], pts[hi]
	return { x = p.x + (q.x - p.x) * u, y = p.y + (q.y - p.y) * u, z = p.z + (q.z - p.z) * u }
end
LiftLogic.upPoint = upPoint

-- Arc d'un porteur dans la boucle [0, 2L) à l'instant t.
function LiftLogic.carrierArc(P: Prepared, k: number, t: number, t0: number): number
	local u = P.speed * (t - t0) + k * P.spacing
	return u % P.loop
end

-- Position d'un porteur (centre du porteur, sans décalage de siège) et sa voie.
function LiftLogic.carrierPosition(P: Prepared, k: number, t: number, t0: number): (Vec, string)
	local arc = LiftLogic.carrierArc(P, k, t, t0)
	if arc <= P.length then
		return upPoint(P, arc), "up"
	end
	local p = upPoint(P, P.loop - arc)
	local o = LiftLogic.RETURN_OFFSET
	-- droite = (-dirZ, dirX)
	return { x = p.x + -P.dirZ * o, y = p.y, z = p.z + P.dirX * o }, "down"
end

-- Position attendue d'un passager (porteur + décalage de siège) à l'instant t.
function LiftLogic.riderPosition(P: Prepared, rider: Rider, t: number): Vec
	local arc = math.clamp(P.speed * (t - rider.boardT), 0, P.length)
	local p = upPoint(P, arc)
	local seats = P.lift.seats
	local off = (rider.seat - (seats + 1) / 2) * LiftLogic.SEAT_SPREAD
	return { x = p.x + -P.dirZ * off, y = p.y + (P.lift.seatHeight or 0), z = p.z + P.dirX * off }
end

function LiftLogic.new(P: Prepared, t0: number): State
	return { P = P, t0 = t0, riders = {}, occupied = {}, count = 0 }
end

function LiftLogic.riderCount(state: State): number
	return state.count
end

function LiftLogic.capacity(P: Prepared): number
	-- passagers simultanément en trajet au maximum : porteurs sur la voie montante × sièges
	return math.floor(P.carriers / 2) * P.lift.seats
end

-- Réserve un siège dans le prochain porteur passant à la gare basse après t + boardLead (et avant t + maxWait).
function LiftLogic.board(state: State, t: number, userId: number): (Rider?, string?)
	local P = state.P
	if state.riders[userId] then
		return nil, "deja_en_trajet"
	end
	local lead = P.lift.boardLead or 1.5
	local maxWait = P.lift.maxWait or 60
	local tMin = t + lead
	local candidates: { { k: number, n: number, time: number } } = {}
	for k = 0, P.carriers - 1 do
		-- le porteur k passe à l'arc 0 quand speed*(T-t0) + k*spacing = n*loop
		local nFirst = math.ceil((P.speed * (tMin - state.t0) + k * P.spacing) / P.loop)
		for n = nFirst, nFirst + 1 do
			local time = state.t0 + (n * P.loop - k * P.spacing) / P.speed
			if time >= tMin and time <= t + maxWait then
				table.insert(candidates, { k = k, n = n, time = time })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.time < b.time
	end)
	for _, c in ipairs(candidates) do
		local key = c.k .. ":" .. c.n
		local occ = state.occupied[key]
		if not occ then
			occ = {}
			state.occupied[key] = occ
		end
		for seat = 1, P.lift.seats do
			if not occ[seat] then
				occ[seat] = userId
				local rider: Rider = {
					userId = userId,
					key = key,
					carrier = c.k,
					seat = seat,
					boardT = c.time,
					arrivalT = c.time + P.rideTime,
				}
				state.riders[userId] = rider
				state.count += 1
				return rider, nil
			end
		end
	end
	return nil, "complet"
end

local function remove(state: State, rider: Rider)
	local occ = state.occupied[rider.key]
	if occ then
		occ[rider.seat] = nil
		if next(occ) == nil then
			state.occupied[rider.key] = nil
		end
	end
	state.riders[rider.userId] = nil
	state.count -= 1
end

-- Libère le siège d'un joueur (déconnexion, éjection). Retourne true s'il était en trajet.
function LiftLogic.release(state: State, userId: number): boolean
	local r = state.riders[userId]
	if not r then
		return false
	end
	remove(state, r)
	return true
end

-- Retire et retourne les passagers arrivés en haut à l'instant t.
function LiftLogic.update(state: State, t: number): { Rider }
	local arrived: { Rider } = {}
	for _, r in pairs(state.riders) do
		if t >= r.arrivalT then
			table.insert(arrived, r)
		end
	end
	for _, r in ipairs(arrived) do
		remove(state, r)
	end
	table.sort(arrived, function(a, b)
		return a.userId < b.userId
	end)
	return arrived
end

-- Durée (secondes) de la fenêtre de déplacement à déclarer à AntiExploit : temps restant avant l'arrivée prévue + marge, bornée par `cap`
-- et jamais négative. Toujours finie et bornée, quel que soit `t` (horloge en avance/en retard).
function LiftLogic.movementWindow(rider: Rider, t: number, margin: number, cap: number): number
	if t ~= t then
		t = rider.boardT -- horloge invalide : fenêtre du trajet complet, jamais NaN
	end
	local remaining = rider.arrivalT - math.max(t, rider.boardT - 1)
	return math.clamp(remaining + margin, 0, cap)
end

-- Géométrie verticale : la ligne `bottom → top` (+ arche) est le CHEMIN DES PIEDS du passager (riderPosition = chemin + seatHeight, soit
-- seatHeight = 3,2 : racine du personnage 3,2 studs au-dessus des pieds) ; aux gares les pieds sont donc au niveau du quai.
-- Le câble passe au-dessus : hauteur du câble par rapport au chemin (0 = pas de câble, tapis roulant).
local CABLE_RISE = { gondola = 11.5, chair = 9.5, drag = 11, carpet = 0 }
function LiftLogic.cableRise(lift: any): number
	return CABLE_RISE[lift.type] or 0
end

-- Dégagement du terrain sous le chemin des pieds : cabines et sièges survolent le sol (dégagement du couloir), téléskis et tapis
-- suivent le sol (pieds à 0,2 stud de la neige, aucune arche).
function LiftLogic.groundClearance(lift: any, corridorClearance: number): number
	if lift.type == "drag" or lift.type == "carpet" then
		return 0.2
	end
	return corridorClearance
end

-- Annulation possible tant que le siège n'est pas parti (t < boardT) ; jamais en trajet.
function LiftLogic.canCancel(rider: Rider?, t: number): boolean
	return rider ~= nil and t == t and t < rider.boardT
end

-- Contrôle de désynchronisation : compteur de manquements avec DÉCROISSANCE (un bon échantillon retire 1, il ne remet pas à zéro) :
-- alterner mauvais/bons échantillons ne contourne pas l'éjection. Retourne (nouveau compteur, éjecter).
function LiftLogic.strikeUpdate(strikes: number, outOfTolerance: boolean, limit: number): (number, boolean)
	local s = if outOfTolerance then strikes + 1 else math.max(0, strikes - 1)
	return s, s >= limit
end

-- Boîte « sans glisse » (tag NoGlide) autour d'une gare (zone piétonne d'embarquement/débarquement) : 44 × 40 × 44 studs.
function LiftLogic.stationBox(lift: any, side: string): { cx: number, cy: number, cz: number, sx: number, sy: number, sz: number }
	local p = if side == "top" then lift.top else lift.bottom
	return { cx = p.x, cy = p.y + 15, cz = p.z, sx = 44, sy = 40, sz = 44 }
end

-- Débit théorique (passagers/heure).
function LiftLogic.throughput(lift: any): number
	return lift.seats * 3600 / lift.interval
end

-- Validation d'une définition de remontée. Retourne la liste d'erreurs.
function LiftLogic.validate(lift: any): { string }
	local errs: { string } = {}
	local function err(m: string)
		table.insert(errs, tostring(lift.id) .. " : " .. m)
	end
	if type(lift.id) ~= "string" or lift.id == "" then
		table.insert(errs, "id manquant")
		return errs
	end
	if not TYPES[lift.type] then
		err("type invalide : " .. tostring(lift.type))
	end
	if type(lift.nameKey) ~= "string" or type(lift.name) ~= "string" then
		err("name/nameKey requis")
	end
	local function finite(v: any): boolean
		return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
	end
	for _, k in ipairs({ "speed", "interval", "seats" }) do
		if not finite(lift[k]) or lift[k] <= 0 then
			err(k .. " doit être > 0")
		end
	end
	if #errs > 0 then
		return errs
	end
	if lift.seats ~= math.floor(lift.seats) or lift.seats > 8 then
		err("seats : entier 1..8")
	end
	for _, side in ipairs({ "bottom", "top" }) do
		local p = lift[side]
		if type(p) ~= "table" or not finite(p.x) or not finite(p.y) or not finite(p.z) then
			err(side .. " invalide")
			return errs
		end
	end
	if lift.top.y <= lift.bottom.y then
		err("top doit être plus haut que bottom")
	end
	if lift.bottom.x == lift.top.x and lift.bottom.z == lift.top.z then
		err("remontée verticale")
	end
	if not finite(lift.arch or 0) or (lift.arch or 0) < 0 or (lift.arch or 0) > 60 then
		err("arch hors [0, 60]")
	end
	local P = LiftLogic.prepare(lift)
	if P.rideTime < 8 or P.rideTime > 120 then
		err(("durée de trajet %.0f s hors [8, 120]"):format(P.rideTime))
	end
	if P.carriers < 2 then
		err("moins de 2 porteurs")
	end
	if P.spacing < 4 then
		err("porteurs trop rapprochés (< 4 studs)")
	end
	if type(lift.sector) ~= "string" then
		err("sector requis (débutant / intermediaire / expert / village / dev)")
	end
	if lift.license ~= nil and type(lift.license) ~= "string" then
		err("license doit être un identifiant de licence (Config/Progression.Licenses)")
	end
	if lift.anyLicense ~= nil then
		local okList = type(lift.anyLicense) == "table" and #lift.anyLicense > 0 and lift.license == nil
		for _, id in if okList then lift.anyLicense else {} do
			okList = okList and type(id) == "string"
		end
		if not okList then
			err("anyLicense doit être une liste non vide d'identifiants de licence, sans champ license")
		end
	end
	if lift.enabled ~= nil and type(lift.enabled) ~= "boolean" then
		err("enabled doit être un booléen")
	end
	return errs
end

return LiftLogic
