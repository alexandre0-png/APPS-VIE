-- ModuleScript : ReplicatedStorage/Shared/Defense (LOT 22 : protections de base achetables, règles PURES, aucun service Roblox)
-- Données : Config.PROTECTIONS. Serveur : ServerScriptService/Protections.lua (applique ces décisions) ; client : ProtectionsUi.client.lua (affichage seulement).
-- Profil `prot` = { lv = { [clé] = 0..3 }, wear = { [clé] = charges }, rb = { [clé] = niveaux payés en Robux }, day = jour UTC, rn = achats Robux ce jour }.
-- Le profil legacy `sec` (modules de Config.SECURITY achetés aux postes) compte comme le niveau 1 de la protection équivalente (champ `legacy`).
-- Une protection ne fait JAMAIS perdre un œuf ni un pet et ne rend JAMAIS un vol impossible : plafonds holdMax / failMax, jamais deux échecs de suite.
-- Style projet : pas de `+=`, pas de `continue`.
local Defense = {}

Defense.ORDER = { "fence", "door", "alarm", "camera", "laser", "efence", "guard" }

local function num(v, d)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return d
	end
	return v
end

local function int(v, lo, hi, d)
	local n = math.floor(num(v, d))
	if n < lo then
		return lo
	end
	if n > hi then
		return hi
	end
	return n
end

local function P(Config)
	return Config.PROTECTIONS
end

-- Assainit un profil sauvegardé (absent, corrompu, clés inconnues) ; `sec` (legacy) relève à 1 le niveau des protections équivalentes. Idempotent.
function Defense.sanitize(Config, saved, sec)
	local C = P(Config)
	local out = { lv = {}, wear = {}, rb = {}, day = 0, rn = 0 }
	local s = type(saved) == "table" and saved or {}
	local lv = type(s.lv) == "table" and s.lv or {}
	local wear = type(s.wear) == "table" and s.wear or {}
	local rb = type(s.rb) == "table" and s.rb or {}
	for _, key in ipairs(Defense.ORDER) do
		local k = C.kinds[key]
		local n = int(lv[key], 0, C.maxLevel, 0)
		if n == 0 and k.legacy and type(sec) == "table" and sec[k.legacy] == true then
			n = 1
		end
		if n > 0 then
			out.lv[key] = n
			out.wear[key] = int(wear[key], 0, n * C.wearPerLevel, n * C.wearPerLevel)
			local r = int(rb[key], 0, math.min(n, C.robuxMaxLevel), 0)
			if r > 0 then
				out.rb[key] = r
			end
		end
	end
	out.day = int(s.day, 0, 1e7, 0)
	out.rn = int(s.rn, 0, 1000, 0)
	return out
end

-- Niveau effectif d'une protection (profil + legacy).
function Defense.level(Config, prot, sec, key)
	local k = P(Config).kinds[key]
	if not k then
		return 0
	end
	local n = type(prot) == "table" and type(prot.lv) == "table" and int(prot.lv[key], 0, P(Config).maxLevel, 0) or 0
	if n == 0 and k.legacy and type(sec) == "table" and sec[k.legacy] == true then
		n = 1
	end
	return n
end

function Defense.levels(Config, prot, sec)
	local out = {}
	for _, key in ipairs(Defense.ORDER) do
		out[key] = Defense.level(Config, prot, sec, key)
	end
	return out
end

function Defense.points(levels)
	local n = 0
	for _, key in ipairs(Defense.ORDER) do
		n = n + (levels[key] or 0)
	end
	return n
end

