-- ReturnCalendar : « Calendrier de retour » (logique PURE, horloge SERVEUR, testable sous Lune : tests/calendrier.luau).
-- Couche simple au-dessus de ZooCalendar (cycle de 30 jours renouvelable, deja sauvegarde dans le champ `calendar` du zoo) :
--   * un seul geste par jour : « RECLAMER » donne les pieces du jour + la decoration du jour si elle est offerte ;
--   * les jours passes du cycle restent reclamables jusqu'a la fin du cycle (regle de ZooCalendar), les jours futurs non ;
--   * SERIE DE CONNEXION : jours de calendrier consecutifs avec une reclamation. Bonus a 3 et 7 jours (puis 10 et 14, ...
--     chaque semaine). Un jour manque : la serie repart a 1, rien de ce qui a ete gagne n'est jamais retire ;
--   * anti-triche horloge : aucune reclamation si l'horloge serveur est EN ARRIERE de la derniere reclamation (lastAt) ;
--   * AUCUNE offre Robux : une entree dont le decor est vendu en Robux ne donne que ses pieces (ZooData.CalendarRobuxSale) ;
--   * recompenses deterministes (aucun tirage), montants en pieces de BASE x multiplicateur d'ile fourni par le serveur.
-- Le serveur (ZooService) ecrit le zoo AVANT de crediter les pieces et annule la reclamation (ReturnCalendar.undo) si
-- l'ecriture echoue ; les credits passent par DataService.canCredit (verrou de session) comme les autres.
local ZooData, ZooState, Calendar
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	Calendar = require(script.Parent:WaitForChild("ZooCalendar"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
	Calendar = require("./ZooCalendar")
end

local RC = {}

RC.DAY = 86400
-- Bonus de serie (pieces de base) : serie % 7 == 3 (3e, 10e, 17e jour...) et serie % 7 == 0 (7e, 14e...).
RC.STREAK_BONUS = { [3] = 30, [7] = 100 }
-- Plafonds economiques (pieces de BASE, avant le multiplicateur d'ile ; verifies par tests/calendrier.luau) :
RC.MAX_CLAIM_BASE = 300 -- une reclamation (jour + bonus de serie)
RC.MAX_CYCLE_BASE = 2400 -- un cycle complet de 30 jours, series comprises
RC.ZONE_SHARE = 0.6 -- un cycle complet au multiplicateur de l'ile <= 60 % du prix de la zone suivante
RC.CLAIM_INTERVAL = 0.5 -- s minimum entre deux reclamations d'un joueur (serveur, en plus de la cadence du zoo)

local function isNum(v)
	return ZooState.isNumber(v)
end

-- Complete les champs de serie (anciennes sauvegardes, etat construit a la main). Idempotent.
function RC.ensure(state)
	local cal = state.calendar
	cal.streak = (isNum(cal.streak) and cal.streak >= 0) and math.floor(cal.streak) or 0
	cal.lastDay = (isNum(cal.lastDay) and cal.lastDay >= 0) and math.floor(cal.lastDay) or 0
	cal.lastAt = (isNum(cal.lastAt) and cal.lastAt >= 0) and cal.lastAt or 0
	cal.best = math.max((isNum(cal.best) and cal.best >= 0) and math.floor(cal.best) or 0, cal.streak)
	return cal
end

-- Pieces d'un montant de base au multiplicateur d'ile du SERVEUR (1 a 10, invalide = 1) : meme regle que ZooActions.
function RC.coins(base, mult)
	local m = isNum(mult) and ZooState.clamp(mult, 1, 10) or 1
	return math.floor((tonumber(base) or 0) * m + 1e-6)
end

-- Index ABSOLU du jour de calendrier (continu d'un cycle a l'autre : le debut avance par cycles entiers de 30 jours).
function RC.absDay(state, now)
	return (state.calendar.cycle - 1) * ZooData.CalendarDays + Calendar.today(state, now)
end

-- Bonus de base d'une serie qui vient d'atteindre `streak` jours.
function RC.streakBonus(streak)
	local s = math.floor(tonumber(streak) or 0)
	if s <= 0 then
		return 0
	end
	local r = s % 7
	if r == 3 then
		return RC.STREAK_BONUS[3]
	elseif r == 0 then
		return RC.STREAK_BONUS[7]
	end
	return 0
end

-- Serie AFFICHEE a l'instant now : la serie enregistree si le dernier jour compte est aujourd'hui ou hier, sinon 0
-- (elle repartira a 1 a la prochaine reclamation). N'ecrit rien.
function RC.liveStreak(state, now)
	local cal = RC.ensure(state)
	local abs = RC.absDay(state, now)
	if cal.lastDay > 0 and abs - cal.lastDay <= 1 then
		return cal.streak
	end
	return 0
end

-- Ce que donnera / a donne un jour : { Coins (base), Item, Decor (offert), Locked (offre Robux masquee) }.
local function entryFor(day)
	if not isNum(day) or day ~= math.floor(day) or day < 1 or day > ZooData.CalendarDays then
		return nil
	end
	return ZooData.Calendar[day]
end

-- Reste-t-il quelque chose a prendre ce jour-la (pieces non versees ou decor offert non recupere) ?
local function pending(cal, e)
	local key = tostring(e.Day)
	local coins = cal.rewarded[key] ~= true
	local decor = e.Free == true and cal.claimed[key] ~= true
	return coins, decor
end

-- RECLAMATION d'un jour (today ou passe). ctx = { mult = multiplicateur serveur }. Retour :
-- { ok, reason, gained (pieces, mult. compris), base, dayBase, streakBonus, streak, item, receipt }.
-- receipt : de quoi annuler exactement la reclamation si l'ecriture du zoo echoue (RC.undo). Raisons : bad_time,
-- clock_back, bad_day, not_yet, already_claimed.
function RC.claim(state, day, now, ctx)
	if not isNum(now) then
		return { ok = false, reason = "bad_time" }
	end
	local cal = RC.ensure(state)
	if now < cal.lastAt then
		return { ok = false, reason = "clock_back" } -- l'horloge serveur a recule : rien n'est accorde
	end
	Calendar.renew(state, now)
	local e = entryFor(day)
	if not e then
		return { ok = false, reason = "bad_day" }
	end
	if day > Calendar.today(state, now) then
		return { ok = false, reason = "not_yet" }
	end
	local wantCoins, wantDecor = pending(cal, e)
	if not wantCoins and not wantDecor then
		return { ok = false, reason = "already_claimed" }
	end
	local receipt = {
		day = day,
		cycle = cal.cycle,
		streak = cal.streak,
		lastDay = cal.lastDay,
		lastAt = cal.lastAt,
		best = cal.best,
		bonus30 = day == ZooData.CalendarDays and wantCoins and not (state.bonusGrants or {}).CalendarDay30,
	}
	local item = nil
	if wantDecor then
		local good = Calendar.claim(state, day, now)
		if good then
			receipt.claimed = true
			receipt.item = e.Item
			item = e.Item
		end
	end
	local dayBase = 0
	if wantCoins then
		local good, base = Calendar.reward(state, day, now) -- jour 30 : Arche du grand rodeo (une seule fois)
		if good then
			receipt.rewarded = true
			dayBase = base
		end
	end
	-- serie : comptee une fois par jour de calendrier (un rattrapage de jours passes compte pour AUJOURD'HUI)
	local abs = RC.absDay(state, now)
	local bonus = 0
	if abs > cal.lastDay then
		if cal.lastDay > 0 and abs == cal.lastDay + 1 then
			cal.streak = math.min(cal.streak + 1, 1e6)
		else
			cal.streak = 1 -- premier jour ou jour manque : la serie repart (aucun gain retire)
		end
		cal.lastDay = abs
		cal.best = math.max(cal.best, cal.streak)
		bonus = RC.streakBonus(cal.streak)
	end
	cal.lastAt = now
	local base = math.min(dayBase + bonus, RC.MAX_CLAIM_BASE)
	return {
		ok = true,
		gained = RC.coins(base, ctx and ctx.mult),
		base = base,
		dayBase = dayBase,
		streakBonus = bonus,
		streak = cal.streak,
		item = item,
		bonusDecor = receipt.bonus30 and ZooData.BonusDecor.CalendarDay30 or nil,
		receipt = receipt,
	}
end

-- Annule exactement une reclamation (ecriture du zoo echouee : rien n'a ete credite). Sans effet si le cycle a change.
function RC.undo(state, receipt)
	if type(receipt) ~= "table" then
		return false
	end
	local cal = state.calendar
	if cal.cycle == receipt.cycle then
		local key = tostring(receipt.day)
		if receipt.rewarded then
			cal.rewarded[key] = nil
		end
		if receipt.claimed then
			cal.claimed[key] = nil
			local n = (state.inventory[receipt.item] or 0) - 1
			state.inventory[receipt.item] = n > 0 and n or nil
		end
		if receipt.bonus30 and state.bonusGrants and state.bonusGrants.CalendarDay30 then
			state.bonusGrants.CalendarDay30 = nil
			local id = ZooData.BonusDecor.CalendarDay30
			local n = (state.inventory[id] or 0) - 1
			state.inventory[id] = n > 0 and n or nil
		end
	end
	cal.streak, cal.lastDay, cal.lastAt, cal.best = receipt.streak, receipt.lastDay, receipt.lastAt, receipt.best
	return true
end

-- Nombre de jours avec quelque chose a reclamer maintenant (pastille rouge du bateau). Renouvelle le cycle si besoin.
function RC.readyCount(state, now)
	if not isNum(now) then
		return 0
	end
	RC.ensure(state)
	Calendar.renew(state, now)
	local today = Calendar.today(state, now)
	local n = 0
	for day = 1, today do
		local c, d = pending(state.calendar, ZooData.Calendar[day])
		if c or d then
			n += 1
		end
	end
	return n
end

-- VUE pour l'interface (aucun identifiant de produit, aucune offre Robux) :
-- { Cycle, Today, ServerTime, NextDayIn, RenewsIn, Streak, Best, NextBonus = { At, Coins }, Ready, ClockBack,
--   Days = { { Day, Coins, Decor (nom), Item, Status = "claimed" | "ready" | "locked", Today, Big } } }.
function RC.view(state, now, mult)
	RC.ensure(state)
	local cal = Calendar.view(state, now) -- renouvelle le cycle si besoin
	local c = state.calendar
	local days = {}
	local ready = 0
	for _, e in ipairs(cal.Entries) do
		local wantCoins, wantDecor = pending(c, ZooData.Calendar[e.Day])
		local status
		if not e.Unlocked then
			status = "locked"
		elseif wantCoins or wantDecor then
			status = "ready"
			ready += 1
		else
			status = "claimed"
		end
		local free = ZooData.Calendar[e.Day].Free == true
		table.insert(days, {
			Day = e.Day,
			Coins = RC.coins(e.Reward, mult),
			Decor = free and e.Name or nil,
			Item = free and e.Item or nil,
			Exclusive = e.Day == ZooData.CalendarDays and ZooData.DecorationById[ZooData.BonusDecor.CalendarDay30].Name
				or nil,
			Status = status,
			Today = e.Day == cal.Today,
			Big = e.Reward > ZooData.CalendarRewardBase,
		})
	end
	local live = RC.liveStreak(state, now)
	-- prochain bonus : la serie qu'aura le joueur a sa prochaine reclamation compte (aujourd'hui s'il n'a rien pris)
	local abs = RC.absDay(state, now)
	local nextStreak = (c.lastDay == abs) and live + 1 or ((c.lastDay > 0 and abs - c.lastDay == 1) and live + 1 or 1)
	local at = nextStreak
	while RC.streakBonus(at) == 0 do
		at += 1
	end
	local dayEnd = c.start + cal.Today * RC.DAY
	return {
		Cycle = cal.Cycle,
		Today = cal.Today,
		ServerTime = now,
		NextDayIn = math.max(0, dayEnd - now),
		RenewsIn = math.max(0, cal.RenewsAt - now),
		Streak = live,
		Best = c.best,
		NextBonus = { At = at, Coins = RC.coins(RC.streakBonus(at), mult), InDays = at - nextStreak },
		Ready = ready,
		ClockBack = now < c.lastAt,
		Days = days,
	}
end

-- Pieces de base d'un cycle PARFAIT (30 jours reclames a temps) avec le pire cas de serie sur 30 jours consecutifs
-- (5 bonus de chaque sorte : borne haute). Sert au plafond economique.
function RC.cycleMaxBase()
	local total = 0
	for _, e in ipairs(ZooData.Calendar) do
		total += e.Reward
	end
	return total + 5 * RC.STREAK_BONUS[3] + 5 * RC.STREAK_BONUS[7]
end

-- INTERFACE (pur) ---------------------------------------------------------------------------------------------

-- Duree courte : « 5 h 12 min », « 12 min », « < 1 min ».
function RC.durationText(seconds)
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	local h, m = math.floor(s / 3600), math.floor((s % 3600) / 60)
	if h > 0 then
		return string.format("%d h %02d min", h, m)
	elseif m > 0 then
		return string.format("%d min", m)
	end
	return "< 1 min"
end

-- Heure serveur UTC « 15:04 UTC » d'un instant (secondes depuis l'epoque).
function RC.utcText(t)
	local s = math.max(0, math.floor(tonumber(t) or 0)) % RC.DAY
	return string.format("%02d:%02d UTC", math.floor(s / 3600), math.floor((s % 3600) / 60))
end

-- Jour choisi par defaut : aujourd'hui s'il reste quelque chose, sinon le premier jour passe a rattraper, sinon aujourd'hui.
function RC.defaultDay(view)
	local days = type(view) == "table" and view.Days or {}
	local today = type(view) == "table" and view.Today or 1
	if days[today] and days[today].Status == "ready" then
		return today
	end
	for _, d in ipairs(days) do
		if d.Status == "ready" then
			return d.Day
		end
	end
	return today
end

-- Texte du bouton principal pour le jour choisi.
function RC.buttonText(view, day)
	local d = type(view) == "table" and view.Days and view.Days[day] or nil
	if not d then
		return "CHARGEMENT…", false
	elseif d.Status == "ready" then
		local extra = d.Decor and (" + " .. d.Decor) or ""
		return string.format("RÉCLAMER LE JOUR %d : +%d pièces%s", d.Day, d.Coins, extra), true
	elseif d.Status == "claimed" then
		return "JOUR " .. d.Day .. " DÉJÀ RÉCLAMÉ", false
	end
	return "JOUR " .. d.Day .. " : REVIENS PLUS TARD", false
end

-- Retours v103 (U2) : un refus n'est JAMAIS silencieux. Message court pour chaque raison du serveur (ZooResult.Reason)
-- et pour un clic local sur un jour non reclamable. Toujours une chaine non vide (raison inconnue : message generique).
RC.REASON_TEXT = {
	already_claimed = "Déjà réclamé !",
	not_yet = "Reviens demain : ce jour n'est pas encore ouvert.",
	clock_back = "Horloge du serveur en retard : réessaie plus tard.",
	credits_paused = "Sauvegarde indisponible, réessaie dans un instant.",
	save_unavailable = "Sauvegarde indisponible, réessaie.",
	save_failed = "Sauvegarde indisponible, réessaie.",
	loading = "Chargement de ta sauvegarde… réessaie dans un instant.",
	busy = "Un instant… réessaie.",
	timeout = "Pas de réponse du serveur : réessaie.",
	bad_day = "Jour invalide.",
	left = "Réclamation annulée.",
}
RC.DEFAULT_REFUSAL = "Réclamation impossible pour le moment : réessaie."

function RC.reasonText(reason)
	return RC.REASON_TEXT[reason] or RC.DEFAULT_REFUSAL
end

-- Message d'un resultat de reclamation (ZooResult) : gain ou raison du refus. nil si ce n'est pas une reclamation.
function RC.resultText(res)
	if type(res) ~= "table" or res.Action ~= "returnClaim" then
		return nil
	end
	if res.Ok then
		local msg = "+" .. tostring(math.max(0, math.floor(tonumber(res.Gained) or 0))) .. " pièces"
		if (tonumber(res.StreakBonus) or 0) > 0 then
			msg ..= " (bonus de série !)"
		end
		return msg
	end
	return RC.reasonText(res.Reason)
end

-- Clic sur RECLAMER (ou sur une case) quand le jour choisi n'est pas reclamable : explication locale, sans demande au
-- serveur. Retour : texte ou nil (jour reclamable : la demande part).
function RC.clickText(view, day)
	if type(view) ~= "table" or type(view.Days) ~= "table" then
		return RC.REASON_TEXT.loading
	end
	if view.ClockBack then
		return RC.REASON_TEXT.clock_back
	end
	local d = view.Days[day]
	if not d then
		return RC.REASON_TEXT.bad_day
	elseif d.Status == "ready" then
		return nil
	elseif d.Status == "claimed" then
		return string.format("Jour %d déjà réclamé !", d.Day)
	end
	if day == (tonumber(view.Today) or 0) + 1 then
		return "Reviens demain : jour suivant dans " .. RC.durationText(view.NextDayIn)
	end
	return RC.REASON_TEXT.not_yet
end

-- Mise en page LOCALE du corps du panneau (HudLayout.panel().Body) : bandeau d'infos, grille de 30 cases (defilante si
-- besoin), bouton principal. Toutes les cases >= 44 px ; colonnes : 7 (une semaine par ligne) si la place le permet,
-- sinon 6 puis 5. Retour : { Info, Grid, Button, Cols, Rows, Cell, CellH, Gap, CanvasH, TextSize }.
function RC.layout(bodyW, bodyH, buttonH, textSize)
	local w = math.max(math.floor(tonumber(bodyW) or 300), 200)
	local h = math.max(math.floor(tonumber(bodyH) or 300), 160)
	local bh = math.max(math.floor(tonumber(buttonH) or 48), 48)
	local ts = math.max(math.floor(tonumber(textSize) or 18), 16)
	local gap = 6
	local infoH = math.max(ts * 2 + 16, 52)
	local cols = 5
	for _, c in ipairs({ 7, 6, 5 }) do
		if (w - (c - 1) * gap) / c >= 52 or c == 5 then
			cols = c
			break
		end
	end
	local cell = math.max(math.floor((w - (cols - 1) * gap) / cols), 44)
	local cellH = math.clamp(math.floor(cell * 0.9), 52, 96)
	local rows = math.ceil(ZooData.CalendarDays / cols)
	local gridY = infoH + gap
	local gridH = math.max(h - infoH - bh - 2 * gap, 52)
	local canvasH = rows * cellH + (rows - 1) * gap
	local function rect(x, y, rw, rh)
		return { x = x, y = y, w = rw, h = rh, bottom = y + rh, right = x + rw }
	end
	return {
		Info = rect(0, 0, w, infoH),
		Grid = rect(0, gridY, w, math.min(gridH, canvasH)),
		Button = rect(0, gridY + math.min(gridH, canvasH) + gap, w, bh),
		Cols = cols,
		Rows = rows,
		Cell = cell,
		CellH = cellH,
		Gap = gap,
		CanvasH = canvasH,
		TextSize = ts,
	}
end

-- Rectangle (dans le canevas de la grille) de la case d'un jour.
function RC.cellRect(L, day)
	local i = day - 1
	local c, r = i % L.Cols, math.floor(i / L.Cols)
	local x, y = c * (L.Cell + L.Gap), r * (L.CellH + L.Gap)
	return { x = x, y = y, w = L.Cell, h = L.CellH, bottom = y + L.CellH, right = x + L.Cell }
end

return RC
