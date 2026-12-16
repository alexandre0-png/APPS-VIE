-- HubGuide : logique PURE du guidage d'interface (retour v95 R4 « interface trop chargee, expliquer les menus ») :
--   * tutoriel d'accueil des MENUS : 9 cartes courtes (dont « Calendrier » et « Coffre gratuit »), une a la fois, passables, vues une seule fois par profil (drapeau
--     « MenuIntro » dans profil.Tutorial.Flags, pose par le serveur) ; rappelable par le bouton « ? Aide » du bateau ;
--   * TRACKER d'objectif toujours visible, tres court (« Objectif : Capture 1 animal 0/1 »), et bouton a mettre en
--     evidence (pulsation) : recette du zoo, mission a reclamer, caisse a ouvrir, sinon JOUER ;
--   * explication de la PREMIERE variante capturee (drapeau « VariantIntro »).
-- Aucune API Roblox (testable sous Lune) ; le client (HubGuideUI) dessine. Le tutoriel de course (3 bulles) est a part.
local HubGuide = {}

HubGuide.FLAG_MENU = "MenuIntro"
HubGuide.FLAG_VARIANT = "VariantIntro"
HubGuide.MAX_TEXT = 90 -- caracteres au plus par carte (pas de mur de texte)

-- Cible = Id d'un bouton du bateau (HudLayout.HubButtons), « Play » (JOUER), « Coins » (bouton « + ») ou « Chest »
-- (coffre gratuit de la barre du haut, HudLayout.hub().Chest).
HubGuide.CARDS = {
	{
		Id = "Play",
		Title = "Jouer",
		Text = "Lance une course : saute d'animal en animal sans tomber.",
		Target = "Play",
	},
	{ Id = "Zoo", Title = "Zoo", Text = "Tes animaux capturés vivent ici et rapportent des pièces.", Target = "Zoo" },
	{
		Id = "Map",
		Title = "Carte",
		Text = "Les îles et tes objectifs de niveau. Ouvre tes caisses ici.",
		Target = "Map",
	},
	{
		Id = "Missions",
		Title = "Missions",
		Text = "Petits défis du jour : réclame la récompense.",
		Target = "Missions",
	},
	{ Id = "Shop", Title = "Boutique", Text = "Skins et bonus. Rien n'est obligatoire pour jouer.", Target = "Shop" },
	{
		Id = "Album",
		Title = "Album",
		Text = "Tous les animaux et leurs couleurs rares à trouver.",
		Target = "Collection",
	},
	{
		Id = "Calendar",
		Title = "Calendrier",
		Text = "Un cadeau gratuit chaque jour. Reviens souvent : ta série donne des bonus.",
		Target = "Calendar",
	},
	{
		Id = "Chest",
		Title = "Coffre gratuit",
		Text = "Des pièces gratuites toutes les 4 heures. Le point rouge dit qu'il est prêt.",
		Target = "Chest",
	},
	{ Id = "Coins", Title = "Pièces", Text = "Ton argent. Le « + » ouvre la boutique.", Target = "Coins" },
}

-- Faut-il proposer l'accueil des menus ? seen : drapeau lu au serveur (nil = pas encore recu : on attend).
function HubGuide.shouldOffer(seen, tutorialFinished, inHub, panelOpen): boolean
	return seen == false and tutorialFinished == true and inHub == true and panelOpen ~= true
end

-- Etat du tutoriel d'accueil : { Index = 1..n, Done = bool }. action : "next" | "skip".
function HubGuide.step(state, action)
	local n = #HubGuide.CARDS
	local s = type(state) == "table" and state or { Index = 1, Done = false }
	local i = math.clamp(math.floor(tonumber(s.Index) or 1), 1, n)
	if s.Done then
		return { Index = i, Done = true }
	end
	if action == "skip" then
		return { Index = i, Done = true }
	elseif action == "next" then
		if i >= n then
			return { Index = n, Done = true }
		end
		return { Index = i + 1, Done = false }
	end
	return { Index = i, Done = false }
end

