--!strict
-- VillageKit : hauteur du terrain du village et validation de l'implantation. Module PUR (testé sous Lune).
local VillageKit = {}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Distance extérieure signée au rectangle du plateau (0 dedans).
local function outside(v: any, x: number, z: number): number
	local dx = math.max(math.abs(x - v.center.x) - v.halfSize.x, 0)
	local dz = math.max(math.abs(z - v.center.z) - v.halfSize.z, 0)
	return math.sqrt(dx * dx + dz * dz)
end
VillageKit.outside = outside

function VillageKit.heightAt(v: any, x: number, z: number): (number, string)
	local over = outside(v, x, z)
	local h = v.center.y
	if over > 0 then
		local b = v.basin
		h += b.ridgeHeight * smooth(over / b.ramp) + math.min(over, 200) * b.slope
	end
	return h, "Snow" -- la roche apparaît sur les pentes raides (TerrainPlan.shade), pas par zone
end

-- Boîte « sans glisse » (tag NoGlide) couvrant tout le plateau du village + 10 studs, de 10 sous le sol à 70 au-dessus.
function VillageKit.noGlideBox(v: any): { cx: number, cy: number, cz: number, sx: number, sy: number, sz: number }
	return { cx = v.center.x, cy = v.center.y + 30, cz = v.center.z, sx = v.halfSize.x * 2 + 20, sy = 80, sz = v.halfSize.z * 2 + 20 }
end

function VillageKit.worldPos(v: any, dx: number, dz: number): { x: number, z: number }
	return { x = v.center.x + dx, z = v.center.z + dz }
end

-- Demi-emprise axe-aligné d'un rectangle (sizeX, sizeZ) tourné de yaw degrés.
local function halfExtent(sx: number, sz: number, yawDeg: number): (number, number)
	local r = math.rad(yawDeg)
	local c, s = math.abs(math.cos(r)), math.abs(math.sin(r))
	return (sx * c + sz * s) / 2, (sx * s + sz * c) / 2
end

function VillageKit.footprint(b: any): (number, number, number, number)
	local hx, hz = halfExtent(b.size[1], b.size[3], b.yaw or 0)
	return b.dx - hx, b.dx + hx, b.dz - hz, b.dz + hz
end

local function overlap(a: { number }, b: { number }, gap: number): boolean
	return a[1] < b[2] + gap and a[2] > b[1] - gap and a[3] < b[4] + gap and a[4] > b[3] - gap
end

-- ===== Monde vivant : rues, lacets, chemins, accessoires (pur, déterministe) =====

local function streetById(v: any, id: string): any?
	for _, st in ipairs(v.streets or {}) do
		if st.id == id then
			return st
		end
	end
	return nil
end
VillageKit.street = streetById

-- Rectangle {x0, x1, z0, z1} d'une rue.
function VillageKit.streetRect(st: any): { number }
	local w = st.width / 2
	if st.axis == "x" then
		return { st.a, st.b, st.at - w, st.at + w }
	end
	return { st.at - w, st.at + w, st.a, st.b }
end

-- Point de l'axe de la rue le plus proche de (x, z).
local function nearestOnStreet(st: any, x: number, z: number): (number, number)
	if st.axis == "x" then
		return math.clamp(x, st.a, st.b), st.at
	end
	return st.at, math.clamp(z, st.a, st.b)
end

local function plazaRect(v: any): { number }
	local p = v.plaza
	return { p.dx - p.sizeX / 2, p.dx + p.sizeX / 2, p.dz - p.sizeZ / 2, p.dz + p.sizeZ / 2 }
end
VillageKit.plazaRect = plazaRect

function VillageKit.plazaContains(v: any, x: number, z: number): boolean
	local r = plazaRect(v)
	return x >= r[1] and x <= r[2] and z >= r[3] and z <= r[4]
end

function VillageKit.onStreet(v: any, x: number, z: number): boolean
	for _, st in ipairs(v.streets or {}) do
		local r = VillageKit.streetRect(st)
		if x >= r[1] and x <= r[2] and z >= r[3] and z <= r[4] then
			return true
		end
	end
	return false
