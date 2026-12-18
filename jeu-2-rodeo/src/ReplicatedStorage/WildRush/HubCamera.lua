-- HubCamera : cadrage PUR de la camera du bateau (hub). Aucun service Roblox : des nombres et des tables { x, y, z }.
-- Cause du retour v76 « au hub on ne voit rien » : l'ancienne camera etait posee a un decalage FIXE et minuscule du
-- personnage (10 studs au-dessus, 18 derriere), en plein dans le bateau : au point d'apparition elle tombait DANS le ballon
-- (sphere de 46 studs centree 30 studs au-dessus de la coque : distance 22,2 < rayon 23), et ailleurs dans les enclos,
-- mats et voiles ; champ de vision 70. Resultat : de grandes formes brunes / dorees plein ecran.
-- Ici : vue de 3/4 a ~35 degres au-dessus de l'horizon, recul calcule pour montrer tout le bateau autour du cavalier
-- (cavalier au centre de l'ecran), puis VERIFICATION qu'aucune boite (pieces du bateau, falaises...) ne coupe le segment
-- cible -> camera ni ne contient la camera ; sinon on monte l'angle, on tourne un peu, puis on recule.
-- boxes = liste de boites alignees sur les axes { minX, minY, minZ, maxX, maxY, maxZ } (le client les tire des pieces du
-- bateau : boite englobante monde de chaque BasePart, voir HubCamera.boxFromPart) ; une piece en boule (le ballon du
-- bateau de repli) est une sphere { ball = true, x, y, z, r }.
-- S'il ne reste AUCUN angle libre (ex. : joueur juste sous le ballon du bateau de repli), frame rend l'angle qui a le moins
-- de pieces genantes et leur liste (Blockers) : le client les rend translucides localement (LocalTransparencyModifier).
-- NON VERIFIE hors Studio : l'impression reelle du cadrage (rendu jamais vu) ; le calcul d'occultation est teste (Lune).
local ZooDeck = (function()
	if script and script.Parent then
		return require(script.Parent:WaitForChild("ZooDeck"))
	end
	return require("./ZooDeck")
end)()

local HubCamera = {}

HubCamera.PitchDeg = 35 -- elevation au-dessus de l'horizon
HubCamera.YawDeg = 0 -- 0 = camera du cote +Z, regard vers -Z (meme cap que la course)
HubCamera.Fov = 50
HubCamera.ViewRadius = 30 -- studs visibles autour du cavalier (demi-largeur minimale a l'ecran)
HubCamera.MinDistance = 60
HubCamera.MaxDistance = 220
HubCamera.LookUp = 2 -- point vise : un peu au-dessus des pieds (le cavalier/monture au centre)
HubCamera.Pad = 0.6 -- marge autour des boites pour le test d'occultation
HubCamera.PitchSteps = { 35, 42, 50, 58, 66, 74 }
HubCamera.YawSteps = { 0, 30, -30, 60, -60 }

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Distance qui montre au moins `radius` studs de chaque cote du cavalier en largeur ET en hauteur d'ecran.
function HubCamera.distanceFor(aspect: number, fovDeg: number, radius: number, maxDistance: number?): number
	aspect = math.max(finite(aspect, 1), 0.2)
	local t = math.tan(math.rad(finite(fovDeg, HubCamera.Fov)) / 2)
	local r = math.max(finite(radius, HubCamera.ViewRadius), 1)
	local byWidth = r / (t * aspect)
	local byHeight = r / t
	local cap = math.max(finite(maxDistance, HubCamera.MaxDistance), HubCamera.MinDistance)
	return math.clamp(math.max(byWidth, byHeight), HubCamera.MinDistance, cap)
end

-- Rayon de cadrage d'un ensemble de boites autour de la cible : moitie de la plus grande dimension horizontale du bateau,
-- bornee (un bateau geant ne fait pas reculer la camera a l'infini).
function HubCamera.radiusFor(boxes: any): number
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	for _, b in ipairs(type(boxes) == "table" and boxes or {}) do
		if b.ball then
			minX, minZ = math.min(minX, b.x - b.r), math.min(minZ, b.z - b.r)
			maxX, maxZ = math.max(maxX, b.x + b.r), math.max(maxZ, b.z + b.r)
		else
			minX, minZ = math.min(minX, b[1]), math.min(minZ, b[3])
			maxX, maxZ = math.max(maxX, b[4]), math.max(maxZ, b[6])
		end
	end
	if minX == math.huge then
		return HubCamera.ViewRadius
	end
	local half = math.max(maxX - minX, maxZ - minZ) / 2
	return math.clamp(half * 0.75, 22, 48)
end

-- Le segment a -> b coupe-t-il la boite (agrandie de pad) ? Methode des dalles ; t dans [0, 1].
function HubCamera.segmentHitsBox(a, b, box, pad: number?): boolean
	local p = pad or 0
	local lo = { box[1] - p, box[2] - p, box[3] - p }
	local hi = { box[4] + p, box[5] + p, box[6] + p }
	local o = { a.x, a.y, a.z }
	local d = { b.x - a.x, b.y - a.y, b.z - a.z }
	local tmin, tmax = 0, 1
	for i = 1, 3 do
		if math.abs(d[i]) < 1e-9 then
			if o[i] < lo[i] or o[i] > hi[i] then
				return false
			end
		else
			local t1 = (lo[i] - o[i]) / d[i]
			local t2 = (hi[i] - o[i]) / d[i]
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin = math.max(tmin, t1)
			tmax = math.min(tmax, t2)
			if tmin > tmax then
				return false
			end
		end
	end
	return true
end

-- Le segment a -> b coupe-t-il la sphere (rayon agrandi de pad) ?
function HubCamera.segmentHitsBall(a, b, ball, pad: number?): boolean
	local r = ball.r + (pad or 0)
	local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
	local fx, fy, fz = a.x - ball.x, a.y - ball.y, a.z - ball.z
	local len2 = dx * dx + dy * dy + dz * dz
	local t = 0
	if len2 > 1e-12 then
		t = math.clamp(-(fx * dx + fy * dy + fz * dz) / len2, 0, 1)
	end
	local px, py, pz = fx + dx * t, fy + dy * t, fz + dz * t
	return px * px + py * py + pz * pz <= r * r
end

local function hits(look, position, box, p)
	if box.ball then
		return HubCamera.segmentHitsBall(look, position, box, p)
	end
	return HubCamera.segmentHitsBox(look, position, box, p)
end

-- Indices des pieces qui bouchent la vue (segment cible -> camera). Une piece qui contient deja la cible (auvent, ballon
-- au-dessus du joueur) compte aussi : sa face tournee vers la camera cacherait le cavalier.
function HubCamera.blockers(look, position, boxes: any, pad: number?): { number }
	local p = pad or HubCamera.Pad
	local out = {}
	for i, box in ipairs(type(boxes) == "table" and boxes or {}) do
		if hits(look, position, box, p) then
			table.insert(out, i)
		end
	end
	return out
end

-- Premiere piece qui bouche la vue, ou nil.
function HubCamera.blocker(look, position, boxes: any, pad: number?)
	local list = HubCamera.blockers(look, position, boxes, pad)
	return list[1]
end

local function poseAt(look, distance: number, pitchDeg: number, yawDeg: number)
	local p, y = math.rad(pitchDeg), math.rad(yawDeg)
	local horiz = distance * math.cos(p)
	return {
		x = look.x + horiz * math.sin(y),
		y = look.y + distance * math.sin(p),
		z = look.z + horiz * math.cos(y),
	}
end

-- Cadrage complet. target = { x, y, z } (pieds / racine du cavalier) ; viewW, viewH en pixels.
-- Retour : { Position, Look, Fov, PitchDeg, YawDeg, Distance, Clear, Blockers } (Clear = aucune piece ne bouche la vue ;
-- sinon Blockers = indices des pieces genantes de l'angle retenu, le moins encombre).
function HubCamera.frame(target, boxes: any, viewW: number, viewH: number)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 50 or h < 50 then
		w, h = 800, 600
	end
	local look = {
		x = finite(target and target.x, 0),
		y = finite(target and target.y, 0) + HubCamera.LookUp,
		z = finite(target and target.z, 0),
	}
	local fov = HubCamera.Fov
	local base = HubCamera.distanceFor(w / h, fov, HubCamera.radiusFor(boxes))
	local best = nil
	for _, extra in ipairs({ 1, 1.25, 1.5 }) do
		local d = math.min(base * extra, HubCamera.MaxDistance)
		for _, yaw in ipairs(HubCamera.YawSteps) do
			for _, pitch in ipairs(HubCamera.PitchSteps) do
				local pos = poseAt(look, d, pitch, HubCamera.YawDeg + yaw)
				local list = HubCamera.blockers(look, pos, boxes)
				if best == nil or #list < #best.Blockers then
					best = {
						Position = pos,
						Look = look,
						Fov = fov,
						PitchDeg = pitch,
						YawDeg = HubCamera.YawDeg + yaw,
						Distance = d,
						Clear = #list == 0,
						Blockers = list,
					}
					if best.Clear then
						return best
					end
				end
			end
		end
	end
	return best
end

-- VUE DU ZOO (retour v87 « on doit voir notre zoo TOUT LE TEMPS, sauf en course »). La camera ne suit plus le cavalier
-- (fige et cache au hub) : elle cadre le bateau du zoo (centre envoye par le serveur, ZooDeck.frame).
HubCamera.ZooLookUp = 1.5 -- point vise au-dessus du pont (le pont lui-meme, agrandi de Pad, ne doit pas le contenir)
-- T8 (IMPL-ENCLOS-GRANDS) : recul borne a 320 (pont x1,4) ; angle du bateau : 380 (portrait, bateau dans la zone libre).
HubCamera.ZooMaxDistance = 380
-- ANGLE DU BATEAU (retour v116 « L'ANGLE A CHANGER DU BATEAU », Jeu-2-Rodeo-IMPL-ANGLE-BATEAU.md) -------------------------
-- Avant : vue presque du dessus (~45 degres) dans l'axe du bateau, centree sur l'ecran entier : pont vu comme un plan,
-- proue/poupe coupees, enclos de profil illisibles, colonne de tuiles / JOUER / bandeaux par-dessus le bateau.
-- Apres (reference zoo_ref_titre.jpg) : trois-quarts a elevation moderee, bateau EN LONG (paysage : proue a droite, maison
-- de poupe a gauche, canon visible), leger lacet pour la profondeur ; le bateau est cadre dans la ZONE LIBRE de l'ecran
-- (HudLayout.hubFree : entre la colonne de tuiles, la barre du haut et la pile JOUER) par un DECALAGE de la camera dans
-- son plan (l'elevation et le lacet restent exacts) ; telephone en portrait : plus vertical (~42 degres), bateau dans la
-- hauteur de l'ecran. TOUS les reglages sont dans ce tableau unique, a retoucher dans Studio :
--   Pitch : elevation (degres au-dessus de l'horizon) ; Yaw : cap de la camera autour du bateau (0 = derriere la poupe,
--   cote +Z ; 90 = flanc tribord +X, bateau vu de cote) ; Fov : champ vertical ; Fill : part de la zone libre occupee par
--   les enclos + proue + canon ; Margin : bord d'ecran que rien d'utile ne franchit (part de chaque cote ; console 5 %) ;
--   Swing : rotation lente automatique (amplitude en degres, periode en s) ; Breath : respiration (variation relative
--   du recul) ; Roll / Tilt : roulis / tangage du bateau (degres, <= 1,5 ; periode ~6 s).
HubCamera.Profile = {
	-- retour v122 (« l'angle doit etre celui de base ») : 35 degres, de face (cote poupe +Z), bateau centre, sans rotation lente
	PhonePortrait = { Pitch = 35, Yaw = 0, Fov = 60, Fill = 0.94, Margin = 0.02, Swing = 0, Breath = 0 },
	TabletPortrait = { Pitch = 35, Yaw = 0, Fov = 50, Fill = 0.94, Margin = 0.02, Swing = 0, Breath = 0 },
	PhoneLandscape = { Pitch = 35, Yaw = 0, Fov = 50, Fill = 0.94, Margin = 0.02, Swing = 0, Breath = 0 },
	Desktop = { Pitch = 35, Yaw = 0, Fov = 50, Fill = 0.94, Margin = 0.02, Swing = 0, Breath = 0 },
	Console = { Pitch = 35, Yaw = 0, Fov = 50, Fill = 0.92, Margin = 0.05, Swing = 0, Breath = 0 },
}
-- Mouvement commun (toutes classes) : sinusoides lentes, jamais de bruit (aucun tremblement), amplitude bornee.
HubCamera.Motion = {
	Roll = 0, -- roulis (degres, <= 1,5) : coupe, camera fixe comme avant la v118
	RollPeriod = 6,
	Tilt = 0, -- tangage (degres, <= 1,5) : coupe
	TiltPeriod = 7.4,
	SwingPeriod = 40, -- rotation lente automatique (aller-retour)
	BreathPeriod = 9,
}
HubCamera.MaxSway = 1.5 -- borne testee du roulis et du tangage (degres)
HubCamera.MaxSwing = 6 -- borne testee de la rotation lente (degres)
HubCamera.PitchRetry = { 0, 4, 8 } -- si une piece bouche la vue : on monte un peu l'angle (jamais au-dela de +8)

-- Classe d'ecran du cadrage : deviceClass (DeviceProfile.classify().Class) si connue, sinon d'apres la taille.
function HubCamera.screenClass(viewW: number, viewH: number, deviceClass: string?): string
	local w, h = finite(viewW, 800), finite(viewH, 600)
	local portrait = w < h
	if deviceClass == "Console" then
		return "Console"
	end
	if portrait then
		return math.min(w, h) < 600 and "PhonePortrait" or "TabletPortrait"
	end
	if deviceClass == "PhoneLandscape" or math.min(w, h) < 600 then
		return "PhoneLandscape"
	end
	return "Desktop"
end

-- Rangees affichees d'apres le `span` envoye par le serveur (inverse de ZooDeck.frame) : repli si opts.Rows manque.
function HubCamera.rowsFromSpan(span: number): number
	local s = finite(span, 0)
	local depth = s / ZooDeck.DepthFill
	local rows = math.floor((depth - ZooDeck.PenSize) / ZooDeck.RowPitch + 1 + 0.5)
	return math.clamp(rows, ZooDeck.MinRows, ZooDeck.MaxRows)
end

-- Points de cadrage, repere de la coque (y = 0 dessus du pont) : Key = coins de toutes les parcelles, bout de la proue,
-- bouche du canon (DOIVENT tenir dans la zone libre) ; Hull = coins du pont, poupe, toit de la maison (a l'ecran).
function HubCamera.deckPoints(rows: number)
	local d = ZooDeck.deck(rows)
	local key, hull = {}, {}
	local half = ZooDeck.PenHalf
	for i = 1, d.Rows * #ZooDeck.Columns do
		local px, pz = ZooDeck.penCenter(i)
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				table.insert(key, { x = px + sx * half, y = 0.6, z = pz + sz * half })
			end
		end
	end
	table.insert(key, { x = 0, y = 0, z = d.ProwTip })
	local a = math.rad(ZooDeck.CannonPitch)
	table.insert(
		key,
		{ x = 0, y = 3 + math.sin(a) * ZooDeck.CannonMuzzle, z = d.CannonZ - math.cos(a) * ZooDeck.CannonMuzzle }
	)
	for _, sx in ipairs({ -1, 1 }) do
		table.insert(hull, { x = sx * d.HalfX, y = 0, z = d.ZFront })
		table.insert(hull, { x = sx * d.HalfX, y = 0, z = d.ZBack })
	end
	table.insert(hull, { x = 0, y = 9.3 * ZooDeck.DeckScale, z = d.ZBack - 7 * ZooDeck.DeckScale })
	return { Key = key, Hull = hull, Deck = d }
end

-- Base orthonormee de la camera (elevation p, cap y en degres) : avant f, droite r, haut u (memes conventions que
-- CameraRig.project : droite = (-fz, 0, fx)).
local function basis(pitchDeg: number, yawDeg: number)
	local p, y = math.rad(pitchDeg), math.rad(yawDeg)
	local f = { -math.cos(p) * math.sin(y), -math.sin(p), -math.cos(p) * math.cos(y) }
	local rl = math.sqrt(f[3] * f[3] + f[1] * f[1])
	local r = { -f[3] / rl, 0, f[1] / rl }
	local u = { -r[3] * f[2], r[3] * f[1] - r[1] * f[3], r[1] * f[2] }
	return f, r, u
end

-- Projection en coordonnees normalisees (-1..1, y vers le HAUT) ; nil derriere la camera.
local function ndc(c, f, r, u, th, aspect, p)
	local vx, vy, vz = p.x - c.x, p.y - c.y, p.z - c.z
	local depth = vx * f[1] + vy * f[2] + vz * f[3]
	if depth <= 0.01 then
		return nil
	end
	return (vx * r[1] + vz * r[3]) / depth / (th * aspect), (vx * u[1] + vy * u[2] + vz * u[3]) / depth / th
end

local function bbox(c, f, r, u, th, aspect, pts)
	local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(pts) do
		local nx, ny = ndc(c, f, r, u, th, aspect, p)
		if not nx then
			return nil
		end
		x0, x1, y0, y1 = math.min(x0, nx), math.max(x1, nx), math.min(y0, ny), math.max(y1, ny)
	end
	return x0, x1, y0, y1
end

-- Zone libre (pixels) -> rectangle normalise ; repli : tout l'ecran moins la marge.
local function freeNdc(free, w: number, h: number, margin: number)
	local m = math.clamp(finite(margin, 0.02), 0, 0.2)
	local fx, fy, fw, fh = m * w, m * h, w * (1 - 2 * m), h * (1 - 2 * m)
	if type(free) == "table" and finite(free.w, 0) >= 40 and finite(free.h, 0) >= 40 then
		-- zone calculee pour la taille de l'interface (vw, vh) : ramenee a la taille de la vue 3D
		local kx, ky = w / math.max(finite(free.vw, w), 1), h / math.max(finite(free.vh, h), 1)
		fx = math.max(finite(free.x, 0) * kx, m * w)
		fy = math.max(finite(free.y, 0) * ky, m * h)
		fw = math.min(fx + free.w * kx, w * (1 - m)) - fx
		fh = math.min(fy + free.h * ky, h * (1 - m)) - fy
		if fw < 40 or fh < 40 then
			fx, fy, fw, fh = m * w, m * h, w * (1 - 2 * m), h * (1 - 2 * m)
		end
	end
	return fx / w * 2 - 1, (fx + fw) / w * 2 - 1, 1 - 2 * (fy + fh) / h, 1 - 2 * fy / h
end

-- Pose a elevation / cap fixes : recul d et decalage (sx, sy) dans le plan de la camera tels que les points Key
-- remplissent la zone libre (Fill) centres sur elle, et que les points Hull restent dans l'ecran (marge). Iteratif
-- (la perspective n'est pas lineaire) ; converge en < 20 pas.
function HubCamera.solve(target, key, hull, prof, w: number, h: number, free, maxD: number)
	local f, r, u = basis(prof.Pitch, prof.Yaw)
	local th = math.tan(math.rad(prof.Fov) / 2)
	local aspect = w / h
	local fx0, fx1, fy0, fy1 = freeNdc(free, w, h, prof.Margin)
	local m = 2 * math.clamp(finite(prof.Margin, 0.02), 0, 0.2)
	-- coque : dans l'ecran, et jamais sous la colonne de tuiles (bord gauche de la zone libre)
	local sx0, sx1, sy0, sy1 = math.max(-1 + m, fx0), 1 - m, -1 + m, 1 - m
	local fcx, fcy = (fx0 + fx1) / 2, (fy0 + fy1) / 2
	local fill = math.clamp(finite(prof.Fill, 0.94), 0.5, 1)
	local d, ox, oy = 150, 0, 0
	local c
	local function cam()
		return {
			x = target.x - f[1] * d + r[1] * ox + u[1] * oy,
			y = target.y - f[2] * d + r[2] * ox + u[2] * oy,
			z = target.z - f[3] * d + r[3] * ox + u[3] * oy,
		}
	end
	for _ = 1, 160 do
		c = cam()
		local ax0, ax1, ay0, ay1 = bbox(c, f, r, u, th, aspect, key)
		local bx0, bx1, by0, by1 = bbox(c, f, r, u, th, aspect, hull)
		if not ax0 or not bx0 then
			d *= 1.5 -- un point derriere la camera : on recule
		else
			local acx, acy = (ax0 + ax1) / 2, (ay0 + ay1) / 2
			local s = math.max((ax1 - ax0) / ((fx1 - fx0) * fill), (ay1 - ay0) / ((fy1 - fy0) * fill))
			-- coque : apres recentrage sur la zone libre, chaque bord reste dans l'ecran
			local function side(edge, centerA, centerF, limit)
				local need, room = edge - centerA, limit - centerF
				if need * room > 0 then
					return need / room
				end
				return 0
			end
			s = math.max(
				s,
				side(bx1, acx, fcx, sx1),
				side(bx0, acx, fcx, sx0),
				side(by1, acy, fcy, sy1),
				side(by0, acy, fcy, sy0)
			)
			-- pas amortis (la perspective d'un point proche de la camera fait osciller un pas plein)
			ox += (acx - fcx) * d * th * aspect * 0.8
			oy += (acy - fcy) * d * th * 0.8
			local nd = math.clamp(d * math.sqrt(s), HubCamera.MinDistance, maxD)
			local k = nd / d
			ox, oy, d = ox * k, oy * k, nd
			if math.abs(s - 1) < 0.002 and math.abs(acx - fcx) < 0.002 and math.abs(acy - fcy) < 0.002 then
				break
			end
		end
	end
	c = cam()
	return {
		Position = c,
		Look = { x = c.x + f[1] * d, y = c.y + f[2] * d, z = c.z + f[3] * d },
		Distance = d,
		Shift = { x = ox, y = oy },
	}
end

-- Cadrage du zoo. center = centre envoye par le serveur (ZooDeck.frame, y = pont + FrameUp) ; opts (facultatif) :
-- { Rows = rangees affichees, Free = zone libre en pixels { x, y, w, h } (HudLayout.hubFree), Class = classe d'appareil }.
-- Retour : { Position, Look, Fov, PitchDeg, YawDeg, Distance, Clear, Blockers, Class, Shift, Target }.
function HubCamera.frameZoo(center, span: number, boxes: any, viewW: number, viewH: number, opts: any)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 50 or h < 50 then
		w, h = 800, 600
	end
	opts = type(opts) == "table" and opts or {}
	local cls = HubCamera.screenClass(w, h, opts.Class)
	local base = HubCamera.Profile[cls] or HubCamera.Profile.Desktop
	local rows
	if type(opts.Rows) == "number" then
		rows = math.clamp(math.floor(finite(opts.Rows, 2)), ZooDeck.MinRows, ZooDeck.MaxRows)
	elseif type(opts.Slots) == "number" then
		rows = ZooDeck.rows(opts.Slots)
	else
		rows = HubCamera.rowsFromSpan(span)
	end
	local fr = ZooDeck.frame(rows * #ZooDeck.Columns)
	local cx, cy, cz = finite(center and center.x, 0), finite(center and center.y, 0), finite(center and center.z, 0)
	-- origine de la coque (repere ZooDeck) : le centre envoye est (cx, pont + FrameUp, cz)
	local ox, oy, oz = cx - fr.cx, cy - fr.cy, cz - fr.cz
	local pts = HubCamera.deckPoints(rows)
	local function world(list)
		local out = {}
		for _, p in ipairs(list) do
			table.insert(out, { x = ox + p.x, y = oy + p.y, z = oz + p.z })
		end
		return out
	end
	local key, hull = world(pts.Key), world(pts.Hull)
	-- point vise du test d'occultation : centre des points utiles, au-dessus du pont (comme avant)
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(key) do
		x0, x1, z0, z1 = math.min(x0, p.x), math.max(x1, p.x), math.min(z0, p.z), math.max(z1, p.z)
	end
	local target = { x = (x0 + x1) / 2, y = cy + HubCamera.ZooLookUp, z = (z0 + z1) / 2 }
	local best
	for _, extra in ipairs(HubCamera.PitchRetry) do
		local prof = table.clone(base)
		prof.Pitch = base.Pitch + extra
		local pose = HubCamera.solve(target, key, hull, prof, w, h, opts.Free, HubCamera.ZooMaxDistance)
		local list = HubCamera.blockers(target, pose.Position, boxes)
		if best == nil or #list < #best.Blockers then
			best = {
				Position = pose.Position,
				Look = pose.Look,
				Fov = prof.Fov,
				PitchDeg = prof.Pitch,
				YawDeg = prof.Yaw,
				Distance = pose.Distance,
				Shift = pose.Shift,
				Target = target,
				Clear = #list == 0,
				Blockers = list,
				Class = cls,
				Rows = rows,
			}
			if best.Clear then
				break
			end
		end
	end
	return best
end

-- Mouvement de la camera du zoo au temps t (s) : { Swing, Tilt, Roll (degres), Breath (facteur de recul) }. PUR, continu,
-- borne (MaxSway, MaxSwing) : sinusoides lentes, aucune composante aleatoire.
function HubCamera.motion(t: number, cls: string?)
	local prof = HubCamera.Profile[cls or ""] or HubCamera.Profile.Desktop
	local M = HubCamera.Motion
	local tt = finite(t, 0)
	local tau = 2 * math.pi
	return {
		Swing = math.min(finite(prof.Swing, 0), HubCamera.MaxSwing) * math.sin(tau * tt / M.SwingPeriod),
		Tilt = math.min(M.Tilt, HubCamera.MaxSway) * math.sin(tau * tt / M.TiltPeriod + 1.1),
		Roll = math.min(M.Roll, HubCamera.MaxSway) * math.sin(tau * tt / M.RollPeriod),
		Breath = 1 + finite(prof.Breath, 0) * math.sin(tau * tt / M.BreathPeriod + 0.6),
	}
end

-- Pose animee : la camera tourne autour du point vise (Look) du lacet Swing, monte / descend du tangage Tilt, recule de
-- Breath ; Roll = roulis (radians) a appliquer en dernier (CFrame * Angles(0, 0, Roll)). Les zones de clic des enclos ne
-- bougent pas (PenSelect lance son rayon depuis la camera de l'image : il suit ce mouvement).
function HubCamera.animate(frame, m)
	if type(frame) ~= "table" or type(m) ~= "table" then
		return frame
	end
	local L, P = frame.Look, frame.Position
	local dx, dy, dz = P.x - L.x, P.y - L.y, P.z - L.z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz) * finite(m.Breath, 1)
	local horiz = math.sqrt(dx * dx + dz * dz)
	local pitch = math.atan2(dy, horiz) + math.rad(finite(m.Tilt, 0))
	local yaw = math.atan2(dx, dz) + math.rad(finite(m.Swing, 0))
	return {
		Position = {
			x = L.x + dist * math.cos(pitch) * math.sin(yaw),
			y = L.y + dist * math.sin(pitch),
			z = L.z + dist * math.cos(pitch) * math.cos(yaw),
		},
		Look = L,
		Fov = frame.Fov,
		Roll = math.rad(finite(m.Roll, 0)),
	}
end

-- Projection ecran (0..1, y vers le bas) d'une pose eventuellement roulee (Roll en radians) ; nil derriere la camera.
function HubCamera.project(pose, w: number, h: number, p)
	local P, L = pose.Position, pose.Look
	local dx, dy, dz = L.x - P.x, L.y - P.y, L.z - P.z
	local horiz = math.sqrt(dx * dx + dz * dz)
	local pitch = math.deg(math.atan2(-dy, horiz))
	local yaw = math.deg(math.atan2(-dx, -dz))
	local f, r, u = basis(pitch, yaw)
	local th = math.tan(math.rad(pose.Fov or HubCamera.Fov) / 2)
	local aspect = w / h
	local nx, ny = ndc(P, f, r, u, th, aspect, p)
	if not nx then
		return nil
	end
	local roll = finite(pose.Roll, 0)
	if roll ~= 0 then
		-- camera tournee de +roll autour de son axe : l'image tourne de -roll (en unites carrees)
		local ax, ay = nx * aspect, ny
		local c, s = math.cos(-roll), math.sin(-roll)
		nx, ny = (ax * c - ay * s) / aspect, ax * s + ay * c
	end
	return 0.5 + nx * 0.5, 0.5 - ny * 0.5
end

-- Boite englobante monde d'une piece orientee : centre (cx, cy, cz), demi-tailles (hx, hy, hz) et matrice de rotation
-- r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 } (lignes, comme CFrame:GetComponents apres la position).
function HubCamera.boxFromPart(cx, cy, cz, hx, hy, hz, r)
	local ex = math.abs(r[1]) * hx + math.abs(r[2]) * hy + math.abs(r[3]) * hz
	local ey = math.abs(r[4]) * hx + math.abs(r[5]) * hy + math.abs(r[6]) * hz
	local ez = math.abs(r[7]) * hx + math.abs(r[8]) * hy + math.abs(r[9]) * hz
	return { cx - ex, cy - ey, cz - ez, cx + ex, cy + ey, cz + ez }
end

return HubCamera
