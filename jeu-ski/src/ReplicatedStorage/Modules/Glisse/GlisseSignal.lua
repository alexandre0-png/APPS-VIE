--!strict
-- GlisseSignal : signal minimal pur (Connect / Fire / Disconnect), sans BindableEvent, testable en Lune.

local Signal = {}
Signal.__index = Signal

function Signal.new(): any
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal:Connect(fn: (...any) -> ()): any
	local handlers = self._handlers
	local entry = { fn = fn }
	table.insert(handlers, entry)
	return {
		Disconnect = function()
			local i = table.find(handlers, entry)
			if i then
				table.remove(handlers, i)
			end
		end,
	}
end

function Signal:Fire(...: any)
	for _, entry in table.clone(self._handlers) do
		local ok, err = pcall(entry.fn, ...)
		if not ok then
			warn("[Glisse] erreur d'un abonné : " .. tostring(err))
		end
	end
end

function Signal:DisconnectAll()
	table.clear(self._handlers)
end

return Signal
