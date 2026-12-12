-- Config/Items : catalogue UNIQUE des équipements et cosmétiques (source de vérité, session Boutique).
--
-- Règles (CDC-SYNTHESE) :
--   * La rareté (common..legendary) est VISUELLE : aucun objet n'a de statistique, de vitesse ou de puissance.
--     Aucun champ de performance n'existe ici ; tests/shop.luau le vérifie. Le prix est indépendant de la rareté.
--   * Prix en pièces uniquement pour source = "shop", dans la fourchette de Prices.Tiers[tier].
--   * Les noms de modèles (`name`) sont des noms propres non traduits ; l'interface affiche
--     Locale("slot.<slot>") .. " " .. name. Titres et emotes utilisent `nameKey` (traduits).
--   * source : "starter" (donné à tous, gratuit) | "shop" (pièces) | "season" (piste du Season Pass, voir Config/Season)
--             | "bundle" (pack Robux, voir Config/Products.Bundles) | "vip" (passe Station VIP, voir Products.GamePasses)
--             | "reward" (succès / mission, accordé par une autre session via InventoryService.grant).
--   * Disponibilité honnête : `season = "<id>"` indique l'objet de la piste de saison ; aucune mention « limité »
--     n'est affichée sauf si la date de fin de saison est réellement fixée (Season.Current.endsAt > 0).

local Items = {}

Items.Rarities = { "common", "uncommon", "rare", "epic", "legendary" }
Items.Sources = { "starter", "shop", "season", "bundle", "vip", "reward" }

