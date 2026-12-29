-- Tests Lune du catalogue de modèles de décor : noms uniques, tailles plausibles en studs, motif de nom de pièce, références des repères.
local process = require("@lune/process")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local Village = require("../src/ReplicatedStorage/Config/Village")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local byName: { [string]: any } = {}
local unique, sizesOk = true, true
for _, m in ipairs(DecorModels.Models) do
	if byName[m.name] then
		unique = false
	end
	byName[m.name] = m
	for i = 1, 3 do
		-- personnage ≈ 5 studs : aucun décor sous 0,5 stud ; rien au-delà de 120 studs (un bâtiment max 60)
		-- équipement porté (masque, bâton…) : pièces fines, au moins 0,05 stud
		if not (m.size[i] >= (if m.group == "equip" then 0.05 else 0.5) and m.size[i] <= 120) then
			sizesOk = false
		end
	end
end
check("noms de modèles uniques", unique)
check("tailles en studs plausibles (0,5 à 120 ; équipement dès 0,05)", sizesOk)
check("limite de 40 pièces par modèle", DecorModels.MaxParts == 40)
check("motif Nom__RRGGBB accepte Snow_Roof__EEF2F6", string.match("Snow_Roof__EEF2F6", DecorModels.PartNamePattern) ~= nil)
check("motif Nom__RRGGBB refuse un nom sans couleur", string.match("Snow_Roof", DecorModels.PartNamePattern) == nil)
check("motif Nom__RRGGBB refuse une couleur invalide", string.match("Wall__GG0000", DecorModels.PartNamePattern) == nil)

-- Les bâtiments du village référencent des modèles du catalogue, et leur boîte placeholder correspond à la taille cible.
-- Exception documentée : le salon Station VIP (`lounge = true`) est un bâtiment creux construit en procédural, sans modèle plein.
for _, b in ipairs(Village.buildings) do
	local m = if b.model then byName[b.model] else nil
	check(b.id .. " : modèle " .. tostring(b.model) .. " au catalogue (ou salon creux sans modèle)", m ~= nil or (b.model == nil and b.lounge == true))
	if m then
		check(b.id .. " : taille du placeholder = taille du modèle", m.size[1] == b.size[1] and m.size[2] == b.size[2] and m.size[3] == b.size[3])
	end
end
check("gare de la télécabine au catalogue", byName.Gondola_StationBottom ~= nil)
check("empreinte du village inchangée par le catalogue", #VillageKit.validate(Village, nil) == 0)

print(("decor : %d modèles, %d OK, %d échec(s)"):format(#DecorModels.Models, passed, failed))
if failed > 0 then
	process.exit(1)
end
