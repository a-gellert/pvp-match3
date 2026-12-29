-- The portal (Yandex Games through Playgama Bridge): gameplay marks, ads, pause and sound commands,
-- server clock, rating request. Purchases live in iap.lua, saves in save.lua, records in leaderboard.lua.
--
-- Yandex rules kept here:
--   * GameplayAPI.start / stop alternate and never repeat, an ad always stops gameplay first;
--   * the game is silent and frozen while an ad is on screen or the portal asks for a pause;
--   * a reward is given only after the "rewarded" state, never for a closed or failed video;
--   * interstitials only between fights, with our own gap on top of the portal's.
local bridge = require "main.modules.bridge"
local audio = require "main.modules.audio"
local config = require "main.modules.config"

local M = {}

local OPEN_TIMEOUT = 8      -- the portal did not open the ad: go on
local INTER_TIMEOUT = 120
local REWARD_TIMEOUT = 240

local st

local function reset()
	st = { inited = false, ready = false, gameplay = false, host_pause = false, host_mute = false, ad = nil, watchdog = 0, last_ad = nil }
end
reset()
M._reset = reset -- for tests

local function now()
	local s = rawget(_G, "socket")
	return s and s.gettime and s.gettime() or os.time()
end

local function send(name)
	local b = bridge.get()
	local msg = b and b.PLATFORM_MESSAGE and b.PLATFORM_MESSAGE[name]
	if msg then bridge.call("platform", "send_message", msg) end
end

local function sync_sound() audio.ad_mute(st.ad ~= nil or st.host_pause or st.host_mute) end

-- ---------------------------------------------------------------- lifecycle
function M.game_ready()
	if st.ready then return end
	st.ready = true
	send("GAME_READY")
end

function M.gameplay_start()
	if st.gameplay or st.ad or st.host_pause or not st.ready then return end
	st.gameplay = true
	send("GAMEPLAY_STARTED")
end

function M.gameplay_stop()
	if not st.gameplay then return end
	st.gameplay = false
	send("GAMEPLAY_STOPPED")
end

function M.is_gameplay() return st.gameplay end
function M.is_ad_active() return st.ad ~= nil end
-- The world must stand still: an ad, or the portal has paused the game (hidden tab, system dialog).
function M.is_frozen() return st.ad ~= nil or st.host_pause end

-- ---------------------------------------------------------------- ads
local finish

local function arm(sec)
	st.watchdog = st.watchdog + 1
	local token = st.watchdog
	if not timer then return end
	timer.delay(sec, false, function()
		if token == st.watchdog and st.ad then finish(st.ad.rewarded) end
	end)
end

finish = function(ok)
	local ad = st.ad
	if not ad then return end
	st.ad = nil
	st.watchdog = st.watchdog + 1
	st.last_ad = now()
	sync_sound()
	ad.done(ok and true or false)
end

local function begin(kind, done)
	st.ad = { kind = kind, done = done, rewarded = false }
	M.gameplay_stop()
	sync_sound()
	arm(OPEN_TIMEOUT)
end

local function on_state(kind, s)
	local ad = st.ad
	if not ad or ad.kind ~= kind then return end
	if s == "opened" then arm(kind == "rewarded" and REWARD_TIMEOUT or INTER_TIMEOUT)
	elseif s == "rewarded" then ad.rewarded = true
	elseif s == "closed" then finish(kind == "interstitial" or ad.rewarded)
	elseif s == "failed" then finish(ad.rewarded) end
end

-- battle_no: number of the fight about to start. on_done is called exactly once, shown or not.
function M.interstitial(battle_no, no_ads, on_done)
	local recent = st.last_ad and now() - st.last_ad < config.INTERSTITIAL.gap
	if no_ads or recent or st.ad or (battle_no or 1) < config.INTERSTITIAL.first_battle
		or not bridge.is("advertisement", "is_interstitial_supported") then
		on_done(false)
		return
	end
	begin("interstitial", on_done)
	if not bridge.call("advertisement", "show_interstitial", "before_battle") then finish(false) end
end

function M.rewarded_supported()
	if not bridge.get() then return true end -- editor and desktop builds: the button path stays testable
	return bridge.is("advertisement", "is_rewarded_supported")
end

