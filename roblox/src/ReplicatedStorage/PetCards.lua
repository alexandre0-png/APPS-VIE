-- ModuleScript : ReplicatedStorage/Shared/PetCards   (retours Studio n° 4 : « l'interface des pets à droite »)
-- Modèle PUR des cartes de pets de la Collection (onglet Pets) : une carte compacte par pet (liseré de rareté, nom, revenu, mini-barre de production
-- relative au meilleur pet, état « te suit »), triée par Revenu, Rareté ou Emplacement. Aucun service Roblox : le client dessine, le serveur décide
-- (equip / sell restent des RAction validées côté serveur). Testé par tests/retours4_ui.luau.
-- Style : pas de `+=`, pas de `continue`.
local PetCards = {}

PetCards.SORTS = {
	{ key = "inc", label = "Revenu" },
	{ key = "tier", label = "Rareté" },
	{ key = "slot", label = "Emplacement" },
}
PetCards.DEFAULT = "inc"
PetCards.CARD = { cols = 2, h = 132, gap = 8, tile = 48, button = 44, nameMax = 18 }
PetCards.MAX_CARDS = 60 -- au-delà, une note « … et N autres » (le panneau reste léger)

local function isnum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function clip(s, n)
	s = tostring(s or "")
	local count, out = 0, {}
	for _, c in utf8.codes(s) do
		count = count + 1
		if count > n then
			out[#out + 1] = "…"
			break
		end
		out[#out + 1] = utf8.char(c)
	end
	return table.concat(out)
end
PetCards.clip = clip

function PetCards.validSort(key)
	for _, s in ipairs(PetCards.SORTS) do
		if s.key == key then
			return key
		end
	end
	return PetCards.DEFAULT
end

-- ctx = { Config, fmt, iconKey = function(speciesIndex) -> clé d'image | nil, odds = function(o) -> « 1 sur N » | « — » }.
-- slots / cap / equip / mult : vue envoyée par le serveur (state.slots, state.cap, state.equip, state.mult).
-- Retourne la liste triée des cartes { slot, sp, name, tier, tierName, color, inc, incText, frac, equipped, sell, sellText, iconKey }.
function PetCards.build(ctx, slots, cap, equip, mult, sortKey)
	local Config, fmt = ctx.Config, ctx.fmt or tostring
	local cards = {}
	if type(slots) ~= "table" then
		return cards
	end
	local eq = {}
	for _, v in ipairs(type(equip) == "table" and equip or {}) do
		eq[v] = true
	end
	mult = isnum(mult) and mult or 1
	local n = isnum(cap) and math.floor(cap) or 0
	local best = 0
	for i = 1, n do
		local sl = slots[i]
		local p = type(sl) == "table" and sl.k == "p" and Config.PETS[sl.p] or nil
		if p then
			local okInc, inc = pcall(Config.petIncome, sl.p, sl.s, sl.m)
			inc = (okInc and isnum(inc) and inc or 0) * mult
			local okSell, sell = pcall(Config.sellValue, sl.p, sl.s, sl.m)
			sell = okSell and isnum(sell) and sell or 0
			local okName, name = pcall(Config.petName, sl.p, sl.s, sl.m)
			local tier = Config.TIERS[p.tier] or Config.TIERS[1]
			cards[#cards + 1] = {
				slot = i,
				sp = sl.p,
				tier = p.tier,
				tierName = tier.name,
				color = tier.color,
				name = clip(okName and name or p.name or "?", PetCards.CARD.nameMax),
				inc = inc,
				incText = "+" .. fmt(inc) .. "/s",
				equipped = eq[i] == true,
				sell = sell,
				sellText = "Vendre " .. fmt(sell),
				iconKey = ctx.iconKey and ctx.iconKey(sl.p) or nil,
				odds = ctx.odds and ctx.odds(sl.o) or nil, -- lot 10 : « 1 sur N » figé à l'éclosion (« — » pour un pet ancien)
			}
			if inc > best then
				best = inc
			end
		end
	end
	for _, c in ipairs(cards) do
		c.frac = best > 0 and math.max(0.04, math.min(1, c.inc / best)) or 0
	end
	local key = PetCards.validSort(sortKey)
	table.sort(cards, function(a, b)
		if key == "tier" then
			if a.tier ~= b.tier then
				return a.tier > b.tier
			end
			if a.inc ~= b.inc then
				return a.inc > b.inc
			end
		elseif key == "inc" then
			if a.inc ~= b.inc then
				return a.inc > b.inc
			end
			if a.tier ~= b.tier then
				return a.tier > b.tier
			end
		end
		return a.slot < b.slot
	end)
	return cards
end

return PetCards
