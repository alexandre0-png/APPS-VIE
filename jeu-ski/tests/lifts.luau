-- Tests Lune de LiftLogic : validation des définitions, mouvement continu, embarquement/débarquement, déconnexion en trajet, quota.
local process = require("@lune/process")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function copy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = copy(v)
	end
	return c
end

-- 1. Toutes les définitions sont valides ; identifiants cohérents avec les clés ; seules les remontées sûres sont ouvertes.
local all = Lifts.list(true)
check("8 remontées de plan + 1 de test", #all == 9)
for _, l in ipairs(all) do
	local errs = LiftLogic.validate(l)
	for _, e in ipairs(errs) do
		print("  erreur : " .. e)
	end
	check(l.id .. " valide", #errs == 0)
end
for _, l in ipairs(all) do
	if not l.devOnly then
		-- Ouvertes : seulement celles dont le secteur est construit et validé (Prairie : téléski des Écureuils).
		local built = l.id == "teleski_ecureuils" or l.id == "tapis_petitpas" or l.id == "tapis_flocon" or l.id == "telecabine_village" or l.id == "telesiege_melezes" or l.id == "telesiege_park"
		check(l.id .. (if built then " ouverte (secteur Prairie construit)" else " fermée tant que son secteur n'est pas validé"), (l.enabled == true) == built)
	end
end
check("build joueur : aucune remontée de test", #Lifts.list(false) == 8)

-- 2. Géométrie : le trajet du plan (durées) reste dans les bornes, le débit est raisonnable.
local gondola = LiftLogic.prepare(Lifts.get("telecabine_village") :: any)
check("télécabine ≈ 78 s", math.abs(gondola.rideTime - 78) < 8)
check("porteurs uniformément espacés", math.abs(gondola.spacing * gondola.carriers - gondola.loop) < 1e-6)
check("débit télécabine ≈ 2880/h", math.abs(LiftLogic.throughput(Lifts.get("telecabine_village")) - 2880) < 1)

-- 3. Mouvement continu et déterministe : les porteurs avancent à la vitesse exacte, la position est périodique.
local drag = Lifts.get("teleski_ecureuils") :: any
local P = LiftLogic.prepare(drag)
local a0 = LiftLogic.carrierArc(P, 0, 100, 0)
local a1 = LiftLogic.carrierArc(P, 0, 101, 0)
check("vitesse exacte", math.abs(((a1 - a0) % P.loop) - P.speed) < 1e-6)
local pa = LiftLogic.carrierPosition(P, 3, 55.5, 0)
local pb = LiftLogic.carrierPosition(P, 3, 55.5 + P.loop / P.speed, 0)
check("position périodique", math.abs(pa.x - pb.x) + math.abs(pa.y - pb.y) + math.abs(pa.z - pb.z) < 1e-6)
local _, lane = LiftLogic.carrierPosition(P, 0, 0, 0)
check("arc 0 = gare basse, voie montante", lane == "up")
local bot = LiftLogic.upPoint(P, 0)
check("arc 0 à la gare basse", math.abs(bot.x - drag.bottom.x) < 1e-6 and math.abs(bot.z - drag.bottom.z) < 1e-6)
local top = LiftLogic.upPoint(P, P.length)
check("arc L à la gare haute", math.abs(top.x - drag.top.x) < 1e-6 and math.abs(top.y - drag.top.y) < 1e-6)
local midGondola = LiftLogic.upPoint(gondola, gondola.length / 2)
local gl = Lifts.get("telecabine_village") :: any
check("arche (télécabine) : la ligne dépasse la corde au milieu", midGondola.y > (gl.bottom.y + gl.top.y) / 2 + 2)
local midDrag = LiftLogic.upPoint(P, P.length / 2)
check("téléski : aucune arche, le passager suit le sol", math.abs(midDrag.y - (drag.bottom.y + drag.top.y) / 2) < 1)

-- 4. Embarquement : siège réservé dans le prochain porteur, arrivée = embarquement + durée.
local st = LiftLogic.new(P, 0)
local r1 = LiftLogic.board(st, 10, 1) :: any
check("embarquement accepté", r1 ~= nil)
check("embarquement après le délai de montée", r1.boardT >= 10 + (drag.boardLead or 1.5))
check("embarquement dans la fenêtre d'attente", r1.boardT <= 10 + (drag.maxWait or 60))
check("arrivée = embarquement + durée de trajet", math.abs(r1.arrivalT - r1.boardT - P.rideTime) < 1e-9)
local atBoard = LiftLogic.riderPosition(P, r1, r1.boardT)
check("passager à la gare basse au départ", math.abs(atBoard.x - drag.bottom.x) < 1e-6)
local atEnd = LiftLogic.riderPosition(P, r1, r1.arrivalT)
check("passager à la gare haute à l'arrivée (pieds au niveau du quai)", math.abs(atEnd.x - drag.top.x) < 1e-6 and math.abs(atEnd.y - (drag.top.y + drag.seatHeight)) < 1e-6)
-- le porteur réservé est bien à la gare basse à l'instant d'embarquement
local cp = LiftLogic.carrierPosition(P, r1.carrier, r1.boardT, 0)
check("le porteur réservé passe à la gare basse", math.abs(cp.x - drag.bottom.x) < 1e-3 and math.abs(cp.z - drag.bottom.z) < 1e-3)
check("double embarquement refusé", select(2, LiftLogic.board(st, 10, 1)) == "deja_en_trajet")
check("comptage = 1", LiftLogic.riderCount(st) == 1)

-- 5. Débarquement : personne n'arrive avant l'heure, tout le monde arrive après, siège libéré.
check("pas d'arrivée prématurée", #LiftLogic.update(st, r1.arrivalT - 0.01) == 0)
local arrived = LiftLogic.update(st, r1.arrivalT + 0.01)
check("arrivée en haut", #arrived == 1 and arrived[1].userId == 1)
check("comptage = 0 après arrivée", LiftLogic.riderCount(st) == 0)
check("pas de double arrivée", #LiftLogic.update(st, r1.arrivalT + 5) == 0)

-- 6. Déconnexion en trajet : libération immédiate, siège réutilisable, aucun état résiduel.
local g = LiftLogic.prepare(Lifts.get("telecabine_village") :: any)
local st2 = LiftLogic.new(g, 0)
local seatsUsed = {}
for uid = 1, 8 do
	local r = LiftLogic.board(st2, 5, uid) :: any
	check("8 premiers passagers dans un même porteur ou suivants", r ~= nil)
	seatsUsed[uid] = r
end
local first = seatsUsed[1]
local sameCarrier = 0
for _, r in pairs(seatsUsed) do
	if r.key == first.key then
		sameCarrier += 1
	end
end
check("remplissage du premier porteur d'abord (8 sièges)", sameCarrier == 8)
check(
	"sièges distincts",
	(function()
		local seen = {}
		for _, r in pairs(seatsUsed) do
			if r.key == first.key then
				if seen[r.seat] then
					return false
				end
				seen[r.seat] = true
			end
		end
		return true
	end)()
)
local nineth = LiftLogic.board(st2, 5, 9) :: any
check("le 9e passager va dans le porteur suivant", nineth ~= nil and nineth.key ~= first.key)
check("libération à la déconnexion", LiftLogic.release(st2, 3) == true)
check("libération idempotente", LiftLogic.release(st2, 3) == false)
local again = LiftLogic.board(st2, 5, 10) :: any
check("le siège libéré est réattribué", again ~= nil and again.key == first.key and again.seat == seatsUsed[3].seat)
check("comptage cohérent", LiftLogic.riderCount(st2) == 9)
for uid = 1, 10 do
	LiftLogic.release(st2, uid)
end
check("plus aucun état résiduel", LiftLogic.riderCount(st2) == 0 and next(st2.occupied) == nil and next(st2.riders) == nil)

-- 7. Quota : au-delà de ce que la fenêtre d'attente permet, refus propre (pas d'état corrompu).
local carpet = Lifts.get("tapis_petitpas") :: any
local PC = LiftLogic.prepare(carpet)
local st3 = LiftLogic.new(PC, 0)
local accepted, refused = 0, 0
for uid = 1, 500 do
	local r, why = LiftLogic.board(st3, 0, uid)
	if r then
		accepted += 1
	else
		refused += 1
		check("raison de refus connue", why == "complet")
	end
end
check("quota atteint avant 500 (refus)", refused > 0)
check("comptage = acceptés", LiftLogic.riderCount(st3) == accepted)
check("jamais plus que (porteurs × sièges × 2 passages)", accepted <= PC.carriers * carpet.seats * 2)
local freed = 0
for uid = 1, 500 do
	if LiftLogic.release(st3, uid) then
		freed += 1
	end
end
check("tout est libérable", freed == accepted and LiftLogic.riderCount(st3) == 0 and next(st3.occupied) == nil)

-- 8. Passagers simultanés sur 20 minutes simulées : jamais deux passagers sur le même siège/porteur/passage.
local st4 = LiftLogic.new(P, 0)
local clash = false
local uid = 0
local active: { [number]: any } = {}
for t = 0, 1200, 2 do
	for _, r in ipairs(LiftLogic.update(st4, t)) do
		active[r.userId] = nil
	end
	for _ = 1, 2 do
		uid += 1
		local r = LiftLogic.board(st4, t, uid)
		if r then
			for _, o in pairs(active) do
				if o.key == r.key and o.seat == r.seat then
					clash = true
				end
			end
			active[uid] = r
		end
	end
end
check("aucun siège attribué deux fois", not clash)

-- 8b. Gares piétonnes : zone NoGlide autour des deux gares de chaque remontée.
for _, l in ipairs(all) do
	for _, side in ipairs({ "bottom", "top" }) do
		local b = LiftLogic.stationBox(l, side)
		local p = l[side]
		check(l.id .. " " .. side .. " : gare dans la zone NoGlide", math.abs(p.x - b.cx) <= b.sx / 2 and p.y >= b.cy - b.sy / 2 and p.y <= b.cy + b.sy / 2 and math.abs(p.z - b.cz) <= b.sz / 2)
		-- la sortie (exitDistance 14) reste dans la zone
		local P0 = LiftLogic.prepare(l)
		local ex = p.x + (if side == "top" then P0.dirX * 14 else -P0.dirX * 8)
		local ez = p.z + (if side == "top" then P0.dirZ * 14 else -P0.dirZ * 8)
		check(l.id .. " " .. side .. " : point de sortie dans la zone", math.abs(ex - b.cx) <= b.sx / 2 and math.abs(ez - b.cz) <= b.sz / 2)
	end
end

-- 9. Le validateur rejette les défauts.
local function mut(f: (any) -> ()): number
	local l = copy(Lifts.get("telesiege_melezes"))
	f(l)
	return #LiftLogic.validate(l)
end
check("rejette type inconnu", mut(function(l)
	l.type = "fusée"
end) > 0)
check("rejette vitesse nulle", mut(function(l)
	l.speed = 0
end) > 0)
check("rejette remontée qui descend", mut(function(l)
	l.top.y = l.bottom.y - 10
end) > 0)
check("rejette trajet trop long", mut(function(l)
	l.speed = 2
end) > 0)
check("rejette trop de sièges", mut(function(l)
	l.seats = 20
end) > 0)
check("rejette arche excessive", mut(function(l)
	l.arch = 200
end) > 0)
check("rejette secteur manquant", mut(function(l)
	l.sector = nil
end) > 0)

print(("lifts : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
