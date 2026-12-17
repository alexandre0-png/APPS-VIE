-- ModuleScript : ReplicatedStorage/Shared/TourPlan   (lot 24, G_SUIVI_DEMANDES P4-4)
-- PLAN PUR de la CINÉMATIQUE DE DÉPART (visite guidée : 5 lieux essentiels, 14 s ; refonte « début de jeu sans friction », ex-10 lieux en 34 s) : aucun service Roblox, aucune Instance, déterministe, jamais d'erreur.
-- Les positions de caméra sont DÉRIVÉES des repères réels de la carte (Config.Map2, Config.TERR, Config.CAROUSEL, MapGeo.groundY, base du joueur),
-- jamais écrites en dur ; un repère absent ou invalide prend un repli documenté (REPLI ci-dessous) et le plan reste complet (#ORDER prises).
-- Passable d'UN appui (toucher, clic, n'importe quelle touche, bouton) dès la première image : skipOnTap = true.
-- Toutes les prises sont en coordonnées MONDE (ancre « abs » de Cinematics.client = CFrame identité) : le client n'a qu'à appliquer pos/look.
-- Sous-titres : courts (<= TEXT_MAX caractères), affichés en ÉCRAN par Cinematics (bandeau bas), jamais en 3D : rien ne passe à travers un mur.
-- Entrées :
--   TourPlan.build(Config, geo, base) -> { id = "tour", shots = {...}, fallbacks = { clé du lieu = true si repli } }
--     geo  = MapGeo.new(Config) (facultatif : sans lui, sol à 0) ;
--     base = { x, y, z, fx, fz } centre de la base du joueur et direction de sa FAÇADE (vers la place, = LookVector de PlotCF) ; facultatif :
--            repli = MapGeo.bases[1] (ou Config.Map2.bases[1], ou l'origine) avec une façade tournée vers la place.
--   TourPlan.shouldAutoPlay(state, ctx) -> bool, raison : première arrivée d'un profil neuf, jamais déjà vue, jamais en combat / château / danger.
--   TourPlan.seen(state) -> bool (profil corrompu : tout ce qui n'est pas exactement `true` vaut « pas vue »).
--   TourPlan.check(plan) -> ok, message : contrôle de cohérence (tests et client avant lecture).
-- Pas de += ni de continue (lanceur lupa).
local TourPlan = {}

TourPlan.ID = "tour"
TourPlan.SHOT_SECONDS = 2.8 -- durée d'une prise (5 prises : 14 s, passables à tout moment)
TourPlan.TEXT_MAX = 84 -- longueur maximale d'un sous-titre (lisible sur téléphone en 2 lignes)
TourPlan.MAX_TOTAL = 15 -- demande utilisateur : visite de 15 s au plus
-- Ordre de la visite : la base, la boutique, puis l'enclos sauvage (premier vol), les domaines gardés et l'arène. Les autres lieux (maison, vente,
-- améliorations, carrousel, kiosque) gardent leur prise calculée dans `build` (plan.extra) mais ne sont plus filmés : le tutoriel y mène au bon moment.
TourPlan.ORDER = { "base", "shop", "pen", "wild", "arena" }
TourPlan.PLACES = {
	base = { title = "Ta base", text = "Voici ta base : rapporte-y tes œufs, ils y éclosent." },
	house = { title = "Ta maison", text = "Ta maison grandit avec tes pets : plus elle est grande, plus tu gagnes." },
	sell = { title = "Vendre", text = "Vends un œuf ou un pet depuis le menu Pets : pièces gagnées, place libérée." },
	upgrades = { title = "Améliorations", text = "Agrandis ta base et protège-la des voleurs : clôture, alarme, caméra." },
	shop = { title = "La boutique", text = "La halle : œufs, bonus et objets contre tes pièces." },
	eggs = { title = "Les œufs", text = "Au carrousel, chaque œuf affiche sa rareté et son prix : achète, puis fais éclore." },
	kiosk = { title = "Le kiosque", text = "Le kiosque et ses vendeurs : chaque étal a sa spécialité." },
	pen = { title = "L'enclos sauvage", text = "L'enclos sauvage : des œufs sans gardien. Commence ici !" },
	wild = { title = "Les zones sauvages", text = "Les domaines des brigands : œufs plus rares, gardiens aux aguets !" },
	arena = { title = "L'arène", text = "L'arène : fais combattre tes pets et grimpe la tour des Dresseurs." },
}

local function isNum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function point(t)
	if type(t) == "table" and isNum(t.x) and isNum(t.z) then
		return t.x, t.z
	end
	return nil
end

local function groundAt(geo, x, z)
	if type(geo) == "table" and type(geo.groundY) == "function" then
		local ok, y = pcall(geo.groundY, x, z)
		if ok and isNum(y) then
			return y
		end
	end
	return 0
end

-- Direction horizontale normalisée (dx, dz) ; repli (0, 1) si nulle.
local function norm(dx, dz)
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 1e-6 then
		return 0, 1
	end
	return dx / d, dz / d
end

-- Prise « travelling avant » sur un point (x, y, z) : la caméra part de `dist` studs dans la direction (dx, dz) à `h` au-dessus du point et
-- avance de 30 %, en visant `lookH` au-dessus du point.
local function framing(x, y, z, dx, dz, dist, h, lookH)
	local nx, nz = norm(dx, dz)
	local far, near = dist, dist * 0.7
	return { x + nx * far, y + h, z + nz * far }, { x + nx * near, y + h * 0.78, z + nz * near }, { x, y + lookH, z }
end

-- Base du joueur : { x, y, z, fx, fz } (façade normalisée) ; repli sur la première base de la carte, façade vers la place.
function TourPlan.resolveBase(Config, geo, base)
	if type(base) == "table" and isNum(base.x) and isNum(base.z) then
		local fx, fz = norm(isNum(base.fx) and base.fx or 0, isNum(base.fz) and base.fz or 0)
		if not (isNum(base.fx) and isNum(base.fz)) or (math.abs(base.fx) + math.abs(base.fz)) < 1e-6 then
			fx, fz = norm(-base.x, -base.z)
		end
		return { x = base.x, y = isNum(base.y) and base.y or groundAt(geo, base.x, base.z), z = base.z, fx = fx, fz = fz }, false
	end
	local gb = type(geo) == "table" and type(geo.bases) == "table" and geo.bases[1] or nil
	if type(gb) == "table" and isNum(gb.x) and isNum(gb.z) and isNum(gb.fx) and isNum(gb.fz) then
		return { x = gb.x, y = groundAt(geo, gb.x, gb.z), z = gb.z, fx = gb.fx, fz = gb.fz }, true
	end
	local M = type(Config) == "table" and type(Config.Map2) == "table" and Config.Map2 or {}
	local bx, bz = point(type(M.bases) == "table" and M.bases[1] or nil)
	if not bx then
		bx, bz = 0, -140
	end
	local fx, fz = norm(-bx, -bz)
	return { x = bx, y = groundAt(geo, bx, bz), z = bz, fx = fx, fz = fz }, true
end

-- Point local de la base (lx à droite, lz vers l'ARRIÈRE : la façade est -Z local, comme PlotCF) -> monde.
local function baseWorld(b, lx, lz)
	local rx, rz = -b.fz, b.fx -- vecteur « droite » d'une façade (fx, fz)
	return b.x + rx * lx - b.fx * lz, b.z + rz * lx - b.fz * lz
end

function TourPlan.build(Config, geo, base)
	local C = type(Config) == "table" and Config or {}
	local M = type(C.Map2) == "table" and C.Map2 or {}
	local plazaX, plazaZ = point(M.plaza)
	if not plazaX then
		plazaX, plazaZ = 0, 0
	end
	local fallbacks = {}
	local b, baseFallback = TourPlan.resolveBase(C, geo, base)
	if baseFallback then
		fallbacks.base = true
	end
	local byKey = {}
	local function add(key, pos, toPos, look)
		local p = TourPlan.PLACES[key]
		byKey[key] = { key = key, anchor = "abs", pos = pos, toPos = toPos, look = look, toLook = look, dur = TourPlan.SHOT_SECONDS, text = p.text, place = p.title, fade = true }
	end
	-- Repère d'un lieu de la carte : (x, z) ou le repli donné (et le lieu est noté dans `fallbacks`).
	local function landmark(key, t, fbx, fbz)
		local x, z = point(t)
		if x then
			return x, z
		end
		fallbacks[key] = true
		return fbx, fbz
	end

	-- 1. Base : vue haute de face (devant = côté place).
	do
		local p1, p2, lk = framing(b.x, b.y, b.z, b.fx, b.fz, 48, 30, 2)
		add("base", p1, p2, lk)
	end
	-- 2. Maison : au fond de la base (z local +16), vue depuis l'avant-droit de la base.
	do
		local hx, hz = baseWorld(b, 0, 16)
		local dx, dz = baseWorld(b, 14, -14)
		local p1, p2, lk = framing(hx, b.y, hz, dx - hx, dz - hz, 30, 14, 5)
		add("house", p1, p2, lk)
	end
	-- 3. Vendre : les emplacements d'œufs (Config.padLocal(1..5), première rangée), vus de près.
	do
		local lx, lz = -18, -4
		if type(C.padLocal) == "function" then
			local ok, ax, az = pcall(C.padLocal, 3)
			if ok and isNum(ax) and isNum(az) then
				lx, lz = ax, az
			else
				fallbacks.sell = true
			end
		else
			fallbacks.sell = true
		end
		local px, pz = baseWorld(b, lx, lz)
		local dx, dz = baseWorld(b, lx - 6, lz - 12)
		local p1, p2, lk = framing(px, b.y, pz, dx - px, dz - pz, 16, 9, 1)
		add("sell", p1, p2, lk)
	end
	-- 4. Améliorations : la base entière vue de trois quarts arrière (clôtures, portail, protections tout autour).
	do
		local dx, dz = baseWorld(b, -30, 26)
		local p1, p2, lk = framing(b.x, b.y, b.z, dx - b.x, dz - b.z, 44, 26, 0)
		add("upgrades", p1, p2, lk)
	end
	-- 5. Boutique : la halle (Config.Map2.hall), vue depuis la place, sous le toit.
	do
		local x, z = landmark("shop", M.hall, plazaX - 40, plazaZ)
		local y = groundAt(geo, x, z)
		local p1, p2, lk = framing(x, y, z, plazaX - x, plazaZ - z, 34, 9, 4)
		add("shop", p1, p2, lk)
	end
	-- 6. Œufs : le carrousel (Config.CAROUSEL), vu en plongée.
	do
		local x, z = landmark("eggs", C.CAROUSEL, plazaX + 10, plazaZ)
		local y = groundAt(geo, x, z)
		local p1, p2, lk = framing(x, y, z, 0.35, 1, 24, 14, 3)
		add("eggs", p1, p2, lk)
	end
	-- 7. Kiosque (Config.Map2.kiosk), vu depuis le sud de la place.
	do
		local x, z = landmark("kiosk", M.kiosk, plazaX + 14, plazaZ + 22)
		local y = groundAt(geo, x, z)
		local p1, p2, lk = framing(x, y, z, 0.5, 1, 30, 12, 5)
		add("kiosk", p1, p2, lk)
	end
	-- 8. Enclos sauvage (Config.TERR.wild, sinon Config.Map2.wildPen).
	do
		local terr = type(C.TERR) == "table" and C.TERR.wild or nil
		local x, z = point(terr)
		if not x then
			x, z = landmark("pen", M.wildPen, plazaX + 75, plazaZ - 105)
		end
		local y = groundAt(geo, x, z)
		local p1, p2, lk = framing(x, y, z, plazaX - x, plazaZ - z, 34, 18, 1)
		add("pen", p1, p2, lk)
	end
	-- 9. Zones sauvages : le domaine de Gus le plus proche (Config.TERR.gusNW), vu de haut depuis la place (gardien et nids dans le champ).
	do
		local terr = type(C.TERR) == "table" and C.TERR.gusNW or nil
		local x, z = landmark("wild", terr, plazaX - 95, plazaZ - 80)
		local y = groundAt(geo, x, z)
		local p1, p2, lk = framing(x, y, z, plazaX - x, plazaZ - z, 70, 40, 0)
		add("wild", p1, p2, lk)
	end
	-- 10. Arène (Config.Map2.arena), vue depuis son entrée.
	do
		local a = M.arena
		local x, z = landmark("arena", a, plazaX - 265, plazaZ + 165)
		local ex, ez = point(type(a) == "table" and a.entry or nil)
		if not ex then
			ex, ez = plazaX, plazaZ
		end
		local y = groundAt(geo, x, z)
		local r = type(a) == "table" and isNum(a.r) and a.r or 42
		local p1, p2, lk = framing(x, y, z, ex - x, ez - z, r + 34, 34, 2)
		add("arena", p1, p2, lk)
	end
	local shots, extra, filmed = {}, {}, {}
	for _, key in ipairs(TourPlan.ORDER) do
		shots[#shots + 1] = byKey[key]
		filmed[key] = true
	end
	for key, shot in pairs(byKey) do
		if not filmed[key] then
			extra[key] = shot
		end
	end
	return { id = TourPlan.ID, shots = shots, extra = extra, fallbacks = fallbacks, skipOnTap = true }
end

-- Déjà vue ? Seul `true` compte (profil corrompu : chaîne, nombre, table -> « pas vue », jamais d'erreur).
function TourPlan.seen(state)
	return type(state) == "table" and type(state.cine) == "table" and state.cine[TourPlan.ID] == true
end

-- Lecture automatique au premier lancement ? state = instantané client (story.ch, hatched, cine) ; ctx = { enabled, battle, castle, carrying, chased, dead, busy }.
-- Profil NEUF seulement (chapitre 0, aucune éclosion) : un joueur existant peut la lancer depuis le menu Plus, jamais imposée.
function TourPlan.shouldAutoPlay(state, ctx)
	local c = type(ctx) == "table" and ctx or {}
	if c.enabled ~= true then
		return false, "désactivée"
	end
	if type(state) ~= "table" then
		return false, "état absent"
	end
	if TourPlan.seen(state) then
		return false, "déjà vue"
	end
	local story = type(state.story) == "table" and state.story or {}
	if story.ch ~= 0 or state.hatched ~= 0 then
		return false, "profil existant"
	end
	return TourPlan.canPlayNow(c)
end

-- Conditions de lecture (automatique OU depuis le menu) : jamais en combat, au château, avec un œuf porté, poursuivi, mort ou pendant une autre cinématique.
function TourPlan.canPlayNow(ctx)
	local c = type(ctx) == "table" and ctx or {}
	if c.battle == true then
		return false, "combat"
	end
	if c.castle == true then
		return false, "château"
	end
	if c.carrying == true or c.chased == true or c.dead == true then
		return false, "danger"
	end
	if c.busy == true then
		return false, "occupé"
	end
	return true, "ok"
end

function TourPlan.check(plan)
	if type(plan) ~= "table" or type(plan.shots) ~= "table" then
		return false, "plan invalide"
	end
	if #plan.shots ~= #TourPlan.ORDER then
		return false, "nombre de prises"
	end
	local total = 0
	for i, s in ipairs(plan.shots) do
		if type(s) ~= "table" or s.key ~= TourPlan.ORDER[i] or s.anchor ~= "abs" then
			return false, "prise " .. i .. " inattendue"
		end
		for _, v in ipairs({ s.pos, s.toPos, s.look }) do
			if type(v) ~= "table" or not (isNum(v[1]) and isNum(v[2]) and isNum(v[3])) then
				return false, "prise " .. i .. " : coordonnées invalides"
			end
		end
		if s.pos[2] <= s.look[2] then
			return false, "prise " .. i .. " : caméra sous le point visé"
		end
		if type(s.text) ~= "string" or s.text == "" or utf8.len(s.text) == nil or utf8.len(s.text) > TourPlan.TEXT_MAX then
			return false, "prise " .. i .. " : sous-titre trop long ou vide"
		end
		if not isNum(s.dur) or s.dur <= 0 then
			return false, "prise " .. i .. " : durée"
		end
		total = total + s.dur
	end
	if total > TourPlan.MAX_TOTAL then
		return false, "durée totale"
	end
	return true, ""
end

return TourPlan
