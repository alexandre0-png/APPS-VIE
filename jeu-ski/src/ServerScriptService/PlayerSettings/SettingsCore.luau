-- SettingsCore : décodage et validation serveur des réglages et de l'état du tutoriel envoyés par le client.
-- Logique pure (testée sous Lune). Spécification injectée = Config.UI.Settings.Spec (session Interface).
-- Encodage client (Shared/UI/Settings) : toggle = 0/1, choice = indice 1..n, slider = valeur dans [min, max].

local SettingsCore = {}

local function isFinite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Retour : valeur décodée à enregistrer, ou nil, raison.
function SettingsCore.decode(spec, key: string, n: number)
	local s = spec and spec[key]
	if not s then
		return nil, "réglage inconnu"
	end
	if not isFinite(n) then
		return nil, "nombre invalide"
	end
	if s.kind == "toggle" then
		if n == 0 then
			return false
		elseif n == 1 then
			return true
		end
		return nil, "toggle attendu 0/1"
	elseif s.kind == "choice" then
		if math.floor(n) ~= n or n < 1 or n > #s.options then
			return nil, "indice hors liste"
		end
		return s.options[n]
	elseif s.kind == "slider" then
		if n < s.min or n > s.max then
			return nil, "hors bornes"
		end
		if s.step and s.step > 0 then
			n = s.min + math.floor((n - s.min) / s.step + 0.5) * s.step
			n = math.clamp(n, s.min, s.max)
		end
		return n
	end
	return nil, "type de réglage inconnu"
end

SettingsCore.TutorialStatuses = { new = true, active = true, done = true, skipped = true }

-- Retour : { status, index } à enregistrer, ou nil, raison. maxIndex = nombre d'étapes du tutoriel.
function SettingsCore.tutorialState(status: string, index: number, maxIndex: number)
	if not SettingsCore.TutorialStatuses[status] then
		return nil, "statut inconnu"
	end
	if not isFinite(index) or math.floor(index) ~= index or index < 1 or index > maxIndex then
		return nil, "étape hors bornes"
	end
	return { status = status, index = index }
end

-- Transition MONOTONE de l'état du tutoriel : jamais de retour en arrière (« done » et « skipped » sont terminaux),
-- avancée par étapes (au plus `maxJump` étapes d'un coup : le client regroupe ses envois sur 0,6 s), « done » seulement
-- depuis « active » à la dernière étape (index = maxIndex), « skipped » depuis « new » ou « active » sans changer d'étape.
-- current = { status, index } enregistré ou nil. Retour : nouvel état, ou nil, raison (rejet silencieux côté service).
SettingsCore.MaxTutorialJump = 3

function SettingsCore.advanceTutorial(current, status: string, index: number, maxIndex: number, maxJump: number?)
	local target, why = SettingsCore.tutorialState(status, index, maxIndex)
	if not target then
		return nil, why
	end
	local cur = current or { status = "new", index = 1 }
	if not SettingsCore.TutorialStatuses[cur.status] or not isFinite(cur.index) then
		cur = { status = "new", index = 1 }
	end
	if cur.status == "done" or cur.status == "skipped" then
		return nil, "état terminal"
	end
	local jump = maxJump or SettingsCore.MaxTutorialJump
	local delta = target.index - cur.index
	if status == "new" then
		return nil, "retour en arrière"
	elseif status == "active" then
		if delta < 0 or delta > jump then
			return nil, "étape non consécutive"
		end
	elseif status == "done" then
		if cur.status ~= "active" and cur.status ~= "new" then
			return nil, "transition refusée"
		end
		if target.index ~= maxIndex or maxIndex - cur.index > jump then
			return nil, "étape finale non atteinte"
		end
	elseif status == "skipped" then
		if delta ~= 0 then
			return nil, "étape modifiée"
		end
	end
	return target
end

return SettingsCore
