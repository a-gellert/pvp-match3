-- Prestige leaderboard of the portal. A guest sees the table; his own result is sent after he logs in.
local bridge = require "main.modules.bridge"

local M = {}

M.ID = "prestige" -- technical name in the Yandex console and id in playgama-bridge-config.json

local sent = 0

function M.available()
	local ok, kind = bridge.call("leaderboards", "type")
	return ok and kind == "in_game"
end

function M.is_authorized() return bridge.is("player", "is_authorized") end
function M.can_authorize() return bridge.is("player", "is_authorization_supported") and not M.is_authorized() end

local function once(fn)
	local called = false
	return function(v)
		if called then return end
		called = true
		if fn then fn(v) end
	end
end

function M.authorize(on_done)
	local done = once(on_done)
	if not bridge.call("player", "authorize", {}, function() done(true) end, function() done(false) end) then done(false) end
end

function M.submit(score)
	score = math.max(0, math.floor(score or 0))
	if score <= sent or not M.available() or not M.is_authorized() then return false end
	sent = score
	return (bridge.call("leaderboards", "set_score", M.ID, score, function() end, function() sent = 0 end))
end

-- Names come from players: keep only the letters the bundled font has (Latin, Cyrillic, digits, signs).
local LATIN_EXT = {}
for ch in string.gmatch("ĞğİıŞşĄąĆćĘęŁłŃńŚśŹźŻżŒœ", "[\194-\244][\128-\191]*") do LATIN_EXT[ch] = true end
local function clean_name(s)
	if type(s) ~= "string" then return "" end
	local out = {}
	for ch in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
		local a, b = string.byte(ch, 1, 2)
		local cp = #ch == 1 and a or (#ch == 2 and (a % 32) * 64 + b % 64 or 0)
		if (cp >= 32 and cp < 127) or (cp >= 0xC0 and cp <= 0xFF) or LATIN_EXT[ch] or (cp >= 0x410 and cp <= 0x44F) or cp == 0x401 or cp == 0x451 then out[#out + 1] = ch end
	end
	return (string.gsub(table.concat(out), "^%s+", ""))
end
M._clean_name = clean_name

-- on_done(list | nil): { { rank, name, score, me }, ... }
function M.fetch(on_done)
	local done = once(on_done)
	if not M.available() then done(nil); return end
	local ok_id, id = bridge.call("player", "id")
	local me = ok_id and id ~= nil and tostring(id) or nil
	local ok = bridge.call("leaderboards", "get_entries", M.ID, function(_, data)
		if type(data) ~= "table" then done(nil); return end
		local r = {}
		for i, e in ipairs(data) do
			r[#r + 1] = { rank = tonumber(e.rank) or i, name = clean_name(e.name), score = tonumber(e.score) or 0, me = me ~= nil and tostring(e.id) == me }
		end
		done(r)
	end, function() done(nil) end)
	if not ok then done(nil) end
	if timer then timer.delay(8, false, function() done(nil) end) end
end

return M
