-- HudLayout : mise en page PURE du HUD de course (aucune API Roblox, testable sous Lune). Tout est en PIXELS.
-- Principe (reference mobile portrait) : la distance en gros texte blanc en haut a gauche SOUS la barre Roblox,
-- le bouton pause « II » en haut a droite, pieces et saison discretes sous la distance, sans gros cadres.
-- insets = { top, left, right } en pixels (GuiService:GetGuiInset + zones sures) ; le client les relit et rappelle compute.
-- NON VERIFIE hors Studio : la valeur reelle des insets sur telephone (encoche, barre Roblox).
local HudLayout = {}

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

local function rect(x: number, y: number, w: number, h: number)
	return { x = x, y = y, w = w, h = h, bottom = y + h, right = x + w }
end

function HudLayout.compute(viewW: number, viewH: number, insets: any)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 100 or h < 100 then
		w, h = 800, 600
	end
	insets = type(insets) == "table" and insets or {}
	local insetTop = math.max(finite(insets.top, 0), 0)
	local insetLeft = math.max(finite(insets.left, 0), 0)
	local insetRight = math.max(finite(insets.right, 0), 0)
	local m = math.clamp(math.floor(math.min(w, h) * 0.03), 8, 20)
	local top = insetTop + math.floor(m * 0.5)
	local left = insetLeft + m

	local out: any = { Margin = m, Top = top }
	-- distance : gros texte blanc (contour fait par le client)
	local big = math.clamp(math.floor(math.min(h * 0.05, w * 0.09)), 26, 54) -- telephone etroit : jamais sur le total
	out.DistanceSize = big
	out.Distance = rect(left, top, math.floor(big * 4.0), math.floor(big * 1.15))
	-- compteurs discrets : texte seul, petite taille
	-- jamais sous 16 px (volet ecritures) ; seule exception : paysage minuscule (< 380 px de haut, ex. 640x360) a 14 px
	-- pour garder la vue 3D degagee (test hublisible)
	local small = math.clamp(math.floor(h * 0.026), h >= 380 and 16 or 14, 22)
	out.SmallSize = small
	out.Coins = rect(left, out.Distance.bottom, math.floor(small * 9), math.floor(small * 1.3))
	out.Season = rect(left, out.Coins.bottom, math.floor(small * 9), math.floor(small * 1.3))
	out.HudBottom = out.Season.bottom
	-- pause en haut a droite (bouton masque par le drapeau Launch PAUSE_BUTTON ; la place reste reservee), aide « ? » a gauche
	local pz = math.clamp(math.floor(math.min(w, h) * 0.085), 44, 56) -- cible tactile >= 44 px
	out.Pause = rect(w - insetRight - m - pz, top, pz, pz)
	local hz = math.floor(pz * 0.8)
	out.Help = rect(out.Pause.x - hz - 8, top + math.floor((pz - hz) / 2), hz, hz)
	-- total de pieces EN COURSE (reference) : en haut a droite, a gauche de l'aide « ? » et de la pause, aligne a droite ;
	-- gain recent « (+3) » juste dessous. (out.Coins, a gauche, reste la place du compteur du bateau.)
	local cw = math.floor(small * 6)
	-- (aucun bouton « ? » en course : le total se cale contre la pause, jamais sur la distance des telephones etroits)
	out.CoinsTop = rect(out.Pause.x - 8 - cw, top, cw, math.floor(small * 1.4))
	out.CoinsGain = rect(out.CoinsTop.x, out.CoinsTop.bottom, cw, math.floor(small * 1.2))
	-- tracker d'objectif EN COURSE (retour v95 R4) : la ligne libre sous la distance (le compteur du bateau passe en haut
	-- a droite en course) ; une ligne, texte court, jamais sur le total de pieces ni sur son gain.
	local ow = math.max(math.min(math.floor(w * 0.5), small * 18, out.CoinsGain.x - 8 - left), 80)
	out.Objective = rect(left, out.Distance.bottom, ow, out.Coins.h)
	-- colere : sous la pause (et sous le gain), alignee a droite
	local aw = math.clamp(math.floor(w * 0.34), 110, 260)
	out.Anger =
		rect(w - insetRight - m - aw, math.max(out.Pause.bottom, out.CoinsGain.bottom) + 6, aw, math.floor(small * 1.2))
	-- photo : sous la colere, a droite (jamais au centre, la ou passent messages et bulle du tutoriel)
	local photoW, photoH = math.max(pz, 64), math.max(44, math.floor(pz * 0.8))
	out.Photo = rect(w - insetRight - m - photoW, out.Anger.bottom + 6, photoW, photoH)
	-- message : centre, sous les compteurs, en dessous de la colere et de la photo si elles descendent plus bas
	local msgTop = math.max(out.HudBottom, out.Photo.bottom) + 6
	local mw = math.min(w - 2 * m, 560)
	out.Message = rect(math.floor((w - mw) / 2), msgTop, mw, math.clamp(math.floor(small * 2.4), 34, 54))
	local aw2 = math.min(math.floor(w * 0.6), 320)
	out.Animal = rect(math.floor((w - aw2) / 2), out.Message.bottom + 4, aw2, math.floor(small * 1.4))
	out.Boss = rect(math.floor((w - mw) / 2), out.Animal.bottom + 4, mw, math.floor(small * 1.4))
	out.Lanes = rect(math.floor((w - mw) / 2), out.Boss.bottom + 4, mw, math.clamp(math.floor(h * 0.06), 28, 50))
	-- bulle du tutoriel en course : sous tout le HUD haut
	out.TutorialTop = math.max(out.HudBottom, out.Photo.bottom) + 6
	-- rangee de boutons du bateau : jamais sous les compteurs
	out.HubRowY = math.max(math.floor(h * 0.18), out.HudBottom + 10)
	out.View = { w = w, h = h }
	return out
