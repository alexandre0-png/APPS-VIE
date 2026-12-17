-- ModuleScript : ReplicatedStorage/Shared/ArenaGate
-- Retour Studio (refonte v3, « soucis au niveau de l'entrée de l'arène ») : géométrie PURE de l'entrée du colisée. Avant, l'ouverture des couronnes
-- (gradins, mur) était celle du segment le plus proche de l'axe d'entrée : décalée de 8° (le mur mordait sur le chemin, joueur coincé), un poteau
-- de panneau était planté au milieu du couloir et une arche Blender blanche massive (sans collision ni requête : la caméra passait au travers)
-- remplissait l'écran de blanc. Ici : couronnes ouvertes SYMÉTRIQUEMENT autour de l'axe (ouverture calculée pour que même les segments allongés
-- ne mordent pas sur le couloir), piliers et linteau hors du passage, panneau en bois sur le côté, couloir mesurable (tests/monde.luau).
-- Aucun service Roblox : nombres seulement (Scenery.arena pose les Parts, ArenaEntry.client estompe le colisée quand la caméra est dans l'entrée).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2.
local ArenaGate = {}

-- Passage : largeur et hauteur libres (studs) ; minimum exigé par le cahier (largeur >= 10, hauteur >= 12).
ArenaGate.PASSAGE = { width = 14, height = 18, minWidth = 10, minHeight = 12, margin = 0.6 }
-- Piliers (4 x 20 x 4) de part et d'autre, linteau mince en pierre claire (jamais blanc pur : luminance <= 230), panneau « Arène des pets ».
ArenaGate.PYLON = { size = 4, height = 20, lateralMin = 13 }
ArenaGate.LINTEL = { y = 19.4, thick = 1.6, depth = 2 }
ArenaGate.STONE = { 186, 174, 154 } -- pierre claire non saturée (luminance 175)
ArenaGate.BOARD = { text = "Arène des pets", w = 7, h = 2.6, d = 0.4, y = 5.4, out = 6, side = 8, postGap = 0.4 } -- RETOURS STUDIO 4 : side 5 -> 8 (planche à 6,5 studs du bord du chemin), deux poteaux hors de la planche
ArenaGate.MAX_LUMA = 230

-- Luminance perçue (0-255) d'une couleur { r, g, b } (Rec. 709).
function ArenaGate.luma(r, g, b)
	return 0.2126 * r + 0.7152 * g + 0.0722 * b
end

-- Couleur ramenée sous MAX_LUMA en gardant la teinte (aucun blanc pur saturé à l'écran). Retourne r, g, b.
function ArenaGate.soften(r, g, b, maxL)
	local m = maxL or ArenaGate.MAX_LUMA
	local l = ArenaGate.luma(r, g, b)
	if l <= m or l <= 0 then
		return r, g, b
	end
	local k = m / l
	return r * k, g * k, b * k
end

-- Axe de l'entrée : vecteur unitaire (ux, uz) du centre de l'arène vers son entrée, et la normale (nx, nz) à sa gauche. nil si invalide.
function ArenaGate.axis(A)
	if type(A) ~= "table" or type(A.entry) ~= "table" then
		return nil
	end
	local ex, ez = A.entry.x - A.x, A.entry.z - A.z
	local d = math.sqrt(ex * ex + ez * ez)
	if d < 1e-6 then
		return nil
	end
	local ux, uz = ex / d, ez / d
	return ux, uz, -uz, ux
end

-- Couloir de l'entrée : du bord intérieur du sable (sand - 2) jusqu'au-delà des piliers (r + 10), demi-largeur width / 2.
function ArenaGate.corridor(A, width)
	local ux, uz, nx, nz = ArenaGate.axis(A)
	if not ux then
		return nil
	end
	local w = width or ArenaGate.PASSAGE.width
	return { x = A.x, z = A.z, ux = ux, uz = uz, nx = nx, nz = nz, r0 = A.sand - 2, r1 = A.r + 10, half = w / 2, height = ArenaGate.PASSAGE.height }
end

-- Boîte orientée 2D : centre (cx, cz), demi-longueurs (hu le long de (ax, az), hv le long de la normale). Intersection avec le couloir (SAT 2D).
local function project(cx, cz, hu, hv, ax, az, px, pz)
	-- rayon de projection de la boîte sur l'axe (px, pz) et position de son centre
	local bx, bz = -az, ax
	local r = hu * math.abs(ax * px + az * pz) + hv * math.abs(bx * px + bz * pz)
	return cx * px + cz * pz, r
end
function ArenaGate.boxHitsCorridor(box, cor, pad)
	local p = pad or 0
	local half = cor.half + p
	local r0, r1 = cor.r0, cor.r1
	local ccx, ccz = cor.x + cor.ux * (r0 + r1) / 2, cor.z + cor.uz * (r0 + r1) / 2
	local chu, chv = (r1 - r0) / 2, half
	local axes = { { cor.ux, cor.uz }, { cor.nx, cor.nz }, { box.ax, box.az }, { -box.az, box.ax } }
	for _, a in ipairs(axes) do
		local c1, rr1 = project(box.cx, box.cz, box.hu, box.hv, box.ax, box.az, a[1], a[2])
		local c2, rr2 = project(ccx, ccz, chu, chv, cor.ux, cor.uz, a[1], a[2])
		if math.abs(c1 - c2) >= rr1 + rr2 then
			return false
		end
	end
	return true
end

-- Point (x, z) dans la boîte (avec marge pad) ?
function ArenaGate.pointInBox(box, x, z, pad)
	local dx, dz = x - box.cx, z - box.cz
	local u = dx * box.ax + dz * box.az
	local v = -dx * box.az + dz * box.ax
	local p = pad or 0
	return math.abs(u) <= box.hu + p and math.abs(v) <= box.hv + p
end

-- Couronne de `segs` segments de rayon `radius`, épaisseur `thick`, ouverte symétriquement autour de l'axe d'entrée. L'ouverture (demi-angle g)
-- part de asin(largeur / 2 / rayon) et grandit par pas de 0,5° jusqu'à ce qu'aucun segment (longueur allongée contre les fentes extérieures) ne
-- touche le couloir élargi de `margin`. Retourne { gap = g (radians), list = { { cx, cz, len, thick, ax, az, hu, hv, mx, mz } } } ; ax, az =
-- direction du segment (tangente), (mx, mz) = point visé par CFrame.lookAt depuis le centre (même hauteur).
function ArenaGate.ring(A, radius, segs, thick, width)
	local ux, uz, nx, nz = ArenaGate.axis(A)
	if not ux or type(radius) ~= "number" or radius <= 0 or type(segs) ~= "number" or segs < 3 then
		return { gap = 0, list = {} }
	end
	local P = ArenaGate.PASSAGE
	local cor = ArenaGate.corridor(A, width)
	local function build(g)
		local step = (2 * math.pi - 2 * g) / segs
		local ext = 0.4 + thick / 2 * math.tan(step / 2) -- allongement par bout : plus de fente côté extérieur entre deux segments
		local list = {}
		for k = 0, segs - 1 do
			local t0, t1 = g + k * step, g + (k + 1) * step
			local ax0, az0 = ux * math.cos(t0) + nx * math.sin(t0), uz * math.cos(t0) + nz * math.sin(t0)
			local ax1, az1 = ux * math.cos(t1) + nx * math.sin(t1), uz * math.cos(t1) + nz * math.sin(t1)
			local px0, pz0 = A.x + ax0 * radius, A.z + az0 * radius
			local px1, pz1 = A.x + ax1 * radius, A.z + az1 * radius
			local dx, dz = px1 - px0, pz1 - pz0
			local chord = math.sqrt(dx * dx + dz * dz)
			local len = chord + 2 * ext
			local cx, cz = (px0 + px1) / 2, (pz0 + pz1) / 2
			local tx, tz = dx / chord, dz / chord
			list[#list + 1] = { cx = cx, cz = cz, len = len, thick = thick, ax = tx, az = tz, hu = len / 2, hv = thick / 2, mx = cx + tx, mz = cz + tz }
		end
		return list
	end
	local g = math.asin(math.min(1, (cor.half + P.margin) / radius))
	local list = build(g)
	local guard = 0
	local function clear(l)
		for _, b in ipairs(l) do
			if ArenaGate.boxHitsCorridor(b, cor, P.margin) then
				return false
			end
		end
		return true
	end
	while not clear(list) and guard < 120 do
		guard = guard + 1
		g = g + math.rad(0.5)
		list = build(g)
	end
	return { gap = g, list = list }
end

-- Couronnes du colisée (mêmes rayons, hauteurs et épaisseurs qu'avant) : gradins bas, gradins du milieu, mur extérieur.
function ArenaGate.rings(A)
	return {
		{ name = "ArenaSteps", radius = A.sand + 3, segs = 12, height = 2.4, thick = 5, color = { 196, 184, 164 } },
		{ name = "ArenaSteps", radius = A.sand + 8, segs = 14, height = 4.8, thick = 5, color = { 188, 176, 156 } },
		{ name = "ArenaWall", radius = A.r - 2, segs = 16, height = 9, thick = 3, color = { 176, 160, 134 } },
	}
end

-- Plan complet de l'entrée : piliers, linteau, dalle continue, panneau. Positions monde (x, z), tailles en studs.
function ArenaGate.plan(A)
	local ux, uz, nx, nz = ArenaGate.axis(A)
	if not ux then
		return nil
	end
	local P, PY, L, B = ArenaGate.PASSAGE, ArenaGate.PYLON, ArenaGate.LINTEL, ArenaGate.BOARD
	local lat = math.max(PY.lateralMin, P.width / 2 + PY.size / 2 + 2)
	local pr = A.r + 1
	local out = { ux = ux, uz = uz, nx = nx, nz = nz, pylons = {}, lateral = lat }
	for _, side in ipairs({ -1, 1 }) do
		out.pylons[#out.pylons + 1] = { x = A.x + ux * pr + nx * side * lat, z = A.z + uz * pr + nz * side * lat, size = PY.size, height = PY.height, side = side }
	end
	out.lintel = { x = A.x + ux * pr, z = A.z + uz * pr, y = L.y, len = 2 * lat + PY.size, thick = L.thick, depth = L.depth }
	-- dalle d'entrée : du bord intérieur du sable jusqu'au bout du chemin (au-delà du mur), largeur du passage + 2 : sol continu
	local d0, d1 = A.sand - 1, A.r + 4
	out.paving = { x = A.x + ux * (d0 + d1) / 2, z = A.z + uz * (d0 + d1) / 2, len = d1 - d0, w = P.width + 2 }
	-- panneau en bois : sur le côté droit du chemin (vu en arrivant), hors du couloir, tourné vers le joueur qui arrive de la place
	local bo = A.r + B.out
	local bl = P.width / 2 + B.side
	out.board = { x = A.x + ux * bo - nx * bl, z = A.z + uz * bo - nz * bl, y = B.y, w = B.w, h = B.h, d = B.d, text = B.text, faceX = ux, faceZ = uz }
	-- deux poteaux aux bouts de la planche (largeur w le long de la normale), jamais à travers le texte
	local po = B.w / 2 + B.postGap
	out.boardPosts = { { x = out.board.x + nx * po, z = out.board.z + nz * po }, { x = out.board.x - nx * po, z = out.board.z - nz * po } }
	return out
end

-- Boîtes solides (collision) de l'entrée posées par Scenery.arena : segments des couronnes, piliers, poteau du panneau. Pour les tests.
function ArenaGate.solidBoxes(A)
	local boxes = {}
	for _, rg in ipairs(ArenaGate.rings(A)) do
		for _, s in ipairs(ArenaGate.ring(A, rg.radius, rg.segs, rg.thick).list) do
			boxes[#boxes + 1] = { name = rg.name, cx = s.cx, cz = s.cz, ax = s.ax, az = s.az, hu = s.hu, hv = s.hv, top = rg.height }
		end
	end
	local p = ArenaGate.plan(A)
	if p then
		for _, py in ipairs(p.pylons) do
			boxes[#boxes + 1] = { name = "ArenaPylon", cx = py.x, cz = py.z, ax = 1, az = 0, hu = py.size / 2, hv = py.size / 2, top = py.height }
		end
		for _, pp in ipairs(p.boardPosts) do
			boxes[#boxes + 1] = { name = "ArenaSign", cx = pp.x, cz = pp.z, ax = 1, az = 0, hu = 0.4, hv = 0.4, top = 8 }
		end
	end
	return boxes
end

-- Caméra dans l'entrée (couloir élargi de 6 studs, du sable jusqu'à 14 studs devant les piliers, sous 30 studs) ou dans l'épaisseur des murs
-- du colisée (anneau r - 8 .. r + 3, sous 24 studs) : le client estompe alors le colisée Blender (LocalTransparencyModifier), pour ne jamais
-- remplir l'écran d'un mur blanc. Pur.
function ArenaGate.cameraFade(A, x, y, z)
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return false
	end
	local cor = ArenaGate.corridor(A)
	if not cor then
		return false
	end
	local dx, dz = x - A.x, z - A.z
	local along = dx * cor.ux + dz * cor.uz
	local lat = dx * cor.nx + dz * cor.nz
	if along >= cor.r0 and along <= A.r + 14 and math.abs(lat) <= cor.half + 6 and y < 30 then
		return true
	end
	local d = math.sqrt(dx * dx + dz * dz)
	return d >= A.r - 8 and d <= A.r + 3 and y < 24
end

return ArenaGate
