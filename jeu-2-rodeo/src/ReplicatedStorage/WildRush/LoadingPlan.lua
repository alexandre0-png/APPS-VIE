-- LoadingPlan : regles PURES de l'ecran de CHARGEMENT du jeu (ReplicatedFirst/Loading.client.lua). Aucune API Roblox ici :
-- testable sous Lune (tests/chargement.luau). Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-CHARGEMENT.md.
-- Contenu :
--   * build(quality) : etapes ORDONNEES et PONDEREES (logo, polices, icones, modeles, jeu charge, donnees du joueur),
--     avec la liste courte des assets a precharger (allegee en qualite basse : moins de modeles et de vignettes) ;
--   * newState / mark / partial / expire / progress : progression = ratio REEL des etapes terminees (pondere), monotone
--     (jamais de recul), toujours bornee (chaque etape a un delai, l'ecran a un delai maximal) ;
--   * decide(state, now) : sortie « ready » (tout est pret ET affiche au moins MIN_SHOW s) ou « forced » (MAX_TIME) ;
--   * conseils : liste par appareil (Strings.LoadingTips), tirage aleatoire sans repetition immediate ;
--   * layout(w, h, profile, insets) : rectangles en pixels (logo, vignettes, etat, barre, conseil, panneau de bois) dans
--     la zone sure (marge TV de 5 % sur console), textes >= 16 px (18 px console).
-- Le client ne fait que poser les Instances, lancer ContentProvider:PreloadAsync et lire l'attribut « pret ».
local function load(name)
	if script and script.Parent then
		local m = script.Parent:WaitForChild(name, 5)
		assert(m, "LoadingPlan : module absent " .. name)
		return require(m)
	end
	return require("./" .. name)
end
local Theme = load("Theme")
local Strings = load("Strings")
local DeviceProfile = load("DeviceProfile")
local MenuStyle = load("MenuStyle")
local UIImages = load("UIImages")
local Assets = load("Assets")

local LoadingPlan = {}

LoadingPlan.MAX_TIME = 15 -- s : sortie FORCEE, meme si rien n'est pret (jamais d'ecran fige)
LoadingPlan.MIN_SHOW = 1.0 -- s : affichage minimal (un chargement tres rapide ne clignote pas)
LoadingPlan.FADE_TIME = 0.5 -- s : fondu de sortie, puis destruction complete du ScreenGui
LoadingPlan.TIP_PERIOD = 3.5 -- s : rotation des conseils
LoadingPlan.TICK = 0.05 -- s : pas de la boucle du client
LoadingPlan.DISPLAY_ORDER = 1000 -- ScreenGui dedie, devant le HUD et les menus (aucun ZIndex Global)
LoadingPlan.GUI_NAME = "WildRushLoading"
-- Signal « client pret » : attribut pose sur Players.LocalPlayer par WildRushClient a la reception des donnees du joueur
-- (premier evenement Update « Loaded » ou « Progress » du serveur). Aucun RemoteEvent nouveau.
LoadingPlan.READY_ATTR = "WildRushReady"

-- Icones du hub (bateau, menus) prechargees : celles que le joueur voit des l'arrivee.
LoadingPlan.HUB_ICONS = {
	"piece",
	"carte",
	"missions",
	"album",
	"boutique",
	"zoo_maison",
	"coffre_ferme",
	"etoile",
	"cadenas",
	"croix",
	"coche",
	"patte",
}
-- Vignettes d'animaux de l'ecran (defilent et rebondissent) : especes de depart d'abord (buffle, zebre).
LoadingPlan.SPECIES = { "Buffalo", "Zebra", "Elephant", "Giraffe", "Lion", "Rhino", "Hippo", "Ostrich" }
LoadingPlan.SPECIES_LOW = 4 -- qualite basse : 4 vignettes seulement
LoadingPlan.FONTS = { Theme.Font.Title, Theme.Font.Small }