-- Libelle du bouton principal de la carte i.
function HubGuide.nextLabel(i): string
	return (tonumber(i) or 1) >= #HubGuide.CARDS and "Compris !" or "Suivant"
end

function HubGuide.counter(i): string
	return string.format("%d/%d", math.clamp(math.floor(tonumber(i) or 1), 1, #HubGuide.CARDS), #HubGuide.CARDS)
end

local function rect(x, y, w, h)
	return { x = x, y = y, w = w, h = h, bottom = y + h, right = x + w }
end

local function overlaps(a, b): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
HubGuide.overlaps = overlaps

-- POSITION D'UNE CIBLE DANS LE REPERE DU CALQUE (retour v98 S1 : « l'anneau du tutoriel est pose sur le compteur de
-- pieces au lieu du bouton Carte »). Cause : AbsolutePosition est mesure SOUS la barre Roblox (GuiInset), alors que le
-- ScreenGui « WildRushUI » a IgnoreGuiInset = true (son repere local commence en haut de l'ecran). Recopier
-- AbsolutePosition dans Position decalait donc l'anneau de la hauteur de la barre (36 ou 58 px) vers le HAUT.
-- Regle : local = absolu(cible) - absolu(calque). Le calque (voile plein ecran pose en (0,0) du ScreenGui) donne son
-- propre AbsolutePosition (0, -inset) : la difference est juste quelle que soit la barre. Sans cette mesure (nil) :
-- repli explicite, + insetTop si le ScreenGui ignore la barre. Entrees : tables {X, Y} ou Vector2 ; sortie : rect.
function HubGuide.localRect(absPos, absSize, originAbs, insetTop, ignoreInset)
	local function xy(v)
		if v == nil then
			return nil
		end
		local ok, x, y = pcall(function()
			return v.X, v.Y
		end)
		if ok and type(x) == "number" and type(y) == "number" and x == x and y == y then
			return x, y
		end
		return nil
	end
	local px, py = xy(absPos)
	local sw, sh = xy(absSize)
	if not (px and sw) then
		return nil
	end
	local ox, oy = xy(originAbs)
	if ox == nil then
		ox, oy = 0, (ignoreInset == true) and -math.max(tonumber(insetTop) or 0, 0) or 0
	end
	return rect(px - ox, py - oy, sw, sh)
end

-- Anneau de mise en evidence autour d'une cible (rect local) : pad px de chaque cote.
function HubGuide.ringRect(target, pad)
	local p = tonumber(pad) or 6
	return rect(target.x - p, target.y - p, target.w + 2 * p, target.h + 2 * p)
end

-- Carte du tutoriel : centree, <= 420 px de large ; placee dans la moitie de l'ecran OPPOSEE a la cible (jamais sur
-- elle) ; boutons >= 44 px. target : rectangle du bouton explique (ou nil). Retour : { Card, Next, Skip }.
function HubGuide.cardRect(viewW, viewH, top, target)
	local w = (type(viewW) == "number" and viewW >= 200) and viewW or 800
	local h = (type(viewH) == "number" and viewH >= 200) and viewH or 600
	local t = math.max(tonumber(top) or 0, 0)
	local m = 12
	local cw = math.min(w - 2 * m, 420)
	local ch = math.clamp(math.floor(h * 0.3), 150, 190)
	local x = math.floor((w - cw) / 2)
	local upper = rect(x, t + m, cw, ch)
	local lower = rect(x, h - m - ch, cw, ch)
	local card = upper
	if type(target) == "table" and target.y then
		local cy = target.y + (target.h or 0) / 2
		card = cy < h / 2 and lower or upper
		-- toujours pas de chevauchement (cible au milieu) : decaler a cote si possible
		if overlaps(card, target) then
			local alt = card == lower and upper or lower
			if not overlaps(alt, target) then
				card = alt
			elseif target.right and w - m - (target.right + m) >= 240 then
				-- (retours v103 U3 : tuiles plus larges) carte a droite de la cible, resserree jusqu'a 240 px
				card = rect(target.right + m, card.y, math.min(cw, w - m - target.right - m), ch)
			end
		end
	end
	local bh = 44
	local bw = math.floor((card.w - 3 * m) / 2)
	return {
		Card = card,
		Skip = rect(card.x + m, card.bottom - m - bh, bw, bh),
		Next = rect(card.right - m - bw, card.bottom - m - bh, bw, bh),
	}
end

-- TRACKER -----------------------------------------------------------------------------------------------------

local VERB = {
	Captures = { "Capture %s animal", "Capture %s animaux" },
	SpeciesCaptured = { "Capture %s espèce", "Capture %s espèces" },
	SpeciesDiscovered = { "Rencontre %s espèce", "Rencontre %s espèces" },
	IslandSpecies = { "Capture %s espèce de l'île", "Capture %s espèces de l'île" },
	VariantsDiscovered = { "Trouve %s variante", "Trouve %s variantes" },
	Explorations = { "Fais %s course", "Fais %s courses" },
	CoinsEarned = { "Gagne %s pièce", "Gagne %s pièces" },
	RunDistance = { "Cours %s m", "Cours %s m" },
	RunSurvival = { "Tiens %s s", "Tiens %s s" },
	RunSwaps = { "Change %s fois de monture", "Change %s fois de monture" },
	RunDistinctAnimals = { "Monte %s animal en 1 course", "Monte %s animaux en 1 course" },
	RunDistinctSpecies = { "Monte %s espèce en 1 course", "Monte %s espèces en 1 course" },
	HabitatsAtLevel = { "Améliore %s habitat", "Améliore %s habitats" },
	HabitatUpgrades = { "Améliore %s fois tes habitats de l'île", "Améliore %s fois tes habitats de l'île" },
	CleanRuns = { "Fais %s course sans seconde chance", "Fais %s courses sans seconde chance" },
	BossDefeated = { "Bats le boss", "Bats le boss" },
	Boss = { "Bats le boss", "Bats le boss" },
}

local function num(n): string
	local s = tostring(math.max(0, math.floor(tonumber(n) or 0)))
	local out = s:reverse():gsub("(%d%d%d)", "%1" .. ("\u{00A0}"):reverse()):reverse()
	return (out:gsub("^\u{00A0}", ""))
end

-- Objectif court : « Capture 1 animal 0/1 » (seuil = Min pour les distances / durees, sinon Target).
function HubGuide.shortObjective(o): string
	if type(o) ~= "table" then
		return ""
	end
	if o.Kind == "HabitatLevel" then
		-- « Habitat Buffle au niveau 2 1/2 » (Target = niveau demande, Have = niveau actuel)
		return string.format(
			"Habitat %s au niveau %s %s/%s",
			tostring(o.SpeciesName or o.Species or "?"),
			num(o.Target or 2),
			num(math.min(tonumber(o.Have) or 0, tonumber(o.Target) or 0)),
			num(o.Target or 2)
		)
	end
	local v = VERB[o.Kind]
	local amount = (o.Kind == "RunDistance" or o.Kind == "RunSurvival") and (o.Min or o.Target) or (o.Target or o.Min)
	local text
	if v then
		local plural = (tonumber(amount) or 1) > 1
		text = string.format(plural and v[2] or v[1], num(amount or 1))
		if o.Kind == "HabitatsAtLevel" and o.Min then
			text ..= " au niveau " .. num(o.Min)
		end
	else
		text = tostring(o.Kind or "Objectif")
	end
	if o.Target and o.Kind ~= "RunDistance" and o.Kind ~= "RunSurvival" then
		text ..= string.format(" %s/%s", num(math.min(tonumber(o.Have) or 0, tonumber(o.Target) or 0)), num(o.Target))
	end
	return text
end

-- Objectifs qui s'avancent au zoo (ameliorations d'habitats) : le tracker fait pulser le bouton Zoo.
HubGuide.HABITAT_KINDS = { HabitatsAtLevel = true, HabitatUpgrades = true, HabitatLevel = true }

