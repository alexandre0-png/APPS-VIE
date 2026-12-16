-- Activity : exclusion mutuelle des activités de compétition d'un joueur (course, bataille, concours de freestyle).
-- Logique pure. Un joueur ne peut être que dans UNE activité à la fois : sinon une téléportation légitime d'une activité
-- (placement de bataille, départ de course) déplacerait gratuitement la référence anti-triche d'une autre.

local Activity = {}
Activity.__index = Activity

function Activity.new()
	return setmetatable({ byKey = {} }, Activity)
end

-- Retour : true, ou false + activité en cours. Réclamer deux fois la même activité est un succès (idempotent).
function Activity:claim(key: string, kind: string)
	local cur = self.byKey[key]
	if cur and cur ~= kind then
		return false, cur
	end
	self.byKey[key] = kind
	return true
end

function Activity:release(key: string, kind: string)
	if self.byKey[key] == kind then
		self.byKey[key] = nil
	end
end

function Activity:current(key: string): string?
	return self.byKey[key]
end

return Activity
