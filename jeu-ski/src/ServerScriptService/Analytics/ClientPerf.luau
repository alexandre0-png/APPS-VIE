-- ClientPerf : rapports de performance des clients, regroupés par tactile (oui / non) × qualité (1..4). Logique pure (testée sous Lune).
-- Aucun joueur n'est mémorisé : seulement des fenêtres glissantes de mesures par groupe, de taille bornée (8 groupes × CAPACITY valeurs).
local PerfStats = require(script.Parent.PerfStats)

local ClientPerf = {}
ClientPerf.__index = ClientPerf
ClientPerf.CAPACITY = 200

function ClientPerf.new()
	return setmetatable({ groups = {} }, ClientPerf)
end

function ClientPerf.key(touch: boolean, quality: number): string
	return (if touch then "tactile" else "pc") .. " q" .. quality
end

-- Valeurs déjà bornées par la définition de la remote (Remotes/Definitions).
function ClientPerf:push(fps: number, p10: number, memoryMb: number, quality: number, decorCap: number, touch: boolean)
	local key = ClientPerf.key(touch, quality)
	local g = self.groups[key]
	if not g then
		g = {
			fps = PerfStats.new(ClientPerf.CAPACITY),
			p10 = PerfStats.new(ClientPerf.CAPACITY),
			memory = PerfStats.new(ClientPerf.CAPACITY),
			decor = PerfStats.new(ClientPerf.CAPACITY),
		}
		self.groups[key] = g
	end
	g.fps:push(fps)
	g.p10:push(p10)
	g.memory:push(memoryMb)
	g.decor:push(decorCap)
end

-- [groupe] = { n, fps (médiane des moyennes), p10 (médiane des p10), worst (p10 des p10), memory (médiane, Mo), decor (médiane de la limite) }
function ClientPerf:summary()
	local out = {}
	for key, g in self.groups do
		local p10 = g.p10:summary()
		out[key] = { n = p10.n, fps = g.fps:percentile(50), p10 = p10.p50, worst = p10.p10, memory = g.memory:percentile(50), decor = g.decor:percentile(50) }
	end
	return out
end

-- Une ligne lisible, groupes triés ; nil si aucun rapport.
function ClientPerf.format(summary): string?
	local keys = {}
	for key in summary do
		table.insert(keys, key)
	end
	if #keys == 0 then
		return nil
	end
	table.sort(keys)
	local parts = {}
	for _, key in keys do
		local s = summary[key]
		table.insert(parts, string.format("%s : fps %d, p10 %d (pire %d), %d Mo, décor %d (n=%d)", key, s.fps, s.p10, s.worst, s.memory, s.decor, s.n))
	end
	return "[Perf] clients | " .. table.concat(parts, " | ")
end

return ClientPerf
