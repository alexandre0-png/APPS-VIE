-- LevelRewards : recompenses de VALIDATION DE NIVEAU (lot 4, logique pure, testable sous Lune).
-- Source : Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md, section 3 (recompense de niveau) et DECISIONS VALIDEES.
--   Pieces : 150 / 250 / 400 / 600 / 1 500, multipliees par le multiplicateur d'argent de l'ile (Economy.IslandMult).
--   Caisse : aucune (niveau 1), Amelioree (2), Rare (3 et 4), Legendaire (5). Le niveau 5 s'accompagne du trophee et de la
--   monture exclusive du boss final (versés par LionBoss.applyVictory, une fois).
--   Aucun niveau ne coute de pieces ; aucune recompense n'est achetable ni aleatoire : montant et palier de caisse sont FIXES
--   (la caisse s'ouvre via LevelCrates : contenu fixe en pieces, aucun tirage, jamais vendu).
-- Etat serveur : data.LevelClaimed[ile][tostring(niveau)] = true (profil, SERVER_ONLY, fusion par union dans SaveMerge).
-- Le drapeau est ecrit AVANT le credit dans la meme etape synchrone : une recompense ne peut etre versee qu'une fois.
local Economy
local Islands
local LevelCrates
local Objectives
local Profile
if script and script.Parent then
	Economy = require(script.Parent:WaitForChild("Economy"))
	Islands = require(script.Parent:WaitForChild("Islands"))
	LevelCrates = require(script.Parent:WaitForChild("LevelCrates"))
	Objectives = require(script.Parent:WaitForChild("Objectives"))
	Profile = require(script.Parent:WaitForChild("Profile"))
else
	Economy = require("./Economy")
	Islands = require("./Islands")
	LevelCrates = require("./LevelCrates")
	Objectives = require("./Objectives")
	Profile = require("./Profile")
end

local LevelRewards = {}

LevelRewards.LEVELS_PER_ISLAND = 5
LevelRewards.BASE_COINS = { 150, 250, 400, 600, 1500 }
-- Palier de caisse par niveau ("" = aucune). Paliers : Amelioree, Rare, Legendaire.
LevelRewards.CRATES = { "", "Amelioree", "Rare", "Rare", "Legendaire" }
-- P3 (Jeu-2-Rodeo-IMPL-HABITATS-P3.md) : niveaux qui donnent un JETON d'amelioration d'habitat (gratuit, sans tirage,
-- utilisable jusqu'au niveau 4 d'un habitat de l'ile : ZooState.useToken) et niveau qui livre le DECOR de fin d'ile
-- (ZooData.BonusDecor["IslandDone_<ile>"]). Les deux vivent dans le zoo (ZooState) : ZooService.syncLevelRewards les livre
-- d'apres les drapeaux LevelClaimed (idempotent : cle par ile et niveau), y compris aux anciens profils deja valides.
LevelRewards.TOKEN_LEVELS = { [2] = true, [4] = true }
LevelRewards.DECOR_LEVEL = 5

-- Cle de livraison du decor de fin d'ile (ZooData.BonusDecor).
function LevelRewards.islandDecorKey(island: string): string
	return "IslandDone_" .. tostring(island)
end

-- Multiplicateur d'argent d'une ile de progression (celui de sa premiere zone de course ; 1 si inconnue).
function LevelRewards.islandMult(island: string): number
	local zones = Islands.zonesOf(island)
	return Economy.zoneMult(zones[1] or island)
end

-- Recompense d'un niveau : { Island, Level, Coins, Crate (palier ou nil), Final (niveau 5 = boss final) } ; nil si invalide.
function LevelRewards.reward(island: any, level: any): any
	if not Islands.isActive(island) or type(level) ~= "number" or level ~= math.floor(level) then
		return nil
	end
	local base = LevelRewards.BASE_COINS[level]
	if base == nil then
		return nil
	end
	local crate = LevelRewards.CRATES[level]
	return {
		Island = island,
		Level = level,
		Coins = math.floor(base * LevelRewards.islandMult(island) + 1e-6),
		Crate = crate ~= "" and crate or nil,
		Final = level == LevelRewards.LEVELS_PER_ISLAND,
		Token = LevelRewards.TOKEN_LEVELS[level] == true, -- jeton d'amelioration (livre au zoo)
		Decor = level == LevelRewards.DECOR_LEVEL and LevelRewards.islandDecorKey(island) or nil, -- decor de fin d'ile
	}
end

-- Recompenses du ZOO dues d'apres les niveaux valides (drapeaux LevelClaimed, migration comprise) : { Tokens = { { Island,
-- Level } }, Decors = { cle } }. Pur ; le zoo les livre une seule fois chacune (ZooState.grantToken / grantBonus).
function LevelRewards.zooGrants(data: any): any
	local out = { Tokens = {}, Decors = {} }
	for _, island in ipairs(Islands.Order) do
		for level = 1, LevelRewards.LEVELS_PER_ISLAND do
			if LevelRewards.isClaimed(data, island, level) then
				if LevelRewards.TOKEN_LEVELS[level] then
					table.insert(out.Tokens, { Island = island, Level = level })
				end
				if level == LevelRewards.DECOR_LEVEL then
					table.insert(out.Decors, LevelRewards.islandDecorKey(island))
				end
			end
		end
	end
	return out
