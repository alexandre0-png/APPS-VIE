-- ModuleScript : ReplicatedStorage/Shared/HatchFloor   (éclosion 3D : plancher d'animation par joueur, décision utilisateur du 2026-12-11)
-- RÈGLE : chaque joueur a un plancher (rareté) mémorisé dans son profil (champ `hf`, sans changement de version : absent ou invalide = START).
--   rareté >= plancher : scène 3D complète ; rareté < plancher : révélation rapide (carte seule, sans scène 3D ni machine à sous).
--   Quand le joueur a VU la scène complète d'un œuf réellement éclos dont la rareté = plancher (jouée jusqu'à la carte SANS « Passer »), le plancher
--   monte d'un cran, jusqu'à MAX (Épique) : ensuite Épique et au-dessus gardent toujours la scène. Plancher initial START = Rare.
-- VALIDATION SERVEUR : à chaque éclosion animée, le serveur numérote l'envoi (hid) et, seulement si rareté = plancher < MAX, le garde en attente
-- (HatchFloor.track) avec l'heure d'envoi. Le client signale « vu » (action hatchSeen, hid) ; le serveur l'accepte une seule fois (HatchFloor.consume) si
-- le hid est en attente, sa rareté est toujours le plancher, et le délai écoulé couvre au moins la scène la plus courte (minWatch). Un hid inventé, rejoué,
-- trop rapide ou d'une autre rareté ne change rien. Pur : aucun service Roblox, jamais d'erreur. Lua 5.x compatible.
local HatchFloor = {}

-- Retour Studio du 2026-12-13 (« le PET doit être mis en avant ») : la scène complète est RÉSERVÉE à Rare et au-dessus, sans montée vers Épique
-- (MAX = START). Commun et Peu commun gardent la révélation très courte (≈ 2 s). Un profil enregistré à 4 (ancienne montée) revient à 3 par sanitize.
-- Le mécanisme de montée (track / consume) reste générique : relever MAX à 4 rétablit l'ancienne règle (« Rare, puis seulement à partir d'Épique »).
HatchFloor.START = 3 -- Rare
HatchFloor.MAX = 3 -- Rare (était Épique)
HatchFloor.MIN = 1
HatchFloor.PENDING_MAX = 8 -- envois en attente gardés au plus par joueur (les plus anciens sont oubliés)

local function isNum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Valeur du profil assainie : entier entre START et MAX (absent, texte, NaN, hors bornes -> borne la plus proche, absent -> START). Idempotent.
function HatchFloor.sanitize(v)
	if not isNum(v) then
		return HatchFloor.START
	end
	local f = math.floor(v)
	if f < HatchFloor.START then
		return HatchFloor.START
	elseif f > HatchFloor.MAX then
		return HatchFloor.MAX
	end
	return f
end

-- Scène complète pour cette rareté avec ce plancher ?
function HatchFloor.full(floor, r)
	if not isNum(r) then
		return false
	end
	return math.floor(r) >= HatchFloor.sanitize(floor)
end

-- Rareté éligible à la montée (= plancher, plancher pas encore au maximum).
function HatchFloor.eligible(floor, r)
	local f = HatchFloor.sanitize(floor)
	return isNum(r) and math.floor(r) == f and f < HatchFloor.MAX
end

-- Plancher après une scène vue en entier pour la rareté r (règle seule, sans contrôle d'envoi).
function HatchFloor.afterSeen(floor, r)
	local f = HatchFloor.sanitize(floor)
	if HatchFloor.eligible(f, r) then
		return f + 1
	end
	return f
end

-- Serveur : note l'envoi hid (rareté r, heure now) s'il est éligible. pend = table hid -> { r, at }. Retourne vrai si noté.
function HatchFloor.track(pend, hid, r, floor, now)
	if type(pend) ~= "table" or not isNum(hid) or not isNum(now) or not HatchFloor.eligible(floor, r) then
		return false
	end
	pend[hid] = { r = math.floor(r), at = now }
	local ids = {}
	for k in pairs(pend) do
		ids[#ids + 1] = k
	end
	if #ids > HatchFloor.PENDING_MAX then
		table.sort(ids)
		for i = 1, #ids - HatchFloor.PENDING_MAX do
			pend[ids[i]] = nil
		end
	end
	return true
end

-- Serveur : « vu » reçu pour hid au temps now. minWatch(r) -> secondes minimales entre l'envoi et le signalement. Le hid est retiré (jamais rejoué).
-- Retour : (accepté, nouveau plancher).
function HatchFloor.consume(pend, hid, floor, now, minWatch)
	local f = HatchFloor.sanitize(floor)
	if type(pend) ~= "table" or not isNum(hid) or not isNum(now) then
		return false, f
	end
	local e = pend[hid]
	if type(e) ~= "table" then
		return false, f
	end
	pend[hid] = nil
	local need = 0
	if type(minWatch) == "function" then
		local ok, v = pcall(minWatch, e.r)
		need = (ok and isNum(v)) and v or 0
	end
	if not HatchFloor.eligible(f, e.r) or now - e.at < need then
		return false, f
	end
	return true, f + 1
end

return HatchFloor
