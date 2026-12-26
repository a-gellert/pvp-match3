-- Tower tab (Druid scroll): the gauntlet (5 fights, carried HP, a run relic after every win) and the abyss
-- (endless ladder of floors, every floor pays once).
local ui = require "main.gui.ui"
local widgets = require "main.gui.widgets"
local config = require "main.modules.config"
local campaign = require "main.modules.campaign"
local progress = require "main.modules.progress"
local platform = require "main.modules.platform"
local i18n = require "main.modules.i18n"

local M = {}
local V4 = vmath.vector4

local function step_pips(parent, cx, y, step, total)
	local gap = 58
	local x0 = cx - (total - 1) * gap / 2
	for i = 1, total do
		local cleared, current = i < step, i == step
		local node = ui.box(parent, "badge_dot", x0 + (i - 1) * gap, y, 42, 42,
			cleared and ui.GOLD or (current and ui.PURPLE or V4(0.3, 0.34, 0.45, 0.9)))
		if current then ui.pulse(node, 1.16, 0.45) end
		ui.text(node, tostring(i), 0, 1, 20, cleared and ui.INK or ui.WHITE)
	end
end

local function hero_card(C, y, w, h, sprite, tint)
	local card = ui.slice(C, "panel_stone", 0, y - h / 2, w, h, ui.WHITE, 24)
	local art = ui.box(card, sprite, 0, 0, w - 16, h - 16, tint)
	gui.set_alpha(art, 0.55)
	ui.box(card, "vignette", 0, 0, w - 16, h - 16, V4(1, 1, 1, 0.8))
	return card
end

-- Buttons of the gauntlet: continue, a free run, or two ways to get one more today.
local function gauntlet_buttons(app, C, y, w)
	local bw = w - 120
	if progress.survival_active() then
		ui.btn(C, "btn_gold", 0, y - 42, bw, 84, i18n.t("SURVIVAL_CONTINUE"), 28, function() app.start_survival() end,
			{ icon = "icon_fire", icon_size = 46, pulse = true, id = "gauntlet" })
		return 84
	end
	if progress.survival_runs_left() > 0 then
		ui.btn(C, "btn_gold", 0, y - 42, bw, 84, i18n.t("SURVIVAL_START"), 28, function() app.start_survival() end,
			{ icon = "icon_fire", icon_size = 46, pulse = true, id = "gauntlet" })
		return 84
	end
	local cost = config.SURVIVAL.extra_cost
	local ad = progress.survival_ad_left() > 0 and platform.rewarded_supported()
	local half = ad and (bw - 16) / 2 or bw
	local can = progress.data.diamonds >= cost
	ui.btn(C, can and "btn_purple" or "btn_dark", ad and -half / 2 - 8 or 0, y - 42, half, 84, i18n.t("SURVIVAL_EXTRA", { n = cost }), 22, function()
		if can then app.start_survival(true) else ui.toast(app, i18n.t("NEED_DIAMONDS")) end
	end, { icon = "icon_diamond", icon_size = 40, id = "gauntlet_pay" })
	if ad then
		ui.btn(C, "btn_dark", half / 2 + 8, y - 42, half, 84, i18n.t("SURVIVAL_AD"), 22, function() app.reward_gauntlet_run() end,
			{ icon = "icon_ad", icon_size = 40, id = "gauntlet_ad" })
	end
	ui.label(C, i18n.t("SURVIVAL_TOMORROW"), 0, y - 104, 16, ui.DIM, w - 80)
	return 116
end

