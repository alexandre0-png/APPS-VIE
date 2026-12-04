-- SaveRetry : réessais de sauvegarde/chargement (logique pure, `store` injecté).
-- store : { save = function(self, key, data), load = function(self, key) -> data? }
-- Dans Roblox, un adaptateur enveloppe DataStore:UpdateAsync / GetAsync. Ici, aucun service.
-- Les erreurs sont attrapées par pcall ; l'état en mémoire passé en argument n'est jamais modifié.

local SaveRetry = {}

SaveRetry.DEFAULT_ATTEMPTS = 5
SaveRetry.DEFAULT_BASE_DELAY = 1
SaveRetry.DEFAULT_MAX_DELAY = 16

-- Délai croissant (exponentiel, plafonné) : base, 2*base, 4*base...
function SaveRetry.backoff(base, cap)
	local b = base or SaveRetry.DEFAULT_BASE_DELAY
	local c = cap or SaveRetry.DEFAULT_MAX_DELAY
	return function(attempt)
		return math.min(c, b * 2 ^ (attempt - 1))
	end
end

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in pairs(value) do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- opts : attempts, delay(attempt)->secondes, wait(secondes) (task.wait en prod), key
-- Retour : { ok, attempts, errors = {{attempt, message}}, gaveUp }
function SaveRetry.save(store, key, data, opts)
	local o = opts or {}
	local maxAttempts = math.max(1, math.floor(o.attempts or SaveRetry.DEFAULT_ATTEMPTS))
	local delayFn = o.delay or SaveRetry.backoff()
	local wait = o.wait or function(_s) end
	local snapshot = deepCopy(data) -- instantané unique : cohérent sur tous les essais
	local result = { ok = false, attempts = 0, errors = {}, gaveUp = false }

	for attempt = 1, maxAttempts do
		result.attempts = attempt
		local success, err = pcall(function()
			store:save(key, deepCopy(snapshot))
		end)
		if success then
			result.ok = true
			return result
		end
		table.insert(result.errors, { attempt = attempt, message = tostring(err) })
		if attempt < maxAttempts then
			wait(delayFn(attempt))
		end
	end
	result.gaveUp = true
	return result
end

-- Chargement sécurisé. status : "ok" (données), "empty" (nouveau joueur), "failed" (NE PAS sauvegarder ensuite).
-- Retour : { status, data, attempts, errors }
function SaveRetry.load(store, key, opts)
	local o = opts or {}
	local maxAttempts = math.max(1, math.floor(o.attempts or SaveRetry.DEFAULT_ATTEMPTS))
	local delayFn = o.delay or SaveRetry.backoff()
	local wait = o.wait or function(_s) end
	local result = { status = "failed", data = nil, attempts = 0, errors = {} }

	for attempt = 1, maxAttempts do
		result.attempts = attempt
		local success, value = pcall(function()
			return store:load(key)
		end)
		if success then
			if value == nil then
				result.status = "empty"
			else
				result.status = "ok"
				result.data = value
			end
			return result
		end
		table.insert(result.errors, { attempt = attempt, message = tostring(value) })
		if attempt < maxAttempts then
			wait(delayFn(attempt))
		end
	end
	return result
end

return SaveRetry
