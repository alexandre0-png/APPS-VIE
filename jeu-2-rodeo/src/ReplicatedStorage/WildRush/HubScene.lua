-- HubScene : logique PURE de la scene du zoo (hub) : mise a l'echelle des modeles importes, emprise du pont, visibilite
-- hub/course, promenade des animaux dans leur enclos. Aucun service Roblox (tests Lune).
-- Retour v87 « le bateau n'apparait pas ; sans JOUER on est bloque pres d'un canon sur une grande ligne droite » :
--  * les FBX de blender/make_structures.py (bateau, enclos, canon) sont exportes en centimetres (UnitScaleFactor = 1) :
--    Roblox les importe ~100x trop grands (canon deja corrige dans Track.new). Un bateau de ~3 800 studs centre sur le pont :
--    le joueur pose « sur le pont » etait en fait DANS la coque geante, traversait le maillage et tombait 160 studs plus bas
--    sur la piste (sol a Y = 0, pile sous le hub) : le canon et la ligne droite. La camera du hub suit le joueur : on ne
--    voyait donc jamais le bateau.
--  * ici : cibles de taille derivees des formes de repli (BoatFactory.buildHull : coque 62 x 40, enclos 11 x 11).
local HubScene = {}

HubScene.PenTarget = 11 -- studs : plus grande dimension horizontale d'un enclos (repli : 11 x 11)
HubScene.PenGauge = { 8, 16 } -- apres mise a l'echelle, hors de cet intervalle => enclos procedural
HubScene.BoatGauge = { 60, 170 } -- longueur du bateau apres mise a l'echelle, sinon coque procedurale
HubScene.BoatMargin = 1.06 -- marge : les coins du pont rectangulaire restent dans l'ellipse de la coque
HubScene.DeckHalfX = 31 -- demi-largeur des 4 colonnes d'enclos (Hub.PenColumns +-25,5 et demi-enclos 5,5)
HubScene.DeckHalfZ = 18 -- demi-profondeur des 3 rangees du pont d'origine (Hub.PenRows -12..12, demi-enclos 6)
HubScene.HubOffsetZ = 1500 -- le hub est loin DERRIERE la piste (la piste avance vers -Z) : jamais dans le champ
HubScene.HubHeight = 160
HubScene.WanderHalf = 3.2 -- studs : rayon de promenade d'un animal autour du centre de son enclos

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Facteur qui ramene la plus grande dimension HORIZONTALE (x, z) a target. 1 si les tailles sont invalides.
function HubScene.fitScale(ex: number, ez: number, target: number): number
	local longest = math.max(finite(ex, 0), finite(ez, 0))
	if longest <= 1e-6 or finite(target, 0) <= 0 then
		return 1
	end
	return target / longest
end

-- Facteur pour qu'une coque elliptique d'emprise ex x ez contienne le rectangle de demi-tailles hx, hz (coins inclus).
function HubScene.ellipseCover(ex: number, ez: number, hx: number, hz: number, margin: number?): number
	local a, b = finite(ex, 0) / 2, finite(ez, 0) / 2
	if a <= 1e-6 or b <= 1e-6 then
		return 1
	end
	local f = math.sqrt((hx / a) ^ 2 + (hz / b) ^ 2)
	return f * (margin or HubScene.BoatMargin)
end

function HubScene.inGauge(longest: number, gauge: { number }): boolean
	local v = finite(longest, -1)
	return v >= gauge[1] and v <= gauge[2]
end

-- Faut-il tourner le modele de 90 degres pour mettre sa longueur selon X (comme la coque de repli 62 x 40) ?
function HubScene.needsQuarterTurn(ex: number, ez: number): boolean
	return finite(ez, 0) > finite(ex, 0)
end

-- Hauteur du pont au-dessus du bas de la coque, d'apres le modele d'origine (Assets.Boat[i].Deck / Length en studs
-- natifs) et la longueur reelle apres mise a l'echelle.
function HubScene.deckHeight(stage: any, scaledLength: number): number
	if type(stage) ~= "table" or type(stage.Deck) ~= "number" or type(stage.Length) ~= "number" then
		return 0
	end
	return stage.Deck * finite(scaledLength, 0) / stage.Length
end