function M.build(app, parent, R)
	local d = progress.data
	local land = app.orient == "landscape"
	local w = math.min(R.w, land and 1100 or 720)
	local sc = ui.scroll(parent, R.cx, R.cy, R.w, R.h, "tower")
	local C = sc.content
	local y = -10
	local active = progress.survival_active()
	local total = config.SURVIVAL.battles

	-- Gauntlet
	local hh = 272
	local card = hero_card(C, y, w, hh, "arena_bg_void", V4(0.72, 0.6, 1, 0.7))
	local rays = ui.glow(ui.box(card, "rays", 0, 66, 280, 280, V4(0.8, 0.5, 1, 0.32)))
	ui.spin(rays, 11)
	ui.pulse(ui.icon(card, "icon_fire", 0, 76, 84), 1.12, 0.45)
	ui.label(card, i18n.t("SURVIVAL_TITLE"), 0, 18, 32, ui.GOLD, w - 80)
	ui.label(card, i18n.t("SURVIVAL_SUB"), 0, -20, 17, ui.BONE, w - 80, { lines = 2 })
	step_pips(card, 0, -64, active and progress.survival_step() or 1, total)
	local mx = progress.hero_hp()
	local hp = active and math.max(1, d.survival.hp or mx) or mx
	local bar = ui.bar(card, 0, -108, w - 120, 26, hp / math.max(1, mx), ui.GREEN, { text = hp .. " / " .. mx, text_size = 16 })
	ui.box(bar.bg, "icon_heart", -(w - 120) / 2 - 6, 0, 32, 32)
	y = y - hh - 16
	y = y - gauntlet_buttons(app, C, y, w) - 16

	widgets.section(C, i18n.t("SURVIVAL_REWARD"), 0, y - 23, w, "chest_royal")
	widgets.reward_row(C, { gold = config.SURVIVAL.gold, diamonds = config.SURVIVAL.diamonds, chest = config.SURVIVAL.chest }, 0, y - 80, 38)
	ui.label(C, i18n.t("SURVIVAL_BEST", { n = d.survival.best or 0 }), 0, y - 120, 16, ui.PRESTIGE, w - 80)
	y = y - 146

	-- Relics of the current run
	if active then
		local n = #config.RELICS
		local tw = math.min(88, (w - 40) / n - 6)
		for i, r in ipairs(config.RELICS) do
			local has = progress.survival_has_relic(r.id)
			local box = ui.slice(C, has and "card_epic" or "panel_dark", (i - (n + 1) / 2) * (tw + 6), y - tw / 2, tw, tw, ui.WHITE, 14)
			ui.icon(box, r.sprite, 0, 0, tw * 0.6, has and ui.WHITE or V4(0.4, 0.42, 0.5, 0.9))
			if has then ui.box(box, "icon_check", tw / 2 - 12, tw / 2 - 12, 22, 22) end
		end
		y = y - tw - 10
		ui.label(C, i18n.t("SURVIVAL_RELIC_HINT", { n = #progress.survival_relic_ids() }), 0, y - 8, 15, ui.DIM, w - 60)
		y = y - 34
	end

	-- Abyss
	local open = progress.abyss_unlocked()
	local ah = open and 250 or 170
	local floor = d.abyss + 1
	local ab = hero_card(C, y, w, ah, "arena_bg_lava", open and V4(0.75, 0.7, 1, 0.8) or V4(0.35, 0.36, 0.45, 0.8))
	ui.label(ab, i18n.t("ABYSS_TITLE"), 0, ah / 2 - 38, 30, open and ui.PRESTIGE or ui.DIM, w - 80)
	if open then
		local e = campaign.abyss_enemy(floor)
		ui.bob(ui.icon(ab, e.face, -w / 2 + 80, -4, 100), 4, 0.9)
		ui.label(ab, i18n.t("ABYSS_SUB"), 0, ah / 2 - 66, 16, ui.BONE, w - 80)
		ui.label(ab, i18n.t("ABYSS_FLOOR", { n = floor }) .. (e.boss and ("  " .. i18n.t("BOSS")) or ""), -w / 2 + 150, 26, 22, ui.GOLD, w - 190, { pivot = gui.PIVOT_W })
		local mine, need = progress.rating(), campaign.abyss_rating(floor)
		ui.label(ab, i18n.t("POWER_VS", { a = mine, b = need }), -w / 2 + 150, -3, 17,
			mine >= need and ui.GREEN or (mine >= need * 0.85 and ui.YELLOW or ui.RED), w - 190, { pivot = gui.PIVOT_W })
		widgets.reward_row(ab, campaign.abyss_reward(floor), -w / 2 + 270, -38, 30)
		ui.btn(ab, "btn_crimson", w / 2 - 140, -ah / 2 + 52, 230, 70, i18n.t("FIGHT"), 26, function() app.start_abyss() end,
			{ icon = "icon_pvp", icon_size = 40, id = "abyss" })
		ui.label(ab, i18n.t("ABYSS_NEXT", { n = math.ceil(floor / 10) * 10 }), -w / 2 + 36, -ah / 2 + 40, 16, ui.DIM, w - 330, { pivot = gui.PIVOT_W })
	else
		ui.icon(ab, "icon_lock", 0, 0, 44)
		ui.label(ab, i18n.t("ABYSS_LOCKED", { n = config.ABYSS.unlock_stage - 1 }), 0, -48, 18, ui.DIM, w - 80)
	end
	y = y - ah - 20
	sc.set_height(-y + 10)
end

return M
