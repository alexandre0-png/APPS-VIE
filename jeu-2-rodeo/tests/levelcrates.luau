-- Tests Lune du lot 6 : ouverture des caisses de niveau (LevelCrates), delta de sauvegarde, migration, determinisme, UI pure.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local LevelCrates = require("../src/ReplicatedStorage/WildRush/LevelCrates")
local LevelRewards = require("../src/ReplicatedStorage/WildRush/LevelRewards")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Contenu fixe et deterministe ------------------------------------------------------------------------------------------
check(
	"cles : Palier@Ile",
	LevelCrates.key("Rare", "Jungle") == "Rare@Jungle"
		and LevelCrates.key("Epique", "Jungle") == nil
		and LevelCrates.key("Rare", "Desert") == nil
)
local t, i = LevelCrates.parse("Legendaire@Antique")
check("parse : palier et ile", t == "Legendaire" and i == "Antique")
t, i = LevelCrates.parse("Rare")
check("parse : ancienne cle = ile de depart", t == "Rare" and i == "Savanna")
check(
	"parse : cles hostiles refusees",
	LevelCrates.parse("Rare@Atlantis") == nil
		and LevelCrates.parse("Mythique@Jungle") == nil
		and LevelCrates.parse(5) == nil
		and LevelCrates.parse("") == nil
		and LevelCrates.parse(string.rep("a", 40)) == nil
)
local deterministic = true
for _, island in ipairs(Islands.Order) do
	for _, tier in ipairs(LevelCrates.Tiers) do
		local key = LevelCrates.key(tier, island)
		local a = LevelCrates.coins(key)
		for _ = 1, 20 do
			if LevelCrates.coins(key) ~= a then
				deterministic = false
			end
		end
		local zones = Islands.zonesOf(island)
		local expected = math.floor(LevelCrates.BaseCoins[tier] * LevelRewards.islandMult(island) + 1e-6)
		if a ~= expected or a <= 0 or a ~= math.floor(a) then
			deterministic = false
		end
		_ = zones
	end
end
check("contenu : pieces fixes = base du palier x multiplicateur d'ile (aucun tirage)", deterministic)
check(
	"contenu : Rare Savane 150, Legendaire Savane 1000, Legendaire Antique > Savane",
	LevelCrates.coins("Rare@Savanna") == 150
		and LevelCrates.coins("Legendaire@Savanna") == 1000
		and LevelCrates.coins("Legendaire@Antique") > 1000
)
check(
	"contenu : aucune clef de hasard ni de probabilite dans le module",
	(function()
		local fs = require("@lune/fs")
		local src = fs.readFile("src/ReplicatedStorage/WildRush/LevelCrates.lua")
		return string.find(src, "math.random", 1, true) == nil
			and string.find(src, "Random.new", 1, true) == nil
			and string.find(src, "Robux", 1, true) == nil
	end)()
)

-- 2. Ouverture unique ------------------------------------------------------------------------------------------------------
do
	local data = { Coins = 100, LevelCrates = {} }
	check(
		"gain : caisse comptee par ile",
		LevelCrates.add(data, "Rare", "Jungle") == "Rare@Jungle"
			and data.LevelCrates["Rare@Jungle"] == 1
			and LevelCrates.add(data, "Rare", "Atlantis") == nil
	)
	local r = LevelCrates.open(data, "Rare@Jungle")
	check(
		"ouverture : pieces creditees, compteur consomme",
		r ~= nil
			and r.Coins == LevelCrates.coins("Rare@Jungle")
			and data.Coins == 100 + r.Coins
			and data.LevelCrates["Rare@Jungle"] == nil
	)
	local coins = data.Coins
	local again, reason = LevelCrates.open(data, "Rare@Jungle")
	check(
		"ouverture : deuxieme appel = rien (anti double ouverture)",
		again == nil and reason == "aucune_caisse" and data.Coins == coins
	)
	local spam = 0
	LevelCrates.add(data, "Amelioree", "Glacier")
	for _ = 1, 50 do
		if LevelCrates.open(data, "Amelioree@Glacier") then
			spam += 1
		end
	end
	check("ouverture : 50 demandes pour 1 caisse = 1 seul versement", spam == 1)
	check(
		"ouverture : cle inconnue ou profil absent sans effet",
		select(2, LevelCrates.open(data, "Rare@Atlantis")) == "caisse_inconnue"
			and select(2, LevelCrates.open(nil, "Rare@Jungle")) == "profil_absent"
			and data.Coins == coins + LevelCrates.coins("Amelioree@Glacier")
	)
	local capped = { Coins = Profile.MAX_COINS - 10, LevelCrates = { ["Legendaire@Savanna"] = 1 } }
	LevelCrates.open(capped, "Legendaire@Savanna")
	check(
		"ouverture : plafond de pieces respecte, caisse tout de meme consommee",
		capped.Coins == Profile.MAX_COINS and next(capped.LevelCrates) == nil
	)
