--!strict
-- Validation statique de Config/Missions : renvoie la liste des défauts (vide = valide).
-- Réutilisable par le futur service Missions au démarrage serveur (même module, aucune règle dupliquée).

local Missions = require("../../src/ReplicatedStorage/Config/Missions")
local Economy = require("../../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../../src/ReplicatedStorage/Config/Rewards")
local Progression = require("../../src/ReplicatedStorage/Config/Progression")

local Validate = {}

local KINDS = { daily = true, weekly = true, career = true, sponsor = true }
local SLOTS = { easy = true, medium = true, hard = true }

local function tierExists(id: string): boolean
	for _, t in Progression.Reputation.tiers do
		if t.id == id then
			return true
		end
	end
	return false
end

function Validate.all(): { string }
	local errs: { string } = {}
	local function err(id: string, msg: string)
		table.insert(errs, id .. ": " .. msg)
	end

	local all: { any } = {}
	for _, list in { Missions.Daily, Missions.Weekly, Missions.Career, Missions.Sponsor } do
		for _, m in list do
			table.insert(all, m)
		end
	end

	local raceAvgPerMin = Rewards.average("race") / Rewards.Model.race.cycleMinutes
	local seen: { [string]: boolean } = {}
	local byId: { [string]: any } = {}
	for _, m in all do
		byId[m.id] = m
	end

	for _, m in all do
		local id: string = m.id
		if type(id) ~= "string" or not string.match(id, "^[a-z0-9_%.]+$") then
			err(tostring(id), "identifiant invalide")
			continue
		end
		if seen[id] then
			err(id, "identifiant dupliqué")
		end
		seen[id] = true
		if not KINDS[m.kind] then
			err(id, "kind inconnu")
			continue
		end
		if string.sub(id, 1, #m.kind + 1) ~= m.kind .. "." then
			err(id, "l'identifiant doit commencer par le kind")
		end
		if type(m.titleKey) ~= "string" then
			err(id, "titleKey manquant")
		end
		if m.kind == "daily" and not SLOTS[m.slot] then
			err(id, "slot quotidien invalide")
		end
		if m.kind == "sponsor" and not Missions.Sponsors[m.sponsor] then
			err(id, "sponsor inconnu")
		end
		if type(m.steps) ~= "table" or #m.steps == 0 then
			err(id, "aucune étape")
			continue
		end
		local stepIds: { [string]: boolean } = {}
		for _, step in m.steps do
			if stepIds[step.id] then
				err(id, "étape dupliquée " .. tostring(step.id))
			end
			stepIds[step.id] = true
			local ev = Missions.Events[step.event]
			if not ev then
				err(id, "événement inconnu " .. tostring(step.event))
			elseif step.mode == "sum" and not ev.sumField then
				err(id, "mode sum impossible pour " .. step.event)
			end
			if type(step.target) ~= "number" or step.target < 1 or step.target ~= math.floor(step.target) then
				err(id, "target invalide")
			end
			for key, value in step.conditions or {} do
				local expected = Missions.ConditionKeys[key]
				if not expected then
					err(id, "condition inconnue " .. tostring(key))
				elseif type(value) ~= expected then
					err(id, "type de condition invalide " .. key)
				end
			end
		end
		-- récompenses : budget par type
		local r = m.reward
		local budget = Rewards.MissionBudget[m.kind]
		local coins = r.coins or 0
		if coins < budget.min or coins > budget.max then
			err(id, string.format("pièces %d hors budget %d-%d", coins, budget.min, budget.max))
		end
		if (r.xp or 0) > budget.xpMax then
			err(id, "xp au-dessus du budget")
		end
		if (r.tokens or 0) > budget.tokensMax then
			err(id, "jetons au-dessus du budget")
		end
		for _, field in { "coins", "xp", "tokens", "reputation" } do
			local v = r[field]
			if v ~= nil and (type(v) ~= "number" or v < 0 or v ~= math.floor(v)) then
				err(id, "récompense invalide " .. field)
			end
		end
		-- rentabilité : pas plus de pièces par minute estimée qu'une course moyenne
		if type(m.estimatedMinutes) ~= "number" or m.estimatedMinutes <= 0 then
			err(id, "estimatedMinutes manquant")
		elseif
			coins / m.estimatedMinutes > raceAvgPerMin * Rewards.MissionMaxCoinsPerMinuteFactor
			and m.kind ~= "career"
		then
			err(
				id,
				string.format("%.1f pièces/min dépasse la course (%.1f)", coins / m.estimatedMinutes, raceAvgPerMin)
			)
		end
		-- accès
		local req = m.requires
		if req then
			if req.license and not Progression.Licenses[req.license] then
				err(id, "licence inconnue")
			end
			if req.reputationTier and not tierExists(req.reputationTier) then
				err(id, "palier de réputation inconnu")
			end
			if req.missionDone and not byId[req.missionDone] then
				err(id, "missionDone introuvable")
			end
		end
	end

	-- créneaux quotidiens : chaque créneau a au moins 2 missions pour varier
	for _, slot in Economy.DailyMissionSlots do
		local n = 0
		for _, m in Missions.Daily do
			if m.slot == slot then
				n += 1
			end
		end
		if n < 2 then
			table.insert(errs, "slot " .. slot .. ": moins de 2 missions")
		end
	end
	if #Missions.Weekly < Economy.WeeklyMissionCount * 2 then
		table.insert(errs, "pas assez de missions hebdomadaires pour varier")
	end
	return errs
end

return Validate
