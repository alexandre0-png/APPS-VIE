--!nocheck
-- Aides des campagnes « compétitions » de l'émulateur (course, freestyle, bataille). Voir docs/EXECUTION-REELLE.md.
-- Rien ici n'agit à la place du serveur : les aides OBSERVENT (journaux de remotes reçues par le client, attributs, profil)
-- et PILOTENT un joueur comme un joueur le ferait (touches tenues lues par GlisseClient, marche à pied, remotes).
local Kit = require("../kit")
local roblox = require("@lune/roblox")
local E, I, P, M = Kit.E, Kit.I, Kit.P, Kit.M
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local C = {}

function C.key(pl): string
	return tostring(pl.userId)
end

----------------------------------------------------------------------------------------------------------------------
-- Journaux de remotes serveur → client
----------------------------------------------------------------------------------------------------------------------
-- Écoute plusieurs remotes chez un client : { [nom] = journal { { t, args } } }.
function C.listenAll(ctx, pl, names: { string })
	local logs = {}
	for _, name in names do
		logs[name] = ctx:listen(pl, name)
	end
	return logs
end

-- Première entrée (à partir de l'indice `from`) dont la charge utile (1er argument) satisfait pred. Retour : entrée, indice.
function C.find(log, pred, from: number?)
	for i = from or 1, #log do
		local e = log[i]
		if pred(e.args[1], e) then
			return e, i
		end
	end
	return nil, nil
end

function C.count(log, pred, from: number?): number
	local n = 0
	for i = from or 1, #log do
		if pred(log[i].args[1], log[i]) then
			n += 1
		end
	end
	return n
end

-- Attend (temps simulé) une entrée satisfaisant pred, à partir de l'indice `from`. Retour : entrée, indice (nil si délai dépassé).
function C.await(ctx, log, pred, maxSeconds: number, from: number?)
	local nextIdx = from or 1
	local found, foundIdx = nil, nil
	ctx:waitFor(function()
		while nextIdx <= #log do
			local e = log[nextIdx]
			if pred(e.args[1], e) then
				found, foundIdx = e, nextIdx
				return true
			end
			nextIdx += 1
		end
		return false
	end, maxSeconds)
	return found, foundIdx
end

-- Résumé lisible d'une charge utile (détail d'étape).
function C.show(v, depth: number?): string
	depth = depth or 0
	if type(v) ~= "table" then
		return tostring(v)
	end
	if depth > 2 then
		return "{…}"
	end
	local keys = {}
	for k in v do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local out = {}
	for _, k in keys do
		table.insert(out, tostring(k) .. "=" .. C.show(v[k], depth + 1))
	end
	return "{" .. table.concat(out, ", ") .. "}"
end

----------------------------------------------------------------------------------------------------------------------
-- Observation de l'état serveur
----------------------------------------------------------------------------------------------------------------------
function C.charAttr(ctx, pl, name: string)
	local char = ctx:character(pl)
	return char and I.GetAttribute(char, name)
end

-- Même attribut, vu par le client du joueur (réplication).
function C.clientCharAttr(ctx, pl, name: string)
	local char = ctx:character(pl)
	local seen = char and pl.client.map[char]
	return seen and I.GetAttribute(seen, name)
end

function C.wallet(ctx, pl)
	local ok, bal = ctx:onServer(function()
		local Economy = E.require(ctx.server, Kit.child(ctx.server.services.ServerScriptService, "Economy"))
		return Economy.getBalance(pl.sp)
	end)
	return if ok and type(bal) == "table" then bal else nil
end

function C.profile(ctx, pl, section: string?)
	local ok, data = ctx:onServer(function()
		local PlayerData = E.require(ctx.server, Kit.child(ctx.server.services.ServerScriptService, "PlayerData"))
		return PlayerData.get(pl.sp, section)
	end)
	return if ok then data else nil
end

-- Gain d'un portefeuille entre deux relevés : texte « xp +12, coins +30 » et total des gains.
function C.walletGain(before, after): (string, number)
	local parts, total = {}, 0
	if type(before) ~= "table" or type(after) ~= "table" then
		return "portefeuille illisible", 0
	end
	local keys = {}
	for k, v in after do
		if type(v) == "number" then
			table.insert(keys, k)
		end
	end
	table.sort(keys)
	for _, k in keys do
		local d = after[k] - (if type(before[k]) == "number" then before[k] else 0)
		if d ~= 0 then
			table.insert(parts, ("%s %+d"):format(k, d))
			if d > 0 then
				total += d
			end
		end
	end
	return if #parts > 0 then table.concat(parts, ", ") else "aucun changement", total