end

-- 3. Claim -> caisse par ile, bout en bout --------------------------------------------------------------------------------
do
	local data = { Coins = 0 }
	LevelRewards.claim(data, "Jungle", 3)
	LevelRewards.claim(data, "Polar", 4)
	LevelRewards.claim(data, "Jungle", 3)
	check(
		"claim : caisses Rare@Jungle et Rare@Polar, une seule fois chacune",
		data.LevelCrates["Rare@Jungle"] == 1 and data.LevelCrates["Rare@Polar"] == 1
	)
	local view = LevelCrates.view(data)
	check(
		"vue : lignes rangees par ile, contenu annonce",
		#view == 2
			and view[1].Island == "Jungle"
			and view[1].Coins == LevelCrates.coins("Rare@Jungle")
			and view[2].Island == "Polar"
			and view[1].Name == "Rare"
	)
	local hist = LevelRewards.history(data)
	check(
		"historique persistant : niveaux valides avec pieces et caisse",
		#hist == 2
			and hist[1].Island == "Jungle"
			and hist[1].Level == 3
			and hist[1].Crate == "Rare"
			and hist[1].Coins > 0
	)
end

-- 4. Migration d'anciens LevelCrates (cle = palier seul, lot 4) ----------------------------------------------------------
do
	local old = Profile.sanitize({ LevelCrates = { Rare = 2, Amelioree = 1, Legendaire = 0 } })
	check(
		"migration : anciennes cles conservees par la sauvegarde",
		old.LevelCrates.Rare == 2 and old.LevelCrates.Amelioree == 1 and old.LevelCrates.Legendaire == nil
	)
	local view = LevelCrates.view(old)
	check(
		"migration : comptees sur l'ile de depart",
		#view == 2
			and view[1].Island == "Savanna"
			and view[1].Tier == "Amelioree"
			and view[1].Count == 1
			and view[2].Tier == "Rare"
			and view[2].Count == 2
	)
	LevelCrates.add(old, "Rare", "Savanna") -- une nouvelle caisse de meme ile s'ajoute a l'ancienne
	check("migration : ancienne et nouvelle cle additionnees dans la vue", LevelCrates.view(old)[2].Count == 3)
	local coins = old.Coins
	local r1 = LevelCrates.open(old, "Rare@Savanna")
	check(
		"migration : ouverture consomme d'abord la nouvelle cle",
		r1 ~= nil and old.LevelCrates["Rare@Savanna"] == nil and old.LevelCrates.Rare == 2
	)
	local r2 = LevelCrates.open(old, "Rare@Savanna")
	local r3 = LevelCrates.open(old, "Rare")
	check(
		"migration : puis l'ancienne cle (par la cle neuve ou ancienne)",
		r2 ~= nil and r3 ~= nil and old.LevelCrates.Rare == nil and old.Coins == coins + 3 * 150
	)
	check(
		"migration : plus rien a ouvrir",
		LevelCrates.open(old, "Rare@Savanna") == nil and #LevelCrates.view(old) == 1
	)
	local hostile = Profile.sanitize({
		LevelCrates = { ["Rare@Jungle"] = -4, [""] = 1, [string.rep("x", 40)] = 3, ["Rare@Polar"] = 1e30, Bad = "x" },
	})
	check(
		"assainissement : valeurs hostiles bornees, zero retire",
		hostile.LevelCrates["Rare@Jungle"] == nil
			and hostile.LevelCrates[""] == nil
			and hostile.LevelCrates["Rare@Polar"] == 100000
			and hostile.LevelCrates.Bad == nil
	)
	local many = {}
	for n = 1, 40 do
		many["Rare@I" .. n] = 1
	end
	local c = 0
	for _ in pairs(Profile.sanitize({ LevelCrates = many }).LevelCrates) do
		c += 1
	end
	check("assainissement : 24 cles au plus", c == 24)
end