-- on_done(true) only for a video watched to the end.
function M.rewarded(placement, on_done)
	if st.ad then on_done(false); return end
	if not bridge.get() then on_done(true); return end
	if not M.rewarded_supported() then on_done(false); return end
	begin("rewarded", on_done)
	if not bridge.call("advertisement", "show_rewarded", placement) then finish(false) end
end

-- ---------------------------------------------------------------- start
-- on_pause(paused): the portal pauses or resumes the game
function M.init(on_pause)
	if st.inited then return end
	st.inited = true
	local b = bridge.get()
	if not b then return end
	local EV = b.EVENT_NAME or {}
	bridge.call("advertisement", "set_minimum_delay_between_interstitial", config.INTERSTITIAL.gap)
	bridge.call("advertisement", "on", EV.INTERSTITIAL_STATE_CHANGED, function(_, s) on_state("interstitial", s) end)
	bridge.call("advertisement", "on", EV.REWARDED_STATE_CHANGED, function(_, s) on_state("rewarded", s) end)
	bridge.call("platform", "on", EV.PAUSE_STATE_CHANGED, function(_, paused)
		paused = paused == true
		if paused == st.host_pause then return end
		if paused then M.gameplay_stop() end
		st.host_pause = paused
		sync_sound()
		if on_pause then on_pause(paused) end
	end)
	bridge.call("platform", "on", EV.AUDIO_STATE_CHANGED, function(_, on)
		st.host_mute = on == false
		sync_sound()
	end)
	local ok, on = bridge.call("platform", "is_audio_enabled")
	if ok and on == false then st.host_mute = true; sync_sound() end
end

-- ---------------------------------------------------------------- analytics
-- Custom events for portal analytics: PokiSDK.measure on Poki, a no-op on the other portals.
function M.measure(category, what, action)
	if not bridge.get() then return end
	bridge.call("platform", "send_custom_message", category, { category = category, what = what, action = action })
end

function M.language()
	-- Poki reports the page locale (PokiSDK.getLanguage): more accurate than navigator.language.
	if html5 and html5.run then
		local ok, code = pcall(html5.run, "window.PokiSDK&&PokiSDK.getLanguage?PokiSDK.getLanguage():''")
		if ok and type(code) == "string" and code ~= "" then return code end
	end
	local ok, code = bridge.call("platform", "language")
	return ok and type(code) == "string" and code ~= "" and code or nil
end

-- Seconds that moving the device clock does not change: the server clock of the Yandex SDK (Bridge asks it
-- once and then adds the device time) or the browser's own counter since the page was opened.
-- Read at most once a frame: tick() is called by the app every update.
local CLOCK_JS = "(function(){var p=window.bridge&&bridge.platform,s=p&&p.sdk;"
	.. "return s&&s.serverTime?'s'+s.serverTime():'p'+performance.now()})()"
local clock = {}
function M.tick() clock.now = nil end
function M.clock()
	if not rawget(_G, "html5") then return os.time() end
	if not clock.now then
		local ok, v = pcall(html5.run, CLOCK_JS)
		local kind, ms = tostring(ok and v or ""):match("^(%a)([%d%.]+)$")
		local sec = math.floor((tonumber(ms) or 0) / 1000)
		if kind == "s" and sec > 1e9 then clock.now = sec
		elseif kind == "p" then
			clock.base = clock.base or os.time() - sec
			clock.now = clock.base + sec
		else return os.time() end
	end
	return clock.now
end

-- on_done(seconds to add to M.clock())
function M.sync_time(on_done)
	local called = false
	local function done(offset)
		if called then return end
		called = true
		on_done(offset)
	end
	local ok = bridge.call("platform", "get_server_time", function(_, t)
		t = tonumber(t)
		if t and t > 1e11 then t = t / 1000 end -- milliseconds
		done(t and math.floor(t - M.clock() + 0.5) or 0)
	end, function() done(0) end)
	if not ok then done(0) end
	if timer then timer.delay(4, false, function() done(0) end) end
end

-- The portal's own "rate the game" window; the portal decides whether to show it.
function M.rate_supported() return bridge.is("social", "is_rate_supported") end
function M.rate() bridge.call("social", "rate", function() end, function() end) end

return M
