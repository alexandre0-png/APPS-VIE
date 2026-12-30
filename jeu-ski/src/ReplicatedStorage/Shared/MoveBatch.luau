--!strict
-- MoveBatch : regroupe les déplacements d'une image dans un seul WorldRoot:BulkMoveTo (un appel moteur au lieu d'une écriture de CFrame par
-- pièce). Pièces ANCRÉES seulement. `push` pendant l'image, `flush` une fois à la fin ; les tables sont réutilisées, aucune allocation par image.
local MoveBatch = {}
MoveBatch.__index = MoveBatch

export type Batch = { push: (Batch, BasePart, CFrame) -> (), flush: (Batch, any) -> number }

function MoveBatch.new(): Batch
	return setmetatable({ parts = {}, cframes = {} }, MoveBatch) :: any
end

function MoveBatch.push(self: any, part: BasePart, cf: CFrame)
	local n = #self.parts + 1
	self.parts[n] = part
	self.cframes[n] = cf
end

-- `world` : Workspace. Retourne le nombre de pièces déplacées.
function MoveBatch.flush(self: any, world: any): number
	local n = #self.parts
	if n > 0 then
		world:BulkMoveTo(self.parts, self.cframes, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(self.parts)
		table.clear(self.cframes)
	end
	return n
end

return MoveBatch