end

-- Module serveur de compétition (RaceService / SnowBattle) : lecture de stats() et du registre d'activité.
function C.raceService(ctx)
	return ctx:smod("ServerScriptService", "Competitions")
end

function C.activityOf(ctx, pl)
	local svc = C.raceService(ctx)
	return svc.activity():current(C.key(pl))
end

function C.serverCounts(ctx)
	local row = ctx:probe()
	return { instances = row.instances, conn = row.connLive, tasks = row.tasks, parts = row.parts }
end

-- Pièce d'un dossier côté client (Workspace du client), par chemin de noms.
function C.clientWs(pl, ...)
	return Kit.child(pl.peer.services.Workspace, ...)
end

function C.serverWs(ctx, ...)
	return Kit.child(ctx.server.services.Workspace, ...)
end

function C.partPos(part)
	return part and E.partCF(part).Position
end

----------------------------------------------------------------------------------------------------------------------
-- Déplacement
----------------------------------------------------------------------------------------------------------------------
-- Un pas de marche à pied vers (x, z) SANS avancer le temps (plusieurs joueurs marchent dans la même image). Le personnage est
-- posé sur le sol (raycast serveur). C'est la marche imposée de l'émulateur (pas de Humanoid:Move) : voir « Limites ».
function C.walkStep(ctx, pl, x: number, z: number, speed: number, dt: number): boolean
	local w = ctx.w
	local pos = ctx:pos(pl)
	if not pos then
		return false
	end
	local dx, dz = x - pos.X, z - pos.Z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist < 0.3 then
		return true
	end
	local stepLen = math.min(dist, speed * dt)
	local nx, nz = pos.X + dx / dist * stepLen, pos.Z + dz / dist * stepLen
	local char = ctx:character(pl)
	local gy = M.groundAt(w, nx, nz, pos.Y + 40, { char })
	local ny = if gy then gy + E.HIP else pos.Y
	M.setCharacterCFrame(w, pl.sp, CFrame.new(Vector3.new(nx, ny, nz), Vector3.new(nx + dx, ny, nz + dz)))
	local hum = I.FindFirstChildOfClass(char, "Humanoid")
	if hum then
		P(hum).MoveDirection = Vector3.new(dx / dist, 0, dz / dist)
	end
	return dist - stepLen < 0.3
end

-- Plusieurs joueurs marchent EN MÊME TEMPS vers leur cible { pl, x, z }. Retour : vrai si tous sont arrivés.
function C.walkAll(ctx, moves, speed: number?, maxSeconds: number?): boolean
	local w = ctx.w
	local deadline = w.now + (maxSeconds or 30)
	while w.now < deadline do
		local all = true
		for _, mv in moves do
			if not mv.pl.left and not C.walkStep(ctx, mv.pl, mv.x, mv.z, speed or 16, w.dt) then
				all = false
			end
		end
		if all then
			return true
		end
		ctx:run(w.dt)
	end
	return false
end

function C.releaseKeys(ctx, pl)
	for _, k in { "W", "A", "D", "S", "Space", "LeftShift", "F" } do
		ctx:key(pl, k, false)
	end
end

-- Pilote de glisse : tient « avancer » et corrige le cap par les touches gauche / droite pour suivre l'axe d'une piste
-- (TrackKit) avec un décalage latéral voulu. Aucune position n'est imposée : c'est GlisseClient qui déplace le personnage.
--   opts.lateral(s) -> décalage latéral visé à l'abscisse s (défaut 0) ; opts.lookahead (studs, défaut 20) ;
--   opts.assist : marche à pied quand la glisse ne fait pas avancer (aire de départ sans glisse) — défaut vrai.
function C.newPilot(pl, TrackKit, prep, opts)
	opts = opts or {}
	return {
		pl = pl,
		kit = TrackKit,
		prep = prep,
		lateral = opts.lateral,
		lookahead = opts.lookahead or 20,
		assist = opts.assist ~= false,
		brakeAbove = opts.brakeAbove, -- studs/s : au-delà, la touche « frein » est tenue (coureur volontairement lent)
		last = nil,
		slowFor = 0,
		s = nil,
		lat = nil,
		speed = 0,
		maxSpeed = 0,
		walked = 0,
		glided = 0,
	}
end