end

-- Lacet (degrés, quart de tour) pour que la façade (+Z local) regarde (tx, tz) depuis (x, z).
function VillageKit.faceYaw(x: number, z: number, tx: number, tz: number): number
	local deg = math.deg(math.atan2(tx - x, tz - z))
	local q = math.floor(deg / 90 + 0.5) * 90
	if q > 180 then
		q -= 360
	elseif q <= -180 then
		q += 360
	end
	if q == -180 then
		q = 180
	end
	return q
end

local HUB_KIND = "hub"

-- Bâtiments résolus : existants puis `extra`, avec kind/yaw calculés (faces → lacet vers la rue ou la place).
function VillageKit.layout(v: any): { any }
	local out = {}
	for _, b in ipairs(v.buildings) do
		local r = table.clone(b)
		r.kind = b.kind or (if b.hub then HUB_KIND else "chalet")
		r.yaw = b.yaw or 0
		table.insert(out, r)
	end
	for _, b in ipairs(v.extra or {}) do
		local r = table.clone(b)
		if b.yaw == nil and b.faces then
			local tx, tz
			if b.faces == "plaza" then
				local pr = plazaRect(v)
				tx, tz = math.clamp(b.dx, pr[1], pr[2]), math.clamp(b.dz, pr[3], pr[4])
			else
				local st = streetById(v, b.faces)
				if st then
					tx, tz = nearestOnStreet(st, b.dx, b.dz)
				end
			end
			r.yaw = if tx and tz then VillageKit.faceYaw(b.dx, b.dz, tx, tz) else 0
		else
			r.yaw = b.yaw or 0
		end
		table.insert(out, r)
	end
	return out
end

-- Chemin déneigé de la porte à la rue ciblée : { cx, cz, lenX, lenZ } (rectangle axe-aligné) ou nil (pas de chemin).
function VillageKit.path(v: any, b: any, width: number): { cx: number, cz: number, sx: number, sz: number }?
	if b.path == false or not b.faces then
		return nil
	end
	local tx, tz, half
	if b.faces == "plaza" then
		local pr = plazaRect(v)
		tx, tz = math.clamp(b.dx, pr[1], pr[2]), math.clamp(b.dz, pr[3], pr[4])
		half = 0
	else
		local st = streetById(v, b.faces)
		if not st then
			return nil
		end
		tx, tz = nearestOnStreet(st, b.dx, b.dz)
		half = st.width / 2
	end
	local r = math.rad(b.yaw)
	local fx, fz = math.round(math.sin(r)), math.round(math.cos(r))
	local depth = b.size[3]
	local along = (tx - b.dx) * fx + (tz - b.dz) * fz -- distance centre → axe de la rue le long de la façade
	local len = along - depth / 2 - half
	if len < 1 or len > 60 then
		return nil
	end
	local sx = if fx ~= 0 then len else width
	local sz = if fz ~= 0 then len else width
	local door = depth / 2 + len / 2
	return { cx = b.dx + fx * door, cz = b.dz + fz * door, sx = sx, sz = sz }
end

local function rng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function inRect(r: { number }, x: number, z: number, m: number): boolean
	return x > r[1] - m and x < r[2] + m and z > r[3] - m and z < r[4] + m
end

