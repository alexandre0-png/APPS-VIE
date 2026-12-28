-- Config/Items : catalogue UNIQUE des équipements et cosmétiques (source de vérité, session Boutique).
--
-- Règles (CDC-SYNTHESE) :
--   * La rareté (common..legendary) est VISUELLE : aucun objet n'a de statistique, de vitesse ou de puissance.
--     Aucun champ de performance n'existe ici ; tests/shop.luau le vérifie. Le prix est indépendant de la rareté.
--   * Pas de prix ici (une seule définition, session Économie) : le prix en pièces d'un objet source = "shop" vient de
--     Shared/ItemPricing.priceOf (module partagé : l'interface affiche le prix, le serveur décide)(Prices, item) = Prices.priceOf(palier, emplacement). `tier` = palier de prix ;
--     il ne donne AUCUNE puissance dans ce catalogue.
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

local function add(id: string, slot: string, name: string, rarity: string, tier: string, source: string, extra)
	local item = { id = id, slot = slot, name = name, rarity = rarity, tier = tier, source = source }
	for k, v in extra or {} do
		item[k] = v
	end
	table.insert(Items.List, item)
end

local function starter(id, slot)
	add(id, slot, "Pioneer", "common", "starter", "starter")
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
add("emote_wave", "emote", "", "common", "starter", "starter", { nameKey = "emote.wave" })
add("title_rookie", "title", "", "common", "starter", "starter", { nameKey = "title.rookie" })

-- ===== Skis =====
add("ski_allmountain", "skis", "Meridian", "common", "standard", "shop")
add("ski_carve", "skis", "Arc", "uncommon", "intermediate", "shop")
add("ski_powder", "skis", "Drift", "rare", "advanced", "shop")
add("ski_apex", "skis", "Apex", "epic", "expert", "shop")
add("ski_aurora", "skis", "Aurora", "legendary", "prestige", "shop")

-- ===== Snowboards =====
add("board_allmountain", "snowboard", "Summit", "common", "standard", "shop")
add("board_freestyle", "snowboard", "Flux", "uncommon", "intermediate", "shop")
add("board_powder", "snowboard", "Cirrus", "rare", "advanced", "shop")
add("board_park", "snowboard", "Rail", "epic", "expert", "shop")
add("board_nebula", "snowboard", "Nebula", "legendary", "prestige", "shop")

-- ===== Bâtons, fixations, chaussures =====
add("poles_lynx", "poles", "Lynx", "uncommon", "standard", "shop")
add("poles_helios", "poles", "Helios", "epic", "advanced", "shop")
add("bindski_clasp", "bindings_ski", "Clasp", "uncommon", "intermediate", "shop")
add("bindboard_latch", "bindings_board", "Latch", "uncommon", "intermediate", "shop")
add("bootski_hearth", "boots_ski", "Hearth", "common", "standard", "shop")
add("bootski_talon", "boots_ski", "Talon", "rare", "advanced", "shop")
add("bootboard_moss", "boots_board", "Moss", "common", "standard", "shop")
add("bootboard_ridge", "boots_board", "Ridge", "rare", "advanced", "shop")

-- ===== Casques, masques, gants =====
add("helmet_bastion", "helmet", "Bastion", "common", "standard", "shop")
add("helmet_banner", "helmet", "Banner", "uncommon", "intermediate", "shop")
add("helmet_fox", "helmet", "Fox", "rare", "advanced", "shop")
add("helmet_crystal", "helmet", "Crystal", "epic", "expert", "shop")
add("helmet_boreal", "helmet", "Boreal", "legendary", "prestige", "shop")
add("goggles_clear", "goggles", "Clear", "common", "standard", "shop")
add("goggles_mirror", "goggles", "Mirror", "uncommon", "intermediate", "shop")
add("goggles_prism", "goggles", "Prism", "rare", "advanced", "shop")
add("goggles_lumen", "goggles", "Lumen", "epic", "expert", "shop")
add("gloves_grip", "gloves", "Grip", "common", "standard", "shop")
add("gloves_knit", "gloves", "Knit", "uncommon", "standard", "shop")
add("gloves_talus", "gloves", "Talus", "rare", "advanced", "shop")

-- ===== Vestes, pantalons, sacs, accessoires =====
add("jacket_alpine", "jacket", "Alpine", "common", "standard", "shop")
add("jacket_taiga", "jacket", "Taiga", "uncommon", "intermediate", "shop")
add("jacket_vintage", "jacket", "Vintage", "rare", "advanced", "shop")
add("jacket_summit", "jacket", "Summit", "epic", "expert", "shop")
add("jacket_aurora", "jacket", "Aurora", "legendary", "prestige", "shop")
add("pants_trail", "pants", "Trail", "common", "standard", "shop")
add("pants_cargo", "pants", "Cargo", "uncommon", "intermediate", "shop")
add("pants_vintage", "pants", "Vintage", "rare", "advanced", "shop")
add("pants_summit", "pants", "Summit", "epic", "expert", "shop")
add("bag_daypack", "bag", "Daypack", "common", "standard", "shop")
add("bag_ibex", "bag", "Ibex", "uncommon", "intermediate", "shop")
add("bag_expedition", "bag", "Expedition", "rare", "advanced", "shop")
add("acc_ember", "accessory", "Ember", "common", "standard", "shop")
add("acc_sparrow", "accessory", "Sparrow", "uncommon", "intermediate", "shop")
add("acc_marmot", "accessory", "Marmot", "rare", "advanced", "shop")
add("acc_edelweiss", "accessory", "Edelweiss", "epic", "expert", "shop")

-- ===== Effets de glisse =====
add("trail_powder", "trail", "Powder", "common", "standard", "shop")
add("trail_glitter", "trail", "Glitter", "uncommon", "intermediate", "shop")
add("trail_aurora", "trail", "Aurora", "rare", "advanced", "shop")
add("trail_comet", "trail", "Comet", "epic", "expert", "shop")
add("trail_solstice", "trail", "Solstice", "legendary", "prestige", "shop")

-- ===== Emotes =====
add("emote_cheer", "emote", "", "common", "standard", "shop", { nameKey = "emote.cheer" })
add("emote_bow", "emote", "", "uncommon", "standard", "shop", { nameKey = "emote.bow" })
add("emote_snowangel", "emote", "", "uncommon", "intermediate", "shop", { nameKey = "emote.snowangel" })
add("emote_dance", "emote", "", "rare", "advanced", "shop", { nameKey = "emote.dance" })
add("emote_flip", "emote", "", "epic", "expert", "shop", { nameKey = "emote.flip" })

-- ===== Titres et badges obtenus par le jeu (jamais achetés) =====
add("title_racer", "title", "", "uncommon", "starter", "reward", { nameKey = "title.racer", reward = "first_race_win" })
add("title_freestyler", "title", "", "uncommon", "starter", "reward", { nameKey = "title.freestyler", reward = "first_freestyle_combo" })
add("title_explorer", "title", "", "rare", "starter", "reward", { nameKey = "title.explorer", reward = "explore_all_zones" })
add("badge_chamois", "badge", "Chamois", "rare", "starter", "reward", { reward = "career_level_10" })
add("badge_summitter", "badge", "Summiter", "epic", "starter", "reward", { reward = "career_level_30" })
-- Course communautaire hebdomadaire (Config/LiveEvents.WeeklyRank) : podium (top 3) et champion de la semaine (top 1).
add("badge_weekly_podium", "badge", "Weekly Podium", "rare", "starter", "reward", { reward = "weekly_rank_top3" })
add("title_weekly_champion", "title", "", "epic", "starter", "reward", { nameKey = "title.weekly_champion", reward = "weekly_rank_top1" })

-- ===== Titres des déblocages de missions et de jalons de maîtrise (reward = clé `unlock` de la config) =====
add("title_elite", "title", "", "legendary", "starter", "reward", { nameKey = "title.elite", reward = "title.elite" })
add("title_trickster", "title", "", "epic", "starter", "reward", { nameKey = "title.trickster", reward = "title.trickster" })
add("title_sponsor_cime", "title", "", "rare", "starter", "reward", { nameKey = "title.sponsor_cime", reward = "title.sponsor_cime" })
add("title_sponsor_glacier", "title", "", "epic", "starter", "reward", { nameKey = "title.sponsor_glacier", reward = "title.sponsor_glacier" })
add("title_sponsor_aurore", "title", "", "epic", "starter", "reward", { nameKey = "title.sponsor_aurore", reward = "title.sponsor_aurore" })
add("title_aurore_ambassador", "title", "", "legendary", "starter", "reward", { nameKey = "title.aurore_ambassador", reward = "title.aurore_ambassador" })
add("title_apprentice", "title", "", "uncommon", "starter", "reward", { nameKey = "title.apprentice", reward = "title.apprentice" })
add("title_skilled", "title", "", "rare", "starter", "reward", { nameKey = "title.skilled", reward = "title.skilled" })
add("title_specialist", "title", "", "epic", "starter", "reward", { nameKey = "title.specialist", reward = "title.specialist" })
add("title_master", "title", "", "legendary", "starter", "reward", { nameKey = "title.master", reward = "title.master" })

-- Clé `unlock` (progression.unlocks[clé]) -> objet remis. Les anciennes clés sans objet restent lues (profils existants).
Items.UnlockItems = {
	["title.elite"] = "title_elite",
	["title.explorer"] = "title_explorer",
	["title.trickster"] = "title_trickster",
	["title.sponsor_cime"] = "title_sponsor_cime",
	["title.sponsor_glacier"] = "title_sponsor_glacier",
	["title.sponsor_aurore"] = "title_sponsor_aurore",
	["title.aurore_ambassador"] = "title_aurore_ambassador",
	["title.apprentice"] = "title_apprentice",
	["title.skilled"] = "title_skilled",
	["title.specialist"] = "title_specialist",
	["title.master"] = "title_master",
	["cosmetic.sponsor.cime.jacket"] = "title_sponsor_cime",
	["cosmetic.sponsor.glacier.gloves"] = "title_sponsor_glacier",
	["cosmetic.sponsor.aurore.goggles"] = "title_sponsor_aurore",
	["emote.discipline_a"] = "title_specialist",
}

-- ===== Piste de saison S1 (récompenses de Config/Season ; cosmétiques) =====
add("trail_s1_frostbloom", "trail", "Frostbloom", "epic", "starter", "season", { season = "S1" })
add("jacket_s1_glacier", "jacket", "Glacier", "epic", "starter", "season", { season = "S1" })
add("ski_s1_bloom", "skis", "Glacier Bloom", "epic", "starter", "season", { season = "S1" })
add("board_s1_bloom", "snowboard", "Glacier Bloom", "legendary", "starter", "season", { season = "S1" })
add("emote_s1_toast", "emote", "", "rare", "starter", "season", { season = "S1", nameKey = "emote.toast" })
add("badge_s1", "badge", "Season One", "rare", "starter", "season", { season = "S1" })
add("title_s1", "title", "", "rare", "starter", "season", { season = "S1", nameKey = "title.s1" })

-- Piste de saison S1, suite (50 paliers) : cosmétiques seulement, aucun effet sur la glisse.
add("accessory_s1_pin", "accessory", "Edelweiss Pin", "uncommon", "starter", "season", { season = "S1" })
add("gloves_s1_wool", "gloves", "Wool Mitts", "uncommon", "starter", "season", { season = "S1" })
add("goggles_s1_mist", "goggles", "Mist", "uncommon", "starter", "season", { season = "S1" })
add("trail_s1_flurry", "trail", "Flurry", "rare", "starter", "season", { season = "S1" })
add("poles_s1_pine", "poles", "Pine", "rare", "starter", "season", { season = "S1" })
add("helmet_s1_frost", "helmet", "Frost", "rare", "starter", "season", { season = "S1" })
add("goggles_s1_aurora", "goggles", "Aurora", "epic", "starter", "season", { season = "S1" })
add("gloves_s1_ice", "gloves", "Ice", "rare", "starter", "season", { season = "S1" })
add("pants_s1_glacier", "pants", "Glacier", "epic", "starter", "season", { season = "S1" })
add("bag_s1_alpine", "bag", "Alpine", "rare", "starter", "season", { season = "S1" })
add("accessory_s1_scarf", "accessory", "Frost Scarf", "epic", "starter", "season", { season = "S1" })
add("poles_s1_bloom", "poles", "Bloom", "epic", "starter", "season", { season = "S1" })
add("trail_s1_snowfall", "trail", "Snowfall", "epic", "starter", "season", { season = "S1" })
add("badge_s1_gold", "badge", "Season One Gold", "legendary", "starter", "season", { season = "S1" })

-- ===== Succès (Config/Achievements) : un badge cosmétique par succès sans objet existant (reward = id du succès) =====
add("badge_ach_first_descent", "badge", "First Descent", "common", "starter", "reward", { reward = "first_descent" })
add("badge_ach_descents_50", "badge", "Regular", "uncommon", "starter", "reward", { reward = "descents_50" })
add("badge_ach_descents_250", "badge", "Local Legend", "rare", "starter", "reward", { reward = "descents_250" })
add("badge_ach_podium_10", "badge", "Podium Regular", "rare", "starter", "reward", { reward = "podium_10" })
add("badge_ach_tricks_10", "badge", "Trickster", "common", "starter", "reward", { reward = "tricks_10" })
add("badge_ach_tricks_100", "badge", "Park Master", "rare", "starter", "reward", { reward = "tricks_100" })
add("badge_ach_all_greens", "badge", "Green Complete", "uncommon", "starter", "reward", { reward = "all_greens" })
add("badge_ach_all_blues", "badge", "Blue Complete", "rare", "starter", "reward", { reward = "all_blues" })
add("badge_ach_night_run", "badge", "Night Owl", "uncommon", "starter", "reward", { reward = "night_run" })
add("badge_ach_freeride_run", "badge", "Freerider", "rare", "starter", "reward", { reward = "freeride_run" })
add("badge_ach_lifts_100", "badge", "Lift Addict", "uncommon", "starter", "reward", { reward = "lifts_100" })
add("badge_ach_battle_win_5", "badge", "Snowball Champion", "rare", "starter", "reward", { reward = "battle_win_5" })
add("badge_ach_slalom_20", "badge", "Gate Keeper", "uncommon", "starter", "reward", { reward = "slalom_20" })
add("badge_ach_both_disciplines", "badge", "Two Boards", "common", "starter", "reward", { reward = "both_disciplines" })
add("badge_ach_reputation_1000", "badge", "Well Known", "rare", "starter", "reward", { reward = "reputation_1000" })

-- ===== Passe Station VIP (cosmétiques et confort ; voir Products.GamePasses.station_vip) =====
add("helmet_vip", "helmet", "Station", "epic", "starter", "vip")
add("bag_vip", "bag", "Station", "epic", "starter", "vip")
add("poles_vip", "poles", "Station", "rare", "starter", "vip")
add("emote_vip", "emote", "", "rare", "starter", "vip", { nameKey = "emote.toast_vip" })
add("badge_vip", "badge", "Station VIP", "rare", "starter", "vip")

-- ===== Packs Robux (Products.Bundles) : cosmétiques seulement =====
add("jacket_pack_start", "jacket", "Pathfinder", "rare", "starter", "bundle", { bundle = "starter" })
add("helmet_pack_start", "helmet", "Pathfinder", "rare", "starter", "bundle", { bundle = "starter" })
add("goggles_pack_start", "goggles", "Pathfinder", "rare", "starter", "bundle", { bundle = "starter" })
add("ski_pack_mountain", "skis", "Massif", "epic", "starter", "bundle", { bundle = "mountain" })
add("board_pack_mountain", "snowboard", "Massif", "epic", "starter", "bundle", { bundle = "mountain" })
add("bag_pack_mountain", "bag", "Massif", "epic", "starter", "bundle", { bundle = "mountain" })
add("trail_pack_mountain", "trail", "Massif", "epic", "starter", "bundle", { bundle = "mountain" })
add("badge_pack_mountain", "badge", "Massif", "rare", "starter", "bundle", { bundle = "mountain" })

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
