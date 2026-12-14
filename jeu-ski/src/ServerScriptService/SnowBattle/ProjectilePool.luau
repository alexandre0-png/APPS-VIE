-- ProjectilePool : réserve de projectiles préallouée et réutilisée (aucune création en cours de match). Logique pure.
-- Le service Roblox associe chaque `slot.id` à une Part poolée (ou, mieux, laisse les clients simuler la trajectoire
-- à partir de l'événement de tir : aucune réplication par frame). Le pool borne le nombre total et par joueur.

local Pool = {}
Pool.__index = Pool

Pool.Errors = { Exhausted = "pool_exhausted", OwnerCap = "owner_cap" }

function Pool.new(size: number, maxPerOwner: number)
	local self = setmetatable({
		size = size,
		maxPerOwner = maxPerOwner,
		slots = {},
		free = {},
		perOwner = {},
		active = 0,
		stats = { acquired = 0, released = 0, rejected = 0, peak = 0 },
	}, Pool)
	for i = 1, size do
		self.slots[i] = { id = i, active = false }
		self.free[i] = size - i + 1 -- pile : le slot 1 sort en premier
	end
	return self
end

-- Retour : slot ou nil, erreur.
function Pool:acquire(owner: string)
	if (self.perOwner[owner] or 0) >= self.maxPerOwner then
		self.stats.rejected += 1
		return nil, Pool.Errors.OwnerCap
	end
	local id = table.remove(self.free)
	if not id then
		self.stats.rejected += 1
		return nil, Pool.Errors.Exhausted
	end
	local slot = self.slots[id]
	slot.active = true
	slot.owner = owner
	slot.age = 0
	slot.travelled = 0
	self.perOwner[owner] = (self.perOwner[owner] or 0) + 1
	self.active += 1
	self.stats.acquired += 1
	if self.active > self.stats.peak then
		self.stats.peak = self.active
	end
	return slot
end

-- Idempotent : libérer deux fois le même slot est sans effet (pas de double insertion dans la pile).
function Pool:release(slot)
	if not slot or not slot.active then
		return false
	end
	slot.active = false
	local owner = slot.owner
	slot.owner = nil
	slot.pos, slot.vel, slot.origin = nil, nil, nil
	self.perOwner[owner] -= 1
	if self.perOwner[owner] <= 0 then
		self.perOwner[owner] = nil
	end
	self.active -= 1
	table.insert(self.free, slot.id)
	self.stats.released += 1
	return true
end

function Pool:releaseAllOf(owner: string): number
	local n = 0
	for _, slot in self.slots do
		if slot.active and slot.owner == owner then
			self:release(slot)
			n += 1
		end
	end
	return n
end

function Pool:releaseAll()
	for _, slot in self.slots do
		self:release(slot)
	end
end

function Pool:ownerCount(owner: string): number
	return self.perOwner[owner] or 0
end

function Pool:freeCount(): number
	return #self.free
end

return Pool
