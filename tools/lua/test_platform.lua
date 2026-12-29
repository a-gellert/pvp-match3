-- Ads, saves and purchases against a scripted portal (no browser): luajit tools/lua/test_platform.lua
local mock = dofile("tools/lua/mock.lua")
local timers, clock = {}, 1000
timer = { delay = function(sec, _, fn) timers[#timers + 1] = { at = clock + sec, fn = fn }; return #timers end }
socket = { gettime = function() return clock end }
json = { decode = function() error("bad json") end }
local function pass(sec)
	clock = clock + sec
	local due = {}
	for i = #timers, 1, -1 do if timers[i].at <= clock then table.insert(due, 1, table.remove(timers, i)) end end
	for _, t in ipairs(due) do t.fn() end
end
local muted
package.loaded["main.modules.audio"] = { ad_mute = function(on) muted = on end }

local bridge = require "main.modules.bridge"
local platform = require "main.modules.platform"
local save = require "main.modules.save"
local iap = require "main.modules.iap"
local progress = require "main.modules.progress"
local products = require "main.modules.products"
local config = require "main.modules.config"

local P -- the portal
local function portal()
	P = { log = {}, on = {}, cloud = nil, owned = {}, read = "ok", write = "ok", pay = "ok" }
	local function add(x) P.log[#P.log + 1] = x end
	local function listen(_, name, fn) P.on[name] = fn end
	local function yes() return true end
	bridge.override({
		PLATFORM_MESSAGE = { GAME_READY = "ready", GAMEPLAY_STARTED = "start", GAMEPLAY_STOPPED = "stop" },
		EVENT_NAME = { INTERSTITIAL_STATE_CHANGED = "inter", REWARDED_STATE_CHANGED = "rew", PAUSE_STATE_CHANGED = "pause", AUDIO_STATE_CHANGED = "audio" },
		platform = {
			send_message = add, language = function() return "ru" end, is_audio_enabled = yes,
			send_custom_message = function(id, o) add("measure:" .. tostring(o.category) .. "/" .. tostring(o.what) .. "/" .. tostring(o.action)) end,
			on = function(name, fn) listen(nil, name, fn) end,
			get_server_time = function(ok, bad) if P.time then ok(nil, P.time) else bad() end end,
		},
		advertisement = {
			on = function(name, fn) listen(nil, name, fn) end, set_minimum_delay_between_interstitial = function() end,
			is_interstitial_supported = yes, is_rewarded_supported = yes,
			show_interstitial = function() add("inter") end, show_rewarded = function(place) add("rew:" .. place) end,
		},
		player = { id = function() return P.id or "p1" end },
		storage = {
			get = function(_, ok, bad)
				if P.read == "ok" then ok(nil, { progress = P.cloud }) elseif P.read == "fail" then bad(nil, "net") end
			end,
			set = function(t, ok, bad)
				if P.write == "fail" then add("cloud!"); bad(nil, "net"); return end
				local copy = mock.copy(t.progress)
				local function stored() P.cloud = copy; add("cloud"); ok() end
				if P.write == "slow" then P.answer = stored else stored() end
			end,
		},
		payments = {
			is_supported = yes,
			get_catalog = function(ok)
				local r = {}
				for _, p in ipairs(products.LIST) do r[#r + 1] = { id = p.id, price = p.yan .. " YAN" } end
				r[#r + 1] = { id = "unknown", price = "1 YAN" }
				ok(nil, r)
			end,
			purchase = function(id, _, ok, bad)
				if P.pay == "cancel" then bad(nil, "closed"); return end
				P.owned[#P.owned + 1] = { id = id, purchaseToken = id .. #P.log }
				add("pay:" .. id)
				if P.pay == "ok" then ok(nil, P.owned[#P.owned]) end -- "lost": the page closes before the answer
			end,
			get_purchases = function(ok) ok(nil, P.owned) end,
			consume_purchase = function(id, ok)
				add("consume:" .. id)
				for i, it in ipairs(P.owned) do if it.id == id then table.remove(P.owned, i); break end end
				ok()
			end,
		},
	})
end
local function emit(name, v) P.on[name](nil, v) end
local function logged(x) local n = 0; for _, l in ipairs(P.log) do if l == x then n = n + 1 end end; return n end
local function index(x) for i, l in ipairs(P.log) do if l == x then return i end end return nil end

local passed, failed = 0, 0
local function eq(a, b) if a ~= b then error(tostring(a) .. " ~= " .. tostring(b), 2) end end
local function test(name, fn)
	timers = {}; mock.store = {}; clock = clock + 100000
	portal(); platform._reset(); save._reset(); iap._reset()
	save.valid = progress.valid
	progress.persist = save.save
	progress.load(nil)
	platform.init()
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local BATTLE = config.INTERSTITIAL.first_battle

-- ---------------------------------------------------------------- gameplay marks and ads
test("gameplay start and stop alternate, nothing before ready", function()
	platform.gameplay_start(); eq(#P.log, 0)
	platform.game_ready(); platform.game_ready(); eq(logged("ready"), 1)
	platform.gameplay_start(); platform.gameplay_start(); platform.gameplay_stop(); platform.gameplay_stop()
	eq(logged("start"), 1); eq(logged("stop"), 1)
end)

test("measure sends custom events through the portal", function()
	platform.measure("battle", "campaign_12", "start")
	eq(logged("measure:battle/campaign_12/start"), 1)
end)

test("rewarded: paid only after the video, once, silent and frozen meanwhile", function()
	platform.game_ready(); platform.gameplay_start()
	local calls, got = 0, nil
	platform.rewarded("revive", function(ok) calls, got = calls + 1, ok end)
	eq(logged("stop"), 1); eq(muted, true); eq(platform.is_frozen(), true)
	platform.gameplay_start(); eq(logged("start"), 1) -- not during the ad
	emit("rew", "opened"); emit("rew", "rewarded"); eq(calls, 0)
	emit("rew", "closed"); eq(got, true); eq(muted, false); eq(platform.is_frozen(), false)
	emit("rew", "closed"); pass(1000); eq(calls, 1)
end)

test("rewarded: closed early, failed or silent portal give nothing", function()
	for _, states in ipairs({ { "opened", "closed" }, { "failed" }, {} }) do
		local calls, got = 0, nil
		platform.rewarded("x", function(ok) calls, got = calls + 1, ok end)
		for _, s in ipairs(states) do emit("rew", s) end
		pass(20)
		eq(calls, 1); eq(got, false); eq(platform.is_frozen(), false)
	end
end)

test("a second video cannot start over the first", function()
	local a, b
	platform.rewarded("a", function(ok) a = ok end); platform.rewarded("b", function(ok) b = ok end)
	eq(b, false); eq(a, nil); emit("rew", "rewarded"); emit("rew", "closed"); eq(a, true)
end)

test("interstitial: not for beginners, not after a recent ad, not with no_ads", function()
	local n = 0
	local function go() n = n + 1 end
	platform.interstitial(BATTLE - 1, false, go); eq(n, 1); eq(logged("inter"), 0)
	platform.interstitial(BATTLE, true, go); eq(n, 2); eq(logged("inter"), 0)
	platform.interstitial(BATTLE, false, go); eq(logged("inter"), 1); eq(n, 2)
	emit("inter", "opened"); emit("inter", "closed"); eq(n, 3)
	platform.interstitial(BATTLE + 1, false, go); eq(n, 4); eq(logged("inter"), 1)
	pass(config.INTERSTITIAL.gap + 1)
	platform.interstitial(BATTLE + 2, false, go); eq(logged("inter"), 2)
	emit("inter", "failed"); eq(n, 5)
end)

test("a rewarded video also delays the next interstitial", function()
	platform.rewarded("x", function() end); emit("rew", "rewarded"); emit("rew", "closed")
	platform.interstitial(BATTLE, false, function() end); eq(logged("inter"), 0)
end)

test("the portal pauses the game", function()
	platform.game_ready(); platform.gameplay_start()
	emit("pause", true); eq(platform.is_frozen(), true); eq(muted, true); eq(logged("stop"), 1)
	emit("pause", false); eq(platform.is_frozen(), false); eq(muted, false)
	emit("audio", false); eq(muted, true); emit("audio", true); eq(muted, false)
end)

test("server time: milliseconds, or the device clock when the portal is silent", function()
	local off
	P.time = (os.time() + 3600) * 1000
	platform.sync_time(function(o) off = o end); assert(math.abs(off - 3600) <= 1, off)
	P.time = nil; platform.sync_time(function(o) off = o end); eq(off, 0)
end)

-- ---------------------------------------------------------------- saves
local function boot()
	local raw, status
	save.load(function(r, s) raw, status = r, s end)
	return raw, status
end

test("save: first run is new, the next one returns the same profile", function()
	local raw, status = boot(); eq(raw, nil); eq(status, "new")
	progress.data.gold = 555; progress.save(); save.flush(); eq(P.cloud.gold, 555)
	raw, status = boot(); eq(status, "ok"); eq(raw.gold, 555)
end)

test("save: the newer copy wins", function()
	boot(); progress.data.gold = 10; progress.save(); save.flush()
	local old = mock.copy(P.cloud)
	progress.data.gold = 20; progress.save(); save.flush()
	P.cloud = old; eq(boot().gold, 20)                        -- the cloud missed the last fight
	P.cloud.rev, P.cloud.gold = 999, 30; eq(boot().gold, 30) -- played on another device
end)

test("save: a copy of another account is ignored", function()
	boot(); progress.data.gold = 10; progress.save(); save.flush()
	P.id, P.cloud = "p2", nil
	local raw, status = boot(); eq(raw, nil); eq(status, "new")
end)

test("save: a silent cloud never gets overwritten", function()
	boot(); progress.data.gold = 10; progress.save(); save.flush()
	for _, how in ipairs({ "fail", "hang" }) do
		P.read = how
		local raw, status
		save.load(function(r, s) raw, status = r, s end)
		pass(30); eq(status, "offline"); eq(raw.gold, 10); eq(save.is_blocked(), true)
		local n = logged("cloud"); progress.save(); save.flush(); eq(logged("cloud"), n)
	end
	mock.store = {}
	local _, status = boot(); if not status then pass(30) end
	P.read = "fail"; _, status = boot(); eq(status, "error")
end)

test("save: a damaged copy does not beat a good one", function()
	boot(); progress.data.gold = 10; progress.save(); save.flush()
	for _, bad in ipairs({ { oops = 1, rev = 9999 }, {}, }) do P.cloud = bad; eq(boot().gold, 10) end
	P.cloud = "{broken"; local _, status = boot(); eq(status, "offline")
end)

test("save: the cloud is written at most once in five seconds", function()
	boot(); for _ = 1, 100 do progress.save(); save.update(0.1) end
	assert(logged("cloud") >= 1 and logged("cloud") <= 3, logged("cloud"))
end)

-- ---------------------------------------------------------------- purchases
test("catalog: prices of the portal, unknown products skipped", function()
	boot(); iap.load_catalog(); eq(iap.item("gems_s").price, "59 YAN"); eq(iap.item("unknown"), nil); assert(iap.any())
end)

test("buy: grant, save, then consume", function()
	boot(); iap.load_catalog()
	local dia, got = progress.data.diamonds, nil
	iap.buy("gems_s", function(s) got = s end)
	eq(got, "ok"); eq(progress.data.diamonds, dia + 100); eq(#P.owned, 0); eq(P.cloud.diamonds, dia + 100)
	assert(index("cloud") < index("consume:gems_s"))
end)

test("buy: not consumed until the cloud has the purchase", function()
	boot(); iap.load_catalog(); P.write = "fail"
	local dia, got = progress.data.diamonds, nil
	iap.buy("gems_s", function(s) got = s end)
	eq(got, "ok"); eq(progress.data.diamonds, dia + 100); eq(logged("consume:gems_s"), 0); eq(#P.owned, 1)
	save.update(6); eq(logged("consume:gems_s"), 0) -- still no network
	P.write = "ok"; save.update(6); eq(logged("consume:gems_s"), 1); eq(P.cloud.diamonds, dia + 100)
end)

test("buy: a write that left before the purchase does not confirm it", function()
	boot(); iap.load_catalog(); P.write = "slow"
	progress.save(); save.flush()
	local early = P.answer
	iap.buy("gems_s", function() end)
	early(); eq(logged("consume:gems_s"), 0)
	P.answer(); eq(logged("consume:gems_s"), 1)
end)

test("buy: no cloud, the page is closed: paid once here and on another device", function()
	boot(); iap.load_catalog(); progress.save(); save.flush(); P.write = "fail"
	local dia, ids = progress.data.diamonds, nil
	iap.buy("gems_s", function() end)
	local device = mock.copy(mock.store)
	-- this device: the local copy already has the diamonds
	save._reset(); iap._reset(); P.write = "ok"
	progress.load((boot())); iap.load_catalog(); eq(progress.data.diamonds, dia + 100)
	local receipt = mock.copy(P.owned)
	iap.restore(function(r) ids = r end); eq(#ids, 0); eq(progress.data.diamonds, dia + 100); eq(#P.owned, 0); eq(P.cloud.diamonds, dia + 100)
	-- another device: the cloud knows nothing, the receipt is still there
	mock.store = {}; P.owned = receipt; P.cloud.diamonds, P.cloud.iap_tokens = dia, {}
	save._reset(); iap._reset(); progress.load((boot())); iap.load_catalog()
	iap.restore(function(r) ids = r end); eq(#ids, 1); eq(progress.data.diamonds, dia + 100); eq(#P.owned, 0)
	mock.store = device
end)

test("buy: a second tap while the payment window is open is ignored", function()
	boot(); iap.load_catalog(); P.pay = "lost"
	iap.buy("gems_s", function() end)
	local got; iap.buy("gems_s", function(s) got = s end); eq(got, "busy"); eq(logged("pay:gems_s"), 1)
end)

test("clock: the device time does not move it", function()
	local perf, server = 5000, nil
	html5 = { run = function() return server and "s" .. server or "p" .. perf end }
	local real, shift = os.time, 0
	os.time = function(t) return t and real(t) or real() + shift end
	local a = platform.clock()
	shift, perf = 7 * 86400, perf + 60000; platform.tick(); eq(platform.clock(), a + 60)
	server = 1.8e12; platform.tick(); eq(platform.clock(), 1.8e9)
	html5, os.time = nil, real
end)

test("buy: cancel gives nothing and does not block the next try", function()
	boot(); iap.load_catalog(); P.pay = "cancel"
	local dia, got = progress.data.diamonds, nil
	iap.buy("gems_s", function(s) got = s end); eq(got, "cancel"); eq(progress.data.diamonds, dia)
	P.pay = "ok"; iap.buy("gems_s", function(s) got = s end); eq(got, "ok")
end)

test("buy: the page closed after payment, the next start delivers once", function()
	boot(); iap.load_catalog(); P.pay = "lost"
	local dia, ids = progress.data.diamonds, nil
	iap.buy("gems_m", function() error("no answer expected") end); eq(progress.data.diamonds, dia)
	iap._reset(); iap.load_catalog()
	iap.restore(function(r) ids = r end); eq(#ids, 1); eq(progress.data.diamonds, dia + 340)
	iap.restore(function(r) ids = r end); eq(#ids, 0); eq(progress.data.diamonds, dia + 340)
end)

test("forever products: kept, restored on a new device, never paid twice", function()
	boot(); iap.load_catalog()
	iap.buy("no_ads", function() end); assert(progress.no_ads()); eq(iap.available("no_ads"), false); eq(#P.owned, 1)
	local dia = progress.data.diamonds
	iap.restore(); eq(progress.data.diamonds, dia)
	progress.load(nil); eq(progress.no_ads(), false)
	iap.restore(); assert(progress.no_ads())
end)

test("every product can be granted and changes something", function()
	for _, p in ipairs(products.LIST) do
		progress.load(nil); progress.data.gold = 0
		assert(progress.grant_product(p.id, "t_" .. p.id), p.id)
		eq(progress.grant_product(p.id, "t_" .. p.id), false)
	end
end)

test("no purchases while the cloud is blocked", function()
	boot(); progress.save(); save.flush(); P.read = "fail"; boot(); iap.load_catalog()
	local got; iap.buy("gems_s", function(s) got = s end); eq(got, "unavailable")
end)

print(string.format("test_platform: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