-- Libelles d'etat (une ligne, au-dessus de la barre).
LoadingPlan.LABELS = {
	Logo = "Peinture du logo…",
	Fonts = "Préparation des textes…",
	Icons = "Rassemblement des animaux…",
	Models = "Préparation du bateau…",
	Game = "Ouverture du ranch…",
	Data = "Récupération de ton zoo…",
	Done = "C’est parti !",
}

local function id(v)
	if type(v) == "number" then
		return "rbxassetid://" .. tostring(math.floor(v))
	end
	if type(v) == "string" and v ~= "" then
		return v
	end
	return nil
end

local function push(list, v)
	local s = id(v)
	if s then
		for _, e in ipairs(list) do
			if e == s then
				return
			end
		end
		table.insert(list, s)
	end
end

-- Modeles de depart : bateau (etape 1), enclos de savane, canon, buffle et zebre. Qualite basse : bateau + 2 animaux.
function LoadingPlan.models(quality: string?)
	local list = {}
	local boat = Assets.Boat and Assets.Boat[1]
	push(list, boat and boat.Id)
	push(list, Assets.Animals and Assets.Animals.Buffalo)
	push(list, Assets.Animals and Assets.Animals.Zebra)
	if quality ~= "Low" then
		push(list, Assets.Pen and Assets.Pen[1])
		push(list, Assets.Cannon)
	end
	return list
end

-- Especes affichees (vignettes existantes seulement).
function LoadingPlan.species(quality: string?)
	local out = {}
	local max = quality == "Low" and LoadingPlan.SPECIES_LOW or #LoadingPlan.SPECIES
	for _, sp in ipairs(LoadingPlan.SPECIES) do
		if #out >= max then
			break
		end
		if UIImages.Species[sp] then
			table.insert(out, sp)
		end
	end
	return out
end

-- Etapes ordonnees. Kind : « preload » (assets, ContentProvider), « fonts » (etiquettes cachees prechargees), « game »
-- (game.Loaded), « data » (attribut READY_ATTR). Timeout = delai propre depuis le debut (s) ; data : MAX_TIME.
function LoadingPlan.build(quality: string?)
	local low = quality == "Low"
	local icons = {}
	for _, name in ipairs(LoadingPlan.HUB_ICONS) do
		push(icons, UIImages.get(name))
	end
	for _, sp in ipairs(LoadingPlan.species(quality)) do
		push(icons, UIImages.Species[sp])
	end
	local logo = {}
	push(logo, UIImages.get("logo_wild_rush"))
	if not low then
		push(logo, UIImages.get("banniere_evenement"))
	end
	return {
		{ Id = "Logo", Kind = "preload", Weight = 1, Timeout = 6, Assets = logo },
		{ Id = "Fonts", Kind = "fonts", Weight = 1, Timeout = 6, Assets = table.clone(LoadingPlan.FONTS) },
		{ Id = "Icons", Kind = "preload", Weight = 2, Timeout = 8, Assets = icons },
		{
			Id = "Models",
			Kind = "preload",
			Weight = low and 2 or 3,
			Timeout = 10,
			Assets = LoadingPlan.models(quality),
		},
		{ Id = "Game", Kind = "game", Weight = 1, Timeout = 12 },
		{ Id = "Data", Kind = "data", Weight = 3, Timeout = LoadingPlan.MAX_TIME },
	}
end

-- ETAT ----------------------------------------------------------------------------------------------------------------
function LoadingPlan.newState(steps, t0: number?)
	local state = { Steps = steps, T0 = tonumber(t0) or 0, Status = {}, Frac = {}, Shown = 0, Log = {} }
	return state
end

local function find(state, stepId)
	for _, s in ipairs(state.Steps) do
		if s.Id == stepId then
			return s
		end
	end
	return nil
end

function LoadingPlan.isDone(state, stepId): boolean
	return state.Status[stepId] ~= nil
end

