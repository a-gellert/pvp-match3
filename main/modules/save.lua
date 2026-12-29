-- Where the progress lives: the portal cloud (Bridge storage, player.setData on Yandex) + a copy on the device.
--   * "no save" and "could not read" are different answers: after a failed read nothing is written to the
--     cloud, otherwise a new profile would wipe the real one;
--   * the newer of the two copies wins (data.rev grows with every save), a copy of another account is ignored;
--   * writes are batched: the device at most once a second, the cloud once in 5 seconds (portal limits),
--     flush() writes at once - fight results, purchases, a hidden tab;
--   * when_stored() waits for the cloud to confirm what is in the save now: only then is a purchase consumed.
--     On Yandex the answer means "on the server" because tools/patch_bundle.js makes Bridge send with flush.
local bridge = require "main.modules.bridge"

local M = {}

M.KEY = "progress"
M.valid = function(raw) return next(raw) ~= nil end -- progress.valid: is it a profile at all
local FILE_APP, FILE_NAME = "GemVanguard", "save_v2"
local CLOUD_GAP, LOCAL_GAP = 5, 1
local READ_TIMEOUT = 8

local st

local function reset()
	st = { data = nil, local_dirty = false, cloud_dirty = false, t_local = LOCAL_GAP, t_cloud = CLOUD_GAP, blocked = false, owner = "", waiting = {} }
end
reset()
M._reset = reset

local function path() return sys.get_save_file(FILE_APP, FILE_NAME) end

local function read_local()
	local ok, t = pcall(sys.load, path())
	if ok and type(t) == "table" and type(t.data) == "table" and M.valid(t.data) then return t end
	return nil
end

local function write_local()
	st.local_dirty, st.t_local = false, 0
	pcall(sys.save, path(), { owner = st.owner, data = st.data })
end

local function write_cloud()
	if st.blocked or not bridge.get() then return end
	st.cloud_dirty, st.t_cloud = false, 0
	local rev = tonumber(st.data.rev) or 0
	local ok = bridge.call("storage", "set", { [M.KEY] = st.data }, function()
		local still, ready = {}, {}
		for _, w in ipairs(st.waiting) do
			local list = w.rev <= rev and ready or still
			list[#list + 1] = w
		end
		st.waiting = still
		for _, w in ipairs(ready) do w.fn() end
	end, function() st.cloud_dirty = true end)
	if not ok then st.cloud_dirty = true end
end

function M.is_blocked() return st.blocked end

-- progress.persist
function M.save(data)
	st.data = data
	st.local_dirty, st.cloud_dirty = true, true
end

function M.update(dt)
	st.t_local, st.t_cloud = st.t_local + dt, st.t_cloud + dt
	if st.local_dirty and st.t_local >= LOCAL_GAP then write_local() end
	if st.cloud_dirty and st.t_cloud >= CLOUD_GAP then write_cloud() end
end

function M.flush()
	if not st.data then return end
	if st.local_dirty then write_local() end
	if st.cloud_dirty then write_cloud() end
end

-- fn runs once, after the cloud has accepted the current save (a failed write is repeated by update()).
-- No answer before the page is closed: fn never runs.
function M.when_stored(fn)
	if not st.data then return end
	st.waiting[#st.waiting + 1] = { rev = tonumber(st.data.rev) or 0, fn = fn }
	st.local_dirty, st.cloud_dirty = true, true
	M.flush()
end

-- Which copy to play with. cloud, mine: progress tables or nil.
function M.choose(cloud, mine, same_owner)
	if not cloud then return same_owner and mine or nil end
	if not mine or not same_owner then return cloud end
	return (tonumber(mine.rev) or 0) > (tonumber(cloud.rev) or 0) and mine or cloud
end

-- on_done(raw | nil, status): "ok", "new", "offline" (the cloud is silent, playing the device copy) or
-- "error" (the cloud is silent and there is no copy: ask the player to try again).
function M.load(on_done)
	local mine = read_local()
	local _, id = bridge.call("player", "id")
	st.owner = id ~= nil and tostring(id) or ""
	local same = mine ~= nil and (mine.owner == st.owner or mine.owner == "" or st.owner == "")
	local called = false
	local function done(cloud, failed)
		if called then return end
		called = true
		st.blocked = failed == true
		if failed then
			if mine and same then on_done(mine.data, "offline") else on_done(nil, "error") end
			return
		end
		local raw = M.choose(cloud, mine and mine.data, same)
		on_done(raw, raw and "ok" or "new")
	end
	if not bridge.get() then done(nil, false); return end
	local ok = bridge.call("storage", "get", { M.KEY }, function(_, res)
		local v = type(res) == "table" and res[M.KEY] or nil
		if type(v) == "string" then
			local dec, t = pcall(json.decode, v)
			v = dec and t or false
		end
		if v == nil then done(nil, false)
		elseif type(v) == "table" then done(M.valid(v) and v or nil, false) -- a damaged copy never beats a good one
		else done(nil, true) end
	end, function() done(nil, true) end)
	if not ok then done(nil, true) end
	if timer then timer.delay(READ_TIMEOUT, false, function() done(nil, true) end) end
end

return M