function Defense.maxPoints(Config, house)
	local pts = P(Config).points
	return pts[int(house, 1, #pts, 1)]
end

-- Charges restantes (nil = pleine : protection legacy jamais usée).
function Defense.wearLeft(Config, prot, key, level)
	local full = level * P(Config).wearPerLevel
	local w = type(prot) == "table" and type(prot.wear) == "table" and prot.wear[key] or nil
	if type(w) ~= "number" then
		return full
	end
	return int(w, 0, full, full)
end

local function dayCount(prot, day)
	if type(prot) ~= "table" or prot.day ~= day then
		return 0
	end
	return num(prot.rn, 0)
end

-- Achat du niveau suivant. via = "coins" ou "robux". ctx = { coins, house, day, purchasable (produit Robux renseigné) }.
-- Retourne (true, { level = n, cost = pièces | nil }) ou (false, code) ; codes : unknown, max, house, points, coins, robuxMax, robuxDay, noId.
-- Rien n'est modifié ici (Defense.apply après le débit).
function Defense.canBuy(Config, prot, sec, key, via, ctx)
	local C = P(Config)
	local k = type(key) == "string" and C.kinds[key] or nil
	if not k or (via ~= "coins" and via ~= "robux") then
		return false, "unknown"
	end
	ctx = type(ctx) == "table" and ctx or {}
	local cur = Defense.level(Config, prot, sec, key)
	local nxt = cur + 1
	if nxt > C.maxLevel then
		return false, "max"
	end
	if via == "robux" then
		if ctx.purchasable ~= true then
			return false, "noId"
		end
		if nxt > C.robuxMaxLevel then
			return false, "robuxMax"
		end
		if dayCount(prot, int(ctx.day, 0, 1e7, 0)) >= C.robuxPerDay then
			return false, "robuxDay"
		end
	end
	if int(ctx.house, 1, 8, 1) < k.house[nxt] then
		return false, "house"
	end
	if Defense.points(Defense.levels(Config, prot, sec)) + 1 > Defense.maxPoints(Config, ctx.house) then
		return false, "points"
	end
	if via == "coins" then
		local cost = k.coins[nxt]
		if num(ctx.coins, 0) < cost then
			return false, "coins"
		end
		return true, { level = nxt, cost = cost }
	end
	return true, { level = nxt }
end

-- Applique un achat validé : niveau +1, charges remises au plein, compteurs Robux. Retourne le nouveau niveau.
function Defense.apply(Config, prot, sec, key, via, day)
	local C = P(Config)
	local n = Defense.level(Config, prot, sec, key) + 1
	prot.lv = type(prot.lv) == "table" and prot.lv or {}
	prot.wear = type(prot.wear) == "table" and prot.wear or {}
	prot.rb = type(prot.rb) == "table" and prot.rb or {}
	prot.lv[key] = n
	prot.wear[key] = n * C.wearPerLevel
	if via == "robux" then
		prot.rb[key] = (prot.rb[key] or 0) + 1
		if prot.day ~= day then
			prot.day, prot.rn = day, 0
		end
		prot.rn = (prot.rn or 0) + 1
	end
	return n
end

-- Entretien : prix en pièces (repairPct du prix du niveau installé) ou nil si rien à réparer.
function Defense.repairCost(Config, prot, sec, key)
	local C = P(Config)
	local k = C.kinds[key]
	local n = k and Defense.level(Config, prot, sec, key) or 0
	if n == 0 or Defense.wearLeft(Config, prot, key, n) >= n * C.wearPerLevel then
		return nil
	end
	return math.max(1, math.floor(k.coins[n] * C.repairPct))
end

function Defense.repair(Config, prot, sec, key)
	local n = Defense.level(Config, prot, sec, key)
	prot.wear = type(prot.wear) == "table" and prot.wear or {}
	prot.lv = type(prot.lv) == "table" and prot.lv or {}
	prot.lv[key] = math.max(prot.lv[key] or 0, n) -- une protection legacy réparée entre dans le profil
	prot.wear[key] = n * P(Config).wearPerLevel
end

-- Effets cumulés sur un vol : { hold = s, fail = p, alert = bool, named = bool, levels }. Protection usée (0 charge) : effet x wornMul.
function Defense.effects(Config, prot, sec)
	local C = P(Config)
	local hold, fail = 0, 0
	local lv = Defense.levels(Config, prot, sec)
	for _, key in ipairs(Defense.ORDER) do
		local n = lv[key]
		if n > 0 then
			local k = C.kinds[key]
			local mul = Defense.wearLeft(Config, prot, key, n) > 0 and 1 or C.wornMul
			hold = hold + k.hold[n] * mul
			fail = fail + k.fail[n] * mul
		end
	end
	return { hold = math.min(hold, C.holdMax), fail = math.min(fail, C.failMax), alert = lv.alarm > 0, named = lv.camera > 0, levels = lv }
end

-- État d'une base visée (session serveur, jamais sauvegardé) : dernier échec par voleur, dernière usure par voleur.
function Defense.newState()
	return { failed = {}, wornAt = {} }
end

-- Une tentative commence. `roll` dans [0, 1[ (tiré par l'appelant). Retourne true si elle est REPOUSSÉE. Après un échec, la tentative suivante du même voleur
-- passe toujours (le vol reste possible) ; le compteur est remis à zéro.
function Defense.attempt(Config, st, thief, fail, roll)
	local who = tostring(thief)
	if st.failed[who] and P(Config).retryAfterFail then
		st.failed[who] = nil
		return false
	end
	if num(fail, 0) > 0 and num(roll, 1) < fail then
		st.failed[who] = true
		return true
	end
	return false
end

-- Usure subie : une charge de chaque protection installée, au plus une fois par voleur et par wearGap secondes (anti-usure abusive). Retourne true si usé.
function Defense.wearHit(Config, prot, sec, st, thief, now)
	local C = P(Config)
	local who = tostring(thief)
	local t = num(now, 0)
	local last = st.wornAt[who]
	if last ~= nil and t - last < C.wearGap then
		return false
	end
	st.wornAt[who] = t
	prot.wear = type(prot.wear) == "table" and prot.wear or {}
	prot.lv = type(prot.lv) == "table" and prot.lv or {}
	local any = false
	for _, key in ipairs(Defense.ORDER) do
		local n = Defense.level(Config, prot, sec, key)
		if n > 0 then
			local w = Defense.wearLeft(Config, prot, key, n)
			prot.lv[key] = math.max(prot.lv[key] or 0, n)
			prot.wear[key] = math.max(0, w - 1)
			any = true
		end
	end
	return any
end

-- Clé de protection d'un produit Robux (nil si ce n'est pas un produit de protection).
function Defense.keyOfProduct(Config, name)
	for key, k in pairs(P(Config).kinds) do
		if k.product == name then
			return key
		end
	end
	return nil
end

-- Compensation en pièces d'un achat Robux qu'on ne peut plus livrer (course entre deux invites) : même formule que la boutique (lot 16).
function Defense.compensation(Config, robux, incomePerSec)
	return math.floor(math.max(Config.COIN_PACK_MIN, num(incomePerSec, 0) * Config.timeRobux(robux)))
end

Defense.MSG = {
	unknown = "Protection inconnue.",
	max = "Cette protection est déjà au niveau maximum.",
	house = "Ta maison doit être au niveau %d pour ce niveau de protection.",
	points = "Limite atteinte pour ta maison (%d niveaux de protection au total) : agrandis ta maison.",
	coins = "Pas assez de pièces (il faut %s).",
	robuxMax = "En Robux, seulement jusqu'au niveau %d : le niveau suivant s'achète en pièces.",
	robuxDay = "Limite de %d achats Robux de protection par jour atteinte : reviens demain (ou achète en pièces).",
	noId = "Cet achat en Robux n'est pas encore disponible. Les pièces fonctionnent déjà.",
	repairNone = "Cette protection n'a pas besoin d'entretien.",
	repairCoins = "Pas assez de pièces pour l'entretien (il faut %s).",
}

-- Message de refus lisible (sans emoji de créature).
function Defense.refusal(Config, code, key, prot, sec, house)
	local C = P(Config)
	local k = C.kinds[key]
	local nxt = k and math.min(C.maxLevel, Defense.level(Config, prot, sec, key) + 1) or 1
	local fmt = Defense.MSG[code] or "Achat impossible."
	if code == "house" then
		return string.format(fmt, k and k.house[nxt] or 1)
	elseif code == "points" then
		return string.format(fmt, Defense.maxPoints(Config, house))
	elseif code == "coins" then
		return string.format(fmt, Config.fmt(k and k.coins[nxt] or 0))
	elseif code == "robuxMax" then
		return string.format(fmt, C.robuxMaxLevel)
	elseif code == "robuxDay" then
		return string.format(fmt, C.robuxPerDay)
	end
	return fmt
end

-- Texte d'effet d'un niveau (interface) : « +0,35 s de maintien · 8 % d'échec ».
function Defense.effectText(Config, key, n)
	local k = P(Config).kinds[key]
	if not k or n < 1 then
		return "Aucun effet"
	end
	local bits = {}
	if k.hold[n] > 0 then
		bits[#bits + 1] = "+" .. string.gsub(string.format("%.2f", k.hold[n]), "%.", ",") .. " s de maintien du vol"
	end
	if k.fail[n] > 0 then
		bits[#bits + 1] = math.floor(k.fail[n] * 100 + 0.5) .. " % de tentatives repoussées"
	end
	if key == "alarm" then
		bits[#bits + 1] = "alerte à chaque tentative"
	elseif key == "camera" then
		bits[#bits + 1] = "nom du voleur"
	end
	return table.concat(bits, " · ")
end

-- Vue plate publiée en attributs du joueur (le client n'affiche que ça ; le serveur revalide tout). Clés : ProtHouse, ProtPoints, ProtMax, ProtRobuxLeft,
-- et par protection ProtLv_<clé>, ProtWear_<clé> (charges), ProtWearMax_<clé>, ProtRb_<clé>, ProtRepair_<clé> (prix ou 0).
function Defense.view(Config, prot, sec, house, day)
	local C = P(Config)
	local lv = Defense.levels(Config, prot, sec)
	local out = { ProtHouse = int(house, 1, 8, 1), ProtPoints = Defense.points(lv), ProtMax = Defense.maxPoints(Config, house), ProtRobuxLeft = math.max(0, C.robuxPerDay - dayCount(prot, day)) }
	for _, key in ipairs(Defense.ORDER) do
		local n = lv[key]
		out["ProtLv_" .. key] = n
		out["ProtWear_" .. key] = n > 0 and Defense.wearLeft(Config, prot, key, n) or 0
		out["ProtWearMax_" .. key] = n * C.wearPerLevel
		out["ProtRb_" .. key] = type(prot) == "table" and type(prot.rb) == "table" and (prot.rb[key] or 0) or 0
		out["ProtRepair_" .. key] = Defense.repairCost(Config, prot, sec, key) or 0
	end
	return out
end

-- Le serveur exige `hold * holdServerShare` secondes de plus que le temps de base (marge de latence).
function Defense.serverExtra(Config, hold)
	return math.max(0, num(hold, 0)) * P(Config).holdServerShare
end

return Defense