end

-- Ce niveau est-il deja valide (et sa recompense versee, ou ignoree par la migration) ?
function LevelRewards.isClaimed(data: any, island: any, level: any): boolean
	local claimed = type(data) == "table" and data.LevelClaimed or nil
	local levels = type(claimed) == "table" and type(island) == "string" and claimed[island] or nil
	return type(levels) == "table" and type(level) == "number" and levels[tostring(level)] == true
end

-- L'ile a-t-elle ses 5 niveaux valides (drapeaux LevelClaimed) ? Sert a la regle des zones du bateau (Hub).
function LevelRewards.islandDone(data: any, island: any): boolean
	if not Islands.isActive(island) then
		return false
	end
	for level = 1, LevelRewards.LEVELS_PER_ISLAND do
		if not LevelRewards.isClaimed(data, island, level) then
			return false
		end
	end
	return true
end

-- Ce niveau a-t-il ete marque par la migration (valide, mais AUCUNE recompense versee) ?
function LevelRewards.isMigrated(data: any, island: any, level: any): boolean
	local m = type(data) == "table" and data.LevelMigrated or nil
	local levels = type(m) == "table" and type(island) == "string" and m[island] or nil
	return type(levels) == "table" and type(level) == "number" and levels[tostring(level)] == true
end

local function setFlag(data: any, island: string, level: number): boolean
	if type(data.LevelClaimed) ~= "table" then
		data.LevelClaimed = {}
	end
	local levels = data.LevelClaimed[island]
	if levels == nil then
		local count = 0
		for _ in pairs(data.LevelClaimed) do
			count += 1
		end
		if count >= Profile.MAX_ISLANDS then
			return false
		end
		levels = {}
		data.LevelClaimed[island] = levels
	end
	levels[tostring(level)] = true
	return true
end

-- Verse la recompense d'UN niveau au profil, une seule fois. Retourne la recompense, ou nil si le niveau est invalide ou
-- deja reclame (aucun effet dans ce cas). Pieces plafonnees (Profile.MAX_COINS) ; caisse ajoutee a data.LevelCrates["Palier@Ile"].
function LevelRewards.claim(data: any, island: any, level: any): any
	if type(data) ~= "table" then
		return nil
	end
	local reward = LevelRewards.reward(island, level)
	if reward == nil or LevelRewards.isClaimed(data, island, level) then
		return nil
	end
	if not setFlag(data, island, level) then
		return nil
	end
	data.Coins = math.min((data.Coins or 0) + reward.Coins, Profile.MAX_COINS)
	if reward.Crate then
		LevelCrates.add(data, reward.Crate, island) -- compteur "Palier@Ile" ; ouverture : LevelCrates.open (lot 6)
	end
	return reward
end

