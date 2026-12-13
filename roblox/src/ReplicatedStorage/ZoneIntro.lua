-- ModuleScript : ReplicatedStorage/Shared/ZoneIntro
-- Cinématique de PREMIÈRE ENTRÉE dans chaque zone (mission vol/gardiens, point 4) : une fois par joueur, mémorisée dans le profil (d.cine[id], liste
-- blanche ZoneIntro.IDS : aucun changement de version, un ancien profil n'a simplement rien vu), caméras DÉFINIES EN CODE (positions relatives au
-- centre de la zone, pas de pièce posée dans Studio), passable (bouton « Passer », Entrée, manette B : Cinematics.client), jamais bloquante (le joueur
-- garde son personnage, la caméra est rendue quoi qu'il arrive). Jouée seulement au calme : ni œuf porté, ni poursuite, ni coup reçu récent,
-- ni autre cinématique.
-- PUR (positions = nombres) : testé hors de Roblox (tests/volgardes.luau). Le client calcule l'ancre (CFrame du centre) avec ZoneIntro.center.
local ZoneIntro = {}

ZoneIntro.enabled = true
ZoneIntro.minGap = 25 -- secondes au moins entre deux cinématiques de zone (deux zones voisines ne s'enchaînent pas)

-- Ordre de détection : les zones les plus petites d'abord (le salon du château est hors de la carte).
ZoneIntro.ZONES = {
	{ key = "hall", id = "zone_hall", title = "🏰 Le salon du Château" },
	{ key = "wild", id = "zone_wild", title = "🌿 L'enclos sauvage" },
	{ key = "gus", id = "zone_gus", title = "🌾 La ferme de Gus" },
	{ key = "mara", id = "zone_mara", title = "🌲 Le bois de Mara" },
	{ key = "zed", id = "zone_zed", title = "🏯 La citadelle de Zed" },
	{ key = "arena", id = "zone_arena", title = "⚔️ L'arène des pets" },
}

ZoneIntro.IDS = {}
for _, z in ipairs(ZoneIntro.ZONES) do
	ZoneIntro.IDS[#ZoneIntro.IDS + 1] = z.id
end

function ZoneIntro.isId(id)
	for _, z in ipairs(ZoneIntro.ZONES) do
		if z.id == id then
			return true
		end
	end
	return false
end

local function byKey(key)
	for _, z in ipairs(ZoneIntro.ZONES) do
		if z.key == key then
			return z
		end
	end
	return nil
end

-- Plans (repère du centre de la zone : x à droite, y en haut, z vers la caméra) : survol d'ensemble puis plan rapproché, 6 à 7 s au total.
local SHOTS = {
	hall = {
		{ pos = { 0, 14, 30 }, look = { 0, 4, 0 }, toPos = { 0, 10, 20 }, dur = 3.2, text = "Le salon du Château : neuf créatures légendaires veillent ici." },
		{ pos = { 16, 7, 10 }, look = { 0, 3, -6 }, toPos = { 8, 6, 4 }, dur = 3, text = "La Porte de l'Arène mène aux salles à pièges ; la sortie te ramène dehors." },
	},
	wild = {
		{ pos = { 0, 16, 26 }, look = { 0, 1, 0 }, toPos = { 0, 11, 18 }, dur = 3, text = "L'enclos sauvage : des œufs communs, sans gardien. Parfait pour s'entraîner !" },
		{ pos = { 12, 5, 8 }, look = { 0, 1, 0 }, toPos = { 6, 4, 6 }, dur = 3, text = "Maintiens le bouton devant un œuf, puis rapporte-le à ta base." },
	},
	gus = {
		{ pos = { 0, 30, 52 }, look = { 0, 2, 0 }, toPos = { 0, 22, 38 }, dur = 3.4, text = "La ferme de Gus : si son chien t'attrape, retour à ta base (tu gardes ton œuf)." },
		{ pos = { 22, 8, 20 }, look = { 0, 2, -4 }, toPos = { 12, 7, 14 }, dur = 3, text = "Plus tu fais éclore de raretés, plus ses œufs précieux deviennent chipables." },
	},
	mara = {
		{ pos = { 0, 32, 60 }, look = { 0, 4, 0 }, toPos = { 0, 22, 42 }, dur = 3.4, text = "Le bois de Mara : ses loups patrouillent dans tous les sens et te poursuivent." },
		{ pos = { -20, 9, 18 }, look = { 0, 3, -4 }, toPos = { -12, 7, 12 }, dur = 3, text = "Ne traîne pas à l'entrée : il faut aller jusqu'au nid. Puis file !" },
	},
	zed = {
		{ pos = { 0, 36, 58 }, look = { 0, 6, 0 }, toPos = { 0, 26, 40 }, dur = 3.4, text = "La citadelle de Zed : trois ours, des pièges, et ils se coupent la route." },
		{ pos = { 18, 10, 16 }, look = { 0, 4, -4 }, toPos = { 10, 8, 10 }, dur = 3, text = "Ici dorment les œufs les plus rares du royaume… pour les Chipeurs aguerris." },
	},
	arena = {
		{ pos = { 0, 26, 58 }, look = { 0, 3, 0 }, toPos = { 0, 18, 40 }, dur = 3.2, text = "L'arène des pets : la Tour des Dresseurs, duels et combats classés." },
		{ pos = { 18, 7, 14 }, look = { 0, 3, -4 }, toPos = { 10, 6, 10 }, dur = 3, text = "Forme ton équipe dans le menu Combat, puis défie la tour !" },
	},
}

-- Centre (x, y, z) d'une zone. `hall` = { x, y, z } du salon (attribut serveur HallCenter) ou nil. Gus : le territoire de Gus le plus proche de (px, pz).
function ZoneIntro.center(Config, key, px, pz, hall)
	if key == "hall" then
		if type(hall) == "table" then
			return hall.x, hall.y, hall.z
		end
		return nil
	elseif key == "arena" then
		local A = Config.Map2.arena
		return A.x, 0, A.z
	elseif key == "wild" then
		local t = Config.TERR.wild
		return t.x, 0, t.z
	end
	local rival = (key == "gus" and 1) or (key == "mara" and 2) or (key == "zed" and 3) or nil
	if not rival then
		return nil
	end
	local best, bd = nil, math.huge
	for _, t in ipairs(Config.rivalTerritories(rival)) do
		local d = ((px or t.x) - t.x) ^ 2 + ((pz or t.z) - t.z) ^ 2
		if d < bd then
			best, bd = t, d
		end
	end
	if not best then
		return nil
	end
	local y = (Config.terrHeight and Config.terrHeight(best.key)) or (rival == 3 and Config.rivalHeight(3)) or 0
	return best.x, y, best.z
end

-- Zone où se trouve (x, z) : clé ou nil. Territoires : à l'intérieur du disque (rayon r) ; arène : rayon du colisée ; salon : `inHall` (calculé par l'appelant).
function ZoneIntro.zoneAt(Config, x, z, inHall)
	if inHall then
		return "hall"
	end
	if type(x) ~= "number" or type(z) ~= "number" then
		return nil
	end
	for _, key in ipairs(Config.TERR_ORDER) do
		local t = Config.TERR[key]
		if (x - t.x) ^ 2 + (z - t.z) ^ 2 <= t.r * t.r then
			if t.rival == 0 then
				return "wild"
			end
			return (t.rival == 1 and "gus") or (t.rival == 2 and "mara") or "zed"
		end
	end
	local A = Config.Map2.arena
	if (x - A.x) ^ 2 + (z - A.z) ^ 2 <= A.r * A.r then
		return "arena"
	end
	return nil
end

-- Faut-il jouer la cinématique de cette zone maintenant ? ctx = { seen = { [id] = true }, carrying, chased, hurtRecently, busy, lastAt, now }.
function ZoneIntro.shouldPlay(key, ctx)
	local z = byKey(key)
	if not (ZoneIntro.enabled and z and type(ctx) == "table") then
		return false
	end
	if type(ctx.seen) == "table" and ctx.seen[z.id] then
		return false
	end
	if ctx.carrying or ctx.chased or ctx.hurtRecently or ctx.busy then
		return false
	end
	if type(ctx.lastAt) == "number" and type(ctx.now) == "number" and ctx.now - ctx.lastAt < ZoneIntro.minGap then
		return false
	end
	return true
end

-- Définition Cinema (id, shots) d'une zone : ancre « world » (le client fournit ctx.cf = centre de la zone). Durée totale <= 8 s.
function ZoneIntro.def(key)
	local z = byKey(key)
	local src = SHOTS[key]
	if not (z and src) then
		return nil
	end
	local shots = {}
	for i, sh in ipairs(src) do
		shots[i] = { anchor = "world", pos = sh.pos, look = sh.look, toPos = sh.toPos, dur = sh.dur, text = sh.text, title = (i == 1) and z.title or nil }
	end
	return { id = z.id, shots = shots }
end

function ZoneIntro.title(id)
	for _, z in ipairs(ZoneIntro.ZONES) do
		if z.id == id then
			return z.title
		end
	end
	return nil
end

return ZoneIntro