-- Termine une etape (status : « ok », « timeout » ou « fail ») ; la premiere fin compte, les suivantes sont ignorees.
-- Renvoie la ligne de diagnostic (une seule par etape) ou nil.
function LoadingPlan.mark(state, stepId: string, status: string?, now: number?): string?
	if state.Status[stepId] ~= nil or find(state, stepId) == nil then
		return nil
	end
	status = (status == "timeout" or status == "fail") and status or "ok"
	state.Status[stepId] = status
	state.Frac[stepId] = 1
	local line = string.format(
		"[Loading] t=%.2f step=%s %s",
		math.max(0, (tonumber(now) or state.T0) - state.T0),
		stepId,
		status
	)
	table.insert(state.Log, line)
	return line
end

-- Avancement partiel d'une etape (assets precharges / total), borne [0, 1[, jamais en recul.
function LoadingPlan.partial(state, stepId: string, done: number, total: number)
	if state.Status[stepId] ~= nil then
		return
	end
	local t = tonumber(total) or 0
	local f = t > 0 and (tonumber(done) or 0) / t or 0
	if f ~= f then
		f = 0
	end
	f = math.clamp(f, 0, 0.99)
	state.Frac[stepId] = math.max(state.Frac[stepId] or 0, f)
end

-- Etapes dont le delai est depasse : terminees en « timeout ». Renvoie les lignes de diagnostic.
function LoadingPlan.expire(state, now: number)
	local lines = {}
	local elapsed = (tonumber(now) or 0) - state.T0
	for _, s in ipairs(state.Steps) do
		if state.Status[s.Id] == nil and elapsed >= (s.Timeout or LoadingPlan.MAX_TIME) then
			table.insert(lines, LoadingPlan.mark(state, s.Id, "timeout", now))
		end
	end
	return lines
end

-- Ratio REEL pondere (0..1), monotone : la valeur affichee ne recule jamais.
function LoadingPlan.raw(state): number
	local total, got = 0, 0
	for _, s in ipairs(state.Steps) do
		local w = math.max(0, tonumber(s.Weight) or 0)
		total += w
		got += w * (state.Frac[s.Id] or 0)
	end
	if total <= 0 then
		return 1
	end
	return math.clamp(got / total, 0, 1)
end

function LoadingPlan.progress(state): number
	state.Shown = math.max(state.Shown or 0, LoadingPlan.raw(state))
	return state.Shown
end

function LoadingPlan.allDone(state): boolean
	for _, s in ipairs(state.Steps) do
		if state.Status[s.Id] == nil then
			return false
		end
	end
	return true
end

-- Libelle de l'etat courant : premiere etape non terminee (ordre du plan), sinon « C’est parti ! ».
function LoadingPlan.label(state): string
	for _, s in ipairs(state.Steps) do
		if state.Status[s.Id] == nil then
			return LoadingPlan.LABELS[s.Id] or LoadingPlan.LABELS.Done
		end
	end
	return LoadingPlan.LABELS.Done
end

-- Pourcentage affiche (« 42 % », espace insecable) : arrondi vers le bas (100 % seulement quand tout est fini).
function LoadingPlan.percentText(p: number): string
	local v = math.floor(math.clamp(tonumber(p) or 0, 0, 1) * 100)
	return tostring(v) .. Strings.NBSP .. "%"
end

-- Decision de sortie : nil (on attend), « ready » (tout fini et MIN_SHOW atteint), « forced » (MAX_TIME depasse).
function LoadingPlan.decide(state, now: number): string?
	local elapsed = (tonumber(now) or 0) - state.T0
	if elapsed >= LoadingPlan.MAX_TIME then
		return "forced"
	end
	if LoadingPlan.allDone(state) and elapsed >= LoadingPlan.MIN_SHOW then
		return "ready"
	end
	return nil
end

