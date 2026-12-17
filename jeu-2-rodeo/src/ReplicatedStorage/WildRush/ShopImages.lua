-- ShopImages : images de vente (512x512, rendu Blender, tools/blender/v9_vente_*.py) par cle du catalogue.
-- Assets de type Image televerses et approuves (publication/images/produits/ids_produits.json, verifie par tests/imagesvente.luau).
-- Donnees seulement : elles ne sont PAS associees aux produits Roblox ici (icone de produit = decision a part).
local ShopImages = {}

ShopImages.Ids = {
	VIP = 107055826210026,
	DoubleXP = 127032188576197,
	DoubleZoo = 71194671433258,
	MountSlot = 91916992272735,
	CustomPack = 124089092300436,
	DailyBonus = 118210555513033,
	SeasonPremium = 112279037777552,
	CoinsStarter = 86997511713944,
	CoinsExplorer = 121490387100399,
	Coins500 = 120828069261652,
	Coins2500 = 130433914554336,
	Coins10000 = 109496670184894,
	Coins30000 = 103480458078355,
	ZooPack = 82630210162275,
	Revive = 103000938685898,
	SkinGold = 116442585601995,
	SkinNeon = 87947450402078,
	SkinCrystal = 111376394607521,
	MythicAnimal = 99302619849239,
	SkinPack3 = 105279792514761,
	BossClassique = 136622333679964,
	BossRare = 88532868649088,
	BossEpique = 84762058473135,
	BossLegendaire = 78126792699316,
	ZooRename = 137263894180093,
	MissionMule = 132644099298037,
	FirstRodeoPack = 75980589546249,
}

-- Adresse utilisable par une ImageLabel, ou nil si la cle n'a pas d'image.
function ShopImages.get(key)
	local id = ShopImages.Ids[key]
	if type(id) ~= "number" then
		return nil
	end
	return "rbxassetid://" .. id
end

return ShopImages