end

-- HUB (bateau) : mise en page PURE de l'ecran du bateau, en pixels (refonte C2, references zoo_ref_habitat.jpg).
-- Au bateau on n'affiche QUE : la barre du haut (pieces + petit bouton « + » vers la boutique ; compteur de saison
-- masque par le drapeau Launch SEASON_COUNTER, sa place reste reservee), une pastille « sauvegarde indisponible » (une
-- ligne, seulement si besoin), un message court (temporaire), une COLONNE de 6 boutons-icones a gauche (Zoo, Missions,
-- Album, Carte, Boutique, Calendrier ; icone dessinee + libelle dessous, pastille rouge quand il y a quelque chose a recuperer), le
-- selecteur de monture, un grand bouton JOUER et l'objectif du boss en petit sous JOUER. La scene 3D du zoo occupe le
-- centre. Aucun rectangle ne chevauche un autre (tests/hublisible.luau, tests/hudsizes.luau, tests/menus.luau).
--  * La colonne tient d'un bloc sous la barre du haut ; sinon elle passe sur deux colonnes cote a cote (3 + 3).
--  * La pile JOUER est centree en bas (decalee a droite des colonnes si besoin) ; en tactile, le bouton de saut Roblox
--    (JumpZone, 70 px si le petit cote <= 500 px, 120 px sinon) n'est recouvert par rien.
-- insets = { top, left, right, bottom }. Le rectangle Help (= Pause de HudLayout.compute, haut droite) reste reserve au
-- bouton « ? » du tutoriel. NON VERIFIE hors Studio : la hauteur reelle de la barre Roblox et du bouton de saut.
HudLayout.HubButtons = {
	-- libelle seul (casse mixte, comme la reference) ; l'icone est DESSINEE par le client (UiKit.icon), aucun emoji
	{ Id = "Zoo", Label = "Zoo" },
	{ Id = "Missions", Label = "Missions", Split = "Mis-\nsions" },
	{ Id = "Collection", Label = "Album" },
	{ Id = "Map", Label = "Carte" },
	{ Id = "Shop", Label = "Boutique", Split = "Bou-\ntique" },
	-- calendrier de retour (cadeau du jour, serie) : 6e tuile, la colonne passe sur 2 colonnes (3 + 3) si besoin
	{ Id = "Calendar", Label = "Calendrier", Split = "Calen-\ndrier" },
}
HudLayout.SaveUnavailableText = "Sauvegarde indisponible : progression non enregistrée"
HudLayout.MinTouch = 44 -- taille tactile minimale (px)
HudLayout.LabelText = 16 -- police des libelles sous les icones (px, jamais moins)
HudLayout.CompactSide = 500 -- petit cote (px) en dessous duquel le bateau passe en mode telephone compact

-- LARGEUR D'UNE ETIQUETTE (retours v103, U3) : estimation PRUDENTE (police grasse de type Gotham, contour compris),
-- en px, d'un texte d'une ligne a la taille `size`. Sert a ne jamais laisser deborder un libelle de tuile sur la tuile
-- voisine (« Mission/Boutique », « Album/Calendrier » se chevauchaient : libelle de 16 px plus large que la tuile).
local NARROW =
	{ i = 0.32, l = 0.32, j = 0.34, t = 0.42, f = 0.4, r = 0.42, ["."] = 0.3, [","] = 0.3, ["'"] = 0.28, [" "] = 0.3 }
