-- ModuleScript : StarterPlayerScripts/CalendarUi (retour Studio du propriétaire : « le calendrier n'est pas du tout visuel ; il faudrait les œufs qu'on peut avoir »).
-- AFFICHAGE SEULEMENT de l'onglet Bonus > Calendrier, à partir du modèle pur ReplicatedStorage/CalendarView (aucune règle ici) :
--   1. en-tête : série (jauge), jour du cycle, compte à rebours avant le prochain jour (mis à jour par Client, étiquette « CalCountdown ») ;
--   2. « Grand prix » : le prochain palier (jour 3 Légendaire, puis 7, 10, 14...) avec son œuf dessiné et les pets qu'il peut donner ; objectif du jour 30 ;
--   3. semaine de 7 cases : numéro, œuf de la rareté (ou icône de la récompense), libellé court, pastille d'état (À prendre, ✓ Pris, Manqué, Dans N j) ;
--   4. un seul gros bouton « Récupérer » (action serveur calClaim) ;
--   5. détail du jour choisi : récompenses en pastilles (icône + texte), contenu de l'œuf (vrai pet si découvert, silhouette sinon, chance de chacun) ;
--   6. espèces d'événement et de saison : quelle espèce sort, quand, comment et avec quelle chance (CalendarView.events).
-- Œufs : icône PNG oeuf_rN du jeu (Config.ICONS, publiée par le serveur) sinon œuf DESSINÉ aux couleurs de la rareté (mêmes couleurs que le carrousel de la
-- boutique et que les halos EggAura) ; pets : icône PNG de l'espèce (silhouette noire si non découverte) sinon pastille dessinée. Aucun asset extérieur.
-- Règles d'interface (audit/REFONTE_V3_REFERENCES.md) : texte 12 à 22 px, boutons >= 44 px, glyphes sûrs seulement, rien ne se chevauche (positions explicites,
-- vérifiées par tests/calendrier_visuel.luau). Éléments purement décoratifs : nom commençant par « Deco ». Pas d'affectation composée ni de saut de boucle (lanceur lupa).
--   CalendarUi.render(ctx, model, events)
--     ctx = { parent, make, corner, text, pressFx (facultatif), COL, FONT, iconUrl = fn(key) -> url | nil, onClaim = fn(day), onSelect = fn(day), onWeek = fn(w),
--             pulse = fn(uiStroke) (facultatif), tierColor = fn(tier) -> Color3 }
--     Retourne { countdown = étiquette du compte à rebours (ou nil), cells = { [jour] = bouton } }.
--   CalendarUi.render(ctx, model, events, daily) : daily = DailyDex.view (2026-12-16, défi des espèces du jour) ; carte placée sous le bouton « Récupérer ».
--   CalendarUi.dailyCard(ctx, daily) : la même carte seule (onglet Missions). Aucune action : la récompense est versée d'office par le serveur.
local CalendarUi = {}

CalendarUi.SIZE =
	{ header = 70, prize = 132, nav = 44, cell = 118, claim = 56, chipRow = 34, petTile = 50, petRow = 92, drawRow = 104, eventHead = 46, eventRow = 66, bag = 34, daily = 132, dailyPet = 44 }
CalendarUi.TEXT = { big = 20, heading = 17, body = 14, small = 12 }

local function U2(xs, xo, ys, yo)
	return UDim2.new(xs, xo, ys, yo)
end