-- Tracker du bateau et de la course. badges : MenuModel.hubBadges. Retour : { Text, Target } ; Target = bouton a
-- faire pulser (Id de HudLayout.HubButtons ou « Play »). Une seule consigne a la fois, la plus utile d'abord.
function HubGuide.tracker(progress, badges)
	local p = type(progress) == "table" and progress or {}
	local b = type(badges) == "table" and badges or {}
	if b.Zoo then
		return { Text = "Encaisse les pièces de ton zoo !", Target = "Zoo" }
	elseif b.Missions then
		return { Text = "Mission réussie : réclame ta récompense !", Target = "Missions" }
	elseif b.Map then
		return { Text = "Une caisse t'attend sur la carte !", Target = "Map" }
	elseif b.Calendar then
		return { Text = "Ton cadeau du jour t'attend !", Target = "Calendar" }
	elseif b.Chest then
		return { Text = "Ton coffre gratuit est prêt !", Target = "Chest" }
	end
	local level = type(p.Level) == "table" and p.Level or nil
	for _, o in ipairs(level and type(level.Objectives) == "table" and level.Objectives or {}) do
		if type(o) == "table" and not o.Done then
			-- objectif d'habitat : c'est au zoo qu'on l'avance (bouton Zoo), pas en course
			local target = HubGuide.HABITAT_KINDS[o.Kind] and "Zoo" or "Play"
			return { Text = "Objectif : " .. HubGuide.shortObjective(o) .. " !", Target = target }
		end
	end
	if level and level.Done then
		return { Text = "Niveau fini : ouvre la carte !", Target = "Map" }
	end
	return { Text = "Objectif : fais une course !", Target = "Play" }
