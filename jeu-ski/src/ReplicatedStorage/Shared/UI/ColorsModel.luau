-- Shared/UI/ColorsModel : modèle pur du sélecteur de couleurs personnalisées (écran Tenues). Aucune Instance : la configuration
-- (Config/Colors : Palette, Slots, None) est injectée. Valide les réponses serveur (ColorsState, SetColor) en ignorant tout ce
-- qui est inconnu ou mal typé, et prépare les lignes de pastilles. Le serveur reste l'autorité : aucune mise à jour optimiste.
-- Tests : tests/ui_colors.luau.

local ColorsModel = {}

ColorsModel.MaxIdLen = 16

-- Clés serveur d'erreur acceptées (Locale « shop.err.* ») ; toute autre erreur donne le message générique.
local ERRORS = {
	no_pass = "shop.err.no_pass",
	bad_color = "shop.err.bad_color",
	bad_slot = "shop.err.bad_slot",
}
local GENERIC_ERROR = "ui.common.error.body"

-- Le sélecteur n'existe que si Config/UI.Colors.Enabled vaut exactement true.
function ColorsModel.isEnabled(uiColors: any): boolean
	return type(uiColors) == "table" and uiColors.Enabled == true
end

local function validRgb(rgb: any): { number }?
	if type(rgb) ~= "table" then
		return nil
	end
	local out = {}
	for i = 1, 3 do
		local v = rgb[i]
		if type(v) ~= "number" or v ~= v or v < 0 or v > 255 then
			return nil
		end
		out[i] = math.floor(v)
	end
	return out
end

-- Palette valide : entrées { id, nameKey, rgb } complètes, identifiants uniques (une entrée malformée est écartée).
function ColorsModel.palette(cfg: any): { { id: string, nameKey: string, rgb: { number } } }
	local out = {}
	if type(cfg) ~= "table" or type(cfg.Palette) ~= "table" then
		return out
	end
	local seen = {}
	for _, entry in cfg.Palette do
		if type(entry) == "table" then
			local id, nameKey, rgb = entry.id, entry.nameKey, validRgb(entry.rgb)
			if type(id) == "string" and #id > 0 and #id <= ColorsModel.MaxIdLen and type(nameKey) == "string" and rgb and not seen[id] and id ~= cfg.None then
				seen[id] = true
				table.insert(out, { id = id, nameKey = nameKey, rgb = rgb })
			end
		end
	end
	return out
end

function ColorsModel.slots(cfg: any): { string }
	local out = {}
	if type(cfg) == "table" and type(cfg.Slots) == "table" then
		for _, slot in cfg.Slots do
			if type(slot) == "string" and #slot > 0 then
				table.insert(out, slot)
			end
		end
	end
	return out
end

-- { [emplacement] = id } : seuls les emplacements et couleurs connus sont gardés ; nil si ce n'est pas une table.
function ColorsModel.normalizeColors(raw: any, cfg: any): { [string]: string }?
	if type(raw) ~= "table" then
		return nil
	end
	local known = {}
	for _, entry in ColorsModel.palette(cfg) do
		known[entry.id] = true
	end
	local out = {}
	for _, slot in ColorsModel.slots(cfg) do
		local id = raw[slot]
		if type(id) == "string" and known[id] then
			out[slot] = id
		end
	end
	return out
end

-- Réponse de ColorsState -> { owned, colors } ; nil si invalide (owned non booléen, colors absent ou non table).
function ColorsModel.normalizeState(raw: any, cfg: any): { owned: boolean, colors: { [string]: string } }?
	if type(raw) ~= "table" or type(raw.owned) ~= "boolean" then
		return nil
	end
	local colors = ColorsModel.normalizeColors(raw.colors, cfg)
	if not colors then
		return nil
	end
	return { owned = raw.owned, colors = colors }
end

-- Clé de texte d'une erreur serveur ; repli générique.
function ColorsModel.errorKey(err: any): string
	if type(err) == "string" then
		local key = ERRORS[err] or ERRORS[string.gsub(err, "^shop%.err%.", "")]
		if key then
			return key
		end
	end
	return GENERIC_ERROR
end

-- Réponse de SetColor -> { ok = true, colors? } (colors nil : réponse sans liste exploitable, à redemander)
-- ou { ok = false, errKey }. Tout ce qui n'est pas exactement { ok = true } est un échec.
function ColorsModel.normalizeSet(raw: any, cfg: any): { ok: boolean, colors: { [string]: string }?, errKey: string? }
	if type(raw) ~= "table" then
		return { ok = false, errKey = GENERIC_ERROR }
	end
	if raw.ok == true then
		return { ok = true, colors = ColorsModel.normalizeColors(raw.colors, cfg) }
	end
	return { ok = false, errKey = ColorsModel.errorKey(raw.err) }
end

-- Choisir cette couleur est-il possible ? « aucune » : toujours ; une teinte : seulement avec le passe (le serveur revérifie).
function ColorsModel.canPick(state: any, id: any, cfg: any): boolean
	if type(cfg) ~= "table" or type(id) ~= "string" then
		return false
	end
	if id == cfg.None then
		return true
	end
	return type(state) == "table" and state.owned == true
end

-- Lignes d'affichage : une par emplacement { slot, none = { id, selected }, swatches = { { id, nameKey, rgb, selected } },
-- selectedNameKey? }. Sélection = valeur du serveur (colors[slot]) ; absente = « aucune ».
function ColorsModel.rows(state: any, cfg: any)
	local colors = if type(state) == "table" and type(state.colors) == "table" then state.colors else {}
	local palette = ColorsModel.palette(cfg)
	local rows = {}
	for _, slot in ColorsModel.slots(cfg) do
		local current = colors[slot]
		local swatches = {}
		local selectedNameKey = nil
		for _, entry in palette do
			local selected = current == entry.id
			if selected then
				selectedNameKey = entry.nameKey
			end
			table.insert(swatches, { id = entry.id, nameKey = entry.nameKey, rgb = entry.rgb, selected = selected })
		end
		table.insert(rows, {
			slot = slot,
			none = { id = cfg.None, selected = selectedNameKey == nil },
			swatches = swatches,
			selectedNameKey = selectedNameKey,
		})
	end
	return rows
end

return ColorsModel