local WIDE = { m = 0.92, w = 0.88, M = 0.95, W = 0.98 }
function HudLayout.labelWidth(text: any, size: number?): number
	local s = math.max(finite(size, HudLayout.LabelText), 1)
	local em = 0
	for _, code in utf8.codes(tostring(text or "")) do
		local ch = utf8.char(code)
		if NARROW[ch] then
			em += NARROW[ch]
		elseif WIDE[ch] then
			em += WIDE[ch]
		elseif ch:match("^%u$") then
			em += 0.74
		else
			em += 0.64
		end
	end
	return math.ceil(em * s) + 2 -- + contour du texte
end
HudLayout.LabelPad = 6 -- marge totale (px) entre le libelle et les bords de sa tuile

-- Zone du bouton de saut tactile Roblox (TouchJump) : taille 70 si le petit cote <= 500 px, 120 sinon ;
-- position (1, -(1.5 * taille - 10)) en x, (1, -taille - 20) (petit) ou (1, -1.75 * taille) (grand) en y.
function HudLayout.jumpZone(viewW: number, viewH: number)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	local small = math.min(w, h) <= 500
	local s = small and 70 or 120
	local x = w - (1.5 * s - 10)
	local y = small and (h - s - 20) or (h - 1.75 * s)
	return rect(math.floor(x), math.floor(y), s, s)
end

-- Part minimale de la hauteur laissee a la vue 3D du zoo quand le logo est pose (au-dessus des seuils testes 15 % / 12 %).
HudLayout.LogoFreeShare = { Portrait = 0.2, Landscape = 0.16 }

