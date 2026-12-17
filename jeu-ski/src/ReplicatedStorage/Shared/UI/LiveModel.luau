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
LiveModel.Reasons = { "not_done", "claimed", "grant_failed", "unavailable", "bad_kind", "not_loaded", "no_rank", "settling", "rank_unavailable", "busy" }
LiveModel.MaxItems = 4 -- objets cosmétiques affichés par récompense de rang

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

local RANK_STATUSES = { settling = true, ready = true, unavailable = true }

local function validId(id: any): string?
	if type(id) == "string" and #id >= 1 and #id <= 48 and string.match(id, "^[%w_]+$") then
		return id
	end
	return nil
end

local function idList(list: any): { string }
	local out = {}
	if type(list) == "table" then
		for _, id in list do
			local ok = validId(id)
			if ok and #out < LiveModel.MaxItems and not table.find(out, ok) then
				table.insert(out, ok)
			end
		end
	end
	return out
end

-- Carte « Votre rang de la semaine dernière » : la plus ancienne semaine non réclamée (serveur). nil = rien à réclamer (état vide).
-- "ready" sans palier exploitable est ramené à "unavailable" : jamais de bouton sans palier connu du serveur.
local function normalizeLastWeek(w: any)
	if type(w) ~= "table" or not RANK_STATUSES[w.status] or not isFinite(w.week) then
		return nil
	end
	local best = if isFinite(w.best) and w.best > 0 and w.best <= LiveModel.MaxSeconds then w.best else nil
	if not best then
		return nil
	end
	local status = w.status
	local tier = if type(w.tier) == "string" and #w.tier <= 24 and string.match(w.tier, "^%w+$") then w.tier else nil
	if status == "ready" and not tier then
		status = "unavailable"
	end
	local r = if type(w.reward) == "table" then w.reward else {}
	return {
		status = status,
		week = math.floor(w.week),
		trackId = validTrackId(w.trackId),
		best = best,
		startsAt = stamp(w.startsAt),
		endsAt = stamp(w.endsAt),
		availableAt = stamp(w.availableAt),
		rank = if isFinite(w.rank) and w.rank >= 1 and w.rank <= 1e6 then math.floor(w.rank) else nil,
		tier = tier,
		reward = { coins = amount(r.coins), items = idList(r.items) },
		more = if isFinite(w.more) and w.more >= 0 then math.floor(math.min(w.more, 99)) else 0,
	}
end

-- RequestLive -> { now, xpWeekend?, daily?, weekly?, lastWeek? } ou nil (état erreur). Un événement illisible ou absent = clé absente.
function LiveModel.normalize(raw: any)
	if type(raw) ~= "table" then
		return nil
	end
	return {
		now = stamp(raw.now),
		xpWeekend = normalizeXp(raw.xpWeekend),
		daily = normalizeDaily(raw.daily),
		weekly = normalizeWeekly(raw.weekly),
		lastWeek = normalizeLastWeek(raw.lastWeek),
	}
end

function LiveModel.isEmpty(live): boolean
	return live == nil or (live.xpWeekend == nil and live.daily == nil and live.weekly == nil and live.lastWeek == nil)
end

-- Bouton « Réclamer » du rang : seulement si le serveur dit « ready » (rang lu dans le classement partagé).
function LiveModel.canClaimRank(lastWeek): boolean
	return lastWeek ~= nil and lastWeek.status == "ready"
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
		local g = reward(result.granted)
		local raw = if type(result.granted) == "table" then result.granted else {}
		g.items = idList(raw.items)
		g.rank = if isFinite(raw.rank) and raw.rank >= 1 and raw.rank <= 1e6 then math.floor(raw.rank) else nil
		return { ok = true, granted = g }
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

