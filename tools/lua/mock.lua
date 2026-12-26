-- Runs the pure game logic in LuaJIT without the engine: package path, sys.save in memory, own clock.
-- Use from the project root: luajit tools/lua/<script>.lua
package.path = "./?.lua;" .. package.path
local M = { store = {}, clock = nil }
sys = {
	get_save_file = function(_, name) return name end,
	save = function(path, data) M.store[path] = M.copy(data); return true end,
	load = function(path) return M.copy(M.store[path] or {}) end,
	get_config_int = function(_, d) return d end,
	get_config_string = function(_, d) return d end,
}
function M.copy(v)
	if type(v) ~= "table" then return v end
	local r = {}
	for k, x in pairs(v) do r[k] = M.copy(x) end
	return r
end
hash = function(s) return s end
return M
