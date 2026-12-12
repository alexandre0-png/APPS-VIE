-- RateLimiter : seau à jetons par clé (joueur x remote). Logique pure, horloge injectée (testable sous Lune).
-- rate = { max = N, per = secondes } : N appels autorisés en rafale, recharge continue de N jetons par `per` secondes.

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(now: (() -> number)?)
	return setmetatable({ _buckets = {}, _now = now or os.clock }, RateLimiter)
end

-- Consomme un jeton. Retour : true si l'appel est autorisé.
function RateLimiter:allow(key: string, rate: { max: number, per: number }): boolean
	local t = self._now()
	local b = self._buckets[key]
	if not b then
		b = { tokens = rate.max, at = t }
		self._buckets[key] = b
	else
		local refill = (t - b.at) * rate.max / rate.per
		b.tokens = math.min(rate.max, b.tokens + refill)
		b.at = t
	end
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

-- Oublie toutes les clés commençant par `prefix` (appelé au départ du joueur : pas de fuite mémoire).
function RateLimiter:forgetPrefix(prefix: string)
	for key in self._buckets do
		if string.sub(key, 1, #prefix) == prefix then
			self._buckets[key] = nil
		end
	end
end

function RateLimiter:size(): number
	local n = 0
	for _ in self._buckets do
		n += 1
	end
	return n
end

return RateLimiter
