-- ModuleScript : ReplicatedStorage/Shared/LogLine
-- Avertissement court « [Module] message », TOUJOURS affiché (vrai problème, pas du journal d'information : celui-là passe par DebugLog).
-- Anti-spam : une ligne identique n'est réécrite qu'au plus une fois par WINDOW secondes ; la ligne suivante indique combien de répétitions ont été
-- tues entre-temps (aucune information perdue). Mémoire bornée : au plus MAX lignes distinctes retenues (au-delà, la table est vidée).
-- Un seul état par machine virtuelle : Main, Hub et les modules serveur qui requièrent ce module partagent la même fenêtre anti-spam.
-- Tests : LogLine.new({ warn = fn, clock = fn, window = s, max = n }) crée un journal indépendant (dépendances injectées).
-- Style : pas de `+=`, pas de `continue`. Aucune erreur ne sort d'ici.
local LogLine = {}

LogLine.WINDOW = 60
LogLine.MAX = 200

-- Ligne formatée (pure) : « [tag] message ».
function LogLine.format(tag, msg)
	return "[" .. tostring(tag) .. "] " .. tostring(msg)
end

-- Journal indépendant. Renvoie un objet { warn = function(tag, msg) -> ligne écrite ou nil (tue), state = ... }.
function LogLine.new(opts)
	opts = type(opts) == "table" and opts or {}
	local out = type(opts.warn) == "function" and opts.warn or warn
	local clock = type(opts.clock) == "function" and opts.clock or os.clock
	local W = { window = tonumber(opts.window) or LogLine.WINDOW, max = tonumber(opts.max) or LogLine.MAX, seen = {}, count = 0 }
	local self = { state = W }
	function self.warn(tag, msg)
		local line = LogLine.format(tag, msg)
		local okNow, now = pcall(clock)
		now = (okNow and type(now) == "number") and now or 0
		local s = W.seen[line]
		if s and now - s.at < W.window then
			s.muted = s.muted + 1
			return nil
		end
		if not s then
			if W.count >= W.max then
				W.seen, W.count = {}, 0
			end
			W.count = W.count + 1
		end
		W.seen[line] = { at = now, muted = 0 }
		local text = line .. ((s and s.muted > 0) and (" (+" .. s.muted .. " répétition(s) tue(s) en " .. W.window .. " s)") or "")
		pcall(out, text)
		return text
	end
	return self
end

local default = LogLine.new()

-- Journal partagé de la machine virtuelle (serveur du jeu, serveur du hub).
function LogLine.warn(tag, msg)
	return default.warn(tag, msg)
end

return LogLine
