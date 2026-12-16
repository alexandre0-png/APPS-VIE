-- Shared/UI/SoundModel : résolution des sons d'interface depuis Config/Sounds (identifiants uniquement via cette config). Pur.
-- Un son absent, d'identifiant 0 ou invalide est ignoré sans erreur ; les survols sont coupés par « réduire les effets ».

local SoundModel = {}

-- Sons d'interface autorisés et règles : quiet = coupé quand « réduire les effets » est actif.
SoundModel.Names = {
	ui_click = { quiet = false },
	ui_hover = { quiet = true },
	ui_open = { quiet = false },
	ui_close = { quiet = false },
	ui_erreur = { quiet = false },
	toast = { quiet = true },
	piece = { quiet = false },
	niveau = { quiet = false },
	embarquement = { quiet = false },
	cloche = { quiet = false },
}

-- Retourne { assetId = "rbxassetid://…", volume = 0..1 } ou nil si le son ne doit pas être joué.
function SoundModel.resolve(sounds: any, name: string, reduceEffects: boolean)
	local rule = SoundModel.Names[name]
	if not rule or type(sounds) ~= "table" then
		return nil
	end
	if reduceEffects and rule.quiet then
		return nil
	end
	local entry = sounds[name]
	if type(entry) ~= "table" or type(entry.id) ~= "number" or entry.id ~= entry.id or entry.id <= 0 or entry.id % 1 ~= 0 then
		return nil
	end
	local volume = if type(entry.vol) == "number" and entry.vol == entry.vol then math.clamp(entry.vol, 0, 1) else 0.6
	return { assetId = "rbxassetid://" .. string.format("%d", entry.id), volume = volume, loop = false }
end

return SoundModel
