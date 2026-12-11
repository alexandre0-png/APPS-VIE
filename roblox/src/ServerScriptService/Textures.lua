-- ModuleScript : ServerScriptService/Textures (serveur seulement)
-- Lot « modèles texturés » (pipeline DA « Stylized Semi-Realistic ») : textures des pièces Blender nommées `Nom__RRGGBB__cle`.
--   cle    = nom du PNG tuilable (tuile, pierre, crepi, bois, herbe, terre, metal, tissu, coquille, rocher, ecorce, feuille) ou oeuf_rN (œufs) ;
--   RRGGBB = teinte (Color, posée par Assets.colorize) ; les UV sont déjà en studs (une tuile = TILE[cle] studs) : rien n'est re-tuilé ici.
-- Les textures sont des assets DÉCAL : MeshPart.TextureID a besoin de l'IMAGE sous-jacente. Le serveur la résout une fois par clé
-- (deps.loadAsset(id décal) -> modèle contenant un Decal -> Decal.Texture), en PARALLÈLE au démarrage, avec cache et délai ; un échec laisse la
-- couleur seule (aucune erreur levée, le jeu n'attend jamais). Les pièces `Vitre` deviennent transparentes (matière Glass) par code.
-- Aucun double traitement : chaque pièce traitée porte l'attribut « Tex » (copié par Clone : les copies d'un modèle source traité ne sont pas retraitées).
-- Dépendances injectées (tests hors Roblox) : deps.loadAsset(id), deps.spawn(fn), deps.wait(s), deps.clock(), deps.warn(msg) (facultatif),
-- deps.glass (Enum.Material.Glass, facultatif).
local Textures = {}

Textures.ATTR = "Tex" -- attribut posé sur chaque pièce traitée : clé de texture, "vitre", "-" (texture indisponible : couleur seule) ou "?" (clé inconnue)
Textures.TILE = { crepi = 8, pierre = 6, tuile = 5, bois = 4, tissu = 3, herbe = 8, terre = 8, rocher = 8, metal = 4, ecorce = 4, coquille = 4, feuille = 5 } -- informatif (UV déjà en studs)

-- Décompose un nom de pièce. Retourne { base, r, g, b, key } (key = nil sans clé de texture) ou nil si le nom n'a pas de suffixe de couleur valide.
-- « Murs__C8B89A__crepi.003 » -> { base = "Murs", r = 200, g = 184, b = 154, key = "crepi" }. Pur, testé.
function Textures.parse(name)
	if type(name) ~= "string" then
		return nil
	end
	local n = name:gsub("%.%d+$", "")
	local base, hex, key = n:match("^(.-)__(%x%x%x%x%x%x)__([%a][%w_]*)$")
	if not base then
		base, hex = n:match("^(.-)__(%x%x%x%x%x%x)$")
	end
	if not base then
		return nil
	end
	return { base = base, r = tonumber(hex:sub(1, 2), 16), g = tonumber(hex:sub(3, 4), 16), b = tonumber(hex:sub(5, 6), 16), key = key }
end

-- Nom de base sans suffixe (« Vitre__CFE8F0.002 » -> « Vitre ») ; nom brut s'il n'y a pas de suffixe.
function Textures.baseOf(name)
	local p = Textures.parse(name)
	if p then
		return p.base
	end
	if type(name) ~= "string" then
		return ""
	end
	return (name:gsub("%.%d+$", ""))
end

local function isA(inst, class)
	local ok, res = pcall(function()
		return inst:IsA(class)
	end)
	return ok and res == true
end

