-- ModuleScript : ReplicatedStorage/Shared/EggTimer (audit perf serveur #12). Logique PURE, testée hors de Roblox.
-- Compte à rebours affiché au-dessus d'un œuf posé dans une base : « 🥚 4m05  🛡 ». Avant : le serveur réécrivait le Text de CHAQUE œuf posé chaque
-- seconde (jusqu'à 100 propriétés répliquées par seconde). Maintenant : le CLIENT calcule le texte à partir des attributs Ends et ShieldUntil de l'œuf
-- (heure du serveur : workspace:GetServerTimeNow) ; le serveur n'écrit le Text qu'au changement d'état (serverKey) : nouvelle étiquette (pose,
-- potion express), fin du bouclier, et passage d'une minute entière. Si le client est en retard (script pas encore lancé, erreur), l'étiquette reste
-- lisible, juste mise à jour à la minute au lieu de la seconde. Même format que l'ancien texte serveur (Config.fmtTime).
-- Style : pas de `+=`, pas de `continue` (module partagé).
local EggTimer = {}

EggTimer.SHIELD = "  🛡"

local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- Texte du compte à rebours, ou nil si `ends` / `now` sont invalides. shieldUntil invalide ou absent : pas de bouclier.
function EggTimer.text(Config, ends, shieldUntil, now)
	if not finite(ends) or not finite(now) or type(Config) ~= "table" or type(Config.fmtTime) ~= "function" then
		return nil
	end
	local shielded = finite(shieldUntil) and shieldUntil > now
	return "🥚 " .. Config.fmtTime(ends - now) .. (shielded and EggTimer.SHIELD or "")
end

-- Clé d'état côté serveur : le serveur n'écrit le Text que lorsqu'elle change : quand le bouclier se termine et à chaque minute entière restante
-- (repli lisible pour un client en retard) ; jamais d'une seconde à l'autre à l'intérieur d'une minute. Ends seul n'y entre pas : un clic qui
-- avance l'œuf d'une seconde (jusqu'à 8 par seconde) ne coûte qu'un attribut Ends répliqué, pas un Text de plus. Une nouvelle étiquette (refreshPad)
-- n'a pas encore de clé côté serveur : elle est toujours écrite. nil si invalide.
function EggTimer.serverKey(ends, shieldUntil, now)
	if not finite(ends) or not finite(now) then
		return nil
	end
	local rem = math.max(0, math.ceil(ends - now))
	local shielded = finite(shieldUntil) and shieldUntil > now
	return tostring(math.ceil(rem / 60)) .. "|" .. (shielded and "s" or "-")
end

return EggTimer