-- Accessoires du village, déterministes (graine du village) : lampadaires le long des rues, bancs, fontaine, bûches, bonshommes
-- de neige, râteliers, bannières, dameuses, voitures. Aucun accessoire dans un bâtiment, la place (hors mobilier prévu) ou une rue (hors lampes).
-- Retour : liste de { kind, x, z, yaw } (offsets du centre).
function VillageKit.props(v: any, life: any): { { kind: string, x: number, z: number, yaw: number } }
	local out = {}
	local blds = VillageKit.layout(v)
	local rects = {}
	for _, b in ipairs(blds) do
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		table.insert(rects, { x0, x1, z0, z1 })
	end
	local gs = v.gondolaStation
	table.insert(rects, { gs.dx - gs.sizeX / 2, gs.dx + gs.sizeX / 2, gs.dz - gs.sizeZ / 2, gs.dz + gs.sizeZ / 2 })
	for _, f in ipairs(v.flats or {}) do
		table.insert(rects, { f.dx - f.size[1] / 2, f.dx + f.size[1] / 2, f.dz - f.size[3] / 2, f.dz + f.size[3] / 2 })
	end
	local streets = {}
	for _, st in ipairs(v.streets or {}) do
		table.insert(streets, VillageKit.streetRect(st))
	end
	local function inBuilding(x: number, z: number, m: number): boolean
		for _, r in ipairs(rects) do
			if inRect(r, x, z, m) then
				return true
			end
		end
		return false
	end
	local function inStreet(x: number, z: number): boolean
		for _, r in ipairs(streets) do
			if inRect(r, x, z, 0) then
				return true
			end
		end
		return false
	end
	local pr = plazaRect(v)
	local cap = life.Village.maxProps
	local function add(kind: string, x: number, z: number, yaw: number)
		if #out < cap then
			table.insert(out, { kind = kind, x = x, z = z, yaw = yaw })
		end
	end

	-- Fontaine au centre de la place (l'apparition est à dz = spawn.dz).
	local pcx, pcz = (pr[1] + pr[2]) / 2, (pr[3] + pr[4]) / 2 - 14
	add("fountain", pcx, pcz, 0)
	-- Bancs autour de la fontaine, tournés vers elle ; bannières aux coins de la place.
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + math.pi / 6
		local x, z = pcx + math.cos(a) * 24, pcz + math.sin(a) * 24
		if x > pr[1] + 4 and x < pr[2] - 4 and z > pr[3] + 4 and z < pr[4] - 4 then
			add("bench", x, z, VillageKit.faceYaw(x, z, pcx, pcz))
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			add("banner", (pr[1] + pr[2]) / 2 + sx * (pr[2] - pr[1]) / 2 * 0.9, (pr[3] + pr[4]) / 2 + sz * (pr[4] - pr[3]) / 2 * 0.9, 0)
		end
	end
	-- Lampadaires : de part et d'autre de chaque rue, en quinconce, sans entrer dans un bâtiment.
	local lamps = 0
	for _, st in ipairs(v.streets or {}) do
		local n = math.floor((st.b - st.a) / life.Village.lampSpacing)
		for i = 0, n do
			local t = st.a + 8 + i * life.Village.lampSpacing
			if t <= st.b - 4 then
				local side = if i % 2 == 0 then 1 else -1
				local off = side * (st.width / 2 + 2.5)
				local x = if st.axis == "x" then t else st.at + off
				local z = if st.axis == "x" then st.at + off else t
				if lamps < life.Village.maxLamps and not inBuilding(x, z, 2) and not inStreet(x, z) and not inRect(pr, x, z, 2) then
					add("lamp", x, z, 0)
					lamps += 1
				end
			end
		end
	end
	-- Détails par bâtiment : bûches sur le côté des chalets/mazots/hôtels, râteliers devant école/location/hôtels, bonshommes de neige.
	local rand = rng(v.seed)
	local snowmen = 0
	for _, b in ipairs(blds) do
		local r = math.rad(b.yaw)
		local fx, fz = math.round(math.sin(r)), math.round(math.cos(r)) -- avant
		local rx, rz = fz, -fx -- droite (vue de face)
		local halfW, halfD = b.size[1] / 2, b.size[3] / 2
		if b.kind == "chalet" or b.kind == "mazot" or b.kind == "hotel" or b.kind == "restaurant" then
			local side = if rand() < 0.5 then -1 else 1
			local x = b.dx + rx * side * (halfW + 3) + fx * (halfD - 4)
			local z = b.dz + rz * side * (halfW + 3) + fz * (halfD - 4)
			if not inBuilding(x, z, 1.5) and not inStreet(x, z) then
				add("logs", x, z, b.yaw)
			end
		end
		if b.kind == "school" or b.id == "rental" or b.kind == "hotel" or b.kind == "nursery" then
			local x = b.dx + fx * (halfD + 3.5) + rx * (halfW * 0.6)
			local z = b.dz + fz * (halfD + 3.5) + rz * (halfW * 0.6)
			if not inBuilding(x, z, 1.5) and not inStreet(x, z) then
				add("skirack", x, z, b.yaw)
			end
		end
		if (b.kind == "chalet" or b.kind == "nursery") and snowmen < 6 and rand() < 0.5 then
			local x = b.dx + fx * (halfD + 6) - rx * (halfW * 0.5)
			local z = b.dz + fz * (halfD + 6) - rz * (halfW * 0.5)
			if not inBuilding(x, z, 2) and not inStreet(x, z) then
				add("snowman", x, z, b.yaw)
				snowmen += 1
			end
		end
	end
	-- Dameuses au remisage (deux, côte à côte, devant la porte) et voitures sur le parking.
	for _, b in ipairs(blds) do
		if b.kind == "garage" then
			local r = math.rad(b.yaw)
			local fx, fz = math.round(math.sin(r)), math.round(math.cos(r))
			local rx, rz = fz, -fx
			for _, off in ipairs({ -9, 9 }) do
				local x = b.dx + fx * (b.size[3] / 2 + 10) + rx * off
				local z = b.dz + fz * (b.size[3] / 2 + 10) + rz * off
				if not inBuilding(x, z, 1) then
					add("groomer", x, z, b.yaw)
				end
			end
		end
	end
	for _, f in ipairs(v.flats or {}) do
		if f.kind == "parking" then
			for row = 0, 1 do
				for col = 0, 3 do
					if rand() < 0.75 then
						add("car", f.dx - f.size[1] / 4 + row * f.size[1] / 2, f.dz - f.size[3] / 2 + 8 + col * 11, 0)
					end
				end
			end
		end
	end
	return out
end

local TRAIL_PAD = 22
-- Zones sans glisse d'un sentier piéton : une boîte orientée par segment (de a vers b), un peu plus longue et plus large que le
-- segment (TRAIL_PAD à chaque bout) : raccord aux coudes, et talus de la Veillée jusqu'au bord du damé (le sentier s'arrête à la limite de
-- la zone jouable, 12 studs plus loin). Retour : { { ax, az, bx, bz, y, span, length, width, height } }.
function VillageKit.pathBoxes(path: any): { any }
	local out = {}
	for i = 2, #path.points do
		local a, b = path.points[i - 1], path.points[i]
		local span = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		table.insert(out, { ax = a.x, az = a.z, bx = b.x, bz = b.z, y = (a.y + b.y) / 2 + 10, span = span, length = span + 2 * TRAIL_PAD, width = path.halfWidth * 2 + 6, height = 40 })
	end
	return out