function Textures.new(Config, deps)
	deps = deps or {}
	local opt = type(Config.TEXTURE_OPT) == "table" and Config.TEXTURE_OPT or {}
	local ids = type(Config.TEXTURES) == "table" and Config.TEXTURES or {}
	local T = {
		urls = {}, -- clé -> URL d'image (rbxassetid://...) résolue
		status = {}, -- clé -> { ok, reason, seconds }
		ready = false, -- résolution terminée (succès ou non)
		started = false,
		counts = { textured = 0, glass = 0, colorOnly = 0, unknown = 0, skipped = 0 },
		used = {}, -- clé -> nombre de pièces texturées
		resolveCalls = 0, -- appels réels au chargeur (cache : jamais deux fois la même clé)
	}
	local pending = setmetatable({}, { __mode = "k" }) -- modèles sources traités AVANT la fin de la résolution (références faibles : aucune fuite)

	local function warn(msg)
		if deps.warn then
			pcall(deps.warn, "[Textures] " .. msg)
		end
	end

	local function enabled()
		return opt.Enabled ~= false
	end

	-- Clés à résoudre (triées : ordre stable), au plus maxDistinct (mémoire : une image par clé, mutualisée).
	function T.keys()
		local list = {}
		for k, id in pairs(ids) do
			if type(k) == "string" and type(id) == "number" and id > 0 and id % 1 == 0 then
				list[#list + 1] = k
			end
		end
		table.sort(list)
		local cap = type(opt.maxDistinct) == "number" and opt.maxDistinct or 64
		while #list > cap do
			table.remove(list)
		end
		return list
	end

	-- Résout UNE clé (décal -> image). Retourne l'URL ou nil. Ne lève jamais d'erreur ; le modèle chargé est détruit.
	local function resolveOne(key)
		if T.urls[key] then
			return T.urls[key]
		end
		local id = ids[key]
		if type(id) ~= "number" or not deps.loadAsset then
			T.status[key] = { ok = false, reason = "identifiant ou chargeur absent" }
			return nil
		end
		local t0 = deps.clock and deps.clock() or 0
		local state = { done = false }
		T.resolveCalls = T.resolveCalls + 1
		local spawnFn = deps.spawn or function(fn)
			fn()
		end
		spawnFn(function()
			local ok, model = pcall(deps.loadAsset, id)
			local url = nil
			if ok and model ~= nil then
				pcall(function()
					local list = model:GetDescendants()
					for _, d in ipairs(list) do
						if url == nil and isA(d, "Decal") and type(d.Texture) == "string" and d.Texture ~= "" then
							url = d.Texture
						end
					end
				end)
				pcall(function()
					model:Destroy()
				end)
			end
			state.url, state.ok, state.err, state.done = url, ok, (not ok) and tostring(model) or nil, true
		end)
		local limit = type(opt.timeout) == "number" and opt.timeout or 10
		while not state.done and deps.clock and deps.wait and deps.clock() - t0 < limit do
			deps.wait(0.1)
		end
		local secs = (deps.clock and deps.clock() or 0) - t0
		if state.done and state.url then
			T.urls[key] = state.url
			T.status[key] = { ok = true, seconds = secs }
			return state.url
		end
		local reason = not state.done and ("délai dépassé (" .. limit .. " s)") or (state.err or "aucun décal dans le modèle")
		T.status[key] = { ok = false, reason = reason, seconds = secs }
		warn("« " .. key .. " » (" .. tostring(id) .. ") indisponible : " .. reason .. " ; couleur seule.")
		return nil
	end

	-- Résout TOUTES les clés en parallèle (une tâche par clé), puis retraite les modèles sources en attente. Idempotent (cache). Retourne le
	-- nombre de textures disponibles. Ne lève jamais d'erreur.
	function T.resolveAll()
		if not enabled() then
			T.ready = true
			return 0
		end
		if T.started then
			local n = 0
			for _ in pairs(T.urls) do
				n = n + 1
			end
			return n
		end
		T.started = true
		local keys = T.keys()
		local running = #keys
		for _, k in ipairs(keys) do
			local spawnFn = deps.spawn or function(fn)
				fn()
			end
			spawnFn(function()
				pcall(resolveOne, k)
				running = running - 1
			end)
		end
		local t0 = deps.clock and deps.clock() or 0
		local limit = (type(opt.timeout) == "number" and opt.timeout or 10) + 2
		while running > 0 and deps.clock and deps.wait and deps.clock() - t0 < limit do
			deps.wait(0.05)
		end
		T.ready = true
		local models = {}
		for m in pairs(pending) do
			models[#models + 1] = m
		end
		for _, m in ipairs(models) do
			pending[m] = nil
			pcall(T.applyModel, m)
		end
		local n = 0
		for _ in pairs(T.urls) do
			n = n + 1
		end
		return n
	end

	-- Traite une pièce. Retourne "tex" | "glass" | "color" | "unknown" | "wait" | "skip". Ne lève jamais d'erreur.
	function T.applyPart(p)
		if not isA(p, "BasePart") then
			return "skip"
		end
		local okA, done = pcall(function()
			return p:GetAttribute(Textures.ATTR)
		end)
		if okA and done ~= nil then
			T.counts.skipped = T.counts.skipped + 1
			return "skip"
		end
		local okN, name = pcall(function()
			return p.Name
		end)
		local info = Textures.parse(okN and name or nil)
		local base = info and info.base or Textures.baseOf(okN and name or nil)
		if base == (opt.glassPart or "Vitre") then
			pcall(function()
				p.Transparency = type(opt.glassTransparency) == "number" and opt.glassTransparency or 0.55
				if deps.glass then
					p.Material = deps.glass
				end
				p.CastShadow = false
				p:SetAttribute(Textures.ATTR, "vitre")
			end)
			T.counts.glass = T.counts.glass + 1
			return "glass"
		end
		if not info or not info.key then
			return "skip" -- pas de clé : couleur seule (Assets.colorize), rien à marquer
		end
		local key = info.key
		-- lot 20 : clé de repli (Config.TEXTURE_FALLBACK, ex. pierre_clair -> pierre) quand la clé n'a pas d'id ou que son image ne s'est pas résolue
		local fbKey = type(Config.TEXTURE_FALLBACK) == "table" and Config.TEXTURE_FALLBACK[key] or nil
		if type(fbKey) == "string" and ids[fbKey] ~= nil and (ids[key] == nil or (T.ready and T.urls[key] == nil)) then
			key = fbKey
		end
		if ids[key] == nil then
			pcall(function()
				p:SetAttribute(Textures.ATTR, "?")
			end)
			T.counts.unknown = T.counts.unknown + 1
			return "unknown"
		end
		local url = T.urls[key]
		if not url then
			if not T.ready and enabled() then
				return "wait" -- résolution en cours : la pièce sera traitée au retraitement (modèle en attente) ou au balayage
			end
			pcall(function()
				p:SetAttribute(Textures.ATTR, "-")
			end)
			T.counts.colorOnly = T.counts.colorOnly + 1
			return "color"
		end
		local ok = pcall(function()
			if isA(p, "MeshPart") then
				p.TextureID = url
			end
			p:SetAttribute(Textures.ATTR, key)
		end)
		if ok then
			T.counts.textured = T.counts.textured + 1
			T.used[key] = (T.used[key] or 0) + 1
			return "tex"
		end
		return "color"
	end

	-- Traite toutes les pièces d'un modèle (ou d'un dossier). Un modèle traité avant la fin de la résolution est retenu (référence faible) et
	-- retraité ensuite. Retourne { tex, glass, color, unknown, wait, skip }.
	function T.applyModel(model)
		local res = { tex = 0, glass = 0, color = 0, unknown = 0, wait = 0, skip = 0 }
		if model == nil then
			return res
		end
		local okL, list = pcall(function()
			return model:GetDescendants()
		end)
		if not okL or type(list) ~= "table" then
			return res
		end
		if isA(model, "BasePart") then
			list[#list + 1] = model
		end
		for _, d in ipairs(list) do
			local r = T.applyPart(d)
			res[r] = (res[r] or 0) + 1
		end
		if res.wait > 0 then
			pending[model] = true
		end
		return res
	end

	-- Balaye une ou plusieurs racines (workspace, ServerStorage) : traite les copies posées avant la fin de la résolution. Sans effet avant la fin.
	function T.sweep(roots)
		if not T.ready then
			return 0
		end
		if type(roots) ~= "table" or roots.GetDescendants ~= nil or roots.ClassName ~= nil then
			roots = { roots }
		end
		local n = 0
		for _, r in ipairs(roots) do
			local res = T.applyModel(r)
			n = n + res.tex + res.glass + res.color + res.unknown
		end
		return n
	end

	-- Mesure : textures distinctes réellement utilisées (<= maxDistinct), pièces par état, appels au chargeur.
	function T.stats()
		local distinct = 0
		for _ in pairs(T.used) do
			distinct = distinct + 1
		end
		local resolved = 0
		for _ in pairs(T.urls) do
			resolved = resolved + 1
		end
		return { distinct = distinct, resolved = resolved, calls = T.resolveCalls, textured = T.counts.textured, glass = T.counts.glass, colorOnly = T.counts.colorOnly, unknown = T.counts.unknown, skipped = T.counts.skipped }
	end

	-- Nombre de modèles en attente de retraitement (tests : aucune fuite une fois la résolution finie).
	function T.pendingCount()
		local n = 0
		for _ in pairs(pending) do
			n = n + 1
		end
		return n
	end

	return T
end

return Textures
