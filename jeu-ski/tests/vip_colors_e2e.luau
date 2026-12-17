-- Couleurs VIP de bout en bout (sous Lune, logique réelle sans services Roblox) : passe (GamePassCore) -> choix (ColorCore) ->
-- tenues -> sauvegarde (copie profonde) -> apparence (AvatarLook). Cas : avec / sans passe, achat annoncé non confirmé,
-- remboursement détecté sans reconnexion, anti-spam du routeur, persistance par tenue.
local H = require("./lib/harness")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Colors = require("../src/ReplicatedStorage/Config/Colors")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")
local AvatarLook = require("../src/ReplicatedStorage/Shared/AvatarLook")
local ColorCore = require("../src/ServerScriptService/Boutique/ColorCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local RateLimiter = require("../src/ServerScriptService/RemoteRouter/RateLimiter")

local colorCore = ColorCore.new(Colors)
local PASS = Colors.Pass
local PASS_ID = Products.GamePasses[PASS].id
local USER = 42

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in t do
		out[k] = deepCopy(v)
	end
	return out
end

-- Monde simulé : horloge, réponse de l'API Roblox, cache serveur de possession.
local function world()
	local w = { t = 0, owns = false, calls = 0, fail = false }
	w.core = GamePassCore.new({
		passes = Products.GamePasses,
		ownsAsync = function()
			w.calls += 1
			if w.fail then
				error("API en panne")
			end
			return w.owns
		end,
		now = function()
			return w.t
		end,
		wait = function(s)
			w.t += s
		end,
		maxMultiplier = 3,
	})
	w.core:join(USER)
	w.progression = { outfits = {} }
	-- ce que fait Boutique.hasVip / hasVipVerified / SetColor, avec la même logique
	function w.hasVip()
		return w.core:peek(USER, PASS)
	end
	function w.fresh()
		return w.core:recheck(USER, PASS, 60) == true
	end
	function w.setColor(slot, id)
		local vip = w.fresh()
		w.progression.colors = w.progression.colors or {}
		return colorCore:set(w.progression.colors, slot, id, vip)
	end
	function w.look(equipped, discipline)
		local colors = colorCore:effective(w.progression.colors, w.hasVip())
		return AvatarLook.compute(Items, Colors, equipped, colors, discipline), colors
	end
	function w.buy()
		w.owns = true
		w.core:onPurchased(USER, PASS_ID)
		return w.core:confirm(USER, PASS)
	end
	return w
end

local function same(a, b, msg)
	H.ok(type(a) == "table" and type(b) == "table" and a[1] == b[1] and a[2] == b[2] and a[3] == b[3], msg or "rgb différents")
end
local EQUIPPED = { jacket = "jacket_alpine", helmet = "helmet_bastion", pants = "pants_trail" }
local function rgbOf(id)
	for _, c in Colors.Palette do
		if c.id == id then
			return c.rgb
		end
	end
	error("couleur inconnue " .. id)
end

H.test("sans passe : aucun choix accepté, aucune couleur sur le personnage", function()
	local w = world()
	local ok, err = w.setColor("jacket", "c3")
	H.eq(ok, false)
	H.eq(err, "no_pass")
	H.eq(next(w.progression.colors), nil)
	local look = w.look(EQUIPPED, "ski")
	H.eq(look.tints.torso[1], AvatarLook.itemTint(Items.byId("jacket_alpine"))[1], "teinte de rareté seulement")
end)

H.test("achat annoncé mais NON confirmé : refusé (échec fermé), puis accepté une fois confirmé", function()
	local w = world()
	w.owns = false -- Roblox n'a pas (encore) propagé la possession
	w.core:onPurchased(USER, PASS_ID)
	H.eq(w.hasVip(), false, "pending ne compte pas")
	H.eq(select(2, w.setColor("jacket", "c2")), "no_pass")
	w.owns = true
	w.t += 100
	H.eq(w.core:confirm(USER, PASS), true)
	H.ok(w.setColor("jacket", "c2"))
	H.eq(w.hasVip(), true)
end)

H.test("avec passe : veste, casque et pantalon prennent la teinte de la palette (même sur objets de départ)", function()
	local w = world()
	H.ok(w.buy())
	H.ok(w.setColor("jacket", "c2"))
	H.ok(w.setColor("helmet", "c8"))
	H.ok(w.setColor("pants", "c4"))
	local look = w.look(EQUIPPED, "ski")
	same(look.tints.torso, rgbOf("c2"))
	same(look.tints.arms, rgbOf("c2"))
	same(look.tints.legs, rgbOf("c4"))
	H.eq(look.parts[1].name, "Casque")
	same(look.parts[1].rgb, rgbOf("c8"))
	local starter = w.look({ jacket = "jacket_starter", helmet = "helmet_starter", pants = "pants_starter" }, "snowboard")
	same(starter.tints.torso, rgbOf("c2"))
	H.ok(#look.parts <= AvatarLook.MaxParts)
end)

H.test("retrait « none » : la couleur d'origine (teinte de rareté) revient", function()
	local w = world()
	w.buy()
	w.setColor("jacket", "c2")
	H.ok(w.setColor("jacket", "none"))
	local look = w.look(EQUIPPED, "ski")
	same(look.tints.torso, AvatarLook.itemTint(Items.byId("jacket_alpine")))
end)

H.test("remboursement : les couleurs VIP quittent le personnage à la revérification serveur, sans reconnexion", function()
	local w = world()
	w.buy()
	w.setColor("jacket", "c2")
	same(w.look(EQUIPPED, "ski").tints.torso, rgbOf("c2"))
	w.owns = false -- remboursé côté Roblox
	-- avant la revérification : le cache confirmé tient encore (quota d'API)
	H.eq(w.hasVip(), true)
	-- balayage périodique (180 s) : l'API répond « non »
	w.t += 180
	H.eq(w.core:recheck(USER, PASS, 175), false)
	H.eq(w.hasVip(), false)
	local look, colors = w.look(EQUIPPED, "ski")
	H.eq(next(colors), nil)
	same(look.tints.torso, AvatarLook.itemTint(Items.byId("jacket_alpine")), "retour à la teinte de rareté")
	H.eq(w.progression.colors.jacket, "c2", "choix conservé en veille")
	H.eq(select(2, w.setColor("jacket", "c3")), "no_pass")
	-- rachat : tout revient
	H.ok(w.buy())
	same(w.look(EQUIPPED, "ski").tints.torso, rgbOf("c2"))
end)

H.test("remboursement détecté aussi par une action du joueur (SetColor), pas seulement par le balayage", function()
	local w = world()
	w.buy()
	w.owns = false
	w.t += 61
	local ok, err = w.setColor("helmet", "c3")
	H.eq(ok, false)
	H.eq(err, "no_pass")
	H.eq(w.hasVip(), false)
end)

H.test("revérification : quota d'API respecté (1 appel par fenêtre), erreur API = possession conservée", function()
	local w = world()
	w.buy()
	local before = w.calls
	for _ = 1, 20 do
		w.setColor("jacket", "c1") -- double clic / spam : moins de 60 s depuis la dernière vérification
	end
	H.eq(w.calls, before, "aucun appel API supplémentaire dans la fenêtre")
	w.t += 61
	w.fail = true
	H.eq(w.core:recheck(USER, PASS, 60), true, "API en panne : on ne retire rien")
	H.eq(w.hasVip(), true)
	local c = w.calls
	w.core:recheck(USER, PASS, 60)
	H.eq(w.calls, c, "pas de martèlement après une erreur")
	w.fail = false
	w.owns = false
	w.t += 61
	H.eq(w.core:recheck(USER, PASS, 60), false)
end)

H.test("joueur reparti puis revenu : cache vide, aucune possession fantôme après un remboursement", function()
	local w = world()
	w.buy()
	w.owns = false
	w.t += 200
	-- joueur reparti puis revenu : pierre tombale
	w.core:forget(USER)
	w.core:join(USER)
	-- entrée oubliée : rien à revérifier, aucune possession fantôme ne réapparaît
	H.eq(w.core:recheck(USER, PASS, 60), false)
	H.eq(w.hasVip(), false)
end)

H.test("tenues : couleurs enregistrées par tenue, restaurées avec le passe, en veille sans", function()
	local w = world()
	w.buy()
	w.setColor("jacket", "c2")
	colorCore:saveToOutfit(w.progression, 1)
	w.setColor("jacket", "c6")
	w.setColor("pants", "c7")
	colorCore:saveToOutfit(w.progression, 2)
	H.eq(w.progression.outfitColors["1"].jacket, "c2")
	H.eq(w.progression.outfitColors["1"].pants, nil)
	H.eq(w.progression.outfitColors["2"].pants, "c7")
	H.ok(colorCore:restoreFromOutfit(w.progression, 1))
	H.eq(w.progression.colors.jacket, "c2")
	H.eq(w.progression.colors.pants, nil, "tenue 1 sans pantalon coloré : retiré")
	-- tenue sans entrée (ancienne sauvegarde) : couleurs actuelles inchangées
	H.eq(colorCore:restoreFromOutfit(w.progression, 5), false)
	H.eq(w.progression.colors.jacket, "c2")
	-- données corrompues
	w.progression.outfitColors["3"] = { jacket = "zz", gloves = "c1", pants = "c3" }
	H.ok(colorCore:restoreFromOutfit(w.progression, 3))
	H.eq(w.progression.colors.jacket, nil)
	H.eq(w.progression.colors.gloves, nil)
	H.eq(w.progression.colors.pants, "c3")
	w.progression.outfitColors = "x"
	H.eq(colorCore:restoreFromOutfit(w.progression, 1), false)
end)

H.test("persistance : sauvegarde puis rechargement (copie profonde) = mêmes couleurs ; sans passe au rechargement = veille", function()
	local w = world()
	w.buy()
	w.setColor("jacket", "c2")
	w.setColor("helmet", "c5")
	colorCore:saveToOutfit(w.progression, 4)
	local saved = deepCopy(w.progression)
	local w2 = world() -- nouvelle session, sans passe confirmé
	w2.progression = saved
	H.eq(next(colorCore:effective(saved.colors, w2.hasVip())), nil)
	H.eq(saved.colors.jacket, "c2", "rien perdu")
	H.ok(w2.buy())
	same(w2.look(EQUIPPED, "ski").tints.torso, rgbOf("c2"))
	H.eq(saved.outfitColors["4"].helmet, "c5")
end)

H.test("anti-spam : SetColor limité par le routeur (8 par 10 s), ColorsState 6 par 10 s, recharge continue", function()
	local t = 0
	local rl = RateLimiter.new(function()
		return t
	end)
	local rate = Definitions.Definitions[Definitions.Names.SetColor].rate
	local allowed = 0
	for _ = 1, 50 do
		if rl:allow("1:SetColor", rate) then
			allowed += 1
		end
	end
	H.eq(allowed, rate.max)
	t += rate.per
	H.ok(rl:allow("1:SetColor", rate), "recharge après la fenêtre")
	local stateRate = Definitions.Definitions[Definitions.Names.ColorsState].rate
	H.eq(stateRate.max, 6)
	-- un autre joueur n'est pas affecté
	H.ok(rl:allow("2:SetColor", rate))
end)

H.test("hostile : emplacement / couleur invalides ne modifient rien, même avec le passe", function()
	local w = world()
	w.buy()
	w.setColor("jacket", "c2")
	for _, bad in { { "gloves", "c1" }, { "jacket", "c9" }, { "jacket", "" }, { "", "c1" }, { "__index", "c1" } } do
		H.eq(w.setColor(bad[1], bad[2]), false)
	end
	H.eq(w.progression.colors.jacket, "c2")
	local n = 0
	for _ in w.progression.colors do
		n += 1
	end
	H.eq(n, 1)
end)

H.test("réponse « non » périmée : un rachat annoncé pendant la revérification n'est pas écrasé", function()
	local w = world()
	w.buy()
	w.t += 200
	w.owns = false
	local inner = w.core.deps.ownsAsync
	w.core.deps.ownsAsync = function(...)
		w.core:onPurchased(USER, PASS_ID) -- le joueur rachète pendant l'appel
		return inner(...)
	end
	H.eq(w.core:recheck(USER, PASS, 60), true, "entrée remplacée : réponse périmée ignorée, achat conservé en attente")
	w.core.deps.ownsAsync = inner
	w.owns = true
	w.t += 100
	H.ok(w.core:confirm(USER, PASS))
	H.eq(w.hasVip(), true)
end)

H.finish("vip_colors_e2e")
