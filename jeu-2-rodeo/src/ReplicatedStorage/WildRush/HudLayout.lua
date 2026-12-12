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
	local small = math.clamp(math.floor(h * 0.026), 14, 22)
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

-- HUB (bateau) : mise en page PURE de l'ecran du bateau, en pixels. Retour joueur v76 : « trop de trucs, illisible ».
-- Au bateau on n'affiche QUE : compteurs pieces / saison (petits, sous la barre Roblox), une pastille « sauvegarde
-- indisponible » (une ligne, seulement si besoin), un message court (temporaire), le selecteur de monture ◀ ▶, un grand
-- bouton JOUER, l'objectif du boss en petit sous JOUER et une rangee de 5 boutons-icones (Zoo, Missions, Collection,
-- Carte, Boutique) avec un libelle court sous chaque icone. Aucun rectangle ne chevauche un autre (tests/hublisible.luau).
--  * Portrait : rangee d'icones en bas sur toute la largeur, pile JOUER centree au-dessus.
--  * Paysage / PC : rangee d'icones en bas a gauche, pile JOUER centree (decalee a droite de la rangee si besoin).
--  * Tactile (opts.touch) : le bouton de saut Roblox (JumpZone, zone recalculee comme le module tactile Roblox :
--    70 px si le petit cote <= 500 px, 120 px sinon) n'est recouvert par rien.
-- insets = { top, left, right, bottom } (bottom : zone sure basse, ex. barre d'accueil iOS). Le bouton d'aide « ? » du
-- tutoriel occupe le rectangle Help (= Pause de HudLayout.compute, haut droite) : rien d'autre n'y est pose.
-- NON VERIFIE hors Studio : la hauteur reelle de la barre Roblox sur telephone et la place reelle du bouton de saut.
HudLayout.HubButtons = {
	-- libelle seul, dans le bouton : aucun emoji (rendu incertain selon l'appareil, risque de carre)
	{ Id = "Zoo", Label = "ZOO" },
	{ Id = "Missions", Label = "MISSIONS" },
	{ Id = "Collection", Label = "ALBUM" },
	{ Id = "Map", Label = "CARTE" },
	{ Id = "Shop", Label = "BOUTIQUE" },
}
HudLayout.SaveUnavailableText = "Sauvegarde indisponible : cette partie ne sera pas enregistrée"
HudLayout.MinTouch = 44 -- taille tactile minimale (px)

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
	out.Help = base.Pause -- bouton « ? » du tutoriel au bateau (TutorialUI:PlaceHelp)

	-- compteurs : texte seul, petit, en haut a gauche SOUS la barre Roblox, jamais sous le bouton d'aide
	local small = base.SmallSize
	out.SmallSize = small
	local cw = math.max(math.min(math.floor(small * 9), out.Help.x - 8 - left), 60)
	out.Coins = rect(left, top, cw, math.floor(small * 1.3))
	out.Season = rect(left, out.Coins.bottom, cw, math.floor(small * 1.3))

	-- pastille de sauvegarde : une ligne, centree, sous les compteurs ET sous le bouton d'aide
	local pillSize = math.max(small - 3, 12)
	out.PillTextSize = pillSize
	local pw = math.min(w - 2 * m - insetLeft - insetRight, 560)
	local pillTop = math.max(out.Season.bottom, out.Help.bottom) + 6
	out.SavePill = rect(math.floor((w - pw) / 2), pillTop, pw, math.floor(pillSize * 1.6))
	-- paysage : la pastille tient sur la ligne des compteurs (entre eux et l'aide), la hauteur reste a la vue 3D
	local rowRoom = out.Help.x - 8 - (out.Coins.right + m)
	if not portrait and rowRoom >= 240 then
		local pw2 = math.min(rowRoom, 560)
		out.SavePill = rect(out.Coins.right + m + math.floor((rowRoom - pw2) / 2), top, pw2, math.floor(pillSize * 1.6))
	end

	-- bas d'ecran : rangee d'icones
	local gap = math.clamp(math.floor(m * 0.7), 6, 12)
	local n = #HudLayout.HubButtons
	local icon
	if portrait then
		icon = math.floor((w - insetLeft - insetRight - 2 * m - (n - 1) * gap) / n)
		icon = math.clamp(icon, HudLayout.MinTouch, 72)
	else
		icon = math.clamp(math.floor(h * 0.13), HudLayout.MinTouch, 64)
	end
	local labelH = math.clamp(math.floor(icon * 0.26), 12, 18)
	out.IconSize = icon
	out.LabelSize = labelH
	local cellH = icon + labelH + 2
	local bottom = h - insetBottom - m
	local jump = opts.touch == true and HudLayout.jumpZone(w, h) or nil
	out.JumpZone = jump
	local rowW = n * icon + (n - 1) * gap
	local rowX
	local rowBottom = bottom
	if portrait then
		rowX = math.floor((w - rowW) / 2)
		if jump then
			-- la rangee prend toute la largeur : elle passe au-dessus du bouton de saut
			rowBottom = math.min(rowBottom, jump.y - 6)
		end
	else
		rowX = left
	end
	local rowY = rowBottom - cellH
	out.Buttons = {}
	for i, def in ipairs(HudLayout.HubButtons) do
		local x = rowX + (i - 1) * (icon + gap)
		out.Buttons[def.Id] = rect(x, rowY, icon, cellH)
	end
	out.Row = rect(rowX, rowY, rowW, cellH)

	-- pile JOUER : monture ◀ ▶, JOUER, objectif du boss (petit)
	local jw = portrait and math.min(math.floor(w * 0.66), 320) or math.clamp(math.floor(w * 0.3), 200, 340)
	local jh = math.clamp(math.floor(h * 0.075), 52, 76)
	local bossH = math.max(math.floor(small * 1.5), 20)
	local pickH = HudLayout.MinTouch
	local cx
	local stackBottom
	if portrait then
		cx = math.floor(w / 2)
		stackBottom = rowY - 8
	else
		cx = math.max(math.floor(w / 2), out.Row.right + m + math.ceil(jw / 2))
		stackBottom = bottom
	end
	out.BossLine = rect(cx - math.floor(jw / 2), stackBottom - bossH, jw, bossH)
	out.Play = rect(cx - math.floor(jw / 2), out.BossLine.y - 4 - jh, jw, jh)
	out.MountPicker = rect(cx - math.floor(jw / 2), out.Play.y - 6 - pickH, jw, pickH)
	out.BossTextSize = math.max(small - 2, 13)

	-- message court (notifications du bateau) : entre la pastille et la pile JOUER, dans l'espace libre
	local msgTop = math.max(out.SavePill.bottom, out.Season.bottom, out.Help.bottom) + 6
	local mw = math.min(w - 2 * m, 520)
	local mh = math.clamp(math.floor(small * 2.2), 28, 54) -- petit ecran : 28 px (texte 14 px), la vue 3D garde sa place
	if msgTop + mh > out.MountPicker.y - 6 then
		mh = math.max(out.MountPicker.y - 6 - msgTop, 0)
	end
	out.Message = rect(math.floor((w - mw) / 2), msgTop, mw, mh)
	-- haut de la pile du bas : la bulle du tutoriel au bateau devrait s'arreter au-dessus (information pour TutorialUI)
	out.ControlsTop = math.min(out.MountPicker.y, out.Row.y)
	-- espace libre pour la vue 3D (entre le haut et la pile du bas)
	out.FreeTop, out.FreeBottom = out.Message.bottom, out.ControlsTop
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
		if mode == "end" then
			out.Distance = nil -- l'ecran de fin garde la distance (texte de fin)
		end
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
