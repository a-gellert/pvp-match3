-- State for browser tests (tools/web_smoke.js): window.__game = { screen, tab, popup, buttons, ... }.
-- Works only when the page has set window.__smoke; players never pay for it.
local progress = require "main.modules.progress"
local quests = require "main.modules.quests"

local M = {}
local on
local t = 0

local function enabled()
	if on == nil then
		on = false
		if html5 and json then
			local ok, v = pcall(html5.run, "window.__smoke ? '1' : '0'")
			on = ok and v == "1"
		end
	end
	return on
end

function M.tick(app, dt)
	if not enabled() then return end
	t = t + dt
	if t < 0.2 then return end
	t = 0
	local ui = package.loaded["main.gui.ui"]
	local d, s = progress.data, app.session
	local snap = {
		screen = app.screen, tab = app.tab, popup = app.popup and app.popup.kind or "", vw = app.vw, vh = app.vh,
		buttons = ui.hit_list(app.popup and "popup" or "screen"),
		gold = d.gold, diamonds = d.diamonds, prestige = d.prestige, stage = d.max_stage_unlocked, chests = #d.chests,
		battles = d.stats.battles, wins = d.stats.wins, day = quests.today(),
		run = { step = d.survival.step, hp = d.survival.hp, relics = #progress.survival_relic_ids() },
	}
	if app.screen == "battle" and s then
		snap.battle = { mode = s.mode, status = s.status, turn = s.turn, round = s.turn_num, php = s.player.hp, pmax = s.player.max_hp, ehp = s.enemy.hp }
	end
	pcall(function() html5.run("window.__game = " .. json.encode(snap)) end)
end

return M