-- Liste PERSISTANTE des niveaux valides et de leur recompense (ecran « Recompenses », lecture seule, calculee a partir des
-- drapeaux LevelClaimed : ne depend d'aucun message). { Island, IslandName, Level, Coins, Crate (palier ou nil) } dans l'ordre
-- des iles puis des niveaux. Un niveau marque par la migration SANS versement (data.LevelMigrated) y figure avec
-- Migrated = true, Coins = 0 et AUCUNE caisse : l'ecran ne promet rien. (Une sauvegarde migree avant l'existence de
-- LevelMigrated ne peut pas etre distinguee : ses niveaux restent affiches comme verses.)
function LevelRewards.history(data: any): { any }
	local out = {}
	local claimed = type(data) == "table" and data.LevelClaimed or nil
	if type(claimed) ~= "table" then
		return out
	end
	for _, island in ipairs(Islands.Order) do
		for level = 1, LevelRewards.LEVELS_PER_ISLAND do
			if LevelRewards.isClaimed(data, island, level) then
				local r = LevelRewards.reward(island, level)
				if r and LevelRewards.isMigrated(data, island, level) then
					table.insert(out, {
						Island = island,
						IslandName = Islands.name(island),
						Level = level,
						Coins = 0,
						Crate = nil,
						Migrated = true,
					})
				elseif r then
					table.insert(out, {
						Island = island,
						IslandName = Islands.name(island),
						Level = level,
						Coins = r.Coins,
						Crate = r.Crate,
					})
				end
			end
		end
	end
	return out
end

-- Marque un niveau comme valide SANS rien verser (migration, ile terminee). Le niveau est aussi note dans LevelMigrated
-- (sauf s'il etait deja valide et paye) pour que la liste « Niveaux validés » ne promette ni pieces ni caisse.
function LevelRewards.mark(data: any, island: any, level: any): boolean
	if type(data) ~= "table" or not Islands.isActive(island) or LevelRewards.BASE_COINS[level] == nil then
		return false
	end
	local already = LevelRewards.isClaimed(data, island, level)
	if not setFlag(data, island, level) then
		return false
	end
	if not already then
		if type(data.LevelMigrated) ~= "table" then
			data.LevelMigrated = {}
		end
		data.LevelMigrated[island] = data.LevelMigrated[island] or {}
		data.LevelMigrated[island][tostring(level)] = true
	end
	return true
end

-- ctx :
--   islands : liste ordonnee des iles OUVERTES (Islands.Order filtre par Access.isOpen) ;
--   tables  : { [ile] = { Levels = ... } } (ProgressionTables.Islands) ;
--   state   : function(ile) -> etat lu par Objectives (IslandProgress.state, boss = trophee reel du boss final).
-- Parcourt les niveaux dans l'ordre : chaque niveau valide non reclame est verse, on s'arrete au premier non valide.
-- Retourne la liste des recompenses versees (peut etre vide).
function LevelRewards.process(data: any, ctx: any): { any }
	local granted = {}
	if type(data) ~= "table" or data.LevelClaimed == nil then
		return granted -- ancienne sauvegarde pas encore migree : aucun versement (sinon paiement retroactif de tout l'acquis)
	end
	for _, island in ipairs(ctx.islands) do
		local tbl = ctx.tables[island]
		if tbl then
			local state = nil
			for index, level in ipairs(tbl.Levels) do
				if not LevelRewards.isClaimed(data, island, index) then
					state = state or ctx.state(island)
					if not Objectives.levelStatus(level, state).Done then
						break
					end
					local reward = LevelRewards.claim(data, island, index)
					if reward == nil then
						break
					end
					table.insert(granted, reward)
				end
			end
		end
	end
	return granted
end

-- MIGRATION (une seule fois par sauvegarde : champ LevelClaimed absent). Un niveau deja valide sous l'ANCIENNE regle
-- (ProgressionTables.Legacy, memes compteurs) reste valide : drapeau pose, AUCUNE recompense, aucun recul. Une ile dont le
-- boss final est deja vaincu (cleared(ile) = true, y compris par rang convertie) est entierement validee.
-- ctx : { islands = toutes les iles de progression (Islands.Order), legacy = ProgressionTables.Legacy,
--         state = function(ile), cleared = function(ile) -> bool }.
-- Retourne true si la migration a eu lieu.
function LevelRewards.migrate(data: any, ctx: any): boolean
	if type(data) ~= "table" or data.LevelClaimed ~= nil then
		return false
	end
	data.LevelClaimed = {}
	for _, island in ipairs(ctx.islands) do
		local old = ctx.legacy[island]
		if old then
			local cleared = ctx.cleared(island)
			local state = ctx.state(island)
			for index, level in ipairs(old.Levels) do
				if cleared or Objectives.levelStatus(level, state).Done then
					LevelRewards.mark(data, island, index)
				else
					break
				end
			end
		end
	end
	return true
end

return LevelRewards