----------------------------------------------------------------------------------------------------
-- Carte « rang de la semaine dernière » : lignes (texte déjà localisé fourni par l'appelant) et rectangles
----------------------------------------------------------------------------------------------------

-- Nombre de lignes nécessaires d'un texte (estimation prudente : caractère moyen = 0,56 x corps, coupe de mots = marge de 12 %).
function LiveModel.estimateLines(text: string, widthPx: number, fontPx: number): number
	local chars = utf8.len(text) or #text
	local perLine = math.max(1, math.floor(widthPx * 0.88 / (math.max(fontPx, 1) * 0.56)))
	return math.max(1, math.ceil(chars / perLine))
end

-- Lignes de la carte. lw = lastWeek normalisé ou nil (état vide). tx = { t(key, params?) -> string, trackName(id) -> string?,
-- day(ts) -> string?, number(n) -> string, items(ids) -> string, outsideN : nombre de places du classement }.
-- message = { text, isError }? (résultat de la dernière réclamation). Retour : { { id, kind = "text" | "button", text, size, bold?,
-- enabled?, isError? } }.
function LiveModel.rankRows(lw, tx, message)
	local rows = {}
	local function text(id: string, s: string?, size: number?, bold: boolean?, isError: boolean?)
		if s and s ~= "" then
			table.insert(rows, { id = id, kind = "text", text = s, size = size or 16, bold = bold, isError = isError })
		end
	end
	text("Title", tx.t("ui.live.lastweek.label"), 20, true)
	if lw == nil then
		text("Empty", tx.t("ui.live.lastweek_empty.body"))
		text("Message", if message then message.text else nil, 16, false, message and message.isError)
		return rows
	end
	local day = tx.day(lw.startsAt)
	if day then
		text("Week", tx.t("ui.live.lastweek_old.label", { date = day }))
	end
	local track = if lw.trackId then tx.trackName(lw.trackId) else nil
	if track then
		text("Track", tx.t("ui.live.track.label", { name = track }))
	end
	text("Best", tx.t("ui.live.best.label", { time = LiveModel.formatSeconds(lw.best) }), 18, true)
	if lw.status == "settling" then
		local date = tx.day(lw.availableAt)
		text("Settling", if date then tx.t("ui.live.lastweek_settling.body", { date = date }) else tx.t("ui.live.err.settling.body"))
	elseif lw.status == "unavailable" then
		text("Unavailable", tx.t("ui.live.lastweek_unavailable.body"))
	else
		if lw.rank then
			text("Rank", tx.t("ui.live.rank.label", { n = tx.number(lw.rank) }), 18, true)
		else
			text("Rank", tx.t("ui.live.lastweek_outside.hint", { n = tx.number(tx.outsideN) }))
		end
		text("Reward", tx.t("ui.live.lastweek_reward.label", { coins = tx.number(lw.reward.coins) }))
		if #lw.reward.items > 0 then
			text("Items", tx.t("ui.live.lastweek_items.label", { items = tx.items(lw.reward.items) }))
		end
	end
	if lw.more > 0 then
		text("More", tx.t("ui.live.lastweek_more.label", { n = tx.number(lw.more) }))
	end
	text("Message", if message then message.text else nil, 16, false, message and message.isError)
	if lw.status == "ready" then
		table.insert(rows, { id = "Claim", kind = "button", text = tx.t("ui.live.claim.btn"), enabled = true })
	elseif lw.status == "unavailable" then
		table.insert(rows, { id = "Retry", kind = "button", text = tx.t("ui.common.retry.btn"), enabled = true })
	end
	return rows
end

-- Rectangles de la carte : lignes empilées, hauteur d'un texte = lignes estimées x interligne, bouton de hauteur fixe.
-- m = { width (px, corps de la carte), pad (px, marge totale haut + bas), gap, font(size) -> px, buttonH }.
-- Retour : { rects = { { id, x, y, w, h, lines? } }, height } (y relatif au corps de la carte).
function LiveModel.layoutRows(rows, m)
	local rects = {}
	local y = 0
	for _, r in rows do
		local h, lines
		if r.kind == "button" then
			h = m.buttonH
		else
			local fontPx = m.font(r.size or 16)
			lines = LiveModel.estimateLines(r.text, m.width, fontPx)
			h = math.ceil(lines * fontPx * 1.25)
		end
		table.insert(rects, { id = r.id, x = 0, y = y, w = m.width, h = h, lines = lines })
		y += h + m.gap
	end
	return { rects = rects, height = y + m.pad }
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

-- Date UTC (jour seulement) « 2026-12-14 », nil sans date.
function LiveModel.formatDay(at: any): string?
	local t = stamp(at)
	if not t then
		return nil
	end
	local ok, text = pcall(os.date, "!%Y-%m-%d", math.floor(t))
	return if ok and type(text) == "string" then text else nil
end

return LiveModel