-- Met à jour les touches d'un pilote pour la période dt qui vient. À appeler avant ctx:run(dt).
function C.pilotUpdate(ctx, pilot, dt: number)
	local pl = pilot.pl
	if pl.left or pilot.stopped then
		return
	end
	local pos = ctx:pos(pl)
	if not pos then
		return
	end
	local proj = pilot.kit.project(pilot.prep, pos.X, pos.Z)
	pilot.s, pilot.lat = proj.s, proj.lateral
	local vx, vz, speed = 0, 0, 0
	if pilot.last then
		vx, vz = (pos.X - pilot.last.X) / dt, (pos.Z - pilot.last.Z) / dt
		speed = math.sqrt(vx * vx + vz * vz)
		if not pilot.walkedLast then
			pilot.glided += speed * dt
		end
	end
	pilot.last = pos
	pilot.speed = speed
	pilot.maxSpeed = math.max(pilot.maxSpeed, speed)
	-- un joueur regarde plus loin quand il va vite : à distance fixe (30 studs = 0,3 s à 90 studs/s), le pilote zigzaguait et ratait les tremplins
	local targetS = proj.s + math.max(pilot.lookahead, speed * 0.6)
	local lat = if pilot.lateral then pilot.lateral(targetS, proj.s) else 0
	local tp = pilot.kit.worldPoint(pilot.prep, targetS, lat)
	local tx, tz = tp.x - pos.X, tp.z - pos.Z
	local tl = math.max(math.sqrt(tx * tx + tz * tz), 1e-3)
	tx, tz = tx / tl, tz / tl
	local dx, dz = proj.tx, proj.tz
	if speed > 2 then
		dx, dz = vx / speed, vz / speed
	end
	local angle = math.atan2(dx * tz - dz * tx, dx * tx + dz * tz) -- > 0 : la cible est à droite du cap
	local braking = pilot.brakeAbove ~= nil and speed > pilot.brakeAbove
	ctx:key(pl, "W", not braking)
	ctx:key(pl, "D", angle > 0.05)
	ctx:key(pl, "A", angle < -0.05)
	ctx:key(pl, "S", braking)
	-- à pied (aire de départ sans glisse, verrou levé) : la glisse n'avance pas → quelques pas vers la cible
	pilot.walkedLast = false
	local locked = C.charAttr(ctx, pl, "RaceLocked") == true
	if speed < 1.5 and not locked then
		pilot.slowFor += dt
	else
		pilot.slowFor = 0
	end
	if pilot.assist and pilot.slowFor > 0.6 and not locked then
		C.walkStep(ctx, pl, tp.x, tp.z, 14, dt)
		pilot.walked += 14 * dt
		pilot.walkedLast = true
		pilot.last = ctx:pos(pl)
	end
end

function C.pilotStop(ctx, pilot)
	pilot.stopped = true
	C.releaseKeys(ctx, pilot.pl)
end

-- Fait tourner des pilotes jusqu'à ce que cond() soit vrai (ou le délai). period : pas de commande (s).
function C.pilotRun(ctx, pilots, cond, maxSeconds: number, each, period: number?)
	local w = ctx.w
	period = period or 0.1
	local deadline = w.now + maxSeconds
	while w.now < deadline do
		if cond() then
			return true
		end
		for _, p in pilots do
			C.pilotUpdate(ctx, p, period)
		end
		if each then
			each()
		end
		ctx:run(period)
	end
	return cond()
end

-- Écart vertical du joueur au sol (studs, pieds) : sert à vérifier qu'il n'est ni sous le sol ni en l'air.
function C.groundGap(ctx, pl): number?
	local p = ctx:pos(pl)
	if not p then
		return nil
	end
	local h = M.groundAt(ctx.w, p.X, p.Z, p.Y + 6, { ctx:character(pl) })
	return if h then (p.Y - E.HIP) - h else nil
end

----------------------------------------------------------------------------------------------------------------------
-- Snowpark : pilotage des figures par les touches (sauts chargés, vrille en boucle fermée, saisie, appel avant un rail)
----------------------------------------------------------------------------------------------------------------------
-- Lacet du corps (rad) lu sur la HumanoidRootPart côté serveur (même convention que le jeu : atan2(-look.X, -look.Z)).
function C.bodyYaw(ctx, pl): number?
	local char = ctx:character(pl)
	local hrp = char and I.FindFirstChild(char, "HumanoidRootPart")
	if not hrp then
		return nil
	end
	local look = E.partCF(hrp).LookVector
	return math.atan2(-look.X, -look.Z)
end