-- Emprise des enclos utilises (repere du bateau) : { minX, maxX, minZ, maxZ, cx, cz, span } ; rows = rangees occupees.
function HubScene.footprint(penCount: number, penRows: { number }, columns: number?): any
	local cols = columns or 4
	local n = math.max(math.floor(finite(penCount, 0)), 1)
	local rows = math.clamp(math.ceil(n / cols), 1, #penRows)
	local minZ, maxZ = penRows[1] - 6, penRows[rows] + 6
	local out = {
		minX = -HubScene.DeckHalfX,
		maxX = HubScene.DeckHalfX,
		minZ = minZ,
		maxZ = maxZ,
		cx = 0,
		cz = (minZ + maxZ) / 2,
		rows = rows,
	}
	out.span = math.max(out.maxX - out.minX, out.maxZ - out.minZ)
	return out
end

-- Boite englobante MONDE (alignee sur les axes) d'une liste de pieces. Chaque piece fournit CFrame:GetComponents() et
-- Size (x, y, z) : fonctionne sur les vraies BasePart comme sur des faux (tests). nil si aucune piece.
function HubScene.boundsOf(parts: { any })
	local b = nil
	for _, p in ipairs(parts) do
		local ok, cx, cy, cz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = pcall(function()
			return p.CFrame:GetComponents()
		end)
		if ok and type(cx) == "number" and p.Size then
			local hx, hy, hz = p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2
			local ex = math.abs(r00) * hx + math.abs(r01) * hy + math.abs(r02) * hz
			local ey = math.abs(r10) * hx + math.abs(r11) * hy + math.abs(r12) * hz
			local ez = math.abs(r20) * hx + math.abs(r21) * hy + math.abs(r22) * hz
			if not b then
				b = { math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge }
			end
			b[1], b[2], b[3] = math.min(b[1], cx - ex), math.min(b[2], cy - ey), math.min(b[3], cz - ez)
			b[4], b[5], b[6] = math.max(b[4], cx + ex), math.max(b[5], cy + ey), math.max(b[6], cz + ez)
		end
	end
	if b then
		b.sx, b.sy, b.sz = b[4] - b[1], b[5] - b[2], b[6] - b[3]
		b.cx, b.cy, b.cz = (b[1] + b[4]) / 2, (b[2] + b[5]) / 2, (b[3] + b[6]) / 2
	end
	return b
end

local function partsOf(model: any): { any }
	local out = {}
	local ok = pcall(function()
		if model:IsA("BasePart") then
			table.insert(out, model)
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(out, d)
			end
		end
	end)
	return ok and out or {}
end
HubScene.partsOf = partsOf

-- Met a l'echelle un modele pour que sa plus grande dimension horizontale vaille target (Model:ScaleTo, pivot fixe).
-- Retour : ok (taille finale dans gauge si fourni), longueur finale, facteur applique. Aucune erreur levee.
function HubScene.fitLongest(model: any, target: number, gauge: { number }?)
	local b = HubScene.boundsOf(partsOf(model))
	if not b then
		return false, 0, 1
	end
	local f = HubScene.fitScale(b.sx, b.sz, target)
	-- CAP LISSE des animaux du zoo (retour v95 R9 « les animaux tournent sur eux-memes ») : avec un petit rectangle de
	-- promenade, le cap derive d'un deplacement minuscule faisait des tours complets sur place. Desormais le cap ne suit la
	-- marche que si l'animal avance vraiment (vitesse >= MinTurnSpeed studs/s) et tourne au plus de MaxTurnRate rad/s ;
	-- un enclos trop petit (StillHalf) garde l'animal immobile, tourne vers les visiteurs (cap fixe par graine).
	HubScene.MinTurnSpeed = 0.6
	HubScene.MaxTurnRate = 2.2
	HubScene.StillHalf = 0.35

	local function wrapAngle(a: number): number
		return (a + math.pi) % (2 * math.pi) - math.pi
	end
	HubScene.wrapAngle = wrapAngle

	-- Nouveau cap : current vers target d'au plus maxRate * dt (chemin le plus court). Valeurs non finies : current garde.
	function HubScene.turnToward(current: number, target: number, dt: number, maxRate: number?): number
		local c = finite(current, 0)
		local t = finite(target, c)
		local step = math.max(finite(dt, 0), 0) * math.max(finite(maxRate, HubScene.MaxTurnRate), 0)
		local diff = wrapAngle(t - c)
		if math.abs(diff) <= step then
			return wrapAngle(t)
		end
		return wrapAngle(c + (diff > 0 and step or -step))
	end

	-- Un pas de promenade : etat { Heading, X, Z } (nil au premier appel) -> dx, dz, cap, nouvel etat. Deterministe.
	function HubScene.wanderStep(state: any, t: number, dt: number, seed: number, rect: any)
		local r = type(rect) == "table" and rect or {}
		local hx, hz = math.max(finite(r.hx, 0), 0), math.max(finite(r.hz, 0), 0)
		local s = type(state) == "table" and state or nil
		local rest = wrapAngle(finite(seed, 0) * 2.399) -- cap de repos (angle d'or : chaque enclos differe)
		if hx < HubScene.StillHalf and hz < HubScene.StillHalf then
			local cx, cz = finite(r.cx, 0), finite(r.cz, 0)
			local heading = s and HubScene.turnToward(s.Heading, rest, dt) or rest
			return cx, cz, heading, { Heading = heading, X = cx, Z = cz }
		end
		local dx, dz, target = HubScene.wanderIn(t, seed, r)
		if not s then
			return dx, dz, target, { Heading = target, X = dx, Z = dz }
		end
		local d = math.max(finite(dt, 0), 1e-3)
		local speed = math.sqrt((dx - s.X) ^ 2 + (dz - s.Z) ^ 2) / d
		local heading = s.Heading
		if speed >= HubScene.MinTurnSpeed then
			heading = HubScene.turnToward(s.Heading, target, d)
		end
		return dx, dz, heading, { Heading = heading, X = dx, Z = dz }
	end

	return HubScene.applyScale(model, f, gauge)
end

-- Applique un facteur f (relatif a la taille actuelle) puis mesure. ok = taille horizontale finale dans gauge.
function HubScene.applyScale(model: any, f: number, gauge: { number }?)
	local scaled = pcall(function()
		if math.abs(f - 1) > 1e-4 then
			model:ScaleTo(model:GetScale() * f)
		end
	end)
	local b = HubScene.boundsOf(partsOf(model))
	local longest = b and math.max(b.sx, b.sz) or 0
	local ok = scaled and b ~= nil and (gauge == nil or HubScene.inGauge(longest, gauge))
	return ok, longest, f
end

-- Visibilite attendue des elements de la scene selon le mode ("hub", "run", "end").
-- Hub : zoo seul (ni piste, ni canon, ni cavalier) ; course et ecran de fin : piste et canon, cavalier visible.
function HubScene.visibility(mode: string)
	if mode == "hub" then
		return { Track = false, Cannon = false, Boat = true, Rider = false }
	end
	return { Track = true, Cannon = true, Boat = false, Rider = true }
end

HubScene.PenHalf = 5.5 -- demi-cote interieur de l'enclos (clotures a +-5,5)
HubScene.FenceMargin = 0.3

-- Rayon de promenade d'un animal de demi-longueur halfLength (audit final E9 : l'elephant procedural de 4,5 de
-- demi-longueur + 3,2 de promenade traversait la cloture a 5,5). Le modele tourne : on prend sa plus grande demi-dimension.
function HubScene.wanderHalfFor(halfLength: number): number
	local h = finite(halfLength, 0)
	return math.clamp(HubScene.PenHalf - h - HubScene.FenceMargin, 0, HubScene.WanderHalf)
end

-- Promenade d'un animal dans son enclos : decalage (dx, dz) et cap (radians) au temps t, deterministe par graine.
-- Trajet doux (deux sinusoides de periodes premieres entre elles), toujours dans le carre de demi-cote half.
function HubScene.wander(t: number, seed: number, half: number?)
	local h = finite(half, HubScene.WanderHalf)
	local s = finite(seed, 0)
	local tt = finite(t, 0) * 0.35 + s * 1.7
	local dx = math.sin(tt * 0.61) * 0.7 + math.sin(tt * 1.37 + s) * 0.3
	local dz = math.cos(tt * 0.47 + s * 0.5) * 0.7 + math.sin(tt * 1.13) * 0.3
	-- derivee pour le cap (regarde dans le sens de la marche)
	local vx = math.cos(tt * 0.61) * 0.61 * 0.7 + math.cos(tt * 1.37 + s) * 1.37 * 0.3
	local vz = -math.sin(tt * 0.47 + s * 0.5) * 0.47 * 0.7 + math.cos(tt * 1.13) * 1.13 * 0.3
	return math.clamp(dx * h, -h, h), math.clamp(dz * h, -h, h), math.atan2(-vx, -vz)
end

-- Promenade dans un RECTANGLE (refonte C1 : ZooDeck.wanderRect, enclos de 15 studs, abri exclu) : rect = { cx, cz, hx, hz }
-- relatif au centre de l'enclos. Le centre de l'animal reste toujours dans [cx +- hx] x [cz +- hz] ; cap = sens de marche.
function HubScene.wanderIn(t: number, seed: number, rect: any)
	local r = type(rect) == "table" and rect or {}
	local cx, cz = finite(r.cx, 0), finite(r.cz, 0)
	local hx, hz = math.max(finite(r.hx, 0), 0), math.max(finite(r.hz, 0), 0)
	local ux, uz = HubScene.wander(t, seed, 1)
	local vx, vz = HubScene.wander(finite(t, 0) + 0.05, seed, 1)
	local dx = math.clamp(cx + ux * hx, cx - hx, cx + hx)
	local dz = math.clamp(cz + uz * hz, cz - hz, cz + hz)
	local mx, mz = (vx - ux) * hx, (vz - uz) * hz
	local heading = (math.abs(mx) + math.abs(mz) > 1e-6) and math.atan2(-mx, -mz) or 0
	return dx, dz, heading
end

-- CAP LISSE des animaux du zoo (retour v95 R9 « les animaux tournent sur eux-memes ») : avec un petit rectangle de
-- promenade, le cap derive d'un deplacement minuscule faisait des tours complets sur place. Desormais le cap ne suit la
-- marche que si l'animal avance vraiment (vitesse >= MinTurnSpeed studs/s) et tourne au plus de MaxTurnRate rad/s ;
-- un enclos trop petit (StillHalf) garde l'animal immobile, tourne vers les visiteurs (cap fixe par graine).
HubScene.MinTurnSpeed = 0.6
HubScene.MaxTurnRate = 2.2
HubScene.StillHalf = 0.35

local function wrapAngle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end
HubScene.wrapAngle = wrapAngle

-- Nouveau cap : current vers target d'au plus maxRate * dt (chemin le plus court). Valeurs non finies : current garde.
function HubScene.turnToward(current: number, target: number, dt: number, maxRate: number?): number
	local c = finite(current, 0)
	local t = finite(target, c)
	local step = math.max(finite(dt, 0), 0) * math.max(finite(maxRate, HubScene.MaxTurnRate), 0)
	local diff = wrapAngle(t - c)
	if math.abs(diff) <= step then
		return wrapAngle(t)
	end
	return wrapAngle(c + (diff > 0 and step or -step))
end

-- Un pas de promenade : etat { Heading, X, Z } (nil au premier appel) -> dx, dz, cap, nouvel etat. Deterministe.
function HubScene.wanderStep(state: any, t: number, dt: number, seed: number, rect: any)
	local r = type(rect) == "table" and rect or {}
	local hx, hz = math.max(finite(r.hx, 0), 0), math.max(finite(r.hz, 0), 0)
	local s = type(state) == "table" and state or nil
	local rest = wrapAngle(finite(seed, 0) * 2.399) -- cap de repos (angle d'or : chaque enclos differe)
	if hx < HubScene.StillHalf and hz < HubScene.StillHalf then
		local cx, cz = finite(r.cx, 0), finite(r.cz, 0)
		local heading = s and HubScene.turnToward(s.Heading, rest, dt) or rest
		return cx, cz, heading, { Heading = heading, X = cx, Z = cz }
	end
	local dx, dz, target = HubScene.wanderIn(t, seed, r)
	if not s then
		return dx, dz, target, { Heading = target, X = dx, Z = dz }
	end
	local d = math.max(finite(dt, 0), 1e-3)
	local speed = math.sqrt((dx - s.X) ^ 2 + (dz - s.Z) ^ 2) / d
	local heading = s.Heading
	if speed >= HubScene.MinTurnSpeed then
		heading = HubScene.turnToward(s.Heading, target, d)
	end
	return dx, dz, heading, { Heading = heading, X = dx, Z = dz }
end

return HubScene