function HudLayout.hub(viewW: number, viewH: number, insets: any, opts: any)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 100 or h < 100 then
		w, h = 800, 600
	end
	insets = type(insets) == "table" and insets or {}
	opts = type(opts) == "table" and opts or {}
	local base = HudLayout.compute(w, h, insets)
	local insetLeft = math.max(finite(insets.left, 0), 0)
	local insetRight = math.max(finite(insets.right, 0), 0)
	local insetBottom = math.max(finite(insets.bottom, 0), 0)
	local m = base.Margin
	local top = base.Top
	local left = insetLeft + m
	local portrait = w < h
	local out: any = { Margin = m, Top = top, Portrait = portrait, View = { w = w, h = h } }
	-- bouton « ? Aide » (retour v95 R4 : rappelle l'accueil des menus), en haut a droite, >= 44 px de haut
	local hw = math.max(base.Pause.w * 2, 96)
	out.Help = rect(base.Pause.right - hw, base.Pause.y, hw, base.Pause.h)

	-- barre du haut : pieces (texte) + bouton « + » (>= 44 px) ; saison dessous (masquee en sortie)
	local small = base.SmallSize
	out.SmallSize = small
	local barH = HudLayout.MinTouch
	local plus = HudLayout.MinTouch
	-- (le compteur laisse ~70 px au bouton du coffre gratuit, sans descendre sous min(8 x texte, 96) px)
	local coinsRoom = out.Help.x - 8 - left - plus - 4
	local cw =
		math.max(math.min(math.floor(small * 8), coinsRoom - 70), math.min(math.floor(small * 8), 96, coinsRoom), 60)
	out.Coins = rect(left, top, cw, barH)
	out.CoinsPlus = rect(out.Coins.right + 4, top, plus, barH)
	out.Season = rect(left, out.Coins.bottom, cw, math.floor(small * 1.3))
	-- COFFRE GRATUIT (Retention) : bouton de la barre du haut, entre le « + » et l'aide, >= 44 px. Etroit (telephone) :
	-- icone en haut et minuteur dessous (texte 14 px) ; large : icone a gauche et minuteur a droite. nil si pas la place.
	local chestX = out.CoinsPlus.right + 6
	local chestW = math.min(out.Help.x - 6 - chestX, 132)
	if not portrait then
		-- paysage : la pastille de sauvegarde garde sa place sur la ligne du haut (>= 240 px) ; le coffre se resserre
		-- jusqu'a 100 px (mode large) pour la lui laisser
		local keep = out.Help.x - 8 - m - 240 - chestX
		chestW = math.max(math.min(chestW, keep), math.min(chestW, 100))
	end
	if chestW >= HudLayout.MinTouch then
		out.Chest = rect(chestX, top, chestW, out.Help.h) -- hauteur de l'aide (>= 44 px ; 56 px sur grand ecran / TV)
		out.ChestWide = chestW >= 100
		out.ChestTextSize = out.ChestWide and math.max(small - 2, 16) or 16
	end

	-- colonne(s) de boutons-icones a gauche, sous la barre du haut
	local gap = math.clamp(math.floor(m * 0.7), 6, 12)
	local n = #HudLayout.HubButtons
	-- TELEPHONE (retour v95 R4 « interface trop chargee ») : petit cote <= CompactSide px -> tuiles plus petites
	-- (<= 54 px, jamais < 44), logo masque ; la cible tactile reste >= 44 px et rien ne se chevauche.
	local compact = math.min(w, h) <= HudLayout.CompactSide
	out.Compact = compact
	local icon = compact and math.clamp(math.floor(math.min(w, h) * 0.11), HudLayout.MinTouch, 54)
		or math.clamp(math.floor(math.min(w, h) * 0.14), HudLayout.MinTouch, 72)
	local labelH = HudLayout.LabelText + 2
	local colTop = out.Season.bottom + gap
	local bottom = h - insetBottom - m
	-- pile JOUER (calculee d'abord : la colonne ne doit pas la toucher)
	local jw = portrait and math.min(math.floor(w * 0.66), 320) or math.clamp(math.floor(w * 0.3), 200, 340)
	local jh = math.clamp(math.floor(h * 0.075), 52, 76)
	local bossH = math.max(math.floor(small * 1.5), 20)
	local pickH = HudLayout.MinTouch
	local trackH = math.max(math.floor(small * 1.6), 28) -- tracker d'objectif au-dessus du selecteur de monture
	local stackH = trackH + 6 + pickH + 6 + jh + 4 + bossH
	local jump = opts.touch == true and HudLayout.jumpZone(w, h) or nil
	out.JumpZone = jump
	local function columns(size, cols)
		local cell = size + labelH + 2
		local rows = math.ceil(n / cols)
		return cell, rows, rows * cell + (rows - 1) * gap
	end
	-- U3 : largeur de chaque colonne = max(icone, libelle le plus large de la colonne + marge) : un libelle tient
	-- toujours dans SA tuile (icone carree centree), jamais sur la voisine. Si la colonne deviendrait trop large pour
	-- l'ecran (telephone), les libelles longs passent sur DEUX lignes coupees (« Calen-/drier »), toujours a 16 px.
	local function labelOf(def, twoLines)
		return (twoLines and def.Split) or def.Label
	end
	local function colWidths(size, cols, rowsN, twoLines)
		local widths = {}
		for i, def in ipairs(HudLayout.HubButtons) do
			local c = cols == 1 and 1 or (math.floor((i - 1) / rowsN) + 1)
			local need = 0
			for line in string.gmatch(labelOf(def, twoLines), "[^\n]+") do
				need = math.max(need, HudLayout.labelWidth(line, HudLayout.LabelText) + HudLayout.LabelPad)
			end
			widths[c] = math.max(widths[c] or size, size, need)
		end
		return widths
	end
	local limit = bottom
	if portrait then
		-- en portrait la colonne longe la pile JOUER : elle s'arrete au-dessus d'elle
		limit = bottom - stackH - 8
	end
	local cols, cell, rows, colH
	local function fit()
		cols = 1
		cell, rows, colH = columns(icon, 1)
		if colTop + colH > limit and not portrait then
			-- paysage (PC) : la 6e tuile (Calendrier) ne doit pas faire passer la colonne sur deux ; on reduit d'abord un
			-- peu les tuiles (jamais sous 60 px) ; si cela ne suffit pas, deux colonnes avec la taille d'origine
			local tryIcon = icon
			while colTop + colH > limit and tryIcon > 60 do
				tryIcon -= 2
				cell, rows, colH = columns(tryIcon, 1)
			end
			if colTop + colH <= limit then
				icon = tryIcon
			else
				cell, rows, colH = columns(icon, 1)
			end
		end
		if colTop + colH > limit then
			cols = 2
			cell, rows, colH = columns(icon, 2)
			while colTop + colH > limit and icon > HudLayout.MinTouch do
				icon -= 2
				cell, rows, colH = columns(icon, 2)
			end
		end
	end
	local icon0 = icon
	fit()
	local twoLines = false
	local widths = colWidths(icon, cols, rows, false)
	local total = 0
	for _, cw2 in ipairs(widths) do
		total += cw2
	end
	if total + (cols - 1) * gap > math.floor(w * (portrait and 0.36 or 0.24)) then
		twoLines = true
		labelH = 2 * HudLayout.LabelText + 4
		icon = icon0
		fit()
		widths = colWidths(icon, cols, rows, true)
		if colTop + colH > limit then
			-- deux lignes ne tiennent pas en hauteur (petit paysage) : une ligne, colonnes plus larges
			twoLines = false
			labelH = HudLayout.LabelText + 2
			icon = icon0
			fit()
			widths = colWidths(icon, cols, rows, false)
		end
	end
	out.IconSize = icon
	out.LabelSize = HudLayout.LabelText
	out.LabelLines = twoLines and 2 or 1
	out.LabelH = labelH
	out.Columns = cols
	out.Buttons = {}
	out.Labels = {}
	local colX, colW = {}, 0
	for c = 1, cols do
		colX[c] = left + colW + (c > 1 and gap or 0)
		colW = colX[c] - left + widths[c]
	end
	out.ColumnWidths = widths
	for i, def in ipairs(HudLayout.HubButtons) do
		local c = cols == 1 and 0 or math.floor((i - 1) / rows)
		local r = cols == 1 and (i - 1) or ((i - 1) % rows)
		out.Buttons[def.Id] = rect(colX[c + 1], colTop + r * (cell + gap), widths[c + 1], cell)
		out.Labels[def.Id] = labelOf(def, twoLines)
	end
	out.Column = rect(left, colTop, colW, colH)
	out.Row = out.Column -- (compatibilite : ancien nom de la rangee)
	local contentX = out.Column.right + m -- tout ce qui suit reste a droite des colonnes

	-- pile JOUER : monture, JOUER, objectif du boss (petit), centree en bas, a droite des colonnes
	local cx = math.max(math.floor(w / 2), contentX + math.ceil(jw / 2))
	local maxRight = w - insetRight - m
	if cx + math.ceil(jw / 2) > maxRight then
		jw = math.max(200, math.min(jw, maxRight - contentX))
		cx = math.max(math.floor(w / 2), contentX + math.ceil(jw / 2))
		cx = math.min(cx, maxRight - math.ceil(jw / 2))
	end
	local stackBottom = bottom
	if jump and portrait and cx + math.ceil(jw / 2) > jump.x then
		stackBottom = math.min(stackBottom, jump.y - 6)
	end
	out.BossLine = rect(cx - math.floor(jw / 2), stackBottom - bossH, jw, bossH)
	out.Play = rect(cx - math.floor(jw / 2), out.BossLine.y - 4 - jh, jw, jh)
	out.MountPicker = rect(cx - math.floor(jw / 2), out.Play.y - 6 - pickH, jw, pickH)
	-- tracker d'objectif (retour v95 R4) : une ligne courte juste au-dessus du selecteur, largeur de la pile JOUER
	-- (paysage avec assez de place a droite de la pile : a cote de JOUER, sur 2 lignes, pour garder la vue 3D)
	local sideX = cx + math.ceil(jw / 2) + m
	local sideW = maxRight - sideX
	local side = rect(sideX, out.Play.y, math.min(math.max(sideW, 0), 320), jh)
	if jump and HudLayout.overlaps(side, jump) then
		sideW = 0 -- bouton de saut tactile a droite : pas de tracker lateral
	end
	local leftW = (cx - math.floor(jw / 2) - m) - contentX
	if not portrait and sideW >= 160 then
		out.Tracker = side
	elseif not portrait and leftW >= 140 then
		local lw = math.min(leftW, 320)
		out.Tracker = rect(cx - math.floor(jw / 2) - m - lw, out.Play.y, lw, jh)
	end
	if portrait then
		local tw = math.min(math.max(jw + 40, 240), maxRight - contentX)
		out.Tracker = rect(cx - math.floor(tw / 2), out.MountPicker.y - 6 - trackH, tw, trackH)
	end
	out.TrackerTextSize = math.max(small, 16)
	out.BossTextSize = math.max(small - 2, 16)
	-- ANIMAL DE LA SEMAINE (Retention) : bandeau d'UNE ligne colle au tracker (portrait : juste au-dessus ; paysage : juste
	-- dessous, a hauteur de la ligne du boss). Absent (nil) si l'ecran fait moins de 360 px de large ou si le tracker
	-- partage la ligne du message (paysage serre) : le telephone n'est jamais surcharge.
	-- (paysage : exactement la hauteur de la ligne du boss, qui tient toujours sous JOUER ; portrait : >= 22 px)
	local weekH = portrait and math.max(bossH, 22) or bossH
	local weekSize = math.min(math.max(small - 2, 14), math.floor(weekH / 1.3))
	if w >= 360 and out.Tracker then
		local T = out.Tracker
		local cand
		if portrait then
			cand = rect(T.x, T.y - 4 - weekH, T.w, weekH)
		else
			cand = rect(T.x, T.bottom + 4, T.w, weekH)
			if cand.bottom > bottom or (jump and HudLayout.overlaps(cand, jump)) then
				cand = nil
			end
		end
		if cand then
			out.Weekly = cand
			out.WeeklyTextSize = weekSize
		end
	end

	-- pastille de sauvegarde : une ligne, a droite des colonnes, sous la barre du haut ET sous le bouton d'aide
	local pillSize = math.max(small - 3, 12)
	out.PillTextSize = pillSize
	local areaW = math.max(maxRight - contentX, 80)
	local pw = math.min(areaW, 560)
	local pillTop = math.max(out.Season.bottom, out.Help.bottom) + 6
	out.SavePill = rect(contentX + math.floor((areaW - pw) / 2), pillTop, pw, math.floor(pillSize * 1.6))
	-- paysage : la pastille tient sur la ligne de la barre du haut (entre le « + » et l'aide)
	local barRight = out.Chest and out.Chest.right or out.CoinsPlus.right -- (le coffre gratuit fait partie de la barre)
	local rowRoom = out.Help.x - 8 - (barRight + m)
	-- paysage serre (bouton de saut a droite, pas de place a cote de JOUER) : le tracker partage la ligne du message
	-- court (TrackerShared : le client le masque pendant qu'un message s'affiche) ; la vue 3D garde sa place
	local shared = out.Tracker == nil
	local stackTop = shared and out.MountPicker.y or math.min(out.Tracker.y, out.MountPicker.y)
	if out.Weekly then
		stackTop = math.min(stackTop, out.Weekly.y)
	end
	if not portrait and rowRoom >= 240 then
		local pw2 = math.min(rowRoom, 560)
		out.SavePill = rect(barRight + m + math.floor((rowRoom - pw2) / 2), top, pw2, math.floor(pillSize * 1.6))
	end

	-- message court (notifications du bateau) : a droite des colonnes, sous la pastille, au-dessus de la pile JOUER
	local msgTop = math.max(out.SavePill.bottom, out.Season.bottom, out.Help.bottom) + 6
	local msgX = contentX
	if not portrait then
		-- paysage : le message passe a droite du compteur de saison, juste sous la barre du haut (hauteur rare)
		msgX = math.max(contentX, out.Season.right + m)
		msgTop = math.max(out.SavePill.bottom, out.CoinsPlus.bottom, out.Help.bottom) + 6
		areaW = math.max(maxRight - msgX, 80)
	end
	local mw = math.min(areaW, 520)
	local mh = math.clamp(math.floor(small * 2.2), 28, 54) -- petit ecran : 28 px, la vue 3D garde sa place
	if msgTop + mh > stackTop - 6 then
		mh = math.max(stackTop - 6 - msgTop, 0)
	end
	out.Message = rect(msgX + math.floor((areaW - mw) / 2), msgTop, mw, mh)
	if shared then
		out.Tracker = rect(out.Message.x, out.Message.y, out.Message.w, math.max(out.Message.h, 28))
		out.TrackerShared = true
	end
	-- haut de la pile du bas : la bulle du tutoriel au bateau s'arrete au-dessus (information pour TutorialUI)
	out.ControlsTop = stackTop
	-- logo du jeu (image 2:1, UIImages.logo_wild_rush) juste au-dessus de la pile JOUER, centre sur elle ; seulement s'il
	-- reste au moins LogoFreeShare de la hauteur pour la vue 3D (sinon nil : pas de logo, rien d'autre ne bouge)
	local lh = math.clamp(math.floor(h * 0.08), 36, 80)
	local lw = math.min(lh * 2, jw)
	lh = math.floor(lw / 2)
	local logoY = stackTop - 6 - lh
	local needFree = math.ceil(h * (portrait and HudLayout.LogoFreeShare.Portrait or HudLayout.LogoFreeShare.Landscape))
	if not compact and logoY - out.Message.bottom >= needFree then
		out.Logo = rect(cx - math.floor(lw / 2), logoY, lw, lh)
		out.ControlsTop = out.Logo.y
	end
	-- espace libre pour la vue 3D (entre le message et la pile JOUER, logo compris)
	out.FreeTop, out.FreeBottom = out.Message.bottom, out.ControlsTop
	return out
end

-- ZONE LIBRE de la vue 3D du bateau (angle du bateau, IMPL-ANGLE-BATEAU) : a droite de la colonne de tuiles, sous la barre du
-- haut et le message, au-dessus de la pile JOUER (logo, tracker, animal de la semaine compris), a gauche du bord droit
-- (zone sure). HubCamera.frameZoo y cadre les enclos, la proue et le canon. H = resultat de HudLayout.hub.
function HudLayout.hubFree(H)
	if type(H) ~= "table" or type(H.Column) ~= "table" or type(H.View) ~= "table" then
		return nil
	end
	local m = finite(H.Margin, 8)
	local x0 = H.Column.right + m
	local x1 = (H.Help and H.Help.right or (H.View.w - m))
	-- haut : sous la barre (pieces, aide, pastille de sauvegarde) ; le message court est passager (il peut passer
	-- par-dessus le pont quelques secondes). Bas : haut de la pile JOUER (selecteur, tracker, semaine) ; le logo decoratif
	-- peut couvrir le ciel au-dessus d'elle.
	local y0 = 0
	for _, k in ipairs({ "Help", "Coins", "CoinsPlus", "Chest", "SavePill" }) do
		local r = H[k]
		if type(r) == "table" and r.y < H.View.h / 2 then
			y0 = math.max(y0, r.bottom)
		end
	end
	y0 += 4
	local y1 = H.View.h
	for _, k in ipairs({ "MountPicker", "Tracker", "Weekly", "Play" }) do
		local r = H[k]
		if type(r) == "table" and r.y > H.View.h / 2 then
			y1 = math.min(y1, r.y)
		end
	end
	y1 -= 4
	if x1 - x0 < 40 or y1 - y0 < 40 then
		return nil
	end
	local out = rect(x0, y0, x1 - x0, y1 - y0)
	out.vw, out.vh = H.View.w, H.View.h
	return out
end

-- Panneau du bas des menus (zoo / habitat) : rectangle pose en bas de l'ecran, la scene 3D reste visible au-dessus.
-- Portrait : toute la largeur (marges), au plus 56 % de la hauteur ; paysage : centre, 640 px de large au plus, 62 %.
-- Le haut (barre Roblox) n'est jamais recouvert. ratio : part de la hauteur voulue (defaut 0.5).
function HudLayout.bottomSheet(viewW: number, viewH: number, insets: any, ratio: number?)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 100 or h < 100 then
		w, h = 800, 600
	end
	insets = type(insets) == "table" and insets or {}
	local insetTop = math.max(finite(insets.top, 0), 0)
	local insetBottom = math.max(finite(insets.bottom, 0), 0)
	local portrait = w < h
	local m = math.clamp(math.floor(math.min(w, h) * 0.02), 6, 16)
	local sw = portrait and (w - 2 * m) or math.min(w - 2 * m, 640)
	local want = math.floor(h * math.clamp(finite(ratio, 0.5), 0.3, portrait and 0.56 or 0.62))
	local maxH = h - insetTop - 8 - m - insetBottom
	local sh = math.max(math.min(want, maxH), math.min(280, maxH))
	return rect(math.floor((w - sw) / 2), h - insetBottom - m - sh, sw, sh)
end

-- PANNEAU CENTRAL DES MENUS (retours v98 S2/S3) : missions, liste, fin de course, boutique, album, caisses.
-- Une seule regle de zone sure pour tous : le haut du panneau est SOUS la barre Roblox (insets.top, ~58 px, jamais
-- recouverte : capture « panneau Missions sur la barre Roblox »), marges egales, centre dans la zone sure.
-- opts = { maxW, maxH, frac (part de la largeur en paysage, defaut 0.62), minW, minH }.
-- Retour : rectangle ECRAN { x, y, w, h, bottom, right } + mise en page LOCALE (relative au panneau) :
--   Margin, HeaderH, Title, Close (>= 48 px), Body (contenu defilant), TitleSize, BodySize, ButtonH (>= 48 px).
-- Hierarchie : une seule barre de titre (titre a gauche, croix a droite), puis le contenu, puis l'action principale.
function HudLayout.panel(viewW: number, viewH: number, insets: any, opts: any)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 100 or h < 100 then
		w, h = 800, 600
	end
	insets = type(insets) == "table" and insets or {}
	opts = type(opts) == "table" and opts or {}
	local insetTop = math.max(finite(insets.top, 0), 0)
	local insetBottom = math.max(finite(insets.bottom, 0), 0)
	local insetLeft = math.max(finite(insets.left, 0), 0)
	local insetRight = math.max(finite(insets.right, 0), 0)
	local portrait = w < h
	local m = math.clamp(math.floor(math.min(w, h) * 0.025), 8, 16)
	local safeTop = insetTop + m
	local safeBottom = h - insetBottom - m
	local safeLeft, safeRight = insetLeft + m, w - insetRight - m
	local availW, availH = math.max(safeRight - safeLeft, 100), math.max(safeBottom - safeTop, 100)
	local maxW = finite(opts.maxW, 820)
	local maxH = finite(opts.maxH, 720)
	local pw = portrait and availW or math.floor(w * math.clamp(finite(opts.frac, 0.62), 0.3, 1))
	pw = math.clamp(math.min(pw, maxW, availW), math.min(finite(opts.minW, 300), availW), availW)
	local ph = math.min(availH, maxH)
	ph = math.max(ph, math.min(finite(opts.minH, 240), availH))
	local x = math.floor(safeLeft + (availW - pw) / 2)
	local y = math.floor(safeTop + (availH - ph) / 2)
	local out: any = rect(x, y, pw, ph)
	out.Portrait = portrait
	out.Margin = m
	out.SafeTop = safeTop
	local close = math.clamp(math.floor(math.min(w, h) * 0.1), 48, 56)
	out.HeaderH = close + 2 * math.floor(m / 2)
	local hm = math.floor(m / 2)
	out.Close = rect(pw - m - close, hm, close, close)
	out.Title = rect(m, hm, math.max(pw - 3 * m - close, 60), close)
	out.TitleSize = math.clamp(math.floor(h * 0.04), 24, 34)
	out.BodySize = math.clamp(math.floor(h * 0.026), 18, 22)
	out.ButtonH = math.clamp(math.floor(h * 0.09), 48, 64)
	out.Body = rect(m, out.HeaderH + hm, pw - 2 * m, math.max(ph - out.HeaderH - hm - m, 40))
	return out
end

-- Bouton PASSER du tutoriel : sous la pause et sous le gain de pieces (jamais sur le total), >= 44 px de haut.
function HudLayout.skip(L)
	local r = L.Pause
	local w = math.max(r.w * 2, 88)
	local top = math.max(r.bottom, L.CoinsGain and L.CoinsGain.bottom or r.bottom) + 6
	return rect(r.right - w, top, w, math.max(r.h, 44))
end

-- Rectangles qui s'intersectent (bords qui se touchent = pas de chevauchement).
function HudLayout.overlaps(a, b): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Elements du HUD de COURSE forces caches (false) ou montres (true) selon l'ecran ; nil = laisse aux evenements
-- (ex. jauge de capture, couloirs du boss, cible du lasso : montres seulement quand le serveur les annonce).
-- mode : "hub" (bateau), "run" (course), "end" (ecran de fin).
local RACE_ELEMENTS = { "Distance", "Anger", "Pause", "Photo", "Tame", "Lanes", "BossInfo", "Target", "Animal" }
HudLayout.RaceElements = RACE_ELEMENTS
function HudLayout.raceHud(mode: string)
	local out = {}
	if mode == "run" then
		out.Distance, out.Anger, out.Pause, out.Photo = true, true, true, true
	else
		for _, name in ipairs(RACE_ELEMENTS) do
			out[name] = false
		end
		-- ecran de fin (retour v98 S3) : la distance du HUD est CACHEE ; le panneau de fin l'affiche deja (ligne
		-- « 486 m · RECORD »). Avant : gardee visible, elle chevauchait le compteur de pieces du bateau (haut gauche).
	end
	return out
end

-- Libelle de distance (« 447 m », espace insecable U+00A0 : format unique du jeu) : entier >= 0.
function HudLayout.distanceText(distance: any): string
	local n = finite(distance, 0)
	return string.format("%d\u{00A0}m", math.max(0, math.floor(n)))
end

-- Dimensions de la bulle du tutoriel : texte plus petit si necessaire pour que la consigne ne soit JAMAIS coupee.
-- availW = largeur disponible (px), hasButton = bouton SUITE / PASSER a droite. Retourne { w, h, textSize, lines }.
function HudLayout.bubble(viewH: number, availW: number, textLen: number, hasButton: boolean)
	local h = finite(viewH, 600)
	local w = math.max(math.floor(finite(availW, 400)), 200)
	local maxH = math.floor(h * 0.3)
	local len = math.max(math.floor(finite(textLen, 0)), 1)
	local textSize = math.clamp(math.floor(h * 0.028), 13, 20)
	local textW = (hasButton and 0.68 or 0.94) * w
	while true do
		local perLine = math.max(math.floor(textW / (textSize * 0.56)), 4)
		local lines = math.ceil(len / perLine)
		local need = 20 + math.floor(textSize * 1.25) * lines + 12 -- ligne d'etape + texte + marges
		if need <= maxH or textSize <= 11 then
			return { w = w, h = math.max(need, 56), textSize = textSize, lines = lines }
		end
		textSize -= 1
	end
end

return HudLayout
