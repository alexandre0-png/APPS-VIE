-- ModuleScript : ServerScriptService/ReturnNotice (2026-12-16) : LOGIQUE PURE et TEXTES d'une future notification de retour (hors jeu).
-- RIEN N'EST ENVOYÉ : aucun appel réseau, aucun service Roblox, module non branché dans Main.server.lua. Il prépare seulement « quoi dire et quand »
-- pour le jour où le propriétaire activera les notifications d'expérience de Roblox (opt-in du joueur, modèles de texte créés dans le Creator Hub,
-- envoi par Open Cloud avec une clé) après avoir vérifié les règles de Roblox (voir A_FAIRE_UTILISATEUR.md). Aucune donnée personnelle dans les textes.
-- Règles : (1) jamais moins de minAwayHours après le départ ; (2) au plus une notification par cooldownHours ; (3) plus rien au-delà de maxAwayDays
-- d'absence (on n'insiste pas) ; (4) UNE seule raison, la plus forte : œuf de palier du calendrier, jour du calendrier, œufs éclos, événement en cours,
-- nouveau défi d'espèces du jour ; (5) texte court (<= maxLen caractères), sans emoji ni majuscules criardes.
-- Pas d'affectation composée ni de saut de boucle (lanceur lupa des tests).
local ReturnNotice = {}

ReturnNotice.DEFAULTS = { minAwayHours = 18, cooldownHours = 22, maxAwayDays = 14, maxLen = 80, prizeTier = 5 }
ReturnNotice.ORDER = { "calPrize", "calDay", "eggs", "event", "daily" }

local function isnum(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

-- Textes (un par raison). args : day, tier (nom de rareté), event, species.
function ReturnNotice.text(key, a)
	a = type(a) == "table" and a or {}
	if key == "calPrize" then
		return "Jour " .. tostring(a.day) .. " du calendrier : un œuf " .. tostring(a.tier) .. " t'attend."
	elseif key == "calDay" then
		return "La récompense du jour " .. tostring(a.day) .. " t'attend dans le calendrier."
	elseif key == "eggs" then
		return "Tes œufs ont éclos : viens voir qui est sorti."
	elseif key == "event" then
		return tostring(a.event) .. " a commencé : " .. tostring(a.species) .. " pour peu de temps."
	elseif key == "daily" then
		return "Nouveau défi du jour : 3 espèces à trouver pour ton Grand Index."
	end
	return nil
end

-- Heure (os.time) à partir de laquelle une notification est permise, ou nil si plus aucune (absence trop longue, entrées invalides).
function ReturnNotice.earliest(leftAt, lastSentAt, opts)
	local o = type(opts) == "table" and opts or ReturnNotice.DEFAULTS
	if not isnum(leftAt) or leftAt <= 0 then
		return nil
	end
	local t = leftAt + (o.minAwayHours or 18) * 3600
	if isnum(lastSentAt) and lastSentAt > 0 then
		t = math.max(t, lastSentAt + (o.cooldownHours or 22) * 3600)
	end
	if t > leftAt + (o.maxAwayDays or 14) * 86400 then
		return nil
	end
	return t
end

-- Choix de la notification à l'instant info.now. info = { now, leftAt, lastSentAt, calDay = jour réclamable (ou nil), eggsReady = bool,
--   event = { name, species } (fenêtre ouverte, ou nil), dailyNew = bool }. Retourne { key, text } ou nil (rien à envoyer maintenant).
function ReturnNotice.pick(Config, info, opts)
	local o = type(opts) == "table" and opts or ReturnNotice.DEFAULTS
	if type(info) ~= "table" or not isnum(info.now) then
		return nil
	end
	local t0 = ReturnNotice.earliest(info.leftAt, info.lastSentAt, o)
	if t0 == nil or info.now < t0 or info.now > info.leftAt + (o.maxAwayDays or 14) * 86400 then
		return nil
	end
	local found = {}
	local day = info.calDay
	if isnum(day) and day >= 1 and type(Config) == "table" and Config.CALENDAR and Config.CALENDAR.rewards then
		local r = Config.CALENDAR.rewards[day]
		if type(r) == "table" and isnum(r.egg) and r.egg >= (o.prizeTier or 5) and Config.TIERS[r.egg] then
			found.calPrize = { day = day, tier = Config.TIERS[r.egg].name }
		else
			found.calDay = { day = day }
		end
	end
	if info.eggsReady == true then
		found.eggs = {}
	end
	if type(info.event) == "table" and type(info.event.name) == "string" and type(info.event.species) == "string" then
		found.event = { event = info.event.name, species = info.event.species }
	end
	if info.dailyNew == true then
		found.daily = {}
	end
	for _, key in ipairs(ReturnNotice.ORDER) do
		if found[key] then
			local txt = ReturnNotice.text(key, found[key])
			if txt and (utf8.len(txt) or #txt) <= (o.maxLen or 80) then
				return { key = key, text = txt }
			end
		end
	end
	return nil
end

return ReturnNotice