end

-- Flèche d'un panneau lu depuis `from` et placé en (x, z), pour une direction `to` (offsets {dx, dz}) : « ↑ » tout droit (moins de
-- 45° d'écart), « ← » / « → » sinon. Repère Roblox vu de dessus : X à droite, Z vers le bas.
function VillageKit.arrow(from: { number }, x: number, z: number, to: { number }): string
	local lx, lz = x - from[1], z - from[2]
	local tx, tz = to[1] - x, to[2] - z
	local cross, dot = lx * tz - lz * tx, lx * tx + lz * tz
	local angle = math.deg(math.atan2(cross, dot)) -- positif : à droite du lecteur
	return if math.abs(angle) < 45 then "↑" elseif angle > 0 then "→" else "←"
end

-- Patinoire de village : bandes de bois autour de la glace (repère du centre de la glace, y = 0 au niveau de la neige), avec une entrée de
-- `gate.width` studs sur le côté sud, à `gate.at` du milieu. Pièces : { kind, x, y, z, sx, sy, sz }.
function VillageKit.rink(f: any): { { kind: string, x: number, y: number, z: number, sx: number, sy: number, sz: number } }
	local out = {}
	local hx, hz, T = f.size[1] / 2, f.size[3] / 2, 0.4
	local gate = f.gate or { at = 0, width = 7 }
	local function add(kind: string, x: number, y: number, z: number, sx: number, sy: number, sz: number)
		table.insert(out, { kind = kind, x = x, y = y, z = z, sx = sx, sy = sy, sz = sz })
	end
	-- a..b : portion de bande le long de l'axe, `at` : position de sa face
	local function run(alongX: boolean, a: number, b: number, at: number, outward: number)
		local mid, len = (a + b) / 2, b - a
		local function piece(kind: string, y: number, h: number, thick: number, off: number)
			local across = at + outward * off
			if alongX then
				add(kind, mid, y, across, len, h, thick)
			else
				add(kind, across, y, mid, thick, h, len)
			end
		end
		piece("board", 1.5, 3, T, T / 2)
		piece("rail", 3.1, 0.25, 0.75, T / 2)
		piece("kick", 0.95, 0.6, T + 0.12, T / 2)
		local n = math.max(math.ceil(len / 9), 1)
		for i = 0, n do
			local q = math.clamp(a + len * i / n, a + 0.2, b - 0.2)
			local across = at + outward * (T + 0.15)
			add("post", if alongX then q else across, 1.5, if alongX then across else q, 0.35, 3, 0.35)
		end
	end
	run(true, -hx - T, hx + T, -hz, -1)
	run(false, -hz, hz, -hx, -1)
	run(false, -hz, hz, hx, 1)
	run(true, -hx - T, gate.at - gate.width / 2, hz, 1)
	run(true, gate.at + gate.width / 2, hx + T, hz, 1)
	add("mat", gate.at, 0.2, hz + 2.6, gate.width, 0.4, 5) -- marche de caoutchouc devant l'entrée (glace à 0,7)
	return out
