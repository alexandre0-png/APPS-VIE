-- Retention : deux idees de retour PEU COUTEUSES (logique PURE, horloge SERVEUR, testable sous Lune : tests/retention.luau).
-- Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-RETENTION.md
--
-- 1. ANIMAL DE LA SEMAINE (semaine UTC, du lundi 00:00 au lundi suivant) :
--   * une espece DEJA DEBLOQUEE pour le joueur : choisie de facon deterministe (numero de semaine) parmi les especes que
--     son progres permet de rencontrer (SpawnProgression.discoverable au niveau d'exploration de SON ile, ile ouverte),
--     jamais une espece en sommeil, jamais une espece d'une ile fermee ;
--   * elle apparait plus souvent en course : multiplicateur WEEK_WEIGHT (x2,5) dans les poids d'especes deja bornes par
--     Spawner (MaxWeight = 3 = PerkRuntime.MAX_WEIGHT). Le nombre d'animaux par segment ne depend pas des poids
--     (densite, MaxPerSegment inchanges) et Spawner ne tire que parmi les especes disponibles : rien de non debloque ;
--   * l'etiquette « NOUVEAU » reste celle des especes non capturees (NewBadge) : rien n'est ajoute ici ;
--   * petit bonus de pieces a la PREMIERE capture de cet animal dans la semaine (WEEK_BONUS, <= une course de debutant
--     de l'ile), suivi par un champ plat du profil : WeeklyPickClaimed = numero de la semaine deja payee.
-- 2. COFFRE GRATUIT : un coffre de pieces toutes les CHEST_PERIOD (4 h), au plus 1 en attente (pas de cumul : la
--    reclamation repart de MAINTENANT), montant FIXE par ile (CHEST_COINS, 1/3 a 1/2 d'une course de debutant), aucun
--    tirage, aucun achat, aucune offre Robux. Champ plat du profil : FreeChestAt = heure serveur de la derniere reclamation.
--    Anti-recul d'horloge (comme ReturnCalendar.lastAt) : horloge serveur EN ARRIERE de FreeChestAt = refus (clock_back).
-- Le serveur (Progress) verifie DataService.canCredit (verrou de session) et la cadence avant d'appeler claimChest /
-- claimWeekly ; ces fonctions ECRIVENT d'abord le champ de suivi, PUIS creditent, et undo() annule exactement.
local SpawnProgression, Dex, Islands
if script and script.Parent then
	SpawnProgression = require(script.Parent:WaitForChild("SpawnProgression"))
	Dex = require(script.Parent:WaitForChild("Dex"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	SpawnProgression = require("./SpawnProgression")
	Dex = require("./Dex")
	Islands = require("./Islands")
end

local Retention = {}

Retention.WEEK = 7 * 86400
Retention.MONDAY_EPOCH = 4 * 86400 -- lundi 5 janvier 1970, 00:00 UTC (le 1er janvier 1970 etait un jeudi)
Retention.WEEK_WEIGHT = 2.5 -- poids de l'animal de la semaine (x2 a x3 demande ; borne par MAX_WEIGHT)
Retention.MAX_WEIGHT = 3 -- = PerkRuntime.MAX_WEIGHT = Segments MaxWeight (plafond deja applique par Spawner)
-- Bonus de capture de l'animal de la semaine, par rang d'ile (1 = Savane ... 5 = Antique). Course de debutant
-- (tools/economy_sim.py --section runs) : 146 / 186 / 231 / 285 / 340 -> bonus ~0,7 course, jamais plus d'une course.
Retention.WEEK_BONUS = { 100, 130, 160, 200, 240 }
Retention.CHEST_PERIOD = 4 * 3600
-- Coffre gratuit, par rang d'ile : ~0,41 a 0,43 course de debutant (entre 1/3 et 1/2, tests/retention.luau).
Retention.CHEST_COINS = { 60, 80, 100, 120, 140 }
Retention.BEGINNER_RUN = { 146, 186, 231, 285, 340 } -- reference economy_sim (verifiee par tools/economy_sim.py retention)
Retention.CLAIM_INTERVAL = 1 -- s minimum entre deux demandes de coffre d'un joueur (serveur)
Retention.FUTURE_SLACK = 86400 -- au chargement, un FreeChestAt plus d'un jour dans le futur est ramene a maintenant
Retention.MAX_COINS = 1e12 -- = Profile.MAX_COINS

local function finite(v): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function rankIndex(rank): number
	local r = finite(rank) and math.floor(rank) or 1
	return math.clamp(r, 1, #Retention.CHEST_COINS)
end

-- SEMAINE -----------------------------------------------------------------------------------------------------------

-- Numero de semaine UTC (change le lundi a 00:00 UTC). nil si l'heure est invalide.
function Retention.weekIndex(t): number?
	if not finite(t) then
		return nil
	end
	return math.floor((t - Retention.MONDAY_EPOCH) / Retention.WEEK)
end

-- Secondes jusqu'au prochain lundi 00:00 UTC (> 0).
function Retention.weekEndsIn(t): number
	local w = Retention.weekIndex(t)
	if not w then
		return Retention.WEEK
	end
	return (w + 1) * Retention.WEEK + Retention.MONDAY_EPOCH - t
end

-- Especes que le progres du joueur permet de rencontrer : levels = Progress.exploreLevels (ile -> niveau ; ile fermee
-- absente). Liste triee (determinisme). Le Buffle (monture de depart, deja ~85 % des animaux) est retire des qu'une autre
-- espece est disponible : l'animal de la semaine doit se remarquer.
-- isOpen (optionnel, retours v103 U4) : fonction(ile) -> vrai si l'ile est OUVERTE en course pour ce joueur (Access).
-- Une ile presente dans `levels` mais fermee (ex. ile « terminee » par un trophee d'une ancienne sauvegarde, sans son
-- deblocage) n'est jamais candidate : l'animal de la semaine reste toujours atteignable en course et capturable.
function Retention.weeklyPool(levels, isOpen)
	local out = {}
	if type(levels) ~= "table" then
		return out
	end
	if type(isOpen) == "function" then
		levels = Retention.openLevels(levels, isOpen)
	end
	for species, entry in pairs(SpawnProgression.Table) do
		if not entry.Dormant then
			local sp = Dex.speciesById(species)
			local island = sp and Islands.ofZone(sp.Island) or nil
			local level = island and levels[island]
			if finite(level) and SpawnProgression.discoverable(species, level) then
				table.insert(out, species)
			end
		end
	end
	table.sort(out)
	if #out > 1 then
		local i = table.find(out, "Buffalo")
		if i then
			table.remove(out, i)
		end
	end
	return out
end

-- Copie de `levels` limitee aux iles ouvertes (isOpen(ile) vrai). isOpen absent : copie complete.
function Retention.openLevels(levels, isOpen)
	local out = {}
	for island, level in pairs(type(levels) == "table" and levels or {}) do
		local ok, open = true, true
		if type(isOpen) == "function" then
			ok, open = pcall(isOpen, island)
		end
		if ok and open == true then
			out[island] = level
		end
	end
	return out
end

-- Animal de la semaine (Id d'espece) ou nil (aucune espece disponible, heure invalide). Meme semaine + meme progres
-- = meme animal pour tous les serveurs. Un progres qui ouvre une espece en cours de semaine peut changer le choix : le
-- bonus reste unique par semaine (WeeklyPickClaimed), quel que soit l'animal.
function Retention.weeklySpecies(levels, t): string?
	local w = Retention.weekIndex(t)
	local pool = Retention.weeklyPool(levels)
	if not w or #pool == 0 then
		return nil
	end
	local i = (w * 7919 + 17) % #pool
	return pool[i + 1]
end

-- Poids d'especes de la course avec l'animal de la semaine (copie ; l'entree n'est jamais modifiee). weights = nil ou
-- { [espece] = multiplicateur } (zoo x avantages) ; resultat borne a MAX_WEIGHT par espece. species nil = inchange.
function Retention.applyWeekly(weights, species)
	if type(species) ~= "string" then
		return weights
	end
	local out = {}
	if type(weights) == "table" then
		for k, v in pairs(weights) do
			out[k] = v
		end
	end
	local base = out[species]
	base = (finite(base) and base >= 1) and base or 1
	out[species] = math.min(base * Retention.WEEK_WEIGHT, Retention.MAX_WEIGHT)
	return out
end

function Retention.weekBonus(rank): number
	return Retention.WEEK_BONUS[rankIndex(rank)]
end

-- Bonus de capture : data = profil (WeeklyPickClaimed, Coins) ; species = espece capturee ; levels, t, rank fournis par
-- le serveur. Ecrit d'abord WeeklyPickClaimed puis credite. Retour : recu { Week, Prev, Gained } ou nil, raison.
function Retention.claimWeekly(data, species, levels, t, rank)
	if type(data) ~= "table" or type(species) ~= "string" then
		return nil, "bad_args"
	end
	local w = Retention.weekIndex(t)
	if not w then
		return nil, "bad_time"
	end
	if Retention.weeklySpecies(levels, t) ~= species then
		return nil, "not_weekly"
	end
	local prev = finite(data.WeeklyPickClaimed) and data.WeeklyPickClaimed or 0
	if prev >= w then
		return nil, "already_claimed" -- (>= : une semaine deja payee plus recente, horloge en arriere, ne repaie jamais)
	end
	local gained = Retention.weekBonus(rank)
	data.WeeklyPickClaimed = w
	local before = finite(data.Coins) and data.Coins or 0
	data.Coins = math.min(before + gained, Retention.MAX_COINS)
	return { Kind = "Weekly", Prev = prev, Week = w, Gained = data.Coins - before, CoinsBefore = before }
end

-- COFFRE GRATUIT ----------------------------------------------------------------------------------------------------

function Retention.chestCoins(rank): number
	return Retention.CHEST_COINS[rankIndex(rank)]
end

-- Etat du coffre : { Ready, ReadyIn (s), ClockBack }. lastAt = FreeChestAt (0 = jamais reclame : pret tout de suite).
function Retention.chestState(lastAt, now)
	local last = finite(lastAt) and math.max(lastAt, 0) or 0
	if not finite(now) then
		return { Ready = false, ReadyIn = Retention.CHEST_PERIOD, ClockBack = false }
	end
	if last > 0 and now < last then
		-- horloge du serveur en arriere de la derniere reclamation : rien a reclamer, attente affichee bornee a 4 h
		return { Ready = false, ReadyIn = Retention.CHEST_PERIOD, ClockBack = true }
	end
	local left = last > 0 and math.max(0, last + Retention.CHEST_PERIOD - now) or 0
	return { Ready = left <= 0, ReadyIn = math.ceil(left), ClockBack = false }
end

-- Reclamation du coffre : ecrit FreeChestAt = now PUIS credite le montant fixe de l'ile. Retour : recu ou nil, raison
-- (bad_args, bad_time, clock_back, not_ready). Pas de cumul : FreeChestAt repart de maintenant, jamais de lastAt + 4 h.
function Retention.claimChest(data, now, rank)
	if type(data) ~= "table" then
		return nil, "bad_args"
	end
	if not finite(now) or now <= 0 then
		return nil, "bad_time"
	end
	local st = Retention.chestState(data.FreeChestAt, now)
	if st.ClockBack then
		return nil, "clock_back"
	end
	if not st.Ready then
		return nil, "not_ready"
	end
	local prev = finite(data.FreeChestAt) and data.FreeChestAt or 0
	data.FreeChestAt = math.floor(now)
	local before = finite(data.Coins) and data.Coins or 0
	local gained = Retention.chestCoins(rank)
	data.Coins = math.min(before + gained, Retention.MAX_COINS)
	return { Kind = "Chest", Prev = prev, At = data.FreeChestAt, Gained = data.Coins - before, CoinsBefore = before }
end

-- Annule exactement une reclamation (coffre ou bonus de la semaine) : champ de suivi et pieces.
function Retention.undo(data, receipt)
	if type(data) ~= "table" or type(receipt) ~= "table" then
		return false
	end
	if receipt.Kind == "Chest" then
		data.FreeChestAt = receipt.Prev
	elseif receipt.Kind == "Weekly" then
		data.WeeklyPickClaimed = receipt.Prev
	else
		return false
	end
	local coins = finite(data.Coins) and data.Coins or 0
	data.Coins = math.max(0, coins - (receipt.Gained or 0))
	return true
end

-- Chargement du profil : un FreeChestAt absurde (plus d'un jour dans le futur) est ramene a maintenant (attente de 4 h),
-- comme ReturnCalendar borne lastAt. Retourne true si corrige.
function Retention.clampFuture(data, now): boolean
	if type(data) ~= "table" or not finite(now) then
		return false
	end
	if finite(data.FreeChestAt) and data.FreeChestAt > now + Retention.FUTURE_SLACK then
		data.FreeChestAt = math.floor(now)
		return true
	end
	return false
end

-- VUE (Progress.view) ET TEXTES ----------------------------------------------------------------------------------------

-- Vue envoyee au client : { WeekAnimal = { Species, Name, EndsIn, Bonus, Claimed } | nil, FreeChest = { Ready, ReadyIn,
-- Amount, ClockBack } }. Aucun montant ne revient jamais du client.
function Retention.view(data, levels, now, rank)
	local d = type(data) == "table" and data or {}
	local out = {}
	local species = Retention.weeklySpecies(levels, now)
	if species then
		local sp = Dex.speciesById(species)
		local w = Retention.weekIndex(now) or 0
		out.WeekAnimal = {
			Species = species,
			Name = sp and sp.Name or species,
			EndsIn = Retention.weekEndsIn(now),
			Bonus = Retention.weekBonus(rank),
			Claimed = (finite(d.WeeklyPickClaimed) and d.WeeklyPickClaimed or 0) >= w,
		}
	end
	local st = Retention.chestState(d.FreeChestAt, now)
	out.FreeChest =
		{ Ready = st.Ready, ReadyIn = st.ReadyIn, ClockBack = st.ClockBack, Amount = Retention.chestCoins(rank) }
	return out
end

-- Minuteur court du coffre : « Prêt ! », « 3 h 59 », « 12 min » (jamais de secondes : une minute entamee compte).
function Retention.chestText(readyIn): string
	local s = finite(readyIn) and math.max(0, math.ceil(readyIn)) or 0
	if s <= 0 then
		return "Prêt !"
	end
	local m = math.ceil(s / 60)
	if m >= 60 then
		return string.format("%d h %02d", math.floor(m / 60), m % 60)
	end
	return string.format("%d min", m)
end

-- Bandeau de l'animal de la semaine, sur UNE ligne : le texte le plus long qui tient dans maxChars caracteres.
function Retention.bannerText(name, maxChars, claimed): string
	local n = tostring(name or "?")
	local candidates = {
		string.format("Animal de la semaine : %s ! Plus fréquent jusqu’à lundi", n),
		string.format("Animal de la semaine : %s !", n),
		string.format("Semaine : %s", n),
	}
	if claimed == true then
		table.insert(candidates, 2, string.format("Animal de la semaine : %s ! (bonus pris)", n))
	end
	local limit = finite(maxChars) and math.floor(maxChars) or 999
	for _, text in ipairs(candidates) do
		if utf8.len(text) <= limit then
			return text
		end
	end
	return candidates[#candidates]
end

-- Message apres une reclamation reussie (notification du bateau).
function Retention.chestMessage(gained): string
	return string.format("Coffre gratuit : +%d pièces !", math.max(0, math.floor(tonumber(gained) or 0)))
end

function Retention.weeklyMessage(name, gained): string
	return string.format(
		"Animal de la semaine (%s) : +%d pièces !",
		tostring(name or "?"),
		math.max(0, math.floor(tonumber(gained) or 0))
	)
end

Retention.REASON_TEXT = {
	not_ready = "Le coffre n’est pas encore prêt.",
	clock_back = "Horloge du serveur en retard : réessaie plus tard.",
	credits_paused = "Récompenses en pause (synchronisation de ta session), réessaie dans un instant.",
	busy = "Un instant…",
}

return Retention
