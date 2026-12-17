-- Shared/UI/LiveModel : événements en direct (RequestLive, ClaimLive, LiveReady). Pur.
-- Le serveur est l'autorité (dates UTC, récompenses, classement, validation des temps) : ce module valide la forme reçue
-- (non fiable : types, bornes, longueurs, motifs de clés), formate les nombres et les durées, et ne calcule AUCUNE récompense.
-- Aucune date inventée : une fenêtre absente reste absente (pas de date = pas de compte à rebours).
-- Les noms de joueurs sont nettoyés et tronqués ; ils ne doivent jamais être affichés en RichText.

local LiveModel = {}

LiveModel.CacheSeconds = 30 -- limite serveur 6 appels / 30 s : cache client
LiveModel.BoardShown = 5
LiveModel.BoardMax = 20
LiveModel.NameMax = 16 -- caractères affichés d'un nom de joueur
LiveModel.MaxAmount = 1e9
LiveModel.MaxMultiplier = 10
LiveModel.MaxSeconds = 3600
LiveModel.Reasons = { "not_done", "claimed", "grant_failed", "unavailable", "bad_kind", "not_loaded" }

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function amount(n: any): number
	return if isFinite(n) and n >= 0 then math.floor(math.min(n, LiveModel.MaxAmount)) else 0
end

local function stamp(n: any): number?
	return if isFinite(n) and n > 0 and n < 1e12 then n else nil
end

local function validNameKey(key: any): boolean
	return type(key) == "string" and #key <= 64 and string.match(key, "^live%.[%w_]+%.name$") ~= nil
end

local function validTrackId(id: any): string?
	if type(id) == "string" and #id >= 1 and #id <= 48 and string.match(id, "^[%w_%-]+$") then
		return id
	end
	return nil
end

local function reward(r: any)
	local t = if type(r) == "table" then r else {}
	return { coins = amount(t.coins), xp = amount(t.xp) }
end

