-- ModuleScript : ReplicatedStorage/Shared/Heist
-- Règles PURES du vol d'œufs dans les nids (audit C, décisions utilisateur du 2026-12-10 : vol plus dur, rareté verrouillée selon la progression,
-- délai par joueur, réapparition réglée, accélérateurs plafonnés). Aucun service Roblox : Main applique ces décisions, les tests les vérifient.
--   * zone sûre : aucun vol à moins de Config.GUARD.safeRadius de l'entrée d'un territoire gardé ; le porteur d'un œuf de ce territoire n'y est plus à l'abri ;
--   * verrou de rareté : un œuf de nid n'est prenable que s'il est au plus `lockSteps` raretés PUBLIÉES au-dessus de la meilleure rareté de pet obtenue
--     (aucun pet : Commun seulement). Le serveur refuse ; le nid garde son œuf ; un œuf intact depuis `staleSeconds` est remplacé (aucun nid bloqué) ;
--   * délai par joueur et par territoire (Mara 60 s, Zed 120 s), mémorisé dans le profil (champ `heist`, sans changement de version) ;
--   * réapparition : Config.TERR[terr].respawn = { min, max } secondes (avant : une formule codée en dur qui ignorait ce réglage) ;
--   * revente d'un œuf de nid : min(25 % du prix, 3 min de revenu) ; œufs Légendaire du Château : 3 par jour UTC, au-delà Épique.
-- Style projet : pas de `+=`, pas de `continue`, pas de math.atan2.
local Heist = {}

Heist.CFG = {
	cooldown = { wild = 0, gusNW = 0, gusSW = 0, mara = 60, zed = 120 }, -- secondes entre deux vols d'un MÊME joueur dans ce territoire
	lockSteps = { wild = 2, gusNW = 2, gusSW = 2, mara = 1, zed = 1 }, -- raretés publiées au-dessus de la meilleure rareté de pet obtenue (Gus : un débutant prend Commun et Peu commun)
	staleSeconds = 150, -- œuf de nid intact depuis 150 s : remplacé par un nouveau tirage
	sellRatio = 0.25, sellMinutes = 3, -- revente d'un œuf volé dans un nid : min(25 % du prix, 3 min de revenu)
	castleLegendPerDay = 3, castleFallbackTier = 4, -- œufs Légendaire (et plus) du coffre du Château par jour UTC ; au-delà : Épique
	cooldownMax = 600, -- borne d'assainissement d'un délai lu dans la sauvegarde
}

local function num(v, d)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return d
	end
	return v
end

-- Meilleure rareté de pet obtenue, d'après le pokédex `dex` ({ ["indice d'espèce"] = ... }). 0 = aucun pet.
function Heist.bestTier(Config, dex)
	local best = 0
	if type(dex) == "table" then
		for k in pairs(dex) do
			local p = Config.PETS[tonumber(k) or 0]
			if p and type(p.tier) == "number" and p.tier > best then
				best = p.tier
			end
		end
	end
	return best
end

-- Rareté maximale prenable : `steps` raretés publiées au-dessus de `best` (best = 0 : la première rareté publiée, Commun). Jamais au-dessus de TIER_COUNT.
function Heist.capTier(Config, best, steps)
	local t = math.max(0, math.floor(num(best, 0)))
	local n = math.max(0, math.floor(num(steps, 1)))
	local cap = t
	for _ = 1, n do
		local nx = Config.nextLiveTier(cap)
		if not nx then
			break
		end
		cap = nx
	end
	if cap < 1 then
		cap = 1
	end
	return math.min(cap, Config.TIER_COUNT)
end

function Heist.capFor(Config, best, terr)
	return Heist.capTier(Config, best, Heist.CFG.lockSteps[terr] or 1)
end

-- Délai restant (s) avant un nouveau vol de ce joueur dans ce territoire. `cd` = { [terr] = horodatage de fin } (temps Unix du serveur).
function Heist.cooldownLeft(cd, terr, now)
	if type(cd) ~= "table" then
		return 0
	end
	return math.max(0, num(cd[terr], 0) - num(now, 0))
end

function Heist.startCooldown(cd, terr, now)
	local sec = Heist.CFG.cooldown[terr] or 0
	if sec > 0 and type(cd) == "table" then
		cd[terr] = num(now, 0) + sec
	end
	return sec
end

-- Le point (x, z) est-il dans la zone sûre de l'entrée du territoire `terr` (territoire GARDÉ seulement) ?
function Heist.inSafeEntry(Config, terr, x, z)
	local t = Config.TERR[terr]
	if not t or (t.guards or 0) <= 0 then
		return false
	end
	local ex, ez = Config.territoryEntry(terr)
	return math.sqrt((num(x, 0) - ex) ^ 2 + (num(z, 0) - ez) ^ 2) < Config.GUARD.safeRadius