end

function VillageKit.validate(v: any, lifts: any?): { string }
	local errs: { string } = {}
	local function err(m: string)
		table.insert(errs, "village : " .. m)
	end
	local margin = 20 -- bâtiments à >= 20 studs du bord du plateau
	local hx, hz = v.halfSize.x, v.halfSize.z
	local rects: { { id: string, r: { number } } } = {}
	local seen: { [string]: boolean } = {}
	local plaza = v.plaza
	local plazaR = {
		plaza.dx - plaza.sizeX / 2,
		plaza.dx + plaza.sizeX / 2,
		plaza.dz - plaza.sizeZ / 2,
		plaza.dz + plaza.sizeZ / 2,
	}
	if plazaR[1] < -hx + margin or plazaR[2] > hx - margin or plazaR[3] < -hz + margin or plazaR[4] > hz - margin then
		err("place hors plateau")
	end
	local sp = v.spawn
	if not (sp.dx >= plazaR[1] and sp.dx <= plazaR[2] and sp.dz >= plazaR[3] and sp.dz <= plazaR[4]) then
		err("apparition hors de la place")
	end
	local gs = v.gondolaStation
	local gsR = { gs.dx - gs.sizeX / 2, gs.dx + gs.sizeX / 2, gs.dz - gs.sizeZ / 2, gs.dz + gs.sizeZ / 2 }
	if gsR[1] < -hx + margin or gsR[2] > hx - margin or gsR[3] < -hz + margin or gsR[4] > hz - margin then
		err("gare de la télécabine hors plateau")
	end
	if overlap(gsR, plazaR, 0) then
		err("gare de la télécabine chevauche la place")
	end
	table.insert(rects, { id = "gare", r = gsR })
	for _, b in ipairs(VillageKit.layout(v)) do
		if seen[b.id] then
			err("id dupliqué " .. b.id)
		end
		seen[b.id] = true
		if b.hub and not v.hubs[b.hub] then
			err(b.id .. " : hub inconnu " .. tostring(b.hub))
		end
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		if x0 < -hx + margin or x1 > hx - margin or z0 < -hz + margin or z1 > hz - margin then
			err(b.id .. " trop près du bord du plateau")
		end
		local r = { x0, x1, z0, z1 }
		if overlap(r, plazaR, 0) then
			err(b.id .. " chevauche la place")
		end
		for _, o in ipairs(rects) do
			if overlap(r, o.r, 6) then
				err(b.id .. " chevauche " .. o.id)
			end
		end
		table.insert(rects, { id = b.id, r = r })
	end
	-- Rues : bornes ordonnées, dans le plateau, hors bâtiments et gare ; cibles « faces » connues ; chemins sans traverser un autre bâtiment.
	local streetIds: { [string]: boolean } = {}
	local streetRects: { { id: string, r: { number } } } = {}
	for _, st in ipairs(v.streets or {}) do
		if streetIds[st.id] then
			err("rue dupliquée " .. st.id)
		end
		streetIds[st.id] = true
		if not (st.axis == "x" or st.axis == "z") or st.a >= st.b or st.width < 6 or st.width > 30 then
			err("rue invalide " .. st.id)
		else
			local sr = VillageKit.streetRect(st)
			if sr[1] < -hx + 5 or sr[2] > hx - 5 or sr[3] < -hz + 5 or sr[4] > hz - 5 then
				err("rue hors plateau " .. st.id)
			end
			table.insert(streetRects, { id = st.id, r = sr })
		end
	end
	local resolved = VillageKit.layout(v)
	for _, b in ipairs(resolved) do
		if b.faces and b.faces ~= "plaza" and not streetIds[b.faces] then
			err(b.id .. " : cible faces inconnue " .. tostring(b.faces))
		end
		local fr = { VillageKit.footprint(b) }
		for _, sr in ipairs(streetRects) do
			if overlap(fr, sr.r, 1) then
				err(b.id .. " chevauche la rue " .. sr.id)
			end
		end
		local pth = VillageKit.path(v, b, 4)
		if pth then
			local pr = { pth.cx - pth.sx / 2, pth.cx + pth.sx / 2, pth.cz - pth.sz / 2, pth.cz + pth.sz / 2 }
			for _, o in ipairs(resolved) do
				if o.id ~= b.id and overlap(pr, { VillageKit.footprint(o) }, 0) then
					err(b.id .. " : chemin traverse " .. o.id)
				end
			end
		end
	end
	for _, sr in ipairs(streetRects) do
		if overlap(sr.r, gsR, 1) then
			err("rue " .. sr.id .. " chevauche la gare")
		end
	end
	for _, f in ipairs(v.flats or {}) do
		local fr = { f.dx - f.size[1] / 2, f.dx + f.size[1] / 2, f.dz - f.size[3] / 2, f.dz + f.size[3] / 2 }
		if fr[1] < -hx + margin or fr[2] > hx - margin or fr[3] < -hz + margin or fr[4] > hz - margin then
			err(f.id .. " hors plateau")
		end
		for _, o in ipairs(rects) do
			if overlap(fr, o.r, 6) then
				err(f.id .. " chevauche " .. o.id)
			end
		end
		if overlap(fr, plazaR, 0) then
			err(f.id .. " chevauche la place")
		end
		for _, sr in ipairs(streetRects) do
			if overlap(fr, sr.r, 1) then
				err(f.id .. " chevauche la rue " .. sr.id)
			end
		end
	end
	if lifts then
		local l = lifts.get(gs.liftId)
		if not l then
			err("télécabine inconnue : " .. gs.liftId)
		else
			local w = VillageKit.worldPos(v, gs.dx, gs.dz)
			if math.abs(l.bottom.x - w.x) > 1 or math.abs(l.bottom.z - w.z) > 1 then
				err("la gare ne coïncide pas avec Lifts." .. gs.liftId .. ".bottom")
			end
			if math.abs(l.bottom.y - v.center.y) > 1 then
				err("gare basse à l'altitude du plateau requise")
			end
		end
	end
	for _, k in ipairs({ "ramp", "ridgeHeight", "slope" }) do
		if type(v.basin[k]) ~= "number" or v.basin[k] <= 0 then
			err("basin." .. k .. " > 0 requis")
		end
	end
	if v.basin.ridgeHeight < 25 then
		err("crête trop basse (< 25 studs) : le joueur pourrait sortir")
	end
	return errs
end

return VillageKit
