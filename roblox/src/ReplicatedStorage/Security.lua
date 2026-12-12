-- ModuleScript : ReplicatedStorage/Shared/Security
-- Modules de sécurité OPTIONNELS d'une base (mission Monde : les maisons n'ont plus aucune sécurité intégrée). Ils s'achètent en PIÈCES aux postes de la base.
-- LOT 22 (décision utilisateur) : les protections s'achètent aussi en Robux, en quantité limitée, via Shared/Defense (Config.PROTECTIONS) : le niveau 1 d'une
-- protection équivalente = ce module (Config.PROTECTIONS.kinds[*].legacy) ; ce fichier reste la logique des effets sur un VISITEUR. Un module n'agit que sur un VISITEUR
-- (jamais sur le propriétaire) et ne fait JAMAIS perdre un œuf ni un pet : il alerte l'hôte, ralentit, repousse ou reconduit dehors.
-- Logique PURE (aucun service Roblox), testée : Main applique les décisions rendues par Security.onEntry.
--   alarm  : alerte anonyme de l'hôte                         camera : alerte nominative + journal des 5 derniers intrus
--   laser  : ralentit le visiteur x0,5 pendant 2,5 s          guard  : le garde reconduit le visiteur hors de la base après 2 s
--   fence  : clôture électrique : décharge, recul, ralenti x0,35 pendant 1,2 s
-- Style projet : pas de `+=`, pas de `continue`, pas de math.atan2.
local Security = {}

local function num(v, d)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return d
	end
	return v
end

-- Ordre d'affichage des postes (de gauche à droite dans la base).
Security.ORDER = { "alarm", "camera", "laser", "guard", "fence" }

-- Profil : { [clé] = true } pour les seuls modules connus de Config.SECURITY.modules. Tout le reste (clé inconnue, valeur non booléenne) est ignoré.
function Security.sanitize(Config, saved)
	local out = {}
	if type(saved) ~= "table" then
		return out
	end
	for key in pairs(Config.SECURITY.modules) do
		if saved[key] == true then
			out[key] = true
		end
	end
	return out
end

-- Nombre de modules possédés.
function Security.count(owned)
	local n = 0
	for _, key in ipairs(Security.ORDER) do
		if type(owned) == "table" and owned[key] == true then
			n = n + 1
		end
	end
	return n
end

-- Achat d'un module. Retourne (true, nouveauSolde) ou (false, code) ; codes : "unknown", "owned", "level", "coins".
-- Le solde n'est débité par Main qu'après un succès ; ici rien n'est modifié.
function Security.canBuy(Config, owned, key, coins, baseLevel)
	local def = type(key) == "string" and Config.SECURITY.modules[key] or nil
	if not def then
		return false, "unknown"
	end
	if type(owned) == "table" and owned[key] == true then
		return false, "owned"
	end
	if num(baseLevel, 1) < (def.level or 1) then
		return false, "level"
	end
	local c = num(coins, 0)
	if c < def.cost then
		return false, "coins"
	end
	return true, c - def.cost
end

-- Libellé d'un poste : « 🔔 Alarme · 1 500 🪙 » ou « 🔔 Alarme ✅ ».
function Security.label(Config, owned, key)
	local def = Config.SECURITY.modules[key]
	if not def then
		return ""
	end
	if type(owned) == "table" and owned[key] == true then
		return def.emoji .. " " .. def.name .. " ✅"
	end
	return def.emoji .. " " .. def.name .. " · " .. Config.fmt(def.cost) .. " 🪙"
end

-- État d'intrusion d'un hôte : horodatages de dernier déclenchement par module et par visiteur (secondes de jeu `now`). Toujours borné (journal de 5 entrées).
function Security.newState()
	return { last = {}, log = {} }
end

local function ready(st, key, who, now, cooldown)
	local k = key .. ":" .. tostring(who)
	local t = st.last[k]
	if t ~= nil and now - t < cooldown then
		return false
	end
	st.last[k] = now
	return true
end

