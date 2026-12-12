--!strict
-- Service Progression (logique pure, serveur). Aucune dépendance Roblox : la config est injectée,
-- le stockage appartient à PlayerData (ce module ne lit ni n'écrit le DataStore).
-- Enregistrement géré : { xp, level, reputation, mastery = { [discipline] = { xp, level } }, rewarded = { [id] = true } }
-- Toute mutation vient du serveur ; aucun montant ne vient d'un Remote.

export type Mastery = { xp: number, level: number }
export type Record = {
	xp: number,
	level: number,
	reputation: number,
	mastery: { [string]: Mastery },
	rewardedMilestones: { [string]: boolean },
}
export type Events = {
	levelsGained: { number },
	ranksReached: { string },
	tierReached: string?,
	masteryMilestones: { { discipline: string, level: number, coins: number, unlock: string } },
}

local Service = {}
Service.__index = Service

-- cfg = { Progression = require(Config/Progression), Rewards = require(Config/Rewards) }
function Service.new(cfg: any)
	return setmetatable({ cfg = cfg }, Service)
end

function Service.newRecord(self: any): Record
	local mastery: { [string]: Mastery } = {}
	for _, d in self.cfg.Progression.Mastery.disciplines do
		mastery[d] = { xp = 0, level = 1 }
	end
	return { xp = 0, level = 1, reputation = 0, mastery = mastery, rewardedMilestones = {} }
end

local function emptyEvents(): Events
	return { levelsGained = {}, ranksReached = {}, tierReached = nil, masteryMilestones = {} }
end

-- Ajoute de l'XP (>= 0, entier) et renvoie les niveaux/rangs franchis.
function Service.addXp(self: any, rec: Record, amount: number, events: Events?): Events
	local ev = events or emptyEvents()
	local P = self.cfg.Progression
	if amount ~= amount or amount <= 0 or amount == math.huge then
		return ev
	end
	rec.xp += math.floor(amount)
	local newLevel = P.levelFromXp(rec.xp)
	while rec.level < newLevel do
		local oldRank = P.rankForLevel(rec.level)
		rec.level += 1
		table.insert(ev.levelsGained, rec.level)
		local rank = P.rankForLevel(rec.level)
		if rank ~= oldRank then
			table.insert(ev.ranksReached, rank)
		end
	end
	return ev
end

function Service.addReputation(self: any, rec: Record, amount: number, events: Events?): Events
	local ev = events or emptyEvents()
	local P = self.cfg.Progression
	if amount ~= amount or amount <= 0 or amount == math.huge then
		return ev
	end
	local before = P.reputationTier(rec.reputation)
	rec.reputation += math.floor(amount)
	local after = P.reputationTier(rec.reputation)
	if after ~= before then
		ev.tierReached = after
	end
	return ev
end

-- XP de maîtrise = XP gagnée × ratio. Les jalons de pièces ne sont versés qu'une fois par discipline et niveau.
function Service.addMasteryXp(self: any, rec: Record, discipline: string, xpEarned: number, events: Events?): Events
	local ev = events or emptyEvents()
	local M = self.cfg.Progression.Mastery
	local m = rec.mastery[discipline]
	if not m or xpEarned <= 0 then
		return ev
	end
	m.xp += math.floor(xpEarned * M.xpRatio)
	while m.level < M.maxLevel do
		local need = self.cfg.Progression.masteryToNext(m.level)
		-- XP de maîtrise cumulée requise pour atteindre le niveau suivant
		local total = 0
		for l = 1, m.level do
			total += self.cfg.Progression.masteryToNext(l)
		end
		if m.xp < total or need == math.huge then
			break
		end
		m.level += 1
		local ms = M.milestones[m.level]
		local key = discipline .. ":" .. m.level
		if ms and not rec.rewardedMilestones[key] then
			rec.rewardedMilestones[key] = true
			table.insert(ev.masteryMilestones, {
				discipline = discipline,
				level = m.level,
				coins = self.cfg.Rewards.MasteryMilestoneCoins[m.level] or 0,
				unlock = ms.unlock,
			})
		end
	end
	return ev
end

-- Enregistre le résultat d'une activité déjà validée par le serveur :
-- `granted` = ce qu'Economy.grant a réellement versé (après anti-farm et plafonds), jamais une valeur du client.
function Service.applyActivityResult(
	self: any,
	rec: Record,
	discipline: string,
	granted: { xp: number?, reputation: number? }
): Events
	local ev = emptyEvents()
	self:addXp(rec, granted.xp or 0, ev)
	self:addReputation(rec, granted.reputation or 0, ev)
	self:addMasteryXp(rec, discipline, granted.xp or 0, ev)
	return ev
end

-- Niveaux et rangs franchis entre deux totaux d'XP (le total d'XP vit dans le wallet d'Economy).
function Service.levelEvents(self: any, oldXp: number, newXp: number): Events
	local P = self.cfg.Progression
	local ev = emptyEvents()
	local before = P.levelFromXp(oldXp)
	local after = P.levelFromXp(newXp)
	for l = before + 1, after do
		table.insert(ev.levelsGained, l)
		if P.rankForLevel(l) ~= P.rankForLevel(l - 1) then
			table.insert(ev.ranksReached, P.rankForLevel(l))
		end
	end
	return ev
end

function Service.licenses(self: any, rec: Record): { string }
	local list = {}
	for id in self.cfg.Progression.Licenses do
		if self.cfg.Progression.licenseUnlocked(id, rec.level) then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

function Service.canAccess(self: any, rec: Record, licenseId: string): boolean
	return self.cfg.Progression.licenseUnlocked(licenseId, rec.level)
end

function Service.rank(self: any, rec: Record): string
	return self.cfg.Progression.rankForLevel(rec.level)
end

return Service