-- Emplacements équipables. `keys` = clés dans PlayerData.equipped (équipé[clé] = itemId).
-- `discipline` : "ski" | "snowboard" | "both" (compatibilité : un objet de discipline donnée n'occupe que ses emplacements).
Items.Slots = {
	skis = { discipline = "ski", keys = { "skis" } },
	snowboard = { discipline = "snowboard", keys = { "snowboard" } },
	poles = { discipline = "ski", keys = { "poles" } },
	bindings_ski = { discipline = "ski", keys = { "bindings_ski" } },
	bindings_board = { discipline = "snowboard", keys = { "bindings_board" } },
	boots_ski = { discipline = "ski", keys = { "boots_ski" } },
	boots_board = { discipline = "snowboard", keys = { "boots_board" } },
	helmet = { discipline = "both", keys = { "helmet" } },
	goggles = { discipline = "both", keys = { "goggles" } },
	gloves = { discipline = "both", keys = { "gloves" } },
	jacket = { discipline = "both", keys = { "jacket" } },
	pants = { discipline = "both", keys = { "pants" } },
	bag = { discipline = "both", keys = { "bag" } },
	accessory = { discipline = "both", keys = { "accessory" } },
	trail = { discipline = "both", keys = { "trail" } }, -- effet de glisse (cosmétique)
	emote = { discipline = "both", keys = { "emote1", "emote2", "emote3", "emote4" } },
	title = { discipline = "both", keys = { "title" } },
	badge = { discipline = "both", keys = { "badge" } },
}

-- Ordre d'affichage des emplacements dans la boutique.
Items.SlotOrder = {
	"skis",
	"snowboard",
	"poles",
	"bindings_ski",
	"bindings_board",
	"boots_ski",
	"boots_board",
	"helmet",
	"goggles",
	"gloves",
	"jacket",
	"pants",
	"bag",
	"accessory",
	"trail",
	"emote",
	"title",
	"badge",
}

Items.List = {}

local function add(
	id: string,
	slot: string,
	name: string,
	rarity: string,
	tier: string,
	price: number?,
	source: string,
	extra
)
	local item = { id = id, slot = slot, name = name, rarity = rarity, tier = tier, price = price, source = source }
	for k, v in extra or {} do
		item[k] = v
	end
	table.insert(Items.List, item)
end

local function starter(id, slot)
	add(id, slot, "Pioneer", "common", "beginner", 0, "starter")
end

-- ===== Départ (gratuit, tous les joueurs) =====
starter("ski_starter", "skis")
starter("board_starter", "snowboard")
starter("poles_starter", "poles")
starter("bindski_starter", "bindings_ski")
starter("bindboard_starter", "bindings_board")
starter("bootski_starter", "boots_ski")
starter("bootboard_starter", "boots_board")
starter("helmet_starter", "helmet")
starter("jacket_starter", "jacket")
starter("pants_starter", "pants")
add("emote_wave", "emote", "", "common", "beginner", 0, "starter", { nameKey = "emote.wave" })
add("title_rookie", "title", "", "common", "beginner", 0, "starter", { nameKey = "title.rookie" })

-- ===== Skis =====
add("ski_allmountain", "skis", "Meridian", "common", "standard", 900, "shop")
add("ski_carve", "skis", "Arc", "uncommon", "intermediate", 2400, "shop")
add("ski_powder", "skis", "Drift", "rare", "advanced", 6200, "shop")
add("ski_apex", "skis", "Apex", "epic", "expert", 12500, "shop")
add("ski_aurora", "skis", "Aurora", "legendary", "prestige", 26000, "shop")

-- ===== Snowboards =====
add("board_allmountain", "snowboard", "Summit", "common", "standard", 1100, "shop")
add("board_freestyle", "snowboard", "Flux", "uncommon", "intermediate", 2500, "shop")
add("board_powder", "snowboard", "Cirrus", "rare", "advanced", 6800, "shop")
add("board_park", "snowboard", "Rail", "epic", "expert", 13800, "shop")
add("board_nebula", "snowboard", "Nebula", "legendary", "prestige", 28000, "shop")

-- ===== Bâtons, fixations, chaussures =====
add("poles_lynx", "poles", "Lynx", "uncommon", "standard", 700, "shop")
add("poles_helios", "poles", "Helios", "epic", "advanced", 5500, "shop")
add("bindski_clasp", "bindings_ski", "Clasp", "uncommon", "intermediate", 2100, "shop")
add("bindboard_latch", "bindings_board", "Latch", "uncommon", "intermediate", 2200, "shop")
add("bootski_hearth", "boots_ski", "Hearth", "common", "standard", 800, "shop")
add("bootski_talon", "boots_ski", "Talon", "rare", "advanced", 5200, "shop")
add("bootboard_moss", "boots_board", "Moss", "common", "standard", 850, "shop")
add("bootboard_ridge", "boots_board", "Ridge", "rare", "advanced", 5400, "shop")

-- ===== Casques, masques, gants =====
add("helmet_bastion", "helmet", "Bastion", "common", "standard", 650, "shop")
add("helmet_banner", "helmet", "Banner", "uncommon", "intermediate", 2100, "shop")
add("helmet_fox", "helmet", "Fox", "rare", "advanced", 5800, "shop")
add("helmet_crystal", "helmet", "Crystal", "epic", "expert", 11000, "shop")
add("helmet_boreal", "helmet", "Boreal", "legendary", "prestige", 24000, "shop")
add("goggles_clear", "goggles", "Clear", "common", "standard", 550, "shop")
add("goggles_mirror", "goggles", "Mirror", "uncommon", "intermediate", 2000, "shop")
add("goggles_prism", "goggles", "Prism", "rare", "advanced", 5100, "shop")
add("goggles_lumen", "goggles", "Lumen", "epic", "expert", 10500, "shop")
add("gloves_grip", "gloves", "Grip", "common", "standard", 500, "shop")
add("gloves_knit", "gloves", "Knit", "uncommon", "standard", 750, "shop")
add("gloves_talus", "gloves", "Talus", "rare", "advanced", 5300, "shop")

-- ===== Vestes, pantalons, sacs, accessoires =====
add("jacket_alpine", "jacket", "Alpine", "common", "standard", 600, "shop")
add("jacket_taiga", "jacket", "Taiga", "uncommon", "intermediate", 2600, "shop")
add("jacket_vintage", "jacket", "Vintage", "rare", "advanced", 6500, "shop")
add("jacket_summit", "jacket", "Summit", "epic", "expert", 14000, "shop")
add("jacket_aurora", "jacket", "Aurora", "legendary", "prestige", 30000, "shop")
add("pants_trail", "pants", "Trail", "common", "standard", 550, "shop")
add("pants_cargo", "pants", "Cargo", "uncommon", "intermediate", 2200, "shop")
add("pants_vintage", "pants", "Vintage", "rare", "advanced", 5600, "shop")
add("pants_summit", "pants", "Summit", "epic", "expert", 12000, "shop")
add("bag_daypack", "bag", "Daypack", "common", "standard", 700, "shop")
add("bag_ibex", "bag", "Ibex", "uncommon", "intermediate", 2300, "shop")
add("bag_expedition", "bag", "Expedition", "rare", "advanced", 6000, "shop")
add("acc_ember", "accessory", "Ember", "common", "standard", 520, "shop")
add("acc_sparrow", "accessory", "Sparrow", "uncommon", "intermediate", 2000, "shop")
add("acc_marmot", "accessory", "Marmot", "rare", "advanced", 5000, "shop")
add("acc_edelweiss", "accessory", "Edelweiss", "epic", "expert", 10000, "shop")

-- ===== Effets de glisse =====
add("trail_powder", "trail", "Powder", "common", "standard", 1200, "shop")
add("trail_glitter", "trail", "Glitter", "uncommon", "intermediate", 3200, "shop")
add("trail_aurora", "trail", "Aurora", "rare", "advanced", 7500, "shop")
add("trail_comet", "trail", "Comet", "epic", "expert", 15000, "shop")
add("trail_solstice", "trail", "Solstice", "legendary", "prestige", 32000, "shop")

-- ===== Emotes =====
add("emote_cheer", "emote", "", "common", "standard", 500, "shop", { nameKey = "emote.cheer" })
add("emote_bow", "emote", "", "uncommon", "standard", 800, "shop", { nameKey = "emote.bow" })
add("emote_snowangel", "emote", "", "uncommon", "intermediate", 2000, "shop", { nameKey = "emote.snowangel" })
add("emote_dance", "emote", "", "rare", "advanced", 5000, "shop", { nameKey = "emote.dance" })
add("emote_flip", "emote", "", "epic", "expert", 10000, "shop", { nameKey = "emote.flip" })

-- ===== Titres et badges obtenus par le jeu (jamais achetés) =====
add(
	"title_racer",
	"title",
	"",
	"uncommon",
	"beginner",
	nil,
	"reward",
	{ nameKey = "title.racer", reward = "first_race_win" }
)
add(
	"title_freestyler",
	"title",
	"",
	"uncommon",
	"beginner",
	nil,
	"reward",
	{ nameKey = "title.freestyler", reward = "first_freestyle_combo" }
)
add(
	"title_explorer",
	"title",
	"",
	"rare",
	"beginner",
	nil,
	"reward",
	{ nameKey = "title.explorer", reward = "explore_all_zones" }
)
add("badge_chamois", "badge", "Chamois", "rare", "beginner", nil, "reward", { reward = "career_level_10" })
add("badge_summitter", "badge", "Summiter", "epic", "beginner", nil, "reward", { reward = "career_level_30" })

-- ===== Piste de saison S1 (récompenses de Config/Season ; cosmétiques) =====
add("trail_s1_frostbloom", "trail", "Frostbloom", "epic", "beginner", nil, "season", { season = "S1" })
add("jacket_s1_glacier", "jacket", "Glacier", "epic", "beginner", nil, "season", { season = "S1" })
add("ski_s1_bloom", "skis", "Glacier Bloom", "epic", "beginner", nil, "season", { season = "S1" })
add("board_s1_bloom", "snowboard", "Glacier Bloom", "legendary", "beginner", nil, "season", { season = "S1" })
add("emote_s1_toast", "emote", "", "rare", "beginner", nil, "season", { season = "S1", nameKey = "emote.toast" })
add("badge_s1", "badge", "Season One", "rare", "beginner", nil, "season", { season = "S1" })
add("title_s1", "title", "", "rare", "beginner", nil, "season", { season = "S1", nameKey = "title.s1" })

-- ===== Passe Station VIP (cosmétiques et confort ; voir Products.GamePasses.station_vip) =====
add("helmet_vip", "helmet", "Station", "epic", "beginner", nil, "vip")
add("bag_vip", "bag", "Station", "epic", "beginner", nil, "vip")
add("poles_vip", "poles", "Station", "rare", "beginner", nil, "vip")
add("emote_vip", "emote", "", "rare", "beginner", nil, "vip", { nameKey = "emote.toast_vip" })
add("badge_vip", "badge", "Station VIP", "rare", "beginner", nil, "vip")

-- ===== Packs Robux (Products.Bundles) : cosmétiques seulement =====
add("jacket_pack_start", "jacket", "Pathfinder", "rare", "beginner", nil, "bundle", { bundle = "starter" })
add("helmet_pack_start", "helmet", "Pathfinder", "rare", "beginner", nil, "bundle", { bundle = "starter" })
add("goggles_pack_start", "goggles", "Pathfinder", "rare", "beginner", nil, "bundle", { bundle = "starter" })
add("ski_pack_mountain", "skis", "Massif", "epic", "beginner", nil, "bundle", { bundle = "mountain" })
add("board_pack_mountain", "snowboard", "Massif", "epic", "beginner", nil, "bundle", { bundle = "mountain" })
add("bag_pack_mountain", "bag", "Massif", "epic", "beginner", nil, "bundle", { bundle = "mountain" })
add("trail_pack_mountain", "trail", "Massif", "epic", "beginner", nil, "bundle", { bundle = "mountain" })
add("badge_pack_mountain", "badge", "Massif", "rare", "beginner", nil, "bundle", { bundle = "mountain" })

-- Objets donnés à tous les nouveaux joueurs (et équipés par défaut, dans cet ordre de priorité).
Items.StarterIds = {
	"ski_starter",
	"board_starter",
	"poles_starter",
	"bindski_starter",
	"bindboard_starter",
	"bootski_starter",
	"bootboard_starter",
	"helmet_starter",
	"jacket_starter",
	"pants_starter",
	"emote_wave",
	"title_rookie",
}

-- Index par id (construit une fois).
local index = {}
for _, item in Items.List do
	assert(index[item.id] == nil, "objet en double : " .. item.id)
	index[item.id] = item
end

function Items.byId(id: string)
	return index[id]
end

-- Emplacement d'équipement (clé de PlayerData.equipped) -> type d'objet attendu.
local keyOwner = {}
for slot, def in Items.Slots do
	for _, key in def.keys do
		keyOwner[key] = slot
	end
end

function Items.slotOfKey(key: string): string?
	return keyOwner[key]
end

return Items
