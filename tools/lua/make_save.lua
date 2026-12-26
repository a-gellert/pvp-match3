-- Save file of a simulated player for browser checks and store screenshots.
--   luajit tools/lua/make_save.lua [days] [archetype] > save.json
--   node tools/web_smoke.js bundle/web/GemVanguard out --save=@save.json --steps="ready;wait:1;shot:home"
-- The simulated days are counted from the start of the first season, so the save looks alive within that season.
arg = arg or {}
local days, name = tonumber(arg[1]) or 5, arg[2] or "regular"
arg[0] = "make_save"
local economy = dofile("tools/lua/economy.lua")
local progress = require "main.modules.progress"

local function enc(v)
	local t = type(v)
	if t == "string" then return '"' .. v:gsub('[\\"]', "\\%0"):gsub("\n", "\\n") .. '"' end
	if t == "number" then return v % 1 == 0 and string.format("%d", v) or string.format("%.6g", v) end
	if t ~= "table" then return tostring(v) end
	local n, out = 0, {}
	for _ in pairs(v) do n = n + 1 end
	if n > 0 and n == #v then
		for i, x in ipairs(v) do out[i] = enc(x) end
		return "[" .. table.concat(out, ",") .. "]"
	end
	for k, x in pairs(v) do out[#out + 1] = enc(tostring(k)) .. ":" .. enc(x) end
	table.sort(out)
	return "{" .. table.concat(out, ",") .. "}"
end

economy.run(name, days)
for _, c in pairs(progress.data.cards) do c.new = nil end -- a person has looked at the new cards
for _, r in ipairs({ "silver", "wood", "royal", "silver" }) do progress.add_chest(r) end
progress.data.tower_hint_seen = true
io.write(enc(progress.data))