-- Un visiteur `visitor` ({ id, name, friend }) entre dans la base d'un hôte qui possède `owned`. Retourne une liste d'ACTIONS à appliquer, dans l'ordre :
--   { kind = "notifyHost", text }                      message à l'hôte
--   { kind = "slow", mul, seconds, text }              ralentissement du visiteur
--   { kind = "shock", mul, seconds, push, text }       décharge : recul `push` studs/s vers l'extérieur + ralentissement
--   { kind = "escort", after, text }                   après `after` secondes, reconduire le visiteur hors de la base s'il y est encore
-- Les amis de l'hôte (`visitor.friend`) ne déclenchent que l'alerte nominative de la caméra (jamais d'effet sur eux) ; l'hôte lui-même n'est jamais passé ici.
-- `st` (Security.newState) est mis à jour : délais de récupération par module et par visiteur, journal de la caméra.
function Security.onEntry(Config, owned, st, visitor, now)
	local out = {}
	if type(owned) ~= "table" or type(visitor) ~= "table" then
		return out
	end
	local M = Config.SECURITY.modules
	local who = visitor.id or visitor.name or "?"
	local name = type(visitor.name) == "string" and visitor.name or "Quelqu'un"
	local t = num(now, 0)
	if owned.camera == true and ready(st, "camera", who, t, M.camera.cooldown) then
		st.log[#st.log + 1] = { name = name, at = t }
		while #st.log > 5 do
			table.remove(st.log, 1)
		end
		out[#out + 1] = { kind = "notifyHost", text = "📹 Caméra : " .. name .. " est entré dans ta base" .. (visitor.friend and " (un ami)" or "") .. " (" .. #st.log .. " dans le journal)." }
	end
	if visitor.friend == true then
		return out
	end
	if owned.alarm == true and ready(st, "alarm", "host", t, M.alarm.cooldown) then
		out[#out + 1] = { kind = "notifyHost", text = "🔔 Alarme : un intrus est entré dans ta base !" }
	end
	if owned.laser == true and ready(st, "laser", who, t, M.laser.cooldown) then
		out[#out + 1] = { kind = "slow", mul = M.laser.mul, seconds = M.laser.seconds, text = "🔴 Lasers de " .. (visitor.hostName or "l'hôte") .. " : tu es ralenti !" }
	end
	if owned.fence == true and ready(st, "fence", who, t, M.fence.cooldown) then
		out[#out + 1] = { kind = "shock", mul = M.fence.mul, seconds = M.fence.seconds, push = M.fence.push, text = "⚡ Clôture électrique de " .. (visitor.hostName or "l'hôte") .. " : décharge !" }
	end
	if owned.guard == true and ready(st, "guard", who, t, M.guard.cooldown) then
		out[#out + 1] = { kind = "escort", after = M.guard.after, text = "💂 Le garde de " .. (visitor.hostName or "l'hôte") .. " te reconduit dehors." }
	end
	return out
end

-- Point de sortie de la reconduite : devant l'entrée de la base (repère local : x, z), toujours en dehors de Config.inBase quel que soit le niveau.
function Security.escortPoint(Config)
	return 0, -(Config.Map2.basePlatform / 2) - 8
end

-- Positions locales des poteaux de la clôture électrique d'un niveau de base (périmètre : espacement `Config.SECURITY.fenceSpacing`, ouverture au centre de
-- l'avant pour la porte). Retourne une liste de { x, z }. Borné : jamais plus de `Config.SECURITY.fenceMaxPosts` poteaux.
function Security.fencePosts(Config, level)
	local halfX, backZ = Config.baseExtent(level)
	local step = Config.SECURITY.fenceSpacing
	local gap = Config.SECURITY.fenceGap
	local out = {}
	local x = -halfX
	while x <= halfX + 0.01 do -- avant (z = -26) avec l'ouverture centrale
		if math.abs(x) > gap then
			out[#out + 1] = { x = x, z = -26 }
		end
		x = x + step
	end
	x = -halfX
	while x <= halfX + 0.01 do -- arrière
		out[#out + 1] = { x = x, z = backZ }
		x = x + step
	end
	local z = -26 + step
	while z < backZ - 0.01 do -- côtés
		out[#out + 1] = { x = -halfX, z = z }
		out[#out + 1] = { x = halfX, z = z }
		z = z + step
	end
	while #out > Config.SECURITY.fenceMaxPosts do
		table.remove(out)
	end
	return out
end

return Security
