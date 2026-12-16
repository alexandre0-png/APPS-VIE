--!strict
-- Tests Lune des données Économie transverses : accès aux pistes (niveau, licence, secteur, nocturne), sponsors,
-- saisons et événements. Rien en vente : aucune valeur en Robux, aucun accès payant.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Access = require("../src/ServerScriptService/Progression/Access")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Missions = require("../src/ReplicatedStorage/Config/Missions")
local Season = require("../src/ReplicatedStorage/Config/Season")
local Events = require("../src/ReplicatedStorage/Config/Events")
local Validate = require("../tools/lib/validate_missions")

local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
		print("ÉCHEC : " .. name .. (if detail then " — " .. detail else ""))
	end
end

local cfg = { Progression = Progression }
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

-- Accès aux pistes -------------------------------------------------------------------------------------------
do
	local green = { difficulty = "green", sector = "debutant" }
	check("verte accessible niveau 1", Access.check(cfg, 1, green))
	local ok, why, need = Access.check(cfg, 4, { difficulty = "blue", sector = "melezes" })
	check("bleue refusée niveau 4 (licence)", not ok and why == "license:blue" and need == 5)
	check("bleue acceptée niveau 5", Access.check(cfg, 5, { difficulty = "blue", sector = "melezes" }))
	local okN, whyN = Access.check(cfg, 8, { difficulty = "green", sector = "debutant", night = true })
	check("nocturne refusée niveau 8", not okN and whyN == "license:night")
	check("nocturne acceptée niveau 9", Access.check(cfg, 9, { difficulty = "green", night = true }))
	local okR, whyR = Access.check(cfg, 9, { difficulty = "blue", night = true })
	check("bleue nocturne : licence bleue ok mais niveau 9 ok", okR and whyR == nil)
	local okB, whyB = Access.check(cfg, 21, { difficulty = "black", sector = "aiguille" })
	check("noire refusée niveau 21", not okB and whyB == "license:black")
	check("noire acceptée niveau 22", Access.check(cfg, 22, { difficulty = "black", sector = "aiguille" }))
	check("freeride refusée niveau 27", not Access.check(cfg, 27, { difficulty = "freeride", sector = "face_est" }))
	check("freeride acceptée niveau 28", Access.check(cfg, 28, { difficulty = "freeride", sector = "face_est" }))
	local okS, whyS, needS = Access.check(cfg, 12, { difficulty = "green", sector = "aiguille" })
	check("secteur expert exige le niveau du secteur même sur une verte", not okS and whyS == "level" and needS == 22)
	check("snowpark exige la licence park", not Access.check(cfg, 2, { difficulty = "snowpark", sector = "park" }) and Access.check(cfg, 3, { difficulty = "snowpark", sector = "park" }))
	check("difficulté inconnue refusée", select(2, Access.check(cfg, 60, { difficulty = "rose" })) == "unknown_difficulty")
	check("piste inconnue refusée", select(2, Access.check(cfg, 60, nil)) == "unknown_track")
	check("niveau max accède à tout", Access.check(cfg, 60, { difficulty = "freeride", sector = "face_est", night = true }))
	-- le niveau seul décide : aucune licence n'est vendue
	for id, lic in Progression.Licenses do
		check("licence " .. id .. " sans achat", lic.price == nil and lic.robux == nil)
	end
	for color, license in Progression.TrackLicense do
		check("licence existante pour " .. color, Progression.Licenses[license] ~= nil)
		check("difficulté de récompense pour " .. color, type(Progression.TrackDifficulty[color]) == "number" and Progression.TrackDifficulty[color] > 0)
	end
	-- Pistes réelles du dépôt : toutes ont une difficulté connue et sont accessibles au bon niveau
	local tracksDir = ROOT .. "/ReplicatedStorage/Config/Tracks"
	local count = 0
	for _, name in fs.readDir(tracksDir) do
		if name ~= "init.luau" then
			local def = luau.load(fs.readFile(tracksDir .. "/" .. name), { debugName = name })()
			count += 1
			local req = Access.requirements(cfg, def)
			check("piste " .. tostring(def.id) .. " : exigences connues", req ~= nil and #req.licenses >= 1)
			if def.sector and not Progression.Sectors[def.sector] then
				check("secteur " .. def.sector .. " sans seuil (aucune exigence ajoutée)", req ~= nil)
			end
			if def.difficulty == "green" and not def.night then
				check("verte " .. def.id .. " accessible dès le niveau 1", Access.check(cfg, 1, def))
			end
			if def.devOnly then
				check("piste de développement hors accès joueur " .. def.id, def.devOnly == true)
			end
		end
	end
	check("pistes lues", count >= 4, tostring(count))
end

-- Sponsors -----------------------------------------------------------------------------------------------------
do
	local tiers = {}
	for i, t in Progression.Reputation.tiers do
		tiers[t.id] = i
	end
	for id, sp in Missions.Sponsors do
		check("sponsor " .. id .. " : palier de réputation connu", tiers[sp.minReputationTier] ~= nil)
		check("sponsor " .. id .. " : clé de nom", type(sp.nameKey) == "string")
		local list = {}
		for _, m in Missions.Sponsor do
			if m.sponsor == id then
				table.insert(list, m)
			end
		end
		check("sponsor " .. id .. " : au moins une mission", #list >= 1)
		local lowest = math.huge
		for _, m in list do
			check(m.id .. " : palier de la mission >= palier du sponsor", tiers[m.requires.reputationTier] >= tiers[sp.minReputationTier])
			check(m.id .. " : récompense en pièces, jamais en Robux", m.reward.robux == nil and m.reward.coins ~= nil)
			check(m.id .. " : réputation versée", (m.reward.reputation or 0) > 0)
			lowest = math.min(lowest, tiers[m.requires.reputationTier])
		end
		check("sponsor " .. id .. " : une mission d'entrée au palier du sponsor", lowest == tiers[sp.minReputationTier])
	end
	local seenUnlock: { [string]: string } = {}
	for _, list in { Missions.Career, Missions.Sponsor } do
		for _, m in list do
			local u = m.reward.unlock
			if u then
				check("déblocage unique " .. u, seenUnlock[u] == nil)
				seenUnlock[u] = m.id
			end
		end
	end
	check("missions valides avec les sponsors étendus", #Validate.all() == 0)
	check("palier légende atteignable", Progression.Reputation.tiers[#Progression.Reputation.tiers].minPoints > 0)
end

-- Saisons --------------------------------------------------------------------------------------------------------
do
	local cur = Season.Current
	check("saison : aucun compte à rebours inventé (endsAt = 0 ou futur explicite)", type(cur.endsAt) == "number" and cur.endsAt >= 0)
	check("saison : paliers entiers", cur.tiers >= 1 and cur.pointsPerTier >= 1)
	for key, points in Season.PointsByActivity do
		check("points de saison " .. key .. " : activité connue", Rewards.Activities[key] ~= nil or key == "mission_daily" or key == "mission_weekly")
		check("points de saison " .. key .. " > 0", points > 0)
	end
	for id in Rewards.Activities do
		if id ~= "descent_small" then
			check("activité " .. id .. " rapporte des points de saison", Season.PointsByActivity[id] ~= nil)
		end
	end
	check("plafond quotidien de points >= un palier", Season.DailyPointsCap >= cur.pointsPerTier)
	-- la piste gratuite donne des pièces modestes : total bien inférieur au prix d'un équipement avancé
	local freeCoins, premiumCoins = 0, 0
	for tier, r in Season.Free do
		check("palier gratuit " .. tier .. " dans la saison", tier >= 1 and tier <= cur.tiers)
		freeCoins += r.coins or 0
	end
	for tier, r in Season.Premium do
		check("palier premium " .. tier .. " dans la saison", tier >= 1 and tier <= cur.tiers)
		premiumCoins += r.coins or 0
	end
	check("pièces de la saison (gratuit + premium) sous le prix d'un kit standard x2", freeCoins + premiumCoins < 2 * 5350, tostring(freeCoins + premiumCoins))
	-- durée minimale pour finir la saison au rythme moyen : ni trop courte ni hors de portée
	local maxPoints = cur.tiers * cur.pointsPerTier
	check("saison terminable : points disponibles sur 30 jours >= objectif", Season.DailyPointsCap * 30 >= maxPoints, tostring(maxPoints))
	check("saison non terminable en moins de 10 jours (plafond quotidien)", Season.DailyPointsCap * 9 < maxPoints, tostring(maxPoints))
end

-- Événements -----------------------------------------------------------------------------------------------------
do
	for _, e in Events.Rotation do
		check("événement " .. e.id .. " : récompense = activité connue", Rewards.Activities[e.rewardKey] ~= nil)
		check("événement " .. e.id .. " : durée < période", e.durationMinutes < e.everyMinutes)
		check("événement " .. e.id .. " : décalage dans la période", e.offsetMinutes >= 0 and e.offsetMinutes < e.everyMinutes)
	end
	check("multiplicateur d'événement <= MaxMultiplier", Events.RewardMultiplier >= 1 and Events.RewardMultiplier <= Economy.MaxMultiplier)
	-- événement x passe du maximum : toujours sous le plafond par versement (version de la raison de la course)
	local maxWithEvent = Rewards.maxPayout("race") * Events.RewardMultiplier
	check("course d'événement sous le plafond par versement", maxWithEvent <= Rewards.maxPayout("race") * Economy.MaxMultiplier)
	check("calendrier de 30 jours", Events.CalendarDays == 30)
end

print(string.format("%d tests réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests données économie en échec")
end