-- 5. Delta de sauvegarde (SaveMerge) -------------------------------------------------------------------------------------
do
	local base = SaveMerge.baseOf({ Coins = 0, LevelCrates = { ["Rare@Jungle"] = 2 } })
	check("baseOf : copie des caisses", base.LevelCrates["Rare@Jungle"] == 2 and base.Coins == 0)
	-- le serveur a ouvert 1 caisse sur 2 ; le stocke en a encore 2 (autre ecriture) : le maximum la ressusciterait
	local m = SaveMerge.merge(
		Profile,
		{ LevelCrates = { ["Rare@Jungle"] = 1 }, _Base = base },
		{ LevelCrates = { ["Rare@Jungle"] = 2 } }
	)
	check("delta : une caisse ouverte n'est pas annulee par le stocke", m ~= nil and m.LevelCrates["Rare@Jungle"] == 1)
	local m2 = SaveMerge.merge(Profile, { LevelCrates = {}, _Base = base }, { LevelCrates = { ["Rare@Jungle"] = 2 } })
	check(
		"delta : ouverture de toutes les caisses = zero (cle retiree)",
		m2 ~= nil and m2.LevelCrates["Rare@Jungle"] == nil
	)
	-- gain concurrent d'un autre serveur (stocke 3) pendant l'ouverture ici (2 -> 1) : 3 + (1 - 2) = 2
	local m3 = SaveMerge.merge(
		Profile,
		{ LevelCrates = { ["Rare@Jungle"] = 1 }, _Base = base },
		{ LevelCrates = { ["Rare@Jungle"] = 3 } }
	)
	check("delta : gain d'un autre serveur conserve", m3 ~= nil and m3.LevelCrates["Rare@Jungle"] == 2)
	-- gain ici (+1 : niveau valide) : 2 + (3 - 2) = 3
	local m4 = SaveMerge.merge(
		Profile,
		{ LevelCrates = { ["Rare@Jungle"] = 3, ["Amelioree@Polar"] = 1 }, _Base = base },
		{ LevelCrates = { ["Rare@Jungle"] = 2 } }
	)
	check(
		"delta : gain de la session ajoute, nouvelle cle creee",
		m4 ~= nil and m4.LevelCrates["Rare@Jungle"] == 3 and m4.LevelCrates["Amelioree@Polar"] == 1
	)
	local m5 = SaveMerge.merge(Profile, { LevelCrates = {}, _Base = base }, { LevelCrates = {} })
	check("delta : plancher a zero (jamais negatif)", m5 ~= nil and next(m5.LevelCrates) == nil)
	-- sans base (profil non charge par DataService) : maximum, comme avant
	local m6 = SaveMerge.merge(Profile, { LevelCrates = { Rare = 1 } }, { LevelCrates = { Rare = 2, Amelioree = 1 } })
	check(
		"sans base : maximum par cle (comportement du lot 4)",
		m6 ~= nil and m6.LevelCrates.Rare == 2 and m6.LevelCrates.Amelioree == 1
	)
	-- base sans champ LevelCrates (ancienne forme de _Base) : maximum
	local m7 = SaveMerge.merge(
		Profile,
		{ LevelCrates = { Rare = 1 }, _Base = { Coins = 0, Revives = 0, ZooNameCredits = 0 } },
		{ LevelCrates = { Rare = 2 } }
	)
	check("base ancienne forme : maximum", m7 ~= nil and m7.LevelCrates.Rare == 2)
	-- cycle complet : session -> ouverture -> sauvegarde -> rebase -> deuxieme sauvegarde : jamais recompte ni ressuscite
	local stored = { Version = Profile.VERSION, Coins = 0, LevelCrates = { ["Rare@Jungle"] = 2 } }
	local session = Profile.sanitize(stored)
	session._Base = SaveMerge.baseOf(session)
	LevelCrates.open(session, "Rare@Jungle")
	for _ = 1, 3 do
		local snapshot = Profile.sanitize(session)
		snapshot._Base = session._Base
		local merged = SaveMerge.merge(Profile, snapshot, stored)
		stored = merged
		SaveMerge.rebase(session, snapshot, merged)
	end
	check(
		"cycle de sauvegardes : 1 caisse reste, ouverture non annulee, rien de recompte",
		session.LevelCrates["Rare@Jungle"] == 1
			and stored.LevelCrates["Rare@Jungle"] == 1
			and session._Base.LevelCrates["Rare@Jungle"] == 1
	)
	-- ouverture PENDANT l'ecriture : le snapshot garde 1, la session ouvre la derniere ensuite
	local snapshot = Profile.sanitize(session)
	snapshot._Base = session._Base
	local merged = SaveMerge.merge(Profile, snapshot, stored)
	LevelCrates.open(session, "Rare@Jungle") -- apres l'instantane, avant le rebase
	SaveMerge.rebase(session, snapshot, merged)
	check(
		"ouverture pendant l'ecriture : conservee apres rebase",
		session.LevelCrates["Rare@Jungle"] == nil and session._Base.LevelCrates["Rare@Jungle"] == 1
	)
	local snap2 = Profile.sanitize(session)
	snap2._Base = session._Base
	local merged2 = SaveMerge.merge(Profile, snap2, merged)
	check(
		"ouverture pendant l'ecriture : ecrite a la sauvegarde suivante",
		merged2 ~= nil and merged2.LevelCrates["Rare@Jungle"] == nil
	)
