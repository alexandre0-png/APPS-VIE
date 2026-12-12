-- Validator : vérifie les arguments reçus d'un client contre le schéma de Remotes/Definitions. Logique pure.
-- Le type Vector3 est reconnu par typeof() dans Roblox ; sous Lune, un `typeOf` peut être injecté.

local Validator = {}

local function isFinite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Vérifie un argument. Retour : true ou false, raison.
function Validator.checkArg(spec, value, typeOf): (boolean, string?)
	typeOf = typeOf or typeof
	if value == nil then
		if spec.optional then
			return true
		end
		return false, "manquant"
	end
	local t = spec.type
	if t == "number" then
		if not isFinite(value) then
			return false, "nombre invalide"
		end
		if spec.integer and math.floor(value) ~= value then
			return false, "entier attendu"
		end
		if spec.min and value < spec.min then
			return false, "trop petit"
		end
		if spec.max and value > spec.max then
			return false, "trop grand"
		end
		return true
	elseif t == "string" then
		if type(value) ~= "string" then
			return false, "chaîne attendue"
		end
		if #value > (spec.maxLen or 64) then
			return false, "chaîne trop longue"
		end
		if not utf8.len(value) then
			return false, "UTF-8 invalide"
		end
		if spec.enum then
			for _, allowed in spec.enum do
				if allowed == value then
					return true
				end
			end
			return false, "valeur non autorisée"
		end
		return true
	elseif t == "boolean" then
		if type(value) ~= "boolean" then
			return false, "booléen attendu"
		end
		return true
	elseif t == "Vector3" then
		if typeOf(value) ~= "Vector3" then
			return false, "Vector3 attendu"
		end
		if not (isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)) then
			return false, "Vector3 non fini"
		end
		if spec.maxMagnitude and value.Magnitude > spec.maxMagnitude then
			return false, "Vector3 trop grand"
		end
		return true
	end
	return false, "type de schéma inconnu : " .. tostring(t)
end

-- Vérifie la liste complète. `n` = select("#", ...) côté appelant : un argument en trop est refusé.
function Validator.checkArgs(specs, args, n, typeOf): (boolean, string?)
	if n > #specs then
		return false, "arguments en trop"
	end
	for i, spec in specs do
		local ok, why = Validator.checkArg(spec, args[i], typeOf)
		if not ok then
			return false, string.format("argument %d : %s", i, why or "?")
		end
	end
	return true
end

-- Vérifie qu'une table de définitions est cohérente (utilisé par les tests et au démarrage serveur).
function Validator.checkDefinitions(defs): (boolean, { string })
	local errors = {}
	local known = { number = true, string = true, boolean = true, Vector3 = true }
	for name, def in defs do
		if def.kind ~= "Event" and def.kind ~= "Function" then
			table.insert(errors, name .. " : kind invalide")
		end
		if def.direction ~= "c2s" and def.direction ~= "s2c" then
			table.insert(errors, name .. " : direction invalide")
		end
		if def.direction == "c2s" then
			if
				type(def.rate) ~= "table"
				or not (def.rate.max and def.rate.max >= 1 and def.rate.per and def.rate.per > 0)
			then
				table.insert(errors, name .. " : rate obligatoire pour c2s")
			end
			if type(def.args) ~= "table" then
				table.insert(errors, name .. " : args obligatoire pour c2s")
			else
				local seenOptional = false
				for i, spec in def.args do
					if not known[spec.type] then
						table.insert(errors, string.format("%s : arg %d type inconnu", name, i))
					end
					if spec.type == "number" and not (spec.min and spec.max) then
						table.insert(errors, string.format("%s : arg %d nombre sans bornes", name, i))
					end
					if seenOptional and not spec.optional then
						table.insert(errors, string.format("%s : arg %d obligatoire après un facultatif", name, i))
					end
					seenOptional = seenOptional or spec.optional == true
				end
			end
		end
	end
	return #errors == 0, errors
end

return Validator