-- Nom de joueur : caractères de contrôle retirés, espaces repliés, tronqué proprement par CARACTÈRES UTF-8 (jamais au milieu
-- d'un caractère) avec « … ». Chaîne vide ou illisible -> « ? ».
function LiveModel.cleanName(name: any, maxChars: number?): string
	if type(name) ~= "string" then
		return "?"
	end
	local limit = maxChars or LiveModel.NameMax
	local s = string.sub(name, 1, 80)
	-- la coupe à 80 octets peut tomber au milieu d'un caractère : on retire au plus 3 octets de queue
	for _ = 1, 3 do
		if utf8.len(s) then
			break
		end
		s = string.sub(s, 1, #s - 1)
	end
	if not utf8.len(s) then
		s = string.gsub(s, "[\128-\255]", "") -- octets invalides : retirés
	end
	s = string.gsub(s, "%c", " ")
	s = string.gsub(s, "%s+", " ")
	s = string.match(s, "^%s*(.-)%s*$") or ""
	local n = utf8.len(s) or 0
	if n == 0 then
		return "?"
	end
	if n > limit then
		-- limit - 1 caractères entiers puis « … » (jamais de coupe au milieu d'un caractère)
		local keep = utf8.offset(s, limit) :: number
		s = string.sub(s, 1, keep - 1) .. "…"
	end
	return s
end

-- Week-end double XP. Retourne nil (carte absente) si la forme est inutilisable ou sans multiplicateur > 1, ou sans
-- aucune date (ni active ni prochain week-end connu).
local function normalizeXp(x: any)
	if type(x) ~= "table" or not validNameKey(x.nameKey) or not isFinite(x.multiplier) then
		return nil
	end
	local multiplier = math.clamp(x.multiplier, 1, LiveModel.MaxMultiplier)
	if multiplier <= 1 then
		return nil
	end
	local startAt, endAt = stamp(x.startAt), stamp(x.endAt)
	if endAt and startAt and endAt <= startAt then
		return nil
	end
	local active = x.active == true
	if not active and not startAt then
		return nil
	end
	return { active = active, startAt = startAt, endAt = endAt, multiplier = multiplier, nameKey = x.nameKey }
end

local function normalizeDaily(d: any)
	if type(d) ~= "table" or not validNameKey(d.nameKey) then
		return nil
	end
	local done, claimed = d.done == true, d.claimed == true
	return {
		nameKey = d.nameKey,
		trackId = validTrackId(d.trackId),
		endsAt = stamp(d.endsAt),
		done = done or claimed,
		claimed = claimed,
		reward = reward(d.reward),
	}
end

local function normalizeBoard(board: any)
	local out, seen = {}, {}
	if type(board) ~= "table" then
		return out
	end
	for _, e in board do
		if #out >= LiveModel.BoardMax then
			break
		end
		if
			type(e) == "table"
			and isFinite(e.rank)
			and e.rank >= 1
			and e.rank <= 1e6
			and isFinite(e.userId)
			and e.userId > 0
			and isFinite(e.seconds)
			and e.seconds > 0
			and e.seconds <= LiveModel.MaxSeconds
		then
			local rank = math.floor(e.rank)
			if not seen[rank] then
				seen[rank] = true
				table.insert(out, { rank = rank, userId = math.floor(e.userId), name = LiveModel.cleanName(e.name), seconds = e.seconds })
			end
		end
	end
	table.sort(out, function(a, b)
		return a.rank < b.rank
	end)
	return out
end

local function normalizeWeekly(w: any)
	if type(w) ~= "table" or not validNameKey(w.nameKey) then
		return nil
	end
	local best = if isFinite(w.best) and w.best > 0 and w.best <= LiveModel.MaxSeconds then w.best else nil
	return {
		nameKey = w.nameKey,
		trackId = validTrackId(w.trackId),
		week = if isFinite(w.week) then math.floor(w.week) else nil,
		startsAt = stamp(w.startsAt),
		endsAt = stamp(w.endsAt),
		best = best,
		claimed = w.claimed == true,
		rank = if isFinite(w.rank) and w.rank >= 1 and w.rank <= 1e6 then math.floor(w.rank) else nil,
		board = normalizeBoard(w.board),
		reward = reward(w.reward),
	}
end

-- RequestLive -> { now, xpWeekend?, daily?, weekly? } ou nil (état erreur). Un événement illisible ou absent = clé absente.
function LiveModel.normalize(raw: any)
	if type(raw) ~= "table" then
		return nil
	end
	return {
		now = stamp(raw.now),
		xpWeekend = normalizeXp(raw.xpWeekend),
		daily = normalizeDaily(raw.daily),
		weekly = normalizeWeekly(raw.weekly),
	}
end

function LiveModel.isEmpty(live): boolean
	return live == nil or (live.xpWeekend == nil and live.daily == nil and live.weekly == nil)
end

-- État du week-end à l'instant `now` : "active" (compte à rebours vers endAt si connu) | "soon" (date de début) | "over".
function LiveModel.xpState(xp, now: number): string
	if xp.active and (xp.endAt == nil or xp.endAt > now) then
		return "active"
	end
	if not xp.active and xp.startAt and xp.startAt > now then
		return "soon"
	end
	return "over"
end

-- État du défi quotidien : "claimed" | "done" (récupérable) | "progress".
function LiveModel.dailyState(daily): string
	if daily.claimed then
		return "claimed"
	end
	return if daily.done then "done" else "progress"
end

-- Bouton « Réclamer » actif seulement si le serveur dit terminé et non réclamé.
function LiveModel.canClaimDaily(daily): boolean
	return daily.done and not daily.claimed
end

-- Course : participation réclamable si un temps existe et rien n'a été réclamé.
function LiveModel.canClaimWeekly(weekly): boolean
	return weekly.best ~= nil and not weekly.claimed
end

-- Lignes du classement : top BoardShown + la ligne du joueur si elle est plus bas dans le classement renvoyé.
-- selfId = UserId local (nombre ou nil). -> { { rank, name, seconds, isSelf, gap } } ; gap = vrai avant une ligne détachée.
function LiveModel.boardRows(weekly, selfId: any)
	local rows = {}
	local selfRow = nil
	for i, e in weekly.board do
		local isSelf = selfId ~= nil and e.userId == selfId
		if i <= LiveModel.BoardShown then
			table.insert(rows, { rank = e.rank, name = e.name, seconds = e.seconds, isSelf = isSelf, gap = false })
		elseif isSelf then
			selfRow = { rank = e.rank, name = e.name, seconds = e.seconds, isSelf = true, gap = true }
		end
	end
	if selfRow then
		table.insert(rows, selfRow)
	end
	return rows
end

-- Réponse de ClaimLive -> { ok, reason?, granted? }. `reason` seulement s'il fait partie des raisons connues.
function LiveModel.normalizeClaim(result: any)
	if type(result) ~= "table" then
		return { ok = false, reason = nil }
	end
	if result.ok == true then
		return { ok = true, granted = reward(result.granted) }
	end
	local reason = nil
	for _, r in LiveModel.Reasons do
		if result.reason == r then
			reason = r
		end
	end
	return { ok = false, reason = reason }
end

-- Clé de Locale du message d'échec (bad_kind et raison inconnue : message générique, fourni par l'appelant).
function LiveModel.reasonKey(reason: any, known: (string) -> boolean): string
	if type(reason) == "string" and reason ~= "bad_kind" then
		local key = "ui.live.err." .. reason .. ".body"
		if known(key) then
			return key
		end
	end
	return "ui.common.error.body"
end

-- LiveReady -> { daily, weekly } (booléens) ou nil si rien d'exploitable.
function LiveModel.normalizeReady(raw: any)
	if type(raw) ~= "table" then
		return nil
	end
	local daily = raw.daily ~= nil and raw.daily ~= false
	local weekly = raw.weekly ~= nil and raw.weekly ~= false
	if not daily and not weekly then
		return nil
	end
	return { daily = daily, weekly = weekly }
end

-- 83.456 -> « 1:23.45 » ; sous la minute « 45.12 s » -> « 0:45.12 » (format unique, lisible dans toutes les langues).
function LiveModel.formatSeconds(seconds: number): string
	if not isFinite(seconds) or seconds < 0 then
		return "–"
	end
	local hundredths = math.floor(math.min(seconds, LiveModel.MaxSeconds) * 100 + 0.5)
	local m = hundredths // 6000
	local s = (hundredths % 6000) / 100
	return string.format("%d:%05.2f", m, s)
end

-- 2 -> « ×2 » ; 1.5 -> « ×1,5 » (virgule hors anglais). Deux décimales au plus, zéros inutiles retirés.
function LiveModel.formatMultiplier(m: number, lang: string?): string
	local v = if isFinite(m) then math.clamp(m, 0, LiveModel.MaxMultiplier) else 1
	local s = string.format("%.2f", v)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	if lang ~= "en" then
		s = string.gsub(s, "%.", ",")
	end
	return s
end

-- Date UTC explicite et indépendante de la langue : « 2026-12-19 00:00 UTC ». Nil si pas de date.
function LiveModel.formatDate(at: any): string?
	local t = stamp(at)
	if not t then
		return nil
	end
	local ok, text = pcall(os.date, "!%Y-%m-%d %H:%M UTC", math.floor(t))
	return if ok and type(text) == "string" then text else nil
end

return LiveModel
