-- Access to Playgama Bridge (Yandex Games and other portals). In LuaJIT tests and in the editor there is
-- no module: every call answers "not available". A test may pass its own table: M.override(mock).
local M = {}

local loaded, mod

function M.get()
	if loaded == nil then
		loaded = true
		-- a plain require: the bundler has to see the module
		if rawget(_G, "html5") then mod = require "bridge.bridge" end
	end
	return mod
end

function M.override(mock)
	loaded = mock ~= nil and true or nil
	mod = mock
end

-- Safe call of bridge.<module>.<fn>(...): returns ok, result.
function M.call(module, fn, ...)
	local b = M.get()
	local m = b and b[module]
	if not (m and m[fn]) then return false, nil end
	return pcall(m[fn], ...)
end

function M.is(module, fn)
	local ok, v = M.call(module, fn)
	return ok and v == true
end

return M
