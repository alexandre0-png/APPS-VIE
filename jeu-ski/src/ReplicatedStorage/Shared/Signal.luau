-- Shared/Signal : signal minimal (connect / fire / disconnect), sans dépendance Roblox (testable sous Lune).
-- Les écouteurs sont appelés dans l'ordre de connexion ; une erreur d'un écouteur n'empêche pas les suivants.

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _listeners = {}, _onError = nil }, Signal)
end

function Signal:connect(fn)
	local entry = { fn = fn, connected = true }
	table.insert(self._listeners, entry)
	return {
		disconnect = function()
			entry.connected = false
			local list = self._listeners
			for i = #list, 1, -1 do
				if list[i] == entry then
					table.remove(list, i)
				end
			end
		end,
	}
end

function Signal:fire(...)
	local snapshot = table.clone(self._listeners)
	for _, entry in snapshot do
		if entry.connected then
			local ok, err = pcall(entry.fn, ...)
			if not ok then
				if self._onError then
					self._onError(err)
				else
					warn("[Signal] écouteur en erreur : " .. tostring(err))
				end
			end
		end
	end
end

function Signal:count(): number
	return #self._listeners
end

return Signal