-- CONSEILS ------------------------------------------------------------------------------------------------------------
-- Liste des conseils pour un support (« Pc », « Touch », « Pad ») : une entree de Strings.LoadingTips est soit un texte,
-- soit une table par support.
function LoadingPlan.tipsFor(kind: string?)
	local k = DeviceProfile.sanitizeInput(kind)
	local out = {}
	for _, e in ipairs(Strings.LoadingTips or {}) do
		local s = type(e) == "table" and (e[k] or e.Pc) or e
		if type(s) == "string" and s ~= "" then
			table.insert(out, s)
		end
	end
	return out
end

-- Paquet de conseils melange (Fisher-Yates) : chaque conseil sort une fois par tour, jamais deux fois de suite (y compris
-- d'un tour a l'autre). rng(n) -> entier 1..n (Random:NextInteger cote client, math.random sous Lune).
function LoadingPlan.newTips(list, rng)
	return { List = list, Order = {}, Pos = 0, Last = nil, Rng = rng or math.random }
end

local function shuffle(t)
	local n = #t.List
	local order = {}
	for i = 1, n do
		order[i] = i
	end
	for i = n, 2, -1 do
		local j = t.Rng(i)
		order[i], order[j] = order[j], order[i]
	end
	if n > 1 and order[1] == t.Last then
		order[1], order[n] = order[n], order[1]
	end
	t.Order, t.Pos = order, 0
end

function LoadingPlan.nextTip(t): string?
	local n = #t.List
	if n == 0 then
		return nil
	end
	if t.Pos >= #t.Order then
		shuffle(t)
	end
	t.Pos += 1
	local i = t.Order[t.Pos]
	t.Last = i
	return t.List[i]
end