local function wrapAngle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- Retourne la fonction `each` à passer à C.pilotRun. Par pilote, champs lus : spinAt = { [id de tremplin] = tours },
-- grabAt = { [id de tremplin] = true } (saisie tenue en l'air), grinds = { [id de rail ou boîte] = true } (appel avant la pièce),
-- jumps = { [id de tremplin] = true } (ollie chargé sur la lèvre). diag[pl] reçoit hauteur max, pas en l'air, vrilles tentées.
--   Tout passe par les touches : Espace tenu (charge) puis relâché = ollie ; en l'air, « figure » + virage = vrille ; F = saisie.
function C.parkEach(ctx, def, pilots, diag, airHeight: number)
	local grinds = (def.park and def.park.grind) or {}
	return function()
		for _, p in pilots do
			local pl = p.pl
			if pl.left or p.stopped or not p.s then
				continue
			end
			local d = diag[pl]
			if not d then
				d = { maxGap = 0, airTicks = 0, spins = 0, hops = 0, calls = {} }
				diag[pl] = d
			end
			local gap = C.groundGap(ctx, pl) or 0
			local air = gap > math.min(airHeight, 0.7)
			d.maxGap = math.max(d.maxGap, gap)
			local speed = math.max(p.speed or 0, 8)
			local yaw = C.bodyYaw(ctx, pl)
			-- quel tremplin vient d'être quitté ? (de la lèvre à la fin de la réception)
			local onJump = nil
			for _, f in def.features or {} do
				if f.kind == "tabletop" and p.s > f.s + f.rampLength - 2 and p.s < f.s + f.rampLength + f.tableLength + f.landingLength + 10 then
					onJump = f
				end
			end
			-- appel : touche tenue pendant la charge puis relâchée au point voulu (lèvre d'un tremplin, avant une pièce de grind)
			local jump = false
			for _, f in def.features or {} do
				if f.kind == "tabletop" and p.jumps and p.jumps[f.id] then
					local lip = f.s + f.rampLength
					if p.s > lip - speed * 0.5 and p.s < lip - speed * 0.04 and math.abs(p.lat or 99) < (f.halfWidth or 10) then
						jump = true
					end
				end
			end
			for _, g in grinds do
				if p.grinds and p.grinds[g.id] then
					-- ollie chargé ~0,3 s : retombée sur le dessus de la pièce ~0,33 s après l'appel
					local call = g.s - g.length / 2 + (p.grindInset or 2) - speed * 0.33
					if p.s > call - speed * 0.3 and p.s < call and math.abs((p.lat or 99) - g.lateral) < 4 then
						jump = true
						if not p._hop then
							d.hops += 1
							table.insert(d.calls, ("%s écart %.1f à %.0f studs/s"):format(g.id, (p.lat or 99) - g.lateral, speed))
						end
					end
				end
			end
			p._hop = jump
			ctx:key(pl, "Space", jump)
			if air and not jump then
				d.airTicks += 1
				if not p._air then
					p._air = { yaw = yaw, turned = 0, jump = onJump }
					if onJump and p.spinAt and p.spinAt[onJump.id] then
						d.spins += 1
					end
				end
				local st = p._air
				if yaw and st.yaw then
					st.turned += wrapAngle(yaw - st.yaw) -- signé : les oscillations du corps ne comptent pas comme de la rotation
					st.yaw = yaw
				end
				local turns = st.jump and p.spinAt and p.spinAt[st.jump.id]
				local spinning = turns ~= nil and math.abs(st.turned) < turns * 2 * math.pi - (p.spinStop or 0.4)
				ctx:key(pl, "LeftShift", spinning)
				ctx:key(pl, "F", st.jump ~= nil and p.grabAt ~= nil and p.grabAt[st.jump.id] == true)
				ctx:key(pl, "W", false)
				ctx:key(pl, "S", false)
				if spinning then
					ctx:key(pl, "D", true)
					ctx:key(pl, "A", false)
				else
					-- hors vrille : le corps est réaligné sur la trajectoire (réception droite)
					local turn = 0
					if yaw and p._vdir and not p.noAlign then
						turn = wrapAngle(p._vdir - yaw) -- > 0 : la trajectoire est à gauche du corps (lacet croissant)
					end
					ctx:key(pl, "A", turn > 0.12)
					ctx:key(pl, "D", turn < -0.12)
				end
			elseif not air then
				p._air = nil
				ctx:key(pl, "LeftShift", false)
				ctx:key(pl, "F", false)
				-- direction de déplacement au sol (sert à la réception suivante)
				if p._prevPos then
					local pos = ctx:pos(pl)
					local vx, vz = pos.X - p._prevPos.X, pos.Z - p._prevPos.Z
					if vx * vx + vz * vz > 0.05 then
						p._vdir = math.atan2(-vx, -vz)
					end
				end
			end
			p._prevPos = ctx:pos(pl)
		end
	end
end

C.Vector3 = Vector3
C.CFrame = CFrame
return C