end

-- PULSATION DU BOUTON UTILE (retours v103, U1) -----------------------------------------------------------------------
-- Avant : le contour jaune pulsait EN PERMANENCE sur la cible du tracker (ex. Calendrier tant qu'un jour etait a prendre),
-- y compris pendant les cartes de l'accueil des menus (deux anneaux a la fois). Regle : la pulsation est BREVE
-- (PULSE_SECONDS apres un changement de consigne), jamais pendant une carte du guide ni sous un panneau, et jamais
-- relancee pour une consigne deja montree (cle « muette » posee a la fermeture d'une carte).
HubGuide.PULSE_SECONDS = 4

-- st : etat persistant { key, since, muted } (table du client) ; target : cible du tracker (ou nil) ; key : texte +
-- cible de la consigne ; blocked : carte du guide ouverte, panneau ouvert, tracker cache. Retour : cible a faire pulser
-- (ou nil) et secondes restantes.
function HubGuide.pulseStep(st, target, key, now, blocked)
	if type(st) ~= "table" or type(now) ~= "number" then
		return nil, 0
	end
	if key ~= st.key then
		st.key, st.since = key, now
	end
	if blocked or target == nil or st.muted == key then
		return nil, 0
	end
	local left = HubGuide.PULSE_SECONDS - (now - (st.since or now))
	if left <= 0 then
		return nil, 0
	end
	return target, left
end

-- Fin d'une carte du guide (Passer, derniere carte) : la consigne courante ne pulse plus (aucun anneau ne subsiste).
function HubGuide.mutePulse(st)
	if type(st) == "table" then
		st.muted = st.key
	end
end

-- PREMIERE VARIANTE ---------------------------------------------------------------------------------------------

local RARITY = { Common = "", Uncommon = "", Rare = " (Rare)", Epic = " (Épique)", Legendary = " (Légendaire)" }

-- Premiere variante non Base apparue dans `now` et absente de `before` (listes d'ids) ; byId = Variants.ById.
function HubGuide.newVariant(before, now, byId)
	local had = {}
	for _, id in ipairs(type(before) == "table" and before or {}) do
		had[id] = true
	end
	for _, id in ipairs(type(now) == "table" and now or {}) do
		local v = type(byId) == "table" and byId[id] or nil
		if not had[id] and v and v.Key ~= "Base" then
			return v
		end
	end
	return nil
end

function HubGuide.variantText(v): string
	if type(v) ~= "table" then
		return ""
	end
	return string.format(
		"Variante : %s%s ! Même animal, autre couleur. Vois-la dans l'Album.",
		tostring(v.Name),
		RARITY[v.Rarity] or ""
	)
end

return HubGuide