end

-- 6. Double message : un niveau valide annonce sa caisse une seule fois ---------------------------------------------------
do
	local fs = require("@lune/fs")
	local prog = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	check(
		"message de niveau : une seule notification par recompense versee (boucle sur `granted`)",
		select(2, string.gsub(prog, "NIVEAU %%d VALIDÉ", "")) == 1
	)
	local data = { Coins = 0 }
	local first = LevelRewards.claim(data, "Jungle", 2)
	local second = LevelRewards.claim(data, "Jungle", 2)
	check(
		"un niveau deja reclame ne regenere ni caisse ni message",
		first ~= nil and second == nil and data.LevelCrates["Amelioree@Jungle"] == 1
	)
end

-- 7. Interface pure (MapModel) -------------------------------------------------------------------------------------------
do
	check(
		"ligne de recompense de niveau : caisse annoncee",
		MapModel.rewardLine({ Level = 3, Coins = 400, Crate = "Rare" })
			== "Récompense du niveau : +400 pièces + caisse Rare (à ouvrir)"
	)
	check(
		"ligne de recompense de niveau 1 : pas de caisse",
		MapModel.rewardLine({ Level = 1, Coins = 150 }) == "Récompense du niveau : +150 pièces"
	)
	check(
		"boss final : caisse puis monture",
		MapModel.rewardLine({ Level = 5, Coins = 1500, Crate = "Légendaire", Trophy = "Lion ancestral" })
			== "Récompense du niveau : +1500 pièces + caisse Légendaire (à ouvrir) · Lion ancestral"
	)
	local crates = LevelCrates.view({ LevelCrates = { ["Rare@Jungle"] = 2, ["Amelioree@Savanna"] = 1 } })
	check(
		"bouton : total de caisses",
		MapModel.crateTotal(crates) == 3
			and MapModel.rewardsButtonText(crates) == "RÉCOMPENSES (3)"
			and MapModel.rewardsButtonText({}) == "RÉCOMPENSES"
	)
	check(
		"ligne de caisse : contenu fixe annonce",
		MapModel.crateRow(crates[2])
			== "Caisse Rare · Jungle · x2 : " .. LevelCrates.coins("Rare@Jungle") .. " pièces"
	)
	check(
		"historique : ligne",
		MapModel.historyLine({ IslandName = "Jungle", Level = 2, Coins = 250, Crate = "Amelioree" }, LevelCrates.Names)
			== "Jungle · Niveau 2 : +250 pièces + caisse Améliorée"
	)
	check(
		"resultat : succes et refus conserves en texte",
		MapModel.openResultText({ Ok = true, Tier = "Rare", Coins = 300 }, LevelCrates.Names)
				== "Caisse Rare ouverte : +300 pièces"
			and MapModel.openResultText({ Ok = false, Reason = "aucune_caisse" }) == "Plus aucune caisse de ce type."
			and MapModel.openResultText(nil) == nil
	)
	local a, b = MapModel.openingFrames("Rare"), MapModel.openingFrames("Rare")
	local same = #a == #b
	for n = 1, #a do
		same = same and a[n].t == b[n].t and a[n].angle == b[n].angle and a[n].lid == b[n].lid
	end
	check(
		"animation : deterministe, finit caisse ouverte, plus longue pour une caisse haute",
		same and a[#a].lid == 1 and #MapModel.openingFrames("Legendaire") > #MapModel.openingFrames("Amelioree")
	)
	local ordered = true
	for n = 2, #a do
		if a[n].t < a[n - 1].t then
			ordered = false
		end
	end
	check("animation : instants croissants", ordered)
end

print(string.format("levelcrates : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
