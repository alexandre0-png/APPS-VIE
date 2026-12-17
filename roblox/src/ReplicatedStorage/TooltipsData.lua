-- ModuleScript : ReplicatedStorage/Shared/TooltipsData   (lot 24, G_SUIVI_DEMANDES P4-5)
-- DONNÉES ET RÈGLES PURES des infobulles (aucun service Roblox) : explication courte d'une fonction au survol (souris), à l'appui long (toucher)
-- ou à la sélection (manette). Le client (Tooltips.client.lua) ne fait qu'afficher le résultat de TooltipsData.resolve.
-- Deux façons de reconnaître un bouton :
--   1. par NOM (boutons fixes du HUD, ex. « Nav_shop ») : TooltipsData.BY_NAME ;
--   2. par le DÉBUT de son texte (lignes de menus créées à la volée : « Vendre 25 », « Agrandir », « Installer », « Ouvrir », « Combattre ») :
--      TooltipsData.BY_TEXT, comparaison sans accents ni casse, en début de texte seulement (« Revendre » ne déclenche pas « vendre »).
-- Icônes : clés PNG de Config.ICONS (jamais d'emoji de créature) ; une icône inconnue n'est simplement pas affichée.
-- Style : pas de += ni de continue (lanceur lupa).
local TooltipsData = {}

TooltipsData.TEXT_MAX = 90 -- explication courte : 90 caractères au plus (2 lignes sur téléphone)
TooltipsData.HOVER_DELAY = 0.45 -- secondes de survol avant l'affichage (souris) : pas d'infobulle au simple passage
TooltipsData.LONG_PRESS = 0.5 -- secondes d'appui (toucher) avant l'affichage ; l'action du bouton n'est alors PAS déclenchée au relâchement
TooltipsData.SHOW_MAX = 4 -- secondes d'affichage au plus après un appui long ou une sélection manette (le survol, lui, dure tant que la souris reste)
TooltipsData.MIN_TOUCH = 44 -- taille minimale (pixels) d'une cible tactile ajoutée par ce lot

TooltipsData.BY_NAME = {
	Nav_shop = { title = "Boutique", text = "Achète des œufs, des bonus et des améliorations.", icon = "r_cadeau" },
	Nav_dex = { title = "Pets", text = "Ta collection : regarde, équipe ou vends tes pets et tes œufs.", icon = "egg_r1" },
	Nav_quests = { title = "Missions", text = "Tes objectifs du moment : termine-les pour gagner des récompenses.", icon = "r_parchemin_xp" },
	Nav_bonus = { title = "Bonus", text = "Cadeaux du jour, calendrier et récompenses à réclamer.", icon = "r_calendrier" },
	Nav_top = { title = "Top", text = "Les meilleurs joueurs du serveur et ton classement.", icon = "ui_trophee" },
	Nav_more = { title = "Plus", text = "Bonus et calendrier, Top, réglages, revoir la visite des lieux.", icon = "ui_etoile" },
	Nav_robux = { title = "Robux", text = "La boutique en Robux : packs, passes, passe de combat, protections.", icon = "r_coffre" }, -- refonte v3 : rail de 6 boutons
	Nav_combat = { title = "Combat", text = "Forme une équipe de pets et affronte la tour des Dresseurs.", icon = "ui_epee" },
	ArenaButton = { title = "Arène", text = "Combattre : forme une équipe de pets et affronte la tour des Dresseurs.", icon = "ui_epee" },
	-- lot 26 (P4-5) : boutons fixes ajoutés ou agrandis au lot 26
	EvolveButton = { title = "Évolution", text = "Sacrifie 3 doublons de même rareté pour faire évoluer un pet.", icon = "ui_etoile" },
	SkipHit = { title = "Passer l'étape", text = "Saute cette étape du tutoriel. Menu Plus : l'arrêter ou le rejouer.", icon = "r_parchemin_xp" },
	Hit = { title = "Frapper le boss", text = "Chaque coup compte : à plusieurs, le boss collectif tombe plus vite.", icon = "ui_epee" },
}

-- Ordre important : la première règle dont le préfixe correspond l'emporte.
TooltipsData.BY_TEXT = {
	{ prefix = "vendre", title = "Vendre", text = "Tu récupères des pièces et tu libères un emplacement.", icon = "r_coins_s" },
	{ prefix = "agrandir", title = "Agrandir", text = "Ta base gagne de la place : plus d'œufs et de pets en même temps.", icon = "ui_etoile" },
	{ prefix = "ameliorer", title = "Améliorer", text = "Rend cet élément plus efficace : revenu, vitesse ou protection.", icon = "ui_etoile" },
	{ prefix = "installer", title = "Protéger", text = "Installe une protection : les voleurs ont plus de mal à chiper tes œufs.", icon = "ui_bouclier" },
	{ prefix = "proteger", title = "Protéger", text = "Les voleurs mettent plus longtemps à chiper, ou échouent.", icon = "ui_bouclier" },
	{ prefix = "ouvrir", title = "Ouvrir", text = "Ouvre-le pour découvrir ce qu'il contient.", icon = "r_coffre" },
	{ prefix = "combattre", title = "Combattre", text = "Tes pets affrontent l'adversaire tour par tour : le type compte !", icon = "ui_epee" },
	{ prefix = "acheter", title = "Acheter", text = "Paie avec tes pièces : l'achat est vérifié par le serveur.", icon = "r_coins_s" },
	{ prefix = "eclore", title = "Faire éclore", text = "L'œuf éclot et révèle un pet : sa rareté est affichée.", icon = "egg_r1" },
	-- lot 26 (P4-5) : missions
	{ prefix = "histoire", title = "Histoire", text = "L'aventure en chapitres : chaque étape terminée débloque la suite.", icon = "r_parchemin_xp" },
	{ prefix = "enigme", title = "Énigme", text = "L'énigme de la Mère Poule : plumes dorées, runes, puis berceuse.", icon = "r_plume" },
	{ prefix = "quotidiennes", title = "Quotidiennes", text = "Missions du jour : elles changent chaque jour, la récompense est à réclamer.", icon = "r_parchemin_xp" },
	{ prefix = "reclamer", title = "Réclamer", text = "Récupère la récompense de cet objectif terminé.", icon = "r_cadeau" },
	-- classement
	{ prefix = "combat classe", title = "Combat classé", text = "Affronte un joueur : victoires et défaites font monter ou descendre ta ligue.", icon = "ui_trophee" },
	-- bonus et activités
	{ prefix = "bonus", title = "Bonus du jour", text = "Un cadeau à réclamer chaque jour : reviens demain pour le suivant.", icon = "r_cadeau" },
	{ prefix = "calendrier", title = "Calendrier", text = "Une récompense par jour de connexion, sur 30 jours.", icon = "r_calendrier" },
	{ prefix = "agenda", title = "Agenda", text = "Les événements et les récompenses à venir, avec leur heure.", icon = "r_calendrier" },
	{ prefix = "activites", title = "Activités", text = "Carte au trésor, boss collectif et couveuse : des activités en plus, seul ou à plusieurs.", icon = "r_coffre" },
	{ prefix = "couver", title = "Couveuse", text = "Devant ta base : ton œuf le plus long y éclot plus vite. Pastille verte = prêt.", icon = "egg_r1" },
	{ prefix = "recuperer", title = "Récupérer", text = "L'œuf de la couveuse est prêt : récupère-le avec son bonus.", icon = "r_cadeau" },
	-- échanges
	{ prefix = "echanger", title = "Échanger", text = "Propose un échange à ce joueur : chacun vérifie et confirme avant tout transfert.", icon = "r_mystere" },
	{ prefix = "proposer", title = "Proposer", text = "Ajoute ce pet à ton offre d'échange.", icon = "r_mystere" },
	{ prefix = "accepter", title = "Accepter", text = "Accepte l'invitation de ce joueur.", icon = "ui_coeur" },
	{ prefix = "refuser", title = "Refuser", text = "Décline l'invitation : l'autre joueur est prévenu.", icon = "ui_cadenas" },
	{ prefix = "confirmer", title = "Confirmer", text = "Valide ton choix. Un échange ne se fait que si les deux joueurs confirment.", icon = "ui_coeur" },
	-- protections : SEULEMENT les boutons d'achat du comptoir (« Pièces : 800 », « Robux : R$ 45 »). Retour Studio du 2026-12-16 : la règle « pieces »
	-- reconnaissait aussi la puce de filtre « Pièces » de la boutique (et « robux » l'onglet « Robux ») : l'infobulle « Protection en pièces » s'affichait
	-- par-dessus la boutique. Le deux-points fait maintenant partie du préfixe.
	{ prefix = "pieces :", title = "Protection en pièces", text = "Achète le niveau suivant en pièces (la maison doit avoir le niveau requis).", icon = "ui_bouclier" },
	{ prefix = "robux :", title = "Achat en Robux", text = "Roblox demande ta confirmation, puis le serveur vérifie l'achat.", icon = "ui_bouclier" },
}

-- Minuscules sans accents (lettres françaises courantes), espaces de tête retirés.
local ACCENTS = {
	["à"] = "a", ["â"] = "a", ["ä"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["î"] = "i", ["ï"] = "i",
	["ô"] = "o", ["ö"] = "o", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["œ"] = "oe",
	["À"] = "a", ["Â"] = "a", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Î"] = "i", ["Ô"] = "o", ["Ù"] = "u", ["Û"] = "u", ["Ç"] = "c", ["Œ"] = "oe",
}
function TooltipsData.fold(s)
	if type(s) ~= "string" then
		return ""
	end
	local out = s:sub(1, 200):gsub("[%z\1-\127\194-\244][\128-\191]*", function(ch)
		return ACCENTS[ch] or ch
	end)
	out = out:lower():gsub("^[^%w]+", "") -- symboles et espaces de tête (« › Vendre », « 🛒 Acheter ») ignorés
	return out
end

-- Infobulle d'un bouton : (nom de l'objet, texte affiché) -> { title, text, icon } ou nil.
function TooltipsData.resolve(name, text)
	if type(name) == "string" then
		local byName = TooltipsData.BY_NAME[name]
		if byName then
			return byName
		end
	end
	local f = TooltipsData.fold(text)
	if f == "" then
		return nil
	end
	for _, rule in ipairs(TooltipsData.BY_TEXT) do
		if f:sub(1, #rule.prefix) == rule.prefix then
			local nextCh = f:sub(#rule.prefix + 1, #rule.prefix + 1)
			if nextCh == "" or not nextCh:match("%a") then -- mot entier (« Ouvrir » oui, « Ouvrirai » non)
				return rule
			end
		end
	end
	return nil
end

-- Contrôle de cohérence (tests) : textes courts, non vides, sans emoji de créature (aucun caractère hors du plan multilingue de base).
function TooltipsData.check()
	local function ok(t)
		return type(t) == "table" and type(t.title) == "string" and t.title ~= "" and type(t.text) == "string" and t.text ~= ""
			and utf8.len(t.text) ~= nil and utf8.len(t.text) <= TooltipsData.TEXT_MAX and not t.text:find("[\240-\244]") and not t.title:find("[\240-\244]")
	end
	for k, t in pairs(TooltipsData.BY_NAME) do
		if not ok(t) then
			return false, "BY_NAME." .. tostring(k)
		end
	end
	for i, t in ipairs(TooltipsData.BY_TEXT) do
		if not ok(t) or type(t.prefix) ~= "string" or TooltipsData.fold(t.prefix) ~= t.prefix then
			return false, "BY_TEXT[" .. i .. "]"
		end
	end
	return true, ""
end

-- Position de l'infobulle (pixels) : au-dessus de la cible si la place le permet, sinon en dessous ; toujours dans l'écran (marge 8 px).
-- target = { x, y, w, h } (coin haut-gauche), size = { w, h } de l'infobulle, screen = { w, h }.
function TooltipsData.place(target, size, screen)
	local tx, ty, tw, th = target.x or 0, target.y or 0, target.w or 0, target.h or 0
	local w, h = size.w or 0, size.h or 0
	local sw, sh = screen.w or 0, screen.h or 0
	local m = 8
	local x = tx + tw / 2 - w / 2
	local y = ty - h - 6
	if y < m then
		y = ty + th + 6
	end
	x = math.max(m, math.min(x, sw - w - m))
	y = math.max(m, math.min(y, sh - h - m))
	return math.floor(x), math.floor(y)
end

-- Retour Studio du 2026-12-16 : UNE infobulle à la fois, jamais orpheline. Règles pures appliquées par Tooltips.client.lua.
-- Afficher ? ctx = { cine = cinématique en cours, modalOpen = une fenêtre est ouverte, inModal = le bouton est DANS cette fenêtre, onScreen = bouton visible }.
-- Une fenêtre ouverte (boutique, protections...) : aucune infobulle d'un bouton du HUD ou du monde par-dessus ; et dans la fenêtre, seulement à la manette
-- (sélection) : à la souris et au toucher, les cartes portent déjà leur texte (l'infobulle couvrait les onglets).
function TooltipsData.canShow(ctx, mode)
	if type(ctx) ~= "table" or ctx.cine == true or ctx.onScreen == false then
		return false
	end
	if ctx.modalOpen == true then
		return ctx.inModal == true and mode == "select"
	end
	return true
end
-- Masquer ? st = { attached = bouton encore dans l'interface, visible = bouton et ses parents visibles, hovering = souris dessus (mode survol),
-- modalChanged = une fenêtre s'est ouverte / fermée ou a changé d'onglet depuis l'affichage, elapsed = secondes depuis l'affichage }, mode = "hover" |
-- "press" | "select". Retourne vrai si l'infobulle doit disparaître tout de suite.
TooltipsData.HOVER_MAX = 8 -- filet : même souris immobile, une infobulle de survol ne reste pas plus de 8 s
function TooltipsData.shouldHide(st, mode)
	if type(st) ~= "table" then
		return true
	end
	if st.attached ~= true or st.visible ~= true or st.modalChanged == true then
		return true
	end
	local t = (type(st.elapsed) == "number" and st.elapsed == st.elapsed) and st.elapsed or math.huge
	if mode == "hover" then
		return st.hovering ~= true or t > TooltipsData.HOVER_MAX
	end
	return t > TooltipsData.SHOW_MAX
end

return TooltipsData