-- Œuf dessiné (repli sans image) ou image oeuf_rN, avec un halo de la couleur de la rareté derrière (décor). Retourne le cadre.
local function egg(ctx, parent, tier, w, h, pos, name)
	local col = ctx.tierColor(tier)
	local box = ctx.make("Frame", { Name = name or "Egg", Position = pos, Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, parent)
	local halo = ctx.make("Frame", {
		Name = "DecoHalo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromScale(1, 0.9),
		BackgroundColor3 = col,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
	}, box)
	ctx.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, halo)
	local url = ctx.iconUrl("oeuf_r" .. tostring(tier))
	if url then
		ctx.make("ImageLabel", {
			Name = "EggImage",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.86, 0.92),
			Image = url,
			ScaleType = Enum.ScaleType.Fit,
		}, box)
		return box
	end
	local shell = ctx.make("Frame", { Name = "EggShell", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.62, 0.82), BackgroundColor3 = col }, box)
	ctx.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, shell)
	ctx.make("UIStroke", { Color = Color3.fromRGB(20, 20, 30), Thickness = 2 }, shell)
	ctx.make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(140, 140, 140)), Rotation = 90 }, shell)
	local gloss = ctx.make(
		"Frame",
		{ Name = "DecoGloss", Position = UDim2.fromScale(0.2, 0.12), Size = UDim2.fromScale(0.26, 0.2), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35, BorderSizePixel = 0 },
		shell
	)
	ctx.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, gloss)
	return box
end

-- Icône de récompense : image (Config.ICONS) sinon pastille colorée avec 1-2 lettres sûres.
local FALLBACK = { r_parchemin_xp = "XP", r_plume = "P", r_jeton_combat = "J", r_cosmetique_traine = "C", r_titre = "T", r_mystere = "?", r_coins_s = "$", r_coins_m = "$", r_coins_l = "$" }
local function icon(ctx, parent, key, size, pos, tier)
	if tier then
		return egg(ctx, parent, tier, size, size, pos, "Icon")
	end
	local url = key and ctx.iconUrl(key) or nil
	if url then
		return ctx.make("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, Position = pos, Size = UDim2.fromOffset(size, size), Image = url, ScaleType = Enum.ScaleType.Fit }, parent)
	end
	local gold = key and string.sub(key, 1, 7) == "r_coins"
	local f = ctx.text(parent, {
		Name = "Icon",
		Position = pos,
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 0,
		BackgroundColor3 = gold and ctx.COL.yellow or ctx.COL.panel,
		Text = FALLBACK[key] or "",
		TextSize = CalendarUi.TEXT.small,
		TextColor3 = gold and ctx.COL.dark or ctx.COL.text,
	})
	ctx.corner(f, math.floor(size / 2))
	return f
end

-- Vignette de pet : vraie icône si l'espèce est découverte, silhouette noire sinon ; sans image : pastille (initiale ou « ? »).
local function petPic(ctx, parent, pet, size, pos)
	local col = ctx.tierColor(pet.tier)
	local bg = ctx.make("Frame", { Name = "Pet", Position = pos, Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55 }, parent)
	ctx.corner(bg, 10)
	ctx.make("UIStroke", { Color = pet.known and col or ctx.COL.dis, Thickness = 2 }, bg)
	local url = pet.iconKey and ctx.iconUrl(pet.iconKey) or nil
	if url then
		ctx.make("ImageLabel", {
			Name = pet.known and "PetImage" or "PetSilhouette",
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.06, 0.06),
			Size = UDim2.fromScale(0.88, 0.88),
			Image = url,
			ScaleType = Enum.ScaleType.Fit,
			ImageColor3 = pet.known and Color3.new(1, 1, 1) or Color3.new(0, 0, 0),
			ImageTransparency = pet.known and 0 or 0.1,
		}, bg)
	else
		local initial = pet.known and string.match(pet.name or "", "^[\1-\127\194-\244][\128-\191]*") or "?"
		ctx.text(bg, { Name = "PetLetter", Size = UDim2.fromScale(1, 1), Text = initial or "?", TextSize = CalendarUi.TEXT.big, TextColor3 = pet.known and col or ctx.COL.muted })
	end
	return bg
end

-- Carte (fond, coins, contour) pleine largeur.
local function card(ctx, name, h, strokeColor)
	local f = ctx.make("Frame", { Name = name, Size = U2(1, -8, 0, h), BackgroundColor3 = ctx.COL.panel }, ctx.parent)
	ctx.corner(f, 14)
	if strokeColor then
		ctx.make("UIStroke", { Color = strokeColor, Thickness = 2 }, f)
	end
	return f
end

