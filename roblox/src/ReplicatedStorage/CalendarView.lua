-- ModuleScript : ReplicatedStorage/CalendarView (retour Studio du propriétaire : « le calendrier n'est pas du tout visuel, il faudrait les œufs qu'on peut avoir »).
-- MODÈLE D'AFFICHAGE PUR du calendrier de 30 jours (Config.CALENDAR) et des espèces d'événement (Config.EVENTS_CAL, saison) : aucune règle nouvelle,
-- aucune probabilité ni récompense modifiée. Tout vient des règles existantes : vue serveur `Calendar.view` (états c / t / m / f), Agenda.week (semaine de 7 cases),
-- Calendar.drawTable (tirage du jour 30), Config.speciesPool / eggUpShare / effectiveUp (contenu d'un œuf, comme la boutique), Rewards.rotation (espèce vedette x2),
-- Rewards.openSpeciesEvents (fenêtres des espèces d'événement). Le client l'affiche (StarterPlayerScripts/CalendarUi) ; toute réclamation reste « calClaim », décidée
-- par le serveur. Aucune horloge ici : l'appelant passe `now` (heure du SERVEUR, workspace:GetServerTimeNow()). Textes : glyphes sûrs seulement (UiStyle.safeText).
-- Style : pas de `+=`, pas de `continue`, valeurs d'origine incertaine gardées par type avant toute comparaison numérique.
local CalendarView = {}

local DAY = 86400
CalendarView.DAY = DAY
CalendarView.MAX_PETS = 6 -- vignettes de pets par œuf (le reste : « +N »)
-- Noms courts des raretés (cases de 74 px : 8 caractères au plus).
CalendarView.TIER_SHORT = { "Commun", "Peu com.", "Rare", "Épique", "Légend.", "Mythique", "Ultra R.", "Secret", "Exclusif", "Divin" }
-- États d'une case : clé, texte de la pastille (<= 9 caractères).
CalendarView.STATE = {
	t = { key = "today", chip = "Prendre" },
	c = { key = "claimed", chip = "✓ Pris" },
	m = { key = "missed", chip = "Manqué" },
	f = { key = "future", chip = "" }, -- « dans N j », calculé
}
-- Icônes (Config.ICONS) des récompenses ; l'œuf utilise la clé oeuf_rN (IconKeys.egg).
CalendarView.ICON = { scrolls = "r_parchemin_xp", plumes = "r_plume", tokens = "r_jeton_combat", cosm = "r_cosmetique_traine", title = "r_titre", draw = "r_mystere" }

local function isnum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- « 33 % », « 8,5 % », « 0,2 % », « 0,00025 % » (virgule française, zéros inutiles retirés).
function CalendarView.pct(p)
	if not isnum(p) or p <= 0 then
		return "0 %"
	end
	local s
	if p >= 10 then
		s = tostring(math.floor(p + 0.5))
	elseif p >= 1 then
		s = string.format("%.1f", p)
	elseif p >= 0.01 then
		s = string.format("%.2f", p)
	else
		s = string.format("%.5f", p)
	end
	if string.find(s, ".", 1, true) then
		s = string.gsub(s, "0+$", "")
		s = string.gsub(s, "%.$", "")
	end
	s = string.gsub(s, "%.", ",")
	return s .. " %"
end

-- Nom sans emoji (les titres du calendrier commencent par un emoji) : on retire tout ce qui précède la première lettre ou le premier chiffre ASCII / latin.
local function plainName(s)
	if type(s) ~= "string" then
		return ""
	end
	local i = string.find(s, "[%w\195\197]")
	return i and string.sub(s, i) or s
end
CalendarView.plainName = plainName

-- Secondes avant le prochain jour UTC (minuit UTC, comme le serveur : os.time() // 86400).
function CalendarView.secondsToNextDay(now)
	if not isnum(now) or now < 0 then
		return 0
	end
	return DAY - (math.floor(now) % DAY)
end

-- Clé d'icône d'un œuf de rareté t (oeuf_r1..oeuf_r10) ou nil.
function CalendarView.eggIcon(t)
	if not isnum(t) or t < 1 or t > 10 or t % 1 ~= 0 then
		return nil
	end
	return "oeuf_r" .. t
end

-- Contenu d'un œuf de rareté `tier`, comme la boutique l'affiche : espèces tirables de la rareté (ordre de Config.PETS, espèces d'événement exclues hors
-- fenêtre : open = nil), chance de chacune SACHANT la rareté de l'œuf (part « améliorée » ôtée, espèce vedette de la semaine x WEEKLY_ROTATION_MULT),
-- puis la part d'amélioration d'un cran (eggUpShare + effectiveUp avec UPGRADE.base et la meilleure rareté découverte, règle du lot 9).
-- o = { dex = { ["idx"] = ... } (espèces découvertes), rot = Rewards.rotation(...) (ou nil), modelKey = function(idx) -> clé d'icône (ou nil), open = fenêtres }.
-- Retourne { tier, name, color, pets = { { idx, name, known, iconKey, pct, featured } }, more, upPct, upTier, upName } ou nil.
function CalendarView.eggContent(Config, tier, o)
	o = type(o) == "table" and o or {}
	if type(Config) ~= "table" or not isnum(tier) or not Config.TIERS or not Config.TIERS[tier] then
		return nil
	end
	local t = Config.liveEggTier and Config.liveEggTier(tier) or tier
	local def = Config.TIERS[t]
	local dex = type(o.dex) == "table" and o.dex or {}
	local up = 0
	if Config.eggUpShare and Config.UPGRADE then
		local pts = Config.UPGRADE.base or 0
		if Config.effectiveUp and Config.dexTopTier then
			pts = Config.effectiveUp(t, pts, Config.dexTopTier(dex))
		end
		up = Config.eggUpShare(t, pts) or 0
	end
	local ids = Config.speciesPool and Config.speciesPool(t, o.open) or {}
	local M = Config.WEEKLY_ROTATION_MULT or 2
	local feat = type(o.rot) == "table" and o.rot.featured or nil
	local sum = 0
	for _, i in ipairs(ids) do
		local p = Config.PETS[i]
		sum = sum + ((p and feat and p.name == feat) and M or 1)
	end
	local pets = {}
	for _, i in ipairs(ids) do
		local p = Config.PETS[i]
		local isFeat = (p and feat and p.name == feat) == true
		local w = isFeat and M or 1
		local known = dex[tostring(i)] ~= nil
		pets[#pets + 1] = {
			idx = i,
			name = known and p.name or "???",
			known = known,
			featured = isFeat,
			tier = t,
			iconKey = type(o.modelKey) == "function" and o.modelKey(i) or nil,
			pct = sum > 0 and (100 - up) * w / sum or 0,
		}
	end
	-- les espèces découvertes d'abord (plaisir de les reconnaître), puis la vedette, puis l'ordre du bestiaire
	table.sort(pets, function(a, b)
		if a.featured ~= b.featured then
			return a.featured
		end
		if a.known ~= b.known then
			return a.known
		end
		return a.idx < b.idx
	end)
	local shown, more = {}, 0
	for k, p in ipairs(pets) do
		if k <= CalendarView.MAX_PETS then
			shown[#shown + 1] = p
		else
			more = more + 1
		end
	end
	for _, p in ipairs(shown) do
		p.pctText = CalendarView.pct(p.pct) .. (p.featured and " (vedette)" or "")
	end
	local upTier = (up > 0 and Config.nextLiveTier) and Config.nextLiveTier(t) or nil
	return {
		tier = t,
		name = def.name,
		short = CalendarView.TIER_SHORT[t] or def.name,
		color = def.color,
		pets = shown,
		more = more,
		total = #pets,
		upPct = upTier and up or 0,
		upTier = upTier,
		upName = upTier and Config.TIERS[upTier].name or nil,
		upText = upTier and ("Et " .. CalendarView.pct(up) .. " de chance d'un pet " .. Config.TIERS[upTier].name .. " (rareté au-dessus)") or nil,
	}
end

-- Récompenses d'un jour en « pastilles » : { { kind, iconKey, text, tier } } (œuf / tirage d'abord). income = pièces / s du joueur (affichage : le serveur
-- recalcule au moment de la réclamation, Calendar.plan) ; fmt = format des nombres (Config.fmt).
function CalendarView.chips(Config, day, income, fmt)
	local C = type(Config) == "table" and Config.CALENDAR or nil
	local r = C and C.rewards and C.rewards[day]
	if type(r) ~= "table" then
		return {}
	end
	local f = type(fmt) == "function" and fmt or tostring
	local out = {}
	if r.draw then
		out[#out + 1] = { kind = "draw", iconKey = CalendarView.ICON.draw, text = "Œuf surprise" }
	elseif isnum(r.egg) then
		out[#out + 1] = { kind = "egg", iconKey = CalendarView.eggIcon(r.egg), text = "Œuf " .. Config.TIERS[r.egg].name, tier = r.egg }
	end
	if isnum(r.c) then
		local inc = (isnum(income) and income > 0) and income or 0
		local coins = math.floor(math.max(C.coinFloor or 0, inc * 60 * r.c))
		local key = r.c >= 40 and "r_coins_l" or (r.c >= 15 and "r_coins_m" or "r_coins_s")
		out[#out + 1] = { kind = "coins", iconKey = key, text = f(coins) .. " pièces", coins = coins }
	end
	if isnum(r.scrolls) and r.scrolls > 0 then
		out[#out + 1] = { kind = "scrolls", iconKey = CalendarView.ICON.scrolls, text = r.scrolls .. (r.scrolls > 1 and " parchemins" or " parchemin") }
	end
	if isnum(r.plumes) and r.plumes > 0 then
		out[#out + 1] = { kind = "plumes", iconKey = CalendarView.ICON.plumes, text = r.plumes .. (r.plumes > 1 and " plumes" or " plume") }
	end
	if isnum(r.tokens) and r.tokens > 0 then
		out[#out + 1] = { kind = "tokens", iconKey = CalendarView.ICON.tokens, text = r.tokens .. (r.tokens > 1 and " jetons" or " jeton") }
	end
	if r.cosm and C.cosmetics and C.cosmetics[r.cosm] then
		out[#out + 1] = { kind = "cosm", iconKey = CalendarView.ICON.cosm, text = plainName(C.cosmetics[r.cosm].name) }
	end
	if r.title and C.titles and C.titles[r.title] then
		out[#out + 1] = { kind = "title", iconKey = CalendarView.ICON.title, text = "Titre " .. plainName(C.titles[r.title].name) }
	end
	return out
end

-- Case de la semaine : icône principale et libellé court (<= 8 caractères). Œuf : la rareté ; tirage : « Surprise » ; sinon le nombre de la récompense principale.
local function cellMain(Config, day, income, fmt)
	local C = Config.CALENDAR
	local r = C.rewards[day] or {}
	if r.draw then
		return { kind = "draw", iconKey = CalendarView.ICON.draw, label = "Surprise", eggTier = (C.draw[#C.draw] or {}).tier }
	elseif isnum(r.egg) then
		return { kind = "egg", iconKey = CalendarView.eggIcon(r.egg), label = CalendarView.TIER_SHORT[r.egg] or "Œuf", eggTier = r.egg }
	elseif r.cosm then
		return { kind = "cosm", iconKey = CalendarView.ICON.cosm, label = "Cosmét." }
	elseif r.title then
		return { kind = "title", iconKey = CalendarView.ICON.title, label = "Titre" }
	elseif isnum(r.c) then
		local ch = CalendarView.chips(Config, day, income, fmt)
		for _, c in ipairs(ch) do
			if c.kind == "coins" then
				return { kind = "coins", iconKey = c.iconKey, label = (type(fmt) == "function" and fmt or tostring)(c.coins) }
			end
		end
	end
	if isnum(r.plumes) then
		return { kind = "plumes", iconKey = CalendarView.ICON.plumes, label = "x" .. r.plumes }
	elseif isnum(r.tokens) then
		return { kind = "tokens", iconKey = CalendarView.ICON.tokens, label = "x" .. r.tokens }
	elseif isnum(r.scrolls) then
		return { kind = "scrolls", iconKey = CalendarView.ICON.scrolls, label = "x" .. r.scrolls }
	end
	return { kind = "coins", iconKey = "r_coins_s", label = "" }
end

-- Un jour est-il un « grand prix » (jour du Légendaire ou palier du calendrier) ?
function CalendarView.isPrize(Config, day)
	local C = Config.CALENDAR
	if day == C.legendaryDay then
		return true
	end
	for _, m in ipairs(C.milestones or {}) do
		if m == day then
			return true
		end
	end
	return false
end

-- Grand prix : palier manqué à rattraper (le plus ancien), sinon premier palier (milestones, jour du Légendaire compris) non réclamé à partir du jour courant. Sert le rythme « reviens dans 2 jours » :
-- au jour 1, c'est l'œuf Légendaire du jour 3 ; ensuite le jour 7 (œuf Épique + Ruban doré), 10, 14... jusqu'au tirage du jour 30. nil si tout est réclamé.
function CalendarView.nextPrize(Config, cal)
	local C = Config.CALENDAR
	if type(cal) ~= "table" or type(cal.states) ~= "string" then
		return nil
	end
	local idx = (isnum(cal.idx) and cal.idx >= 1) and math.floor(cal.idx) or 1
	for d = 1, C.days do
		local st = string.sub(cal.states, d, d)
		-- un palier passé mais MANQUÉ reste le grand prix (rattrapable jusqu'à la fin du cycle) ; sinon le prochain palier à venir
		if CalendarView.isPrize(Config, d) and st ~= "c" and (d >= idx or st == "m") then
			return d, d - idx
		end
	end
	return nil
end

-- Texte de délai : « demain », « dans 3 j » ; aujourd'hui : « aujourd'hui » ; jour passé (manqué) : « à rattraper ».
function CalendarView.inDaysText(n)
	if isnum(n) and n < 0 then
		return "à rattraper"
	elseif not isnum(n) or n == 0 then
		return "aujourd'hui"
	elseif n == 1 then
		return "demain"
	end
	return "dans " .. math.floor(n) .. " j"
end

-- Modèle complet de l'écran. cal = vue serveur (state.cal). o = { Agenda, Rewards, SeasonData, now, week, sel, dex, income, fmt, modelKey }.
-- Retourne nil si la vue est absente ou invalide. Le texte de chaque élément est déjà sûr (aucun emoji).
function CalendarView.model(Config, cal, o)
	o = type(o) == "table" and o or {}
	local A = o.Agenda
	if type(Config) ~= "table" or type(Config.CALENDAR) ~= "table" or type(cal) ~= "table" or type(cal.states) ~= "string" or type(A) ~= "table" then
		return nil
	end
	local C = Config.CALENDAR
	local wk = A.week(Config, cal, o.week)
	if not wk then
		return nil
	end
	local now = isnum(o.now) and o.now or 0
	local rot = nil
	if type(o.Rewards) == "table" and type(o.Rewards.rotation) == "function" and type(o.Rewards.weekOf) == "function" then
		rot = o.Rewards.rotation(Config, o.Rewards.weekOf(math.floor(now / DAY)))
	end
	local eggOpts = { dex = o.dex, rot = rot, modelKey = o.modelKey }
	local left = CalendarView.secondsToNextDay(now)
	local m = {
		started = cal.started == true,
		eligible = cal.eligible == true,
		idx = wk.idx,
		total = wk.total,
		streak = wk.streak,
		streakFrac = wk.streakFrac,
		claimed = isnum(cal.claimed) and cal.claimed or 0,
		week = wk.week,
		weeks = wk.weeks,
		nextDayIn = left,
		countdown = "Nouveau jour dans " .. A.countdown(left),
		rotFeatured = type(rot) == "table" and rot.featured or nil,
		cells = {},
	}
	local todayIdx = string.find(cal.states, "t", 1, true)
	m.todayIdx = todayIdx
	m.canClaim = cal.canToday == true and todayIdx ~= nil
	for _, d in ipairs(wk.days) do
		local main = cellMain(Config, d.d, o.income, o.fmt)
		local stDef = CalendarView.STATE[d.st] or CalendarView.STATE.f
		local inDays = d.d - wk.idx
		local chip = stDef.chip
		if stDef.key == "future" then
			chip = (m.started and inDays >= 1) and (inDays == 1 and "Demain" or ("Dans " .. inDays .. " j")) or "Bientôt"
		end
		m.cells[#m.cells + 1] = {
			d = d.d,
			st = d.st,
			state = stDef.key,
			chip = chip,
			dayText = "J" .. d.d,
			iconKey = main.iconKey,
			kind = main.kind,
			label = main.label,
			eggTier = main.eggTier,
			prize = CalendarView.isPrize(Config, d.d),
			legendary = d.legendary == true,
			isToday = d.today == true,
			inDays = inDays,
		}
	end
	-- jour détaillé : celui choisi, sinon le jour à prendre, sinon le jour courant
	local sel = isnum(o.sel) and math.floor(o.sel) or (todayIdx or wk.idx)
	sel = math.min(C.days, math.max(1, sel))
	local sst = string.sub(cal.states, sel, sel)
	local sDef = CalendarView.STATE[sst] or CalendarView.STATE.f
	local det = { d = sel, st = sst, state = sDef.key, chips = CalendarView.chips(Config, sel, o.income, o.fmt), canClaim = sst == "t" and m.canClaim }
	det.title = "Jour "
		.. sel
		.. " · "
		.. (sDef.key == "today" and "aujourd'hui" or (sDef.key == "claimed" and "réclamé" or (sDef.key == "missed" and "manqué" or CalendarView.inDaysText(sel - wk.idx))))
	local r = C.rewards[sel] or {}
	if r.draw and type(Config.CALENDAR.draw) == "table" then
		det.draw = {}
		local tbl = o.Calendar and o.Calendar.drawTable and o.Calendar.drawTable(Config) or C.draw
		for _, e in ipairs(tbl) do
			det.draw[#det.draw + 1] =
				{ tier = e.tier, pct = e.pct, text = CalendarView.pct(e.pct), name = Config.TIERS[e.tier].name, short = CalendarView.TIER_SHORT[e.tier], iconKey = CalendarView.eggIcon(e.tier) }
		end
	elseif isnum(r.egg) then
		det.egg = CalendarView.eggContent(Config, r.egg, eggOpts)
	end
	m.detail = det
	-- grand prix (3 / 7 jours...) et objectif du jour 30
	local pd, pin = CalendarView.nextPrize(Config, cal)
	if pd then
		local pr = C.rewards[pd] or {}
		local p = { d = pd, inDays = pin, when = CalendarView.inDaysText(m.started and pin or pd - 1), chips = CalendarView.chips(Config, pd, o.income, o.fmt) }
		p.title = "Grand prix · jour " .. pd
		if pr.draw then
			p.eggTier = (C.draw[#C.draw] or {}).tier
			p.headline = "Œuf surprise : Mythique, Ultra Rare ou Secret"
		elseif isnum(pr.egg) then
			p.eggTier = pr.egg
			p.egg = CalendarView.eggContent(Config, pr.egg, eggOpts)
			p.headline = "Œuf " .. Config.TIERS[pr.egg].name
		else
			p.headline = (p.chips[1] and p.chips[1].text) or "Récompense"
		end
		m.prize = p
	end
	if not pd or pd < C.days then
		local last = (C.draw[#C.draw] or {}).tier
		m.finale = { d = C.days, eggTier = last, text = "Jour " .. C.days .. " : œuf surprise (" .. CalendarView.drawLine(Config, o.Calendar) .. ")" }
	end
	return m
end

-- « 40 % Mythique · 45 % Ultra Rare · 15 % Secret » (table EFFECTIVE de Calendar.drawTable si fournie).
function CalendarView.drawLine(Config, Calendar)
	local tbl = (type(Calendar) == "table" and Calendar.drawTable) and Calendar.drawTable(Config) or Config.CALENDAR.draw
	local parts = {}
	for _, e in ipairs(tbl) do
		parts[#parts + 1] = CalendarView.pct(e.pct) .. " " .. Config.TIERS[e.tier].name
	end
	return table.concat(parts, " · ")
end

---------------------------------------------------------------- Espèces d'événement et de saison (quelles espèces, quand, avec quelles chances)
-- Fenêtre (début, fin exclue, en secondes UNIX) en cours ou à venir d'un événement « MM-JJ » -> « MM-JJ ».
local function window(Rewards, e, now)
	local fm, fd = string.match(tostring(e.from), "^(%d+)%-(%d+)$")
	local tm, td = string.match(tostring(e.to), "^(%d+)%-(%d+)$")
	if not (fm and tm) then
		return nil
	end
	local today = math.floor(now / DAY)
	local y0 = Rewards.civil(today)
	for y = y0, y0 + 1 do
		local a = Rewards.daysFromCivil(y, tonumber(fm), tonumber(fd))
		local b = Rewards.daysFromCivil(y, tonumber(tm), tonumber(td))
		if b >= a and (b + 1) * DAY > now then
			return a * DAY, (b + 1) * DAY
		end
	end
	return nil
end

local function dateLabel(Rewards, ts)
	local _, mo, d = Rewards.civil(math.floor(ts / DAY))
	return string.format("%02d/%02d", d, mo)
end

-- Comment obtenir l'espèce `idx` et avec quelle chance, d'après les règles EXISTANTES (aucune valeur nouvelle) :
--   espèce à étiquette `event` (rareté Exclusif) : seulement pendant sa fenêtre ; (autre rareté, Divin #75 / #76 : tirage normal pendant la fenêtre seulement)
--   œuf Exclusif contre Config.PLUMES.exclusiveCost plumes d'événement
--   (maxExclusivePerEvent par événement), espèce tirée parmi les n espèces Exclusif ouvertes (1 sur n) ;
--   espèce sans étiquette : tirage normal toute l'année, part de sa rareté dans la table standard (Config.ODDS.STANDARD), puis 1 espèce sur n.
function CalendarView.speciesHow(Config, idx, open)
	local p = Config.PETS[idx]
	if type(p) ~= "table" then
		return nil
	end
	local n = #(Config.speciesPool and Config.speciesPool(p.tier, open) or {})
	local tierName = Config.TIERS[p.tier] and Config.TIERS[p.tier].name or ""
	if p.event ~= nil then
		local P = Config.PLUMES or {}
		local one = n > 0 and CalendarView.pct(100 / n) or "0 %"
		if tierName ~= (P.exclusiveName or "Exclusif") then
			-- 2026-12-16 : espèce d'événement d'une rareté vendue (Divin #75 printemps, #76 été) : tirage normal de son œuf, PENDANT la fenêtre seulement
			local we = Config.ODDS and Config.ODDS.STANDARD and Config.ODDS.STANDARD[p.tier] or 0
			return { exclusive = true, n = n, text = "Seulement pendant l'événement : rareté " .. tierName .. " " .. CalendarView.pct(we) .. ", 1 espèce sur " .. math.max(1, n) }
		end
		return {
			exclusive = true,
			n = n,
			text = "Œuf " .. tierName .. " : " .. tostring(P.exclusiveCost or 0) .. " plumes d'événement (" .. tostring(P.maxExclusivePerEvent or 0) .. " max), " .. one .. " d'avoir cette espèce",
		}
	end
	local w = Config.ODDS and Config.ODDS.STANDARD and Config.ODDS.STANDARD[p.tier] or 0
	return { exclusive = false, n = n, text = "Tirage normal, toute l'année : rareté " .. tierName .. " " .. CalendarView.pct(w) .. ", 1 espèce sur " .. math.max(1, n) }
end

-- Liste des fenêtres : événements limités annuels (Config.EVENTS_CAL) et saison en cours / suivante (SeasonData.SEASON) avec les espèces qui y sortent.
-- o = { Rewards, SeasonData, now, dex, modelKey, Agenda }. Retourne { { id, name, from, to, dates, active, status, species = { { idx, name, known, tier, tierName,
-- iconKey, how, exclusive } } } } trié : en cours d'abord, puis par date de début. Entrées invalides : liste vide.
function CalendarView.events(Config, o)
	o = type(o) == "table" and o or {}
	local R, A = o.Rewards, o.Agenda
	if type(Config) ~= "table" or type(R) ~= "table" or type(A) ~= "table" or not isnum(o.now) then
		return {}
	end
	local now = math.floor(o.now)
	local dex = type(o.dex) == "table" and o.dex or {}
	local function sp(idx, open)
		local p = Config.PETS[idx]
		if type(p) ~= "table" then
			return nil
		end
		local how = CalendarView.speciesHow(Config, idx, open) or {}
		local known = dex[tostring(idx)] ~= nil
		return {
			idx = idx,
			name = known and p.name or "???",
			realName = p.name,
			known = known,
			tier = p.tier,
			tierName = Config.TIERS[p.tier] and Config.TIERS[p.tier].name or "",
			iconKey = type(o.modelKey) == "function" and o.modelKey(idx) or nil,
			how = how.text or "",
			exclusive = how.exclusive == true,
		}
	end
	local out = {}
	local function status(a, b)
		if now >= a and now < b then
			return true, "En cours · encore " .. A.countdown(b - now)
		end
		return false, "Dans " .. A.countdown(a - now)
	end
	for _, e in ipairs(Config.EVENTS_CAL or {}) do
		local a, b = window(R, e, now)
		if a then
			-- fenêtres ouvertes pendant l'événement (même calcul que le serveur : Rewards.openSpeciesEvents au premier jour), sans la saison
			local open = R.openSpeciesEvents and R.openSpeciesEvents(Config, a + 1, nil) or {}
			local list, seen = {}, {}
			local v = type(e.species) == "number" and sp(e.species, open) or nil
			if v then
				list[#list + 1] = v
				seen[e.species] = true
			end
			for i, p in ipairs(Config.PETS) do
				if not seen[i] and p.event ~= nil and open[p.event] == true then
					local s = sp(i, open)
					if s then
						list[#list + 1] = s
						seen[i] = true
					end
				end
			end
			local active, st = status(a, b)
			out[#out + 1] =
				{ id = tostring(e.id), name = tostring(e.name), from = a, to = b, dates = "Du " .. dateLabel(R, a) .. " au " .. dateLabel(R, b - 1), active = active, status = st, species = list }
		end
	end
	local SD = o.SeasonData
	local S = type(SD) == "table" and SD.SEASON or nil
	if type(S) == "table" and isnum(S.start) and isnum(S.days) and S.days > 0 then
		local len = S.days * DAY
		local n = now < S.start and 1 or (math.floor((now - S.start) / len) + 1)
		for k = n, n + 1 do
			local a = S.start + (k - 1) * len
			local list = {}
			for i, p in ipairs(Config.PETS) do
				if p.event == "saison" .. k then
					local s = sp(i, { ["saison" .. k] = true })
					if s then
						list[#list + 1] = s
					end
				end
			end
			if #list > 0 then
				local active, st = status(a, a + len)
				local nm = "Saison " .. k
				if type(SD.get) == "function" then
					local ok, def = pcall(SD.get, k)
					if ok and type(def) == "table" and type(def.name) == "string" then
						nm = nm .. " : " .. plainName(def.name)
					end
				end
				out[#out + 1] =
					{ id = "saison" .. k, name = nm, from = a, to = a + len, dates = "Du " .. dateLabel(R, a) .. " au " .. dateLabel(R, a + len - 1), active = active, status = st, species = list }
			end
		end
	end
	table.sort(out, function(x, y)
		if x.active ~= y.active then
			return x.active
		end
		if x.from ~= y.from then
			return x.from < y.from
		end
		return x.id < y.id
	end)
	return out
end

return CalendarView