end

-- Décision complète d'un vol de nid. ctx = { terr, tier, best, x, z, now, cd }. Retourne (code, info) :
--   "ok" ; "safe" (dans la zone sûre de l'entrée) ; "cooldown" (info = secondes restantes) ; "locked" (info = rareté maximale prenable).
-- L'ordre est fixe (zone sûre, délai, verrou) : le message affiché est toujours le plus utile.
function Heist.decide(Config, ctx)
	if Heist.inSafeEntry(Config, ctx.terr, ctx.x, ctx.z) then
		return "safe", nil
	end
	local left = Heist.cooldownLeft(ctx.cd, ctx.terr, ctx.now)
	if left > 0 then
		return "cooldown", math.ceil(left)
	end
	local cap = Heist.capFor(Config, ctx.best, ctx.terr)
	if type(ctx.tier) ~= "number" or ctx.tier > cap then
		return "locked", cap
	end
	return "ok", cap
end

-- Durée de réapparition d'un nid (Config.TERR[terr].respawn = { min, max }), `r` dans [0, 1). Repli : 20 à 30 s.
function Heist.respawn(Config, terr, r)
	local t = Config.TERR[terr]
	local rs = t and t.respawn
	local a, b = 20, 30
	if type(rs) == "table" and type(rs[1]) == "number" and type(rs[2]) == "number" then
		a, b = math.min(rs[1], rs[2]), math.max(rs[1], rs[2])
	end
	return a + math.max(0, math.min(1, num(r, 0))) * (b - a)
end

-- Revente d'un œuf : `stolen` = œuf pris dans un nid. Valeur normale = Config.eggSellValue(tier) ; œuf volé : plafonnée à sellMinutes min de revenu
-- (plancher : 1 pièce, jamais plus que la valeur normale).
function Heist.sellValue(Config, tier, incomePerSec, stolen)
	local base = Config.eggSellValue(tier)
	if not stolen then
		return base
	end
	local cap = math.max(1, num(incomePerSec, 0) * 60 * Heist.CFG.sellMinutes)
	return math.max(1, math.floor(math.min(base, cap)))
end

-- Œuf du coffre du Château : au-delà de castleLegendPerDay œufs Légendaire+ dans le jour UTC, la rareté retombe à castleFallbackTier.
-- h = profil.heist (modifié : day, cl) ; retourne la rareté donnée.
function Heist.castleEgg(Config, h, tier, nowUnix)
	local day = math.floor(num(nowUnix, 0) / 86400)
	if h.day ~= day then
		h.day, h.cl = day, 0
	end
	local legend = Config.TIER_GATE and Config.TIER_GATE.announce or 5 -- Légendaire (seuil des annonces, pas de nombre codé en dur)
	if type(tier) ~= "number" or tier < legend then
		return tier
	end
	if (h.cl or 0) >= Heist.CFG.castleLegendPerDay then
		return Config.liveEggTier(Heist.CFG.castleFallbackTier)
	end
	h.cl = (h.cl or 0) + 1
	return tier
end

-- Assainit le champ `heist` d'un profil (idempotent) : { cd = { [terr] = fin }, day, cl }. Un territoire inconnu ou un délai absurde est ignoré.
function Heist.sanitize(Config, saved, nowUnix)
	local out = { cd = {}, day = 0, cl = 0 }
	if type(saved) ~= "table" then
		return out
	end
	local now = num(nowUnix, 0)
	if type(saved.cd) == "table" then
		for terr, v in pairs(saved.cd) do
			if type(terr) == "string" and Config.TERR[terr] and type(v) == "number" and v == v and v > now and v <= now + Heist.CFG.cooldownMax then
				out.cd[terr] = v
			end
		end
	end
	out.day = math.max(0, math.floor(num(saved.day, 0)))
	out.cl = math.max(0, math.min(Heist.CFG.castleLegendPerDay, math.floor(num(saved.cl, 0))))
	return out
end

-- Texte du refus (le client n'a rien à décider).
function Heist.refusal(Config, code, info)
	if code == "safe" then
		return "🚧 Trop près de l'entrée : avance vers le nid pour chiper l'œuf."
	elseif code == "cooldown" then
		return "⏳ Les gardiens t'ont à l'œil : attends " .. tostring(info) .. " s avant de rechiper ici."
	elseif code == "locked" then
		local nm = Config.TIERS[info] and Config.TIERS[info].name or "?"
		return "🔒 Œuf trop précieux pour toi (maximum : " .. nm .. "). Fais éclore un pet " .. nm .. " pour viser plus haut."
	end
	return ""
end

return Heist