local function label(ctx, parent, name, pos, size, txt, ts, color, xa)
	return ctx.text(parent, {
		Name = name,
		Position = pos,
		Size = size,
		Text = txt or "",
		TextSize = ts,
		TextColor3 = color or ctx.COL.text,
		TextXAlignment = xa or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
end

local function button(ctx, parent, name, pos, size, txt, bg, fg, onClick)
	local b = ctx.make(
		"TextButton",
		{ Name = name, Position = pos, Size = size, Selectable = true, AutoButtonColor = true, BackgroundColor3 = bg, Text = txt, Font = ctx.FONT, TextSize = CalendarUi.TEXT.body, TextColor3 = fg },
		parent
	)
	ctx.corner(b, 10)
	if ctx.pressFx then
		ctx.pressFx(b)
	end
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

-- Rangée de vignettes de pets (n colonnes égales) avec nom et chance sous chaque vignette. Retourne la hauteur utilisée.
local function petRow(ctx, parent, egg0, y)
	local S, T = CalendarUi.SIZE, CalendarUi.TEXT
	local items = {}
	for _, p in ipairs(egg0.pets) do
		items[#items + 1] = p
	end
	local n = #items + (egg0.more > 0 and 1 or 0)
	n = math.max(n, 4) -- vignettes de taille stable même avec 3 espèces
	local row = ctx.make("Frame", { Name = "PetRow", Position = UDim2.fromOffset(8, y), Size = U2(1, -16, 0, S.petRow), BackgroundTransparency = 1 }, parent)
	for i, p in ipairs(items) do
		local cell = ctx.make("Frame", { Name = "PetCell", Position = U2((i - 1) / n, 2, 0, 0), Size = U2(1 / n, -4, 1, 0), BackgroundTransparency = 1 }, row)
		petPic(ctx, cell, p, S.petTile, U2(0.5, -S.petTile / 2, 0, 0))
		label(ctx, cell, "PetName", UDim2.fromOffset(0, S.petTile + 4), U2(1, 0, 0, 16), p.name, T.small, p.known and ctx.COL.text or ctx.COL.muted, Enum.TextXAlignment.Center)
		label(ctx, cell, "PetPct", UDim2.fromOffset(0, S.petTile + 21), U2(1, 0, 0, 16), p.pctText, T.small, p.featured and ctx.COL.yellow or ctx.COL.muted, Enum.TextXAlignment.Center)
	end
	if egg0.more > 0 then
		local i = #items + 1
		local cell = ctx.make("Frame", { Name = "PetMore", Position = U2((i - 1) / n, 2, 0, 0), Size = U2(1 / n, -4, 1, 0), BackgroundTransparency = 1 }, row)
		local m = ctx.text(cell, {
			Name = "MoreCount",
			Position = U2(0.5, -S.petTile / 2, 0, 0),
			Size = UDim2.fromOffset(S.petTile, S.petTile),
			BackgroundTransparency = 0.55,
			BackgroundColor3 = Color3.new(0, 0, 0),
			Text = "+" .. egg0.more,
			TextSize = T.heading,
		})
		ctx.corner(m, 10)
	end
	return S.petRow
end

---------------------------------------------------------------- Défi des espèces du jour (2026-12-16)
-- Carte compacte : titre + rareté, 3 vignettes (vrai pet si découvert, silhouette « ??? » sinon), consigne, garantie (jauge). Hauteur fixe SIZE.daily.
function CalendarUi.dailyCard(ctx, v)
	if type(v) ~= "table" or type(v.species) ~= "table" then
		return nil
	end
	local S, T, COL = CalendarUi.SIZE, CalendarUi.TEXT, ctx.COL
	local f = card(ctx, "CalDaily", S.daily, v.done and COL.green or ctx.tierColor(v.tier))
	label(ctx, f, "DailyTitle", UDim2.fromOffset(12, 6), U2(0.62, -12, 0, 22), v.title, T.body, v.done and COL.green or COL.yellow)
	label(ctx, f, "DailyTier", U2(0.62, 0, 0, 6), U2(0.38, -12, 0, 22), v.tierName, T.small, ctx.tierColor(v.tier), Enum.TextXAlignment.Right)
	local P = S.dailyPet
	local strip = ctx.make("Frame", { Name = "DailyPets", Position = UDim2.fromOffset(8, 30), Size = U2(1, -16, 0, P + 18), BackgroundTransparency = 1 }, f)
	local n = math.max(#v.species, 3)
	for i, sp in ipairs(v.species) do
		local cell = ctx.make("Frame", { Name = "DailyCell", Position = U2((i - 1) / n, 2, 0, 0), Size = U2(1 / n, -4, 1, 0), BackgroundTransparency = 1 }, strip)
		petPic(ctx, cell, sp, P, U2(0.5, -P / 2, 0, 0))
		label(ctx, cell, "DailyName", UDim2.fromOffset(0, P + 2), U2(1, 0, 0, 16), sp.name, T.small, sp.known and COL.text or COL.muted, Enum.TextXAlignment.Center)
	end
	local y = 30 + P + 20
	label(ctx, f, "DailyText", UDim2.fromOffset(12, y), U2(1, -24, 0, 16), (not v.done and v.newText ~= "") and v.newText or v.text, T.small, COL.text)
	if not v.done then
		local barBg = ctx.make("Frame", { Name = "DailyBar", Position = UDim2.fromOffset(12, y + 22), Size = U2(0.35, -12, 0, 8), BackgroundColor3 = COL.bg }, f)
		ctx.corner(barBg, 4)
		ctx.corner(ctx.make("Frame", { Name = "DailyFill", Size = UDim2.fromScale(math.max(0.02, v.frac), 1), BackgroundColor3 = COL.yellow }, barBg), 4)
		label(ctx, f, "DailyGuarantee", U2(0.35, 4, 0, y + 18), U2(0.65, -16, 0, 16), v.guaranteeText, T.small, COL.muted)
	end
	return f
end

---------------------------------------------------------------- Rendu
function CalendarUi.render(ctx, m, events, daily)
	local S, T, COL = CalendarUi.SIZE, CalendarUi.TEXT, ctx.COL
	local out = { cells = {} }
	if type(m) ~= "table" then
		return out
	end
	-- 1. En-tête : série, jour, compte à rebours
	local head = card(ctx, "CalHeader", S.header)
	label(ctx, head, "Streak", UDim2.fromOffset(12, 6), U2(0.55, -12, 0, 24), "Série : " .. m.streak .. (m.streak > 1 and " jours" or " jour"), T.heading, COL.yellow)
	label(ctx, head, "DayOf", U2(0.55, 0, 0, 6), U2(0.45, -12, 0, 24), m.started and ("Jour " .. m.idx .. "/" .. m.total) or "Pas commencé", T.body, COL.muted, Enum.TextXAlignment.Right)
	local barBg = ctx.make("Frame", { Name = "StreakBar", Position = UDim2.fromOffset(12, 34), Size = U2(1, -24, 0, 10), BackgroundColor3 = COL.bg }, head)
	ctx.corner(barBg, 5)
	ctx.corner(ctx.make("Frame", { Name = "StreakFill", Size = UDim2.fromScale(math.max(0.02, m.streakFrac), 1), BackgroundColor3 = COL.green }, barBg), 5)
	out.countdown = label(ctx, head, "CalCountdown", UDim2.fromOffset(12, 48), U2(1, -24, 0, 18), m.countdown, T.small, COL.text)

	-- 2. Grand prix (prochain palier) + objectif du jour 30
	if m.prize then
		local p = m.prize
		local f = card(ctx, "CalPrize", S.prize, COL.yellow)
		if p.eggTier then
			egg(ctx, f, p.eggTier, 84, 100, UDim2.fromOffset(10, 16), "PrizeEgg")
		else
			icon(ctx, f, p.chips[1] and p.chips[1].iconKey, 64, UDim2.fromOffset(20, 34))
		end
		label(ctx, f, "PrizeTitle", UDim2.fromOffset(104, 8), U2(0.6, -104, 0, 20), p.title, T.body, COL.yellow)
		label(ctx, f, "PrizeWhen", U2(0.6, 0, 0, 8), U2(0.4, -12, 0, 20), p.when, T.body, p.inDays == 0 and COL.green or COL.text, Enum.TextXAlignment.Right)
		label(ctx, f, "PrizeHeadline", UDim2.fromOffset(104, 30), U2(1, -116, 0, 24), p.headline, T.big, p.eggTier and ctx.tierColor(p.eggTier) or COL.text)
		if p.egg and #p.egg.pets > 0 then
			local nmax = math.min(#p.egg.pets, 6)
			local strip = ctx.make("Frame", { Name = "PrizePets", Position = UDim2.fromOffset(104, 60), Size = U2(1, -116, 0, 44), BackgroundTransparency = 1 }, f)
			for i = 1, nmax do
				petPic(ctx, strip, p.egg.pets[i], 40, UDim2.fromOffset((i - 1) * 46, 2))
			end
			label(ctx, f, "PrizePetsNote", UDim2.fromOffset(104, 108), U2(1, -116, 0, 16), p.egg.total .. " pets possibles dans cet œuf", T.small, COL.muted)
		else
			local rest = {}
			for i, c in ipairs(p.chips) do
				if i > 1 or not p.eggTier then
					rest[#rest + 1] = c.text
				end
			end
			label(ctx, f, "PrizeMore", UDim2.fromOffset(104, 62), U2(1, -116, 0, 40), table.concat(rest, " · "), T.small, COL.muted).TextWrapped = true
		end
	end
	if m.finale then
		local f = card(ctx, "CalFinale", 40)
		egg(ctx, f, m.finale.eggTier, 30, 34, UDim2.fromOffset(8, 3), "FinaleEgg")
		local l = label(ctx, f, "FinaleText", UDim2.fromOffset(44, 2), U2(1, -52, 1, -4), m.finale.text, T.small, COL.text)
		l.TextWrapped = true
		l.TextTruncate = Enum.TextTruncate.None
	end

	-- 3. Navigation de semaine et 7 cases
	local nav = ctx.make("Frame", { Name = "CalNav", Size = U2(1, -8, 0, S.nav), BackgroundTransparency = 1 }, ctx.parent)
	local function weekBtn(name, txt, x, delta)
		local w = m.week + delta
		local on = w >= 1 and w <= m.weeks
		local b = button(ctx, nav, name, U2(x, x > 0 and -44 or 0, 0, 0), UDim2.fromOffset(44, 44), txt, on and COL.panel or COL.dis, on and COL.text or COL.disText, on and function()
			ctx.onWeek(w)
		end or nil)
		b.AutoButtonColor = on
	end
	weekBtn("WeekPrev", "‹", 0, -1)
	weekBtn("WeekNext", "›", 1, 1)
	label(ctx, nav, "WeekLabel", UDim2.fromOffset(52, 0), U2(1, -104, 1, 0), "Semaine " .. m.week .. "/" .. m.weeks, T.heading, COL.text, Enum.TextXAlignment.Center)

	local strip = ctx.make("Frame", { Name = "CalWeek", Size = U2(1, -8, 0, S.cell), BackgroundTransparency = 1 }, ctx.parent)
	local n = 7
	for i, c in ipairs(m.cells) do
		local bgc = c.state == "claimed" and COL.dis or (c.state == "today" and COL.green or (c.state == "missed" and Color3.fromRGB(120, 60, 60) or COL.panel))
		local b = ctx.make(
			"TextButton",
			{ Name = "CalDay", LayoutOrder = c.d, Position = U2((i - 1) / n, 2, 0, 0), Size = U2(1 / n, -4, 1, 0), Selectable = true, AutoButtonColor = true, BackgroundColor3 = bgc, Text = "" },
			strip
		)
		b:SetAttribute("Day", c.d)
		b:SetAttribute("State", c.state)
		ctx.corner(b, 10)
		if ctx.pressFx then
			ctx.pressFx(b)
		end
		local dark = c.state == "today"
		label(ctx, b, "DayNum", UDim2.fromOffset(2, 3), U2(1, -4, 0, 16), c.dayText, T.small, dark and COL.dark or COL.muted, Enum.TextXAlignment.Center)
		icon(ctx, b, c.iconKey, 44, U2(0.5, -22, 0, 21), c.eggTier and (c.kind == "egg" or c.kind == "draw") and c.eggTier or nil)
		if c.state == "claimed" then -- coche DESSINÉE par-dessus l'icône (décor) : l'œuf reste visible, grisé
			for k, rot in ipairs({ 45, -45 }) do
				ctx.make("Frame", {
					Name = "DecoCheck",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = U2(0.5, k == 1 and -6 or 4, 0, 46),
					Size = UDim2.fromOffset(k == 1 and 14 or 26, 5),
					Rotation = rot,
					BorderSizePixel = 0,
					BackgroundColor3 = COL.green,
				}, b)
			end
		end
		label(ctx, b, "Label", UDim2.fromOffset(2, 68), U2(1, -4, 0, 18), c.label, T.small, dark and COL.dark or COL.text, Enum.TextXAlignment.Center)
		local chip = ctx.text(b, {
			Name = "Chip",
			Position = UDim2.fromOffset(3, 90),
			Size = U2(1, -6, 0, 22),
			BackgroundTransparency = 0,
			BackgroundColor3 = dark and COL.yellow or COL.bg,
			Text = c.chip,
			TextSize = T.small,
			TextColor3 = dark and COL.dark or (c.state == "missed" and COL.red or COL.text),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		ctx.corner(chip, 8)
		if c.prize then
			local s = ctx.make("UIStroke", { Color = c.eggTier and ctx.tierColor(c.eggTier) or COL.yellow, Thickness = 3 }, b)
			if c.state == "today" and ctx.pulse then
				ctx.pulse(s)
			end
		elseif c.state == "today" then
			local s = ctx.make("UIStroke", { Color = COL.yellow, Thickness = 3 }, b)
			if ctx.pulse then
				ctx.pulse(s)
			end
		elseif m.detail and m.detail.d == c.d then
			ctx.make("UIStroke", { Color = COL.text, Thickness = 2 }, b)
		end
		b.Activated:Connect(function()
			if c.state == "today" and m.canClaim then
				ctx.onClaim(c.d) -- toucher la case du jour la réclame (le serveur valide), comme le gros bouton
			end
			ctx.onSelect(c.d)
		end)
		out.cells[c.d] = b
	end

	-- 4. Un seul gros bouton « Récupérer »
	if m.canClaim and m.eligible then
		local claim = button(ctx, ctx.parent, "CalClaim", nil, U2(1, -8, 0, S.claim), "Récupérer le jour " .. m.todayIdx, COL.green, COL.dark, function()
			ctx.onClaim(m.todayIdx)
		end)
		claim.TextSize = T.big
		out.claim = claim
	end
	out.daily = CalendarUi.dailyCard(ctx, daily) -- 2026-12-16 : défi des espèces du jour (nil si aucun défi aujourd'hui)

	-- 5. Détail du jour choisi
	local d = m.detail
	if d then
		local rows = math.ceil(#d.chips / 2)
		local h = 38 + rows * S.chipRow + 6
		if d.egg then
			h = h + 22 + S.petRow + (d.egg.upPct > 0 and 18 or 0)
		elseif d.draw then
			h = h + 22 + S.drawRow
		end
		local f = card(ctx, "CalDetail", h)
		label(ctx, f, "DetailTitle", UDim2.fromOffset(12, 8), U2(1, -24, 0, 22), d.title, T.heading, d.state == "today" and COL.green or (d.state == "missed" and COL.red or COL.text))
		for i, c in ipairs(d.chips) do
			local col0, row0 = (i - 1) % 2, math.floor((i - 1) / 2)
			local cf = ctx.make("Frame", { Name = "RewardChip", Position = U2(col0 * 0.5, 8, 0, 38 + row0 * S.chipRow), Size = U2(0.5, -12, 0, S.chipRow - 4), BackgroundColor3 = COL.bg }, f)
			ctx.corner(cf, 8)
			icon(ctx, cf, c.iconKey, 26, UDim2.fromOffset(2, 2), c.kind == "egg" and c.tier or nil)
			label(ctx, cf, "ChipText", UDim2.fromOffset(34, 0), U2(1, -38, 1, 0), c.text, T.body, c.tier and ctx.tierColor(c.tier) or COL.text)
		end
		local y = 38 + rows * S.chipRow + 4
		if d.egg then
			label(ctx, f, "EggTitle", UDim2.fromOffset(12, y), U2(1, -24, 0, 18), "Dans cet œuf (" .. d.egg.total .. " pets possibles) :", T.body, COL.yellow)
			y = y + 22
			y = y + petRow(ctx, f, d.egg, y)
			if d.egg.upPct > 0 then
				label(ctx, f, "EggUp", UDim2.fromOffset(12, y), U2(1, -24, 0, 16), d.egg.upText, T.small, COL.muted)
			end
		elseif d.draw then
			label(ctx, f, "DrawTitle", UDim2.fromOffset(12, y), U2(1, -24, 0, 18), "Œuf surprise : une de ces raretés", T.body, COL.yellow)
			y = y + 22
			local row = ctx.make("Frame", { Name = "DrawRow", Position = UDim2.fromOffset(8, y), Size = U2(1, -16, 0, S.drawRow), BackgroundTransparency = 1 }, f)
			for i, e in ipairs(d.draw) do
				local cell = ctx.make("Frame", { Name = "DrawCell", Position = U2((i - 1) / #d.draw, 2, 0, 0), Size = U2(1 / #d.draw, -4, 1, 0), BackgroundTransparency = 1 }, row)
				egg(ctx, cell, e.tier, 52, 60, U2(0.5, -26, 0, 0), "DrawEgg")
				label(ctx, cell, "DrawName", UDim2.fromOffset(0, 64), U2(1, 0, 0, 18), e.name, T.small, ctx.tierColor(e.tier), Enum.TextXAlignment.Center)
				label(ctx, cell, "DrawPct", UDim2.fromOffset(0, 83), U2(1, 0, 0, 18), e.text, T.body, COL.text, Enum.TextXAlignment.Center)
			end
		end
		if d.canClaim then
			out.detailClaim = true -- le gros bouton « Récupérer » au-dessus suffit (un seul bouton de réclamation)
		end
	end
	out.detail = d

	-- 6. Espèces d'événement et de saison
	if type(events) == "table" and #events > 0 then
		label(ctx, ctx.parent, "EventsTitle", nil, U2(1, -8, 0, 24), "Espèces d'événement et de saison", T.heading, COL.yellow)
		for _, e in ipairs(events) do
			local h = S.eventHead + #e.species * S.eventRow + 4
			local f = card(ctx, "CalEvent", h, e.active and COL.green or nil)
			label(ctx, f, "EventName", UDim2.fromOffset(12, 4), U2(0.55, -12, 0, 20), e.name, T.body, e.active and COL.green or COL.text)
			label(ctx, f, "EventStatus", U2(0.55, 0, 0, 4), U2(0.45, -12, 0, 20), e.status, T.small, e.active and COL.green or COL.muted, Enum.TextXAlignment.Right)
			label(ctx, f, "EventDates", UDim2.fromOffset(12, 24), U2(1, -24, 0, 18), e.dates, T.small, COL.muted)
			for i, s in ipairs(e.species) do
				local y = S.eventHead + (i - 1) * S.eventRow
				petPic(ctx, f, s, 56, UDim2.fromOffset(10, y))
				label(ctx, f, "SpeciesName", UDim2.fromOffset(74, y), U2(1, -84, 0, 18), s.name .. " · " .. s.tierName, T.body, s.known and ctx.tierColor(s.tier) or COL.text)
				local how = label(ctx, f, "SpeciesHow", UDim2.fromOffset(74, y + 20), U2(1, -84, 0, 36), s.how, T.small, COL.muted)
				how.TextWrapped = true
				how.TextTruncate = Enum.TextTruncate.None
				how.TextYAlignment = Enum.TextYAlignment.Top
			end
		end
	end
	return out
end

return CalendarUi