-- COULEURS (jetons du Theme ; ciel chaud de fin d'apres-midi sur la savane, falaises brique, planches de bois) ----------
LoadingPlan.COLORS = {
	SkyTop = Theme.Palette.Orange,
	SkyBottom = Theme.Palette.PathYellow,
	Sun = Theme.UI.Coin,
	CliffFar = Theme.Palette.Ochre,
	Cliff = Theme.Palette.Brick,
	Ground = Theme.Palette.Ochre,
	Grass = Theme.Palette.Olive,
	Boat = Theme.Buttons.Back.Edge,
	Sail = Theme.UI.Text,
	Plank = Theme.Buttons.Back.Face,
	PlankEdge = Theme.Buttons.Back.Edge,
	Outline = Theme.Palette.Outline,
	Text = Theme.UI.Text,
	Logo = Theme.UI.Coin,
	BarBack = Theme.UI.PanelEdge,
	BarFill = Theme.Buttons.Play.Face,
	BarEdge = Theme.Buttons.Play.Edge,
}

-- MISE EN PAGE --------------------------------------------------------------------------------------------------------
local function rect(x, y, w, h)
	return { x = math.floor(x), y = math.floor(y), w = math.max(0, math.floor(w)), h = math.max(0, math.floor(h)) }
end

-- Plus long conseil (largeur estimee) pour un support : sert a dimensionner la zone du conseil.
local function longestTipWidth(size, kinds)
	local maxW = 0
	for _, k in ipairs(kinds) do
		for _, s in ipairs(LoadingPlan.tipsFor(k)) do
			maxW = math.max(maxW, Theme.textWidth(s, size, "Body"))
		end
	end
	return maxW
end

LoadingPlan.LINE = 1.25 -- interligne (x taille)
LoadingPlan.WRAP = 0.85 -- part utile d'une ligne quand le texte passe a la ligne (coupure aux mots)

-- w, h : ecran (pixels) ; profile : DeviceProfile.classify(...) ; insets : { top, left, right, bottom } de Roblox
-- (ScreenGui IgnoreGuiInset = true : la barre du haut est dans les insets). Retour : { Safe, Logo, Strip, Status, Bar,
-- Tip, Board, Sizes = { Tip, Status, Title, Min }, TipLines, Icons, IconSize }.
function LoadingPlan.layout(w: number, h: number, profile, insets)
	w = math.max(200, math.floor(tonumber(w) or 1280))
	h = math.max(200, math.floor(tonumber(h) or 720))
	profile = type(profile) == "table" and profile or DeviceProfile.classify({ ViewW = w, ViewH = h })
	local ins = DeviceProfile.safeInsets(insets or {}, w, h, profile)
	local S = rect(ins.left, ins.top, w - ins.left - ins.right, h - ins.top - ins.bottom)
	local minText = MenuStyle.minText(profile)
	local tv = profile.Form == "TV"
	local pad = math.max(12, math.floor(math.min(S.w, S.h) * 0.03))
	local gap = math.max(6, math.floor(pad * 0.6))
	local cw = math.min(S.w - 2 * pad, tv and 1100 or 900)
	local cx = S.x + math.floor((S.w - cw) / 2)

	local tipSize = math.max(minText, math.clamp(math.floor(h * 0.026), 16, 26))
	local statusSize = math.max(minText, math.clamp(math.floor(h * 0.022), 16, 22))
	local titleSize = math.clamp(math.floor(math.min(w, h) * 0.11), 32, 96)

	-- conseil : autant de lignes que le plus long conseil en demande (tous supports confondus : bascule a chaud)
	local innerW = cw - 2 * gap -- marge interieure du panneau de bois
	local longest = longestTipWidth(tipSize, DeviceProfile.KINDS)
	local lines = math.max(1, math.ceil(longest / math.max(1, innerW * LoadingPlan.WRAP)))
	local tipH = math.ceil(lines * tipSize * LoadingPlan.LINE) + 4
	local statusH = math.ceil(statusSize * LoadingPlan.LINE) + 2
	local barH = math.clamp(math.floor(h * 0.03), tv and 24 or 18, 32)

	-- bloc du bas (de bas en haut) : conseil, barre, etat ; dans un panneau de planches
	local bottom = S.y + S.h - pad
	local tip = rect(cx + gap, bottom - gap - tipH, innerW, tipH)
	local bar = rect(cx + gap, tip.y - gap - barH, innerW, barH)
	local status = rect(cx + gap, bar.y - gap - statusH, innerW, statusH)
	local board = rect(cx, status.y - gap, cw, bottom - (status.y - gap))

	-- haut : logo (2:1) puis bande de vignettes, dans la place restante
	local top = S.y + pad
	local avail = board.y - gap - top
	local stripH = math.clamp(math.floor(avail * 0.3), 40, tv and 150 or 130)
	local logoH = math.max(40, avail - stripH - gap)
	local logoW = math.min(cw, logoH * 2)
	logoH = math.min(logoH, math.floor(logoW / 2))
	local logo = rect(S.x + (S.w - logoW) / 2, top, logoW, logoH)
	local strip = rect(cx, logo.y + logo.h + gap, cw, stripH)
	-- espace restant reparti : bande centree entre le logo et le panneau
	local free = board.y - gap - (strip.y + strip.h)
	if free > 0 then
		strip.y += math.floor(free / 2)
	end
	local iconSize = math.max(32, math.floor(stripH * 0.8))
	local icons = math.clamp(math.floor(cw / (iconSize * 1.25)), 3, 8)
	return {
		Safe = S,
		Logo = logo,
		Strip = strip,
		Status = status,
		Bar = bar,
		Tip = tip,
		Board = board,
		Pad = pad,
		Sizes = { Tip = tipSize, Status = statusSize, Title = titleSize, Min = minText },
		TipLines = lines,
		IconSize = iconSize,
		Icons = icons,
	}
end

-- Rebond et defilement des vignettes (pur) : position x (0..1 de la bande, boucle) et decalage y (px, vers le haut).
function LoadingPlan.iconMotion(i: number, n: number, t: number, iconSize: number)
	local spacing = 1 / math.max(1, n)
	local x = ((i - 0.5) * spacing + (tonumber(t) or 0) * 0.04) % 1
	local y = -math.abs(math.sin((tonumber(t) or 0) * 3 + i * 0.9)) * (tonumber(iconSize) or 40) * 0.18
	return x, y
end

return LoadingPlan
