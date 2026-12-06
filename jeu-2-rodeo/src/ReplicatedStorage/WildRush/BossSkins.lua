-- BossSkins : skins du Lion ancestral (logique pure). Prix en R$ = spec ; deblocage gratuit = DEFAUT.
-- 5 skins : 4 prix de la spec + le mythique (399 R$, DEFAUT de la gestion). Le mythique est cree sur Roblox (id 3740741896, non en vente).
local BossSkins = {}

BossSkins.List = {
	{ Id = "classique", Name = "Lion ancestral classique", Price = 99, WinsToUnlock = 1 }, -- DEFAUT deblocage
	{ Id = "rare", Name = "Lion ancestral rare", Price = 199, WinsToUnlock = 3 }, -- DEFAUT
	{ Id = "epique", Name = "Lion ancestral épique", Price = 299, WinsToUnlock = 5 }, -- DEFAUT
	{ Id = "legendaire", Name = "Lion ancestral légendaire", Price = 499, WinsToUnlock = 10 }, -- DEFAUT
	{ Id = "mythique", Name = "Lion ancestral mythique", Price = 399, WinsToUnlock = 15 }, -- 5e skin : prix DEFAUT (aligne sur l'animal mythique), créé sur Roblox (produit développeur 3740741896, non en vente)
}

-- Skins debloques gratuitement par les victoires contre le boss.
function BossSkins.unlocked(wins: number): { string }
	local out = {}
	for _, s in ipairs(BossSkins.List) do
		if (tonumber(wins) or 0) >= s.WinsToUnlock then
			table.insert(out, s.Id)
		end
	end
	return out
end

function BossSkins.find(id: string)
	for _, s in ipairs(BossSkins.List) do
		if s.Id == id then
			return s
		end
	end
	return nil
end

return BossSkins
