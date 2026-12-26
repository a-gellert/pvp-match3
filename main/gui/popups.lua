-- Modal popups (Druid popup layer: blocker + back handler): win / lose, chest opening sequence, chest odds,
-- card details, arena search, stage info, trophy road, daily calendar, rewards, league up, level up,
-- profile, settings / pause. Season pass, talents, leaders, purchases: see meta_popups.lua.
local ui = require "main.gui.ui"
local widgets = require "main.gui.widgets"
local config = require "main.modules.config"
local squads = require "main.modules.squads"
local campaign = require "main.modules.campaign"
local progress = require "main.modules.progress"
local quests = require "main.modules.quests"
local platform = require "main.modules.platform"
local fights = require "main.modules.fights"
local meta_popups = require "main.gui.meta_popups"
local i18n = require "main.modules.i18n"
local audio = require "main.modules.audio"
local loader = require "main.modules.loader"
local battle = require "main.modules.battle"

local M = {}
local V3 = vmath.vector3
local V4 = vmath.vector4

local B = {} -- builders by kind

-- ---------------------------------------------------------------- frame helpers
local function backdrop(app, alpha)
	local root = ui.pane(app.popup_layer, 0, 0)
	app.popup_root = root
	local bg = ui.box(root, "square", app.vw / 2, app.vh / 2, app.vw, app.vh, V4(0.02, 0.03, 0.06, alpha or 0.8))
	ui.fade_in(bg, 0.18)
	ui.druid:new_blocker(bg)
	ui.druid:new_back_handler(function() ui.defer(function() M.on_back(app) end) end)
	return root
end

local function panel_size(app, w, h)
	return math.min(w, app.vw - 24), math.min(h, app.vh - 40)
end

local function panel(root, app, w, h, title, sprite)
	w, h = panel_size(app, w, h)
	local holder = ui.pane(root, app.vw / 2, app.vh / 2)
	local p = ui.slice(holder, sprite or "panel_stone", 0, 0, w, h, ui.WHITE, 24)
	ui.pop(holder, 0.8, 1, 0.26)
	if title then
		local rib = ui.slice(p, "btn_crimson", 0, h / 2 - 2, math.min(w - 60, 420), 62, ui.WHITE, 18)
		ui.label(rib, title, 0, 4, 30, ui.WHITE, math.min(w - 60, 420) - 36)
	end
	return p, w, h
end

local function close_btn(app, p, w, h, fn)
	ui.btn(p, "btn_round", w / 2 - 20, h / 2 - 20, 56, 56, "", 16, fn or function() app.close_popup() end, { icon = "icon_close", icon_size = 26 })
end

local function hub_collect(app, kind, x, y, n)
	local hub = package.loaded["main.gui.hub_view"]
	if app.screen == "hub" and hub and hub.collect_fx then hub.collect_fx(kind, x, y, n) end
end

-- Open a chest result popup or a plain reward popup depending on what was granted.
local function show_reward(app, reward, chest_res, title)
	if chest_res then
		app.open_popup("chest", chest_res)
	else
		app.open_popup("reward", { reward = reward, title = title })
	end
end

-- ---------------------------------------------------------------- win / lose
-- Row of "icon +N" chips centred at y. list: { {sprite, number, colour}, ... }; the first number counts up.
local function chips(p, y, w, list)
	local step = math.min(190, (w - 60) / #list)
	for i, c in ipairs(list) do
		local x = (i - (#list + 1) / 2) * step
		ui.box(p, c[1], x - 46, y, 50, 50)
		local sign = c[2] >= 0 and "+" or ""
		local n = ui.text(p, sign .. c[2], x + 26, y, 31, c[3])
		if i == 1 and c[2] > 0 then ui.count_up(n, 0, c[2], 0.8, function(v) return "+" .. v end) end
	end
end

B.win = function(app, root, data)
	local s = app.session
	local d = progress.data
	local opened = data.opened and #data.opened > 0 and data.opened or nil
	local xp = d.onboarding_done and (data.pass_xp or 0) or 0
	-- Fit the panel to its content: header + stars + rewards + optional rows + button block.
	local need_h = 120 + 130 + 66 + 218
		+ (((data.streak_bonus or 0) > 0 or data.trial) and 46 or 0)
		+ (data.speed_tip and 40 or 0)
		+ (data.is_survival and 50 or 0)
		+ (data.stars and 60 or 0)
		+ (data.chest_rarity and 110 or 0)
		+ (data.chest_limit and 44 or 0)
		+ (opened and 92 or 0)
		+ ((data.stats or xp > 0) and 40 or 0)
	local p, w, h = panel(root, app, 600, math.max(600, need_h), i18n.t("VICTORY"))
	local rays = ui.glow(ui.box(p, "rays", 0, h / 2 - 150, 520, 520, V4(1, 0.85, 0.45, 0.35)))
	ui.spin(rays, 12)
	ui.confetti(app.popup_root, app.vw / 2, app.vh + 40, app.vw, 50)
	audio.play("win")
	local y = h / 2 - 120

	if data.stars then
		for k = 1, 3 do
			local sx = (k - 2) * 120
			local sy = y - (k == 2 and 20 or 0)
			ui.box(p, "icon_star_empty", sx, sy, 100, 100)
			if k <= data.stars then
				ui.after(0.35 + k * 0.32, function()
					local star = ui.box(p, "icon_star", sx, sy, 100, 100)
					ui.pop(star, 2.2, 1, 0.3)
					ui.burst(p, sx, sy, 10, ui.GOLD, 90, 24)
					audio.play("star", 0.9, 0.9 + k * 0.12)
				end)
			end
		end
	else
		local face = ui.box(p, "face_hero", 0, y - 20, 140, 140)
		ui.bob(face, 6, 0.8)
	end
	y = y - 130

	local list = { { "icon_gold", data.gold or 0, ui.GOLD } }
	if (data.prestige_delta or 0) ~= 0 then list[#list + 1] = { "icon_prestige", data.prestige_delta, ui.PRESTIGE } end
	local dia = data.trial and data.trial.diamonds or data.diamonds or 0
	if dia > 0 then list[#list + 1] = { "icon_diamond", dia, ui.DIAMOND } end
	chips(p, y, w, list)
	y = y - 66

	local function fire_line(str)
		ui.pulse(ui.box(p, "icon_fire", -w / 2 + 70, y, 40, 40), 1.15, 0.35)
		ui.label(p, str, 20, y, 20, ui.GOLD, w - 180)
		y = y - 46
	end
	if data.trial then
		fire_line(i18n.t("TRIAL_STREAK", { n = data.trial.streak }))
	elseif (data.streak_bonus or 0) > 0 then
		fire_line(i18n.t("STREAK_BONUS", { n = data.streak, g = data.streak_bonus }))
	end
	if data.is_survival then fire_line(i18n.t("GAUNTLET_COMPLETE_FMT", { a = data.step or 0, b = data.total or 0 })) end
	if data.speed_tip then
		ui.label(p, i18n.t("SPEED_TIP"), 0, y - 2, 16, ui.DIM, w - 70)
		y = y - 40
	end
	if data.stars then
		local have, need = progress.star_chest_progress()
		local cur_need = config.STAR_CHEST_EVERY
		local cur_have = math.min(cur_need, math.max(0, have - (need - cur_need)))
		local ready = progress.star_chest_ready()
		local sc_b = ui.slice(p, ready and "card_rare" or "panel_dark", 0, y - 24, w - 80, 52, ui.WHITE, 14)
		ui.box(sc_b, "icon_star", -(w - 80) / 2 + 28, 0, 34, 34)
		local bar_w = w - 230
		local txt = ready and i18n.t("STAR_CHEST_READY") or (i18n.t("STAR_CHEST") .. ": " .. cur_have .. " / " .. cur_need)
		ui.bar(sc_b, -(w - 80) / 2 + 52 + bar_w / 2, 0, bar_w, 26, math.min(1, cur_have / cur_need), ui.YELLOW, { text = txt, text_size = 15, text_color = ui.WHITE })
		local rarity = ((d.star_chests or 0) + 1) % 3 == 0 and "royal" or "silver"
		local sc_ic = ui.icon(sc_b, config.CHESTS[rarity].sprite, (w - 80) / 2 - 28, 0, 42)
		if ready then ui.pulse(sc_ic, 1.15, 0.35) end
		y = y - 60
	end
	if data.chest_rarity then
		-- every chest is kept: the ones that do not fit the hub wait in the queue
		local cb = ui.slice(p, "panel_dark", 0, y - 34, w - 80, 96, ui.WHITE, 16)
		local ci = ui.icon(cb, config.CHESTS[data.chest_rarity].sprite, -(w - 80) / 2 + 60, 0, 80)
		ui.bob(ci, 5, 0.6)
		local waiting = (data.chest_slot or 1) - config.MAX_CHEST_SLOTS
		local str = i18n.t("CHEST_GOT", { name = i18n.t("CHEST_" .. data.chest_rarity) })
		if waiting > 0 then str = str .. "\n" .. i18n.t("CHEST_QUEUE", { n = waiting }) end
		ui.label(cb, str, 30, 0, 20, ui.BONE, w - 240, { lines = 2 })
		y = y - 110
	elseif data.chest_limit then
		ui.label(p, i18n.t("CHEST_LIMIT"), 0, y - 8, 16, ui.DIM, w - 70, { lines = 2 })
		y = y - 44
	end
	if opened then
		local ob = ui.slice(p, "card_epic", 0, y - 32, w - 80, 80, ui.WHITE, 16)
		ui.label(ob, i18n.t("SQUADS_OPENED"), -(w - 80) / 2 + 24, 0, 17, ui.GOLD, (w - 80) * 0.5, { pivot = gui.PIVOT_W, lines = 2 })
		for i, id in ipairs(opened) do ui.icon(ob, squads.get(id).sprite, (w - 80) / 2 - 48 - (i - 1) * 74, 0, 68) end
		y = y - 92
	end
	if data.stats or xp > 0 then
		local parts = {}
		if data.stats then parts[1] = i18n.t("STATS_LINE", { d = data.stats.damage or 0, c = data.stats.max_combo or 0, s = data.stats.skills or 0 }) end
		if xp > 0 then parts[#parts + 1] = i18n.t("PASS_XP", { n = xp }) end
		ui.label(p, table.concat(parts, "  |  "), 0, y - 4, 18, ui.DIM, w - 60)
	end
	if not data.followups_queued then
		data.followups_queued = true
		if data.league_up then app.queue_popup("league") end
	end

	-- Buttons
	local by = -h / 2 + 150
	local mode = s and s.mode
	local is_camp = mode == "campaign" and not data.heroic
	local can_next = is_camp and (data.stage_id or 0) < campaign.COUNT
	local function to_hub(tab)
		return function()
			app.close_popup(true)
			app.show_hub(tab or "home")
		end
	end
	if d.onboarding_step == 0 and not d.onboarding_done and can_next then
		-- Seamless first 3 battles: straight into the next fight without Hub bounce.
		ui.btn(p, "btn_gold", 0, by - 36, w - 120, 82, i18n.t("NEXT_GO"), 30, function()
			app.next_stage(data.stage_id)
		end, { icon = "icon_play", icon_size = 44, pulse = true, id = "next" })
		return
	elseif not d.onboarding_done then
		-- Stage 3 won: open the Hub with chests, cards and prestige unlocked.
		ui.btn(p, "btn_gold", 0, by - 36, w - 120, 82, i18n.t("OPEN_HUB"), 30, to_hub(), { icon = "icon_cards", icon_size = 44, pulse = true, id = "to_hub" })
		return
	end
	-- Primary action: the next fight of the same mode
	local label, icon, fn = "CONTINUE", nil, to_hub()
	if mode == "pvp" then
		label, icon = "NEXT_OPPONENT", "icon_play"
		fn = function() app.close_popup(true); app.start_pvp_search() end
	elseif mode == "abyss" then
		label, icon = "ABYSS_NEXT_FLOOR", "icon_play"
		fn = function() app.close_popup(true); app.start_abyss() end
	elseif data.is_survival then
		if progress.survival_runs_left() > 0 then
			label, icon = "SURVIVAL_AGAIN", "icon_fire"
			fn = function() app.close_popup(true); app.start_survival() end
		else
			fn = to_hub("tower")
		end
	elseif data.heroic then
		if progress.heroic_open(#d.heroic + 1) and #d.heroic < campaign.COUNT then
			label, icon = "NEXT_STAGE", "icon_play"
			fn = function() app.next_stage(nil, true) end
		else
			fn = to_hub("map")
		end
	elseif can_next then
		label, icon = "NEXT_STAGE", "icon_play"
		fn = function() app.next_stage(data.stage_id) end
	elseif is_camp then
		fn = to_hub("map")
	end
	ui.btn(p, "btn_gold", 0, by, w - 120, 76, i18n.t(label), 28, fn, { icon = icon, icon_size = 40, pulse = true, id = "next" })

	local half = (w - 140) / 2
	if not data.doubled and (data.gold or 0) > 0 and platform.rewarded_supported() then
		ui.btn(p, "btn_dark", -half / 2 - 10, by - 88, half, 66, i18n.t("TO_HUB"), 22, to_hub(), { id = "to_hub" })
		ui.btn(p, "btn_purple", half / 2 + 10, by - 88, half, 66, i18n.t("DOUBLE_GOLD", { n = data.gold }), 22, function()
			app.reward_double_gold(data)
		end, { icon = "icon_ad", icon_size = 30, id = "double_gold" })
	else
		ui.btn(p, "btn_dark", 0, by - 88, w - 140, 66, i18n.t("TO_HUB"), 22, to_hub(), { id = "to_hub" })
	end
end

B.lose = function(app, root, data)
	local s = app.session
	local d = progress.data
	local is_ob = not d.onboarding_done and d.onboarding_step == 0
	local revive = data.can_revive and not is_ob
	local need_h = 262 + (data.survival and 80 or 0) + (data.weak_next and 44 or 0) + (revive and 306 or 200)
	local p, w, h = panel(root, app, 580, need_h, i18n.t("DEFEAT"))
	audio.play("lose")
	local face = ui.box(p, "face_hero", 0, h / 2 - 130, 110, 110, V4(0.7, 0.6, 0.65, 1))
	ui.shake(face, 12)
	local y = h / 2 - 215
	local list = {}
	if (data.gold or 0) > 0 then list[1] = { "icon_gold", data.gold, ui.GOLD } end
	if (data.prestige_delta or 0) ~= 0 then list[#list + 1] = { "icon_prestige", data.prestige_delta, ui.RED } end
	if #list > 0 then chips(p, y, w, list) end
	y = y - 46
	if data.survival then
		local sb = ui.slice(p, "card_epic", 0, y - 30, w - 80, 58, ui.WHITE, 14)
		ui.label(sb, i18n.t("SURVIVAL_OVER"), 0, 13, 20, ui.GOLD, w - 120)
		ui.label(sb, i18n.t("SURVIVAL_REACHED_FMT", { n = data.reached or 0 }), 0, -13, 15, ui.BONE, w - 120)
		y = y - 80
	end
	if data.weak_next then
		ui.label(p, i18n.t("WEAKEN_NEXT", { n = math.floor(data.weak_next * 100 + 0.5) }), 0, y - 14, 18, ui.GREEN, w - 60, { lines = 2 })
		y = y - 44
	end

	local back_tab = data.survival and "tower" or "cards"
	local half = (w - 140) / 2
	if revive then
		local rcard = ui.slice(p, "card_rare", 0, y - 48, w - 70, 92, ui.WHITE, 16)
		local r_glow = ui.glow(ui.box(rcard, "glow", 0, 0, w - 60, 102, V4(1, 0.8, 0.35, 0.25)))
		ui.pulse(r_glow, 1.05, 0.8)
		local ic = ui.icon(rcard, "icon_heart", -(w - 70) / 2 + 38, 0, 46)
		ui.bob(ic, 4, 0.7)
		local streak = d.streak or 0
		local desc = i18n.t("REVIVE_DESC")
		if s and s.mode == "pvp" and streak > 0 then
			desc = desc .. " • " .. i18n.t("REVIVE_STREAK_SAVED", { n = streak })
		end
		ui.label(rcard, i18n.t("REVIVE_TITLE"), 20, 16, 21, ui.GOLD, w - 160)
		ui.label(rcard, desc, 20, -14, 16, ui.WHITE, w - 160)

		-- the free way on (RETRY) is as big as the one for a video
		local by = -h / 2 + 145
		ui.btn(p, "btn_gold", -half / 2 - 10, by, half, 74, i18n.t("RETRY"), 26, function()
			app.retry_battle()
		end, { icon = "icon_play", icon_size = 36, id = "retry" })
		ui.btn(p, "btn_purple", half / 2 + 10, by, half, 74, i18n.t("REVIVE_BTN"), 25, function()
			app.reward_second_chance()
		end, { icon = "icon_ad", icon_size = 34, id = "revive" })
		ui.btn(p, "btn_dark", 0, by - 82, w - 140, 58, i18n.t("TO_HUB"), 22, function()
			app.leave_battle(back_tab)
		end, { id = "to_hub" })
		return
	end
	local tips = { "TIP_1", "TIP_2", "TIP_3", "TIP_4", "TIP_5" }
	ui.label(p, i18n.t(tips[math.random(1, #tips)]), 0, y - 36, 19, ui.DIM, w - 70, { lines = 2 })
	local by = -h / 2 + 68
	if is_ob then
		ui.btn(p, "btn_gold", 0, by, w - 140, 76, i18n.t("RETRY"), 26, function()
			app.retry_battle()
		end, { pulse = true, icon = "icon_play", icon_size = 38, id = "retry" })
	elseif data.survival then
		ui.btn(p, "btn_gold", 0, by, w - 140, 76, i18n.t("CONTINUE"), 26, function() app.leave_battle(back_tab) end, { id = "to_hub" })
	else
		ui.btn(p, "btn_gold", -half / 2 - 10, by, half, 76, i18n.t("RETRY"), 26, function()
			app.retry_battle()
		end, { icon = "icon_play", icon_size = 36, id = "retry" })
		ui.btn(p, "btn_dark", half / 2 + 10, by, half, 76, i18n.t("TO_HUB"), 24, function()
			app.leave_battle(back_tab)
		end, { id = "to_hub" })
	end
end

-- ---------------------------------------------------------------- chests
B.chest = function(app, root, data)
	local vw, vh = app.vw, app.vh
	local cx, cy = vw / 2, vh / 2 + math.min(160, vh * 0.15)
	local rays = ui.glow(ui.box(root, "rays", cx, cy, 620, 620, V4(1, 0.85, 0.45, 0)))
	ui.spin(rays, 10)
	local def = config.CHESTS[data.rarity or "wood"]
	local chest = ui.icon(root, def.sprite, cx, cy, 220)
	ui.pop(chest, 0.2, 1, 0.35)
	local title = ui.label(root, i18n.t("CHEST_" .. (data.rarity or "wood")), cx, cy + 160, 34, ui.GOLD, vw - 60)
	local shakes = { 6, 10, 16 }
	for k, amp in ipairs(shakes) do
		ui.after(0.35 + (k - 1) * 0.28, function()
			audio.play("flip", 0.8, 0.8 + k * 0.1)
			ui.shake(chest, (k % 2 == 0) and amp or -amp)
			ui.burst(root, cx, cy, 4 + k * 2, ui.GOLD, 120, 20)
		end)
	end
	local t_open = 0.35 + #shakes * 0.28 + 0.1
	ui.after(t_open, function()
		audio.play("chest")
		ui.flash(root, vw, vh, V4(1, 0.9, 0.6, 0.6), 0.4)
		ui.ring(root, cx, cy, 500, ui.GOLD, 0.5)
		ui.burst(root, cx, cy, 24, ui.GOLD, 260, 30)
		ui.confetti(root, cx, vh + 40, vw, 40)
		gui.animate(rays, "color.w", 0.4, gui.EASING_OUTQUAD, 0.4)
		gui.animate(rays, "position.y", vh / 2, gui.EASING_OUTQUAD, 0.4)
		gui.animate(chest, "scale", V3(1.5, 1.5, 1), gui.EASING_OUTQUAD, 0.25)
		gui.animate(chest, "color.w", 0, gui.EASING_INQUAD, 0.3, 0.05)
		gui.animate(title, "color.w", 0, gui.EASING_INQUAD, 0.2)
	end)

	-- Gold + cards reveal (grid centred on screen, gold above, claim below)
	ui.after(t_open + 0.3, function()
		local drops = data.drops or {}
		local land = app.orient == "landscape"
		local cols = math.max(1, math.min(#drops, land and 6 or 4))
		local cw, ch = land and 170 or 150, land and 210 or 196
		local rows = math.ceil(#drops / cols)
		local grid_h = rows * ch + (rows - 1) * 14
		local top = vh / 2 + grid_h / 2 - ch / 2 + 20
		local gy = top + ch / 2 + 64
		ui.box(root, "icon_gold", cx - 70, gy, 64, 64)
		local gl = ui.text(root, "+0", cx + 30, gy, 44, ui.GOLD)
		ui.count_up(gl, 0, data.gold or 0, 0.6, function(v) return "+" .. v end)
		audio.play("coin")
		for i, dr in ipairs(drops) do
			local r = math.floor((i - 1) / cols)
			local c = (i - 1) % cols
			local in_row = math.min(cols, #drops - r * cols)
			local x = cx + (c - (in_row - 1) / 2) * (cw + 14)
			local y = top - r * (ch + 14)
			ui.after(0.25 + (i - 1) * 0.22, function()
				local sq = squads.get(dr.id)
				local holder = ui.pane(root, x, y)
				local glow = ui.glow(ui.box(holder, "glow", 0, 0, cw * 1.6, ch * 1.4, ui.RARITY_COLOR[sq.rarity]))
				gui.set_alpha(glow, sq.rarity == "common" and 0.15 or 0.45)
				local card = ui.slice(holder, ui.RARITY_FRAME[sq.rarity], 0, 0, cw, ch, ui.WHITE, 18)
				ui.icon(card, sq.sprite, 0, 18, math.min(cw - 30, 110))
				ui.label(card, i18n.t("SQ_" .. sq.id), 0, -ch / 2 + 46, 15, ui.BONE, cw - 12)
				ui.text(card, "+" .. dr.count, 0, -ch / 2 + 20, 24, ui.GREEN)
				if dr.sold then -- copies of a maxed squad became gold
					ui.text(card, "+" .. dr.sold, 12, ch / 2 - 22, 18, ui.GOLD)
					ui.icon(card, "icon_gold", -26, ch / 2 - 22, 24)
				elseif dr.unlocked_now then
					local tag = ui.slice(card, "btn_crimson", 0, ch / 2 - 4, 90, 30, ui.WHITE, 10)
					ui.text(tag, i18n.t("NEW"), 0, 2, 16, ui.WHITE)
					ui.pulse(tag, 1.12, 0.35)
				end
				gui.set_scale(holder, V3(0.05, 1.1, 1))
				gui.animate(holder, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.3)
				audio.play("flip", 0.8, 1 + math.min(4, (sq.rarity == "legendary" and 4 or (sq.rarity == "epic" and 2 or 0))) * 0.1)
				if sq.rarity == "epic" or sq.rarity == "legendary" then
					ui.burst(root, x, y, 14, ui.RARITY_COLOR[sq.rarity], 140, 26)
					audio.play("star")
				end
			end)
		end
		local t_end = 0.25 + #drops * 0.22 + 0.3
		ui.after(t_end, function()
			local by = math.max(64, top - (rows - 1) * (ch + 14) - ch / 2 - 64)
			ui.btn(root, "btn_gold", cx, by, 320, 82, i18n.t("CLAIM"), 30, function()
				app.close_popup()
				app.rebuild()
				hub_collect(app, "gold", cx, gy, 8)
			end, { pulse = true, id = "claim" })
		end)
	end)
end

-- What a chest holds and the chance of every rarity, before anything is paid.
B.chest_info = function(app, root, data)
	local def = config.CHESTS[data.rarity] or config.CHESTS.wood
	local p, w, h = panel(root, app, 580, 660, i18n.t("CHEST_" .. def.id))
	close_btn(app, p, w, h)
	ui.bob(ui.icon(p, def.sprite, 0, h / 2 - 128, 130), 6, 0.8)
	ui.label(p, i18n.t("CHEST_CONTENTS", { a = def.cards_min, b = def.cards_max, g1 = def.gold_min, g2 = def.gold_max }), 0, h / 2 - 226, 20, ui.BONE, w - 60, { lines = 2 })
	ui.label(p, i18n.t("ODDS_TITLE"), 0, h / 2 - 272, 18, ui.GOLD, w - 60)
	local odds = progress.chest_odds(def.id)
	local rars = {}
	for _, rar in ipairs({ "common", "rare", "epic", "legendary" }) do if odds[rar] > 0 then rars[#rars + 1] = rar end end
	for i, rar in ipairs(rars) do
		local y = h / 2 - 320 - (i - 1) * 68
		local box = ui.slice(p, "panel_dark", 0, y, w - 60, 60, ui.WHITE, 14)
		ui.label(box, i18n.t("RARITY_" .. rar), -w / 2 + 50, 0, 20, ui.RARITY_COLOR[rar], 150, { pivot = gui.PIVOT_W })
		ui.text(box, string.format("%.1f%%", odds[rar] * 100), -30, 0, 22, ui.BONE)
		local pool = squads.pool(rar, progress.region())
		local step = math.min(46, 210 / #pool)
		for k, id in ipairs(pool) do ui.icon(box, squads.get(id).sprite, w / 2 - 62 - (k - 1) * step, 0, 46) end
	end
	ui.label(p, i18n.t("ODDS_NOTE"), 0, -h / 2 + 46, 16, ui.DIM, w - 60, { lines = 2 })
end

-- ---------------------------------------------------------------- card details (Clash Royale style)
local STYLE_ICON = { melee = "icon_pvp", ranged = "proj_arrow", magic = "proj_spell" }

-- 2-column grid of stat boxes: { icon, label, value, next_value } from y downward; returns height.
local function stat_grid(p, stats, cx, y, w)
	local cw = (w - 12) / 2
	local chh = 66
	for i, sd in ipairs(stats) do
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local sx = cx + (col - 0.5) * (cw + 12)
		local sy = y - chh / 2 - row * (chh + 10)
		local box = ui.slice(p, "panel_dark", sx, sy, cw, chh, ui.WHITE, 14)
		ui.icon(box, sd[1], -cw / 2 + 30, 0, 38)
		ui.label(box, sd[2], -cw / 2 + 58, 15, 16, ui.DIM, cw - 70, { pivot = gui.PIVOT_W })
		ui.label(box, tostring(sd[3]), -cw / 2 + 58, -12, 23, ui.BONE, cw - 130, { pivot = gui.PIVOT_W })
		if sd[4] and sd[4] ~= sd[3] then
			ui.label(box, "+" .. (sd[4] - sd[3]), cw / 2 - 12, -12, 21, ui.GREEN, 72, { pivot = gui.PIVOT_E })
		end
	end
	local rows = math.ceil(#stats / 2)
	return rows * (chh + 10) - 10
end

B.card = function(app, root, data)
	local sq = squads.get(data.id)
	local d = progress.data
	local c = d.cards[sq.id]
	progress.mark_seen(sq.id)
	local land = app.orient == "landscape"
	-- Portrait panel height follows the content (trait line / skill box are optional)
	local ph = 96 + 250 + 22 + 142 + 12 + ((sq.trait and sq.trait ~= "none") and 34 or 0) + ((sq.skill and sq.runes) and 98 or 0) + 210
	local p, w, h = panel(root, app, land and 980 or 620, land and 660 or ph, i18n.t("SQ_" .. sq.id))
	close_btn(app, p, w, h)
	local rar = ui.RARITY_COLOR[sq.rarity] or ui.BONE
	local lvl = c.level
	local req = squads.upgrade_req(sq.id, lvl)
	local gcost = squads.upgrade_gold(sq.id, lvl)
	local has_next = c.unlocked and req ~= nil

	-- Column geometry: portrait = one column; landscape = card on the left, details on the right
	local card_w, card_h = land and 240 or 200, land and 300 or 250
	local card_x, card_y, col_cx, col_w, y
	if land then
		card_x, card_y = -w / 2 + 40 + card_w / 2, 30
		col_w = w - card_w - 120
		col_cx = w / 2 - 40 - col_w / 2
		y = h / 2 - 70
	else
		card_x, card_y = 0, h / 2 - 96 - card_h / 2
		col_w = w - 60
		col_cx = 0
		y = card_y - card_h / 2 - 22
	end
	local rays = ui.glow(ui.box(p, "rays", card_x, card_y, card_w * 1.9, card_w * 1.9, V4(rar.x, rar.y, rar.z, 0.22)))
	ui.spin(rays, 14)
	local card = ui.slice(p, ui.RARITY_FRAME[sq.rarity], card_x, card_y, card_w, card_h, ui.WHITE, 20)
	local art = ui.icon(card, sq.sprite, 0, 8, card_w * 0.82, c.unlocked and ui.WHITE or V4(0.08, 0.09, 0.14, 0.92))
	ui.bob(art, 5, 1)
	ui.box(card, ui.GEM_SPRITE[sq.color], -card_w / 2 + 24, card_h / 2 - 24, 34, 34)
	local cls_str = sq.class and ("  |  " .. i18n.t("CLASS_" .. sq.class)) or ""
	local tag = i18n.t("RARITY_" .. sq.rarity) .. cls_str .. (c.unlocked and ("  |  " .. i18n.t("LVL_FMT", { n = lvl })) or "")
	if land then
		ui.label(p, tag, card_x, card_y - card_h / 2 - 26, 20, rar, card_w + 40)
		ui.label(p, i18n.t("SLOT_" .. sq.color), card_x, card_y - card_h / 2 - 58, 17, ui.DIM, card_w + 40)
	else
		ui.label(p, tag, 0, h / 2 - 76, 20, rar, w - 120)
	end

	-- Stats (green +N = what the next level gives)
	-- Every card upgrade also raises the commander level (+HP for the whole team)
	local cmd_next = progress.hero_hp(d.commander_lvl + 1)
	local stats = {
		{ "icon_sword", i18n.t("STAT_DMG"), squads.power(sq.id, lvl), has_next and squads.power(sq.id, lvl + 1) or nil },
		{ "icon_star", i18n.t("STAT_SKILL"), squads.skill_power(sq.id, lvl), has_next and squads.skill_power(sq.id, lvl + 1) or nil },
		{ STYLE_ICON[sq.style] or "icon_sword", i18n.t("STAT_TYPE"), i18n.t("STYLE_" .. sq.style) },
		{ "icon_heart", i18n.t("STAT_CMD_HP"), progress.hero_hp(), has_next and cmd_next or nil },
	}
	y = y - stat_grid(p, stats, col_cx, y, col_w) - 12
	if sq.trait and sq.trait ~= "none" then
		ui.label(p, squads.trait_text(sq.id, lvl, i18n.t("TRAIT_" .. sq.trait)), col_cx, y - 12, 18, ui.GREEN, col_w)
		y = y - 34
	end
	if sq.skill then
		local sk = ui.slice(p, "panel_dark", col_cx, y - 44, col_w, 86, ui.WHITE, 16)
		local rx = -col_w / 2 + 42
		ui.box(sk, "rune_bg", rx, 0, 48, 48)
		ui.box(sk, ui.gem_sprite(sq.color), rx, 0, 36, 36)
		ui.label(sk, squads.skill_text(sq.id, lvl, i18n.t("SK_" .. sq.skill.id)), -col_w / 2 + 80, 14, 19, ui.DIAMOND, col_w - 96, { pivot = gui.PIVOT_W })
		ui.label(sk, i18n.t("SKILL_CHARGE_HINT", { n = squads.skill_cost(sq.id) }), -col_w / 2 + 80, -16, 15, ui.DIM, col_w - 96, { pivot = gui.PIVOT_W })
		y = y - 98
	end

	-- Card count bar + buttons
	local by = -h / 2 + 60
	local half = (col_w - 16) / 2
	if c.unlocked then
		if req then
			local can = progress.can_upgrade_card(sq.id)
			local bar = ui.bar(p, col_cx, by + 84, col_w - 40, 32, math.min(1, c.count / req), can and ui.GREEN or ui.BLUE,
				{ text = c.count .. " / " .. req, text_size = 20 })
			ui.icon(bar.bg, "icon_cards", -(col_w - 40) / 2 - 4, 0, 40)
		end
		local is_eq = d.slots[sq.color] == sq.id
		ui.btn(p, is_eq and "btn_dark" or "btn_purple", col_cx - half / 2 - 8, by, half, 78, i18n.t(is_eq and "EQUIPPED" or "EQUIP"), 24, function()
			if not is_eq and progress.assign_slot(sq.id) then
				audio.play("shield")
				app.close_popup()
				app.rebuild()
			end
		end, { icon = is_eq and "icon_check" or ui.GEM_SPRITE[sq.color], icon_size = 34, id = "equip" })
		if req and gcost then
			local can = progress.can_upgrade_card(sq.id)
			local nb = ui.btn(p, can and "btn_gold" or "btn_dark", col_cx + half / 2 + 8, by, half, 78, i18n.t("UPGRADE", { g = gcost }), 22, function()
				if progress.upgrade_card(sq.id) then
					audio.play("levelup")
					app.refresh_then_popup("levelup", { kind = "card", id = sq.id })
				else
					audio.play("blocked")
					ui.float_text(p, i18n.t(c.count < req and "NEED_CARDS" or "NEED_GOLD"), col_cx + half / 2 + 8, by + 60, 20, ui.RED, 30)
				end
			end, { icon = "icon_gold", icon_size = 32, id = "upgrade" })
			if can then
				ui.pulse(nb, 1.05, 0.45)
				if (d.onboarding_step == 1 or d.onboarding_step == 2) and not d.onboarding_done then
					local hand = ui.box(p, "icon_hand", col_cx + half / 2 + 40, by - 30, 64, 64)
					ui.pulse(hand, 1.2, 0.4)
				end
			end
		else
			ui.label(p, i18n.t("MAX"), col_cx + half / 2 + 8, by, 28, ui.GOLD, half)
		end
	elseif squads.region(sq.id) > progress.region() then
		-- not in chests yet: say when it will be
		local reg = squads.region(sq.id)
		ui.box(p, "icon_lock", col_cx, by + 44, 40, 40)
		ui.label(p, i18n.t("REGION_LOCKED", { n = reg, name = i18n.t(campaign.BIOMES[reg].name_key) }), col_cx, by - 6, 19, ui.BONE, col_w, { lines = 2 })
	else
		ui.label(p, i18n.t("FIND_IN_CHESTS"), col_cx, by + 76, 18, ui.DIM, col_w)
		ui.btn(p, "btn_purple", col_cx, by, col_w - 60, 78, i18n.t("BUY_CARD", { d = squads.unlock_diamonds(sq.id) }), 24, function()
			if progress.buy_locked_card(sq.id) then
				audio.play("levelup")
				app.close_popup()
				app.rebuild()
			else
				audio.play("blocked")
				ui.float_text(p, i18n.t("NEED_DIAMONDS"), col_cx, by + 60, 20, ui.RED, 30)
			end
		end, { icon = "icon_diamond", icon_size = 34, id = "unlock" })
	end
end

-- ---------------------------------------------------------------- gauntlet relic choice
B.relic = function(app, root, data)
	local camp = data.campaign == true
	local p, w, h = panel(root, app, 640, 760, i18n.t("RELIC_TITLE"))
	local sub_key = camp and "RELIC_BOSS_SUB" or "RELIC_SUB"
	ui.label(p, i18n.t(sub_key, { a = data.step or 1, b = data.total or config.SURVIVAL.battles }), 0, h / 2 - 84, 18, ui.DIM, w - 70, { lines = 2 })
	local mx = data.survival_max or progress.hero_hp()
	local hp = data.survival_hp or (progress.data.survival and progress.data.survival.hp) or mx
	local bar = ui.bar(p, 0, h / 2 - 132, w - 110, 30, hp / math.max(1, mx), ui.GREEN, { text = hp .. " / " .. mx, text_size = 17 })
	ui.box(bar.bg, "icon_heart", -(w - 110) / 2 - 6, 0, 36, 36)

	local choices = data.relic_choices or {}
	local top = h / 2 - 182
	local ch = 138
	local function take(id)
		audio.play("star", 0.9, 1.1)
		if camp then
			-- Temporary campaign relic: applies to the remaining waves of this fight only.
			if app.session then battle.grant_relic(app.session, id) end
			app.close_popup(true)
			app.rebuild()
			return
		end
		progress.add_survival_relic(id)
		app.close_popup(true)
		app.start_survival()
	end
	if #choices == 0 then
		ui.label(p, i18n.t("RELIC_ALL"), 0, top - 80, 20, ui.GOLD, w - 80)
	else
		for i, id in ipairs(choices) do
			local r = config.RELIC_BY_ID[id] or { id = id, sprite = "icon_star" }
			local cy = top - (i - 0.5) * (ch + 14)
			local card = ui.slice(p, "card_epic", 0, cy, w - 70, ch, ui.WHITE, 18)
			local gl = ui.glow(ui.box(card, "glow", 0, 0, (w - 70) * 0.9, ch * 1.1, V4(1, 0.85, 0.4, 0.14)))
			ui.pulse(gl, 1.03, 0.7)
			ui.icon(card, r.sprite, -(w - 70) / 2 + 58, 0, 72)
			ui.label(card, i18n.t(r.name_key), -w / 2 + 142, 22, 21, ui.GOLD, w - 230, { pivot = gui.PIVOT_W })
			ui.label(card, i18n.t(r.desc_key), -w / 2 + 142, -18, 16, ui.BONE, w - 230, { pivot = gui.PIVOT_W, lines = 2 })
			ui.button(card, function() take(id) end, { id = "relic" .. i })
		end
	end
	ui.btn(p, "btn_dark", 0, -h / 2 + 62, w - 140, 64, i18n.t("RELIC_SKIP"), 22, function()
		app.close_popup(true)
		if not camp then app.start_survival() end
	end)
end

-- ---------------------------------------------------------------- new story squad
B.new_squad = function(app, root, data)
	local sq = squads.get(data.id)
	if not sq then app.close_popup(true); app.after_new_squad(); return end
	local p, w, h = panel(root, app, 600, 760, i18n.t("NEW_SQUAD_TITLE"))
	local rar = ui.RARITY_COLOR[sq.rarity] or ui.BONE
	ui.label(p, i18n.t("NEW_SQUAD_SUB"), 0, h / 2 - 82, 18, ui.DIM, w - 70, { lines = 2 })
	local card_w, card_h = 220, 268
	local cy = h / 2 - 100 - card_h / 2 - 34
	local rays = ui.glow(ui.box(p, "rays", 0, cy, card_w * 2.1, card_w * 2.1, V4(rar.x, rar.y, rar.z, 0.28)))
	ui.spin(rays, 9)
	local card = ui.slice(p, ui.RARITY_FRAME[sq.rarity], 0, cy, card_w, card_h, ui.WHITE, 20)
	local art = ui.icon(card, sq.sprite, 0, 10, card_w * 0.82)
	ui.bob(art, 6, 0.9)
	ui.box(card, ui.GEM_SPRITE[sq.color], -card_w / 2 + 24, card_h / 2 - 24, 34, 34)
	local tag = ui.slice(card, "btn_crimson", card_w / 2 - 34, card_h / 2 - 20, 62, 26, ui.WHITE, 10)
	ui.text(tag, i18n.t("NEW"), 0, 2, 15, ui.WHITE)
	ui.pulse(tag, 1.12, 0.42)
	ui.label(p, i18n.t("SQ_" .. sq.id), 0, cy - card_h / 2 - 28, 30, rar, w - 60)
	local cls_str = sq.class and ("  |  " .. i18n.t("CLASS_" .. sq.class)) or ""
	ui.label(p, i18n.t("RARITY_" .. sq.rarity) .. cls_str .. "  |  " .. i18n.t("LVL_FMT", { n = 1 }), 0, cy - card_h / 2 - 62, 18, ui.BONE, w - 60)
	local y = cy - card_h / 2 - 118
	if sq.skill then
		local sk = ui.slice(p, "panel_dark", 0, y, w - 70, 92, ui.WHITE, 16)
		local rx = -w / 2 + 74
		ui.box(sk, "rune_bg", rx, 0, 48, 48)
		local gem = ui.box(sk, ui.gem_sprite(sq.color), rx, 0, 36, 36)
		gui.set_alpha(gem, 0.5)
		ui.label(sk, i18n.t("SK_" .. sq.skill.id), -w / 2 + 122, 15, 19, ui.DIAMOND, w - 214, { pivot = gui.PIVOT_W })
		ui.label(sk, i18n.t("SKILL_CHARGE_HINT", { n = squads.skill_cost(sq.id) }), -w / 2 + 122, -17, 15, ui.DIM, w - 214, { pivot = gui.PIVOT_W })
		ui.after(0.45, function()
			gui.set_alpha(gem, 1)
			ui.ring(sk, rx, 0, 96, ui.GEM_COLOR[sq.color] or ui.GOLD, 0.35)
			ui.burst(sk, rx, 0, 8, ui.GEM_COLOR[sq.color] or ui.GOLD, 55, 18)
			audio.play("star", 0.7, 1.1)
		end)
		ui.after(0.95, function()
			ui.banner(p, i18n.t("SKILL_TAG"), 0, y + 84, 34, ui.GOLD, 0.6)
			ui.ring(p, 0, y, 260, ui.GOLD, 0.45)
			ui.flash(p, w, h, V4(1, 0.85, 0.4, 0.16), 0.3)
			audio.play("combo", 0.8, 1.1)
		end)
		y = y - 102
	end
	if sq.trait and sq.trait ~= "none" then
		ui.label(p, i18n.t("TRAIT_" .. sq.trait), 0, y, 18, ui.GREEN, w - 80)
	end
	ui.btn(p, "btn_gold", 0, -h / 2 + 66, w - 130, 82, i18n.t("CLAIM"), 28, function()
		app.close_popup(true)
		app.after_new_squad()
	end, { icon = "icon_check", icon_size = 38, pulse = true })
end

-- ---------------------------------------------------------------- PvP search
B.pvp_search = function(app, root, data)
	local p, w, h = panel(root, app, 560, 560, i18n.t("PVP"))
	local opp = data.opp
	local rays = ui.glow(ui.box(p, "rays", 0, 40, 380, 380, V4(0.85, 0.4, 0.5, 0.3)))
	ui.spin(rays, 4)
	local face = ui.box(p, "face_hero", 0, 50, 150, 150, V4(0.3, 0.3, 0.4, 1))
	local name = ui.text(p, i18n.t("PVP_SEARCH"), 0, -80, 26, ui.BONE)
	local NAMES = { "...", "ShadowFang", "Valkor", "Morwen", "IronCrow", "Zarek", "Hexa" } -- reel before the rival appears
	for k = 1, 6 do
		ui.after(k * 0.14, function()
			gui.set_text(name, NAMES[(k % #NAMES) + 1])
			audio.play("tap", 0.5, 1 + k * 0.05)
		end)
	end
	ui.after(1.0, function()
		loader.apply(face, opp.face)
		gui.set_color(face, ui.WHITE)
		ui.pop(face, 1.4, 1, 0.3)
		ui.burst(p, 0, 50, 14, ui.RED, 120, 24)
		audio.play("hit")
		gui.set_text(name, opp.name)
		ui.fit(name, w - 60, 30)
		ui.text(p, i18n.t("PVP_FOUND"), 0, h / 2 - 100, 22, ui.GOLD)
		ui.box(p, "icon_prestige", -70, -122, 36, 36)
		ui.text(p, tostring(opp.prestige), -20, -122, 22, ui.PRESTIGE)
		ui.box(p, "icon_heart", 70, -122, 32, 32)
		ui.text(p, tostring(opp.hp), 120, -122, 22, ui.BONE)
		ui.btn(p, "btn_crimson", 0, -h / 2 + 64, w - 160, 76, i18n.t("FIGHT"), 30, function()
			app.close_popup(true)
			app.launch_pvp(opp)
		end, { icon = "icon_pvp", icon_size = 46, pulse = true, id = "fight" })
		-- the rival is a computer army matched to the player: say so
		ui.label(p, i18n.t("ARENA_NOTE"), 0, -164, 15, ui.DIM, w - 60)
	end)
end

-- ---------------------------------------------------------------- stage info
-- Your strength against the enemy's, coloured by the odds.
local function strength_line(p, y, w, need)
	local mine = progress.rating()
	local col = mine >= need and ui.GREEN or (mine >= need * 0.85 and ui.YELLOW or ui.RED)
	ui.label(p, i18n.t("POWER_VS", { a = mine, b = need }), 0, y, 20, col, w - 60)
end

local function boss_mod_box(p, y, w, mod)
	local mp = ui.slice(p, "card_rare", 0, y, w - 70, 42, ui.WHITE, 12)
	ui.label(mp, i18n.t("BOSS_MOD_" .. mod) .. ": " .. i18n.t("BOSS_MODD_" .. mod), 0, 1, 15, ui.GOLD, w - 90)
end

B.stage = function(app, root, data)
	local d = progress.data
	local heroic = data.heroic == true
	local f = fights.campaign(data.id, heroic)
	local stg = f.opp
	local biome = campaign.BIOMES[stg.zone]
	local first
	if heroic then first = stg.id > #d.heroic else first = stg.id >= d.max_stage_unlocked end
	local ph = 700 + (stg.waves and 42 or 0) + (stg.boss_mod and 50 or 0) + (f.weak and 32 or 0)
	local p, w, h = panel(root, app, 600, ph, i18n.t(heroic and "HEROIC_STAGE_FMT" or "STAGE_FMT", { n = stg.id }))
	close_btn(app, p, w, h)
	local y = h / 2 - 78
	ui.label(p, i18n.t(biome.name_key), 0, y, 20, ui.hex(biome.tint), w - 80)
	y = y - 106
	local arena = ui.box(p, "arena_bg", 0, y, w - 60, 170, ui.hex(biome.tint))
	gui.set_alpha(arena, 0.7)
	ui.box(p, "vignette", 0, y, w - 60, 170, V4(1, 1, 1, 0.8))
	local face = ui.box(p, stg.face, -w / 2 + 110, y, 136, 136)
	ui.bob(face, 4, 0.9)
	if stg.boss then
		local tag = ui.slice(p, "btn_crimson", -w / 2 + 110, y + 78, 100, 32, ui.WHITE, 12)
		ui.text(tag, i18n.t("BOSS"), 0, 2, 17, ui.WHITE)
	end
	for i, col in ipairs(config.ATTACK_COLORS) do
		local sq = squads.get(stg.squads[col].id)
		local a = ui.icon(p, sq.sprite, -10 + (i - 1) * 110, y, 96)
		gui.set_scale(a, V3(-1, 1, 1))
	end
	y = y - 112
	ui.label(p, i18n.t(stg.name_key), 0, y, 28, ui.BONE, w - 60)
	y = y - 44
	ui.box(p, "icon_heart", -150, y, 34, 34)
	ui.text(p, tostring(stg.hp), -96, y, 24, ui.BONE)
	ui.box(p, "icon_move_orb", 40, y, 30, 30)
	ui.text(p, i18n.t("MOVES_FMT", { n = stg.moves }), 120, y, 22, ui.BONE)
	y = y - 42
	if stg.waves then
		local wp = ui.slice(p, "card_epic", 0, y, 280, 34, ui.WHITE, 12)
		ui.text(wp, i18n.t("WAVES_FMT", { n = #stg.waves }), 0, 2, 19, ui.WHITE)
		y = y - 42
	end
	if stg.boss_mod then
		boss_mod_box(p, y - 4, w, stg.boss_mod)
		y = y - 50
	end
	strength_line(p, y, w, campaign.rating(stg.id, heroic))
	y = y - 32
	if f.weak then
		ui.label(p, i18n.t("WEAKENED", { n = math.floor(f.weak * 100 + 0.5) }), 0, y, 17, ui.GREEN, w - 60)
		y = y - 32
	end
	-- Rewards of this very fight: a replay pays half the gold and a wooden chest while the daily limit lasts
	y = y - 24
	local rb = ui.slice(p, "panel_dark", 0, y, w - 60, 72, ui.WHITE, 16)
	local rw = { gold = math.floor(stg.gold * (first and 1 or config.REPLAY_GOLD) + 0.5) }
	if first then
		rw.chest = stg.chest
		if heroic then rw.diamonds = stg.boss and config.HEROIC.boss_diamonds or config.HEROIC.first_diamonds
		elseif stg.boss then rw.diamonds = config.BOSS_DIAMONDS end
	elseif progress.win_chests_left() > 0 then
		rw.chest = "wood"
	end
	widgets.reward_row(rb, rw, 0, 0, 38)
	y = y - 72
	local stars = heroic and (d.heroic[stg.id] or 0) or progress.stage_stars(stg.id)
	for k = 1, 3 do
		ui.box(p, k <= stars and "icon_star" or "icon_star_empty", (k - 2) * 60, y, 52, 52)
	end
	ui.label(p, i18n.t("STARS_HINT"), 0, y - 40, 15, ui.DIM, w - 60)
	ui.btn(p, stg.boss and "btn_crimson" or "btn_gold", 0, -h / 2 + 58, w - 140, 80, i18n.t("FIGHT"), 32, function()
		app.close_popup(true)
		app.start_campaign(stg.id, false, heroic or nil)
	end, { icon = "icon_pvp", icon_size = 48, pulse = true, id = "fight" })
end

-- ---------------------------------------------------------------- daily trial
B.trial = function(app, root)
	local boss = progress.trial_boss()
	local biome = campaign.BIOMES[boss.biome]
	local p, w, h = panel(root, app, 600, 720 + (boss.boss_mod and 46 or 0), i18n.t("TRIAL"))
	close_btn(app, p, w, h)
	local top = h / 2 - 70
	ui.label(p, i18n.t("TRIAL_SUB"), 0, top - 10, 19, ui.DIM, w - 80, { lines = 2 })
	local ay = top - 150
	local arena = ui.box(p, boss.arena, 0, ay, w - 60, 200, ui.hex(biome.tint))
	gui.set_alpha(arena, 0.7)
	ui.box(p, "vignette", 0, ay, w - 60, 200, V4(1, 1, 1, 0.8))
	local face = ui.box(p, boss.face, -w / 2 + 110, ay, 140, 140)
	ui.bob(face, 4, 0.9)
	for i, col in ipairs(config.ATTACK_COLORS) do
		local sq = squads.get(boss.squads[col].id)
		local a = ui.icon(p, sq.sprite, -10 + (i - 1) * 110, ay, 96)
		gui.set_scale(a, V3(-1, 1, 1))
	end
	local y = ay - 130
	ui.label(p, i18n.t(boss.name_key), 0, y, 28, ui.BONE, w - 60)
	y = y - 46
	ui.box(p, "icon_heart", -150, y, 34, 34)
	ui.text(p, tostring(boss.hp), -96, y, 24, ui.BONE)
	ui.box(p, "icon_move_orb", 40, y, 30, 30)
	ui.text(p, i18n.t("MOVES_FMT", { n = boss.moves }), 120, y, 22, ui.BONE)
	y = y - (boss.boss_mod and 44 or 66)
	if boss.boss_mod then
		boss_mod_box(p, y, w, boss.boss_mod)
		y = y - 54
	end
	-- Reward preview: the streak raises diamonds; every 3rd day in a row pays a royal chest.
	local next_streak = progress.trial_streak() + 1
	local dia = boss.diamonds + math.min(next_streak - 1, 6) * 2
	local chest = (next_streak % 3 == 0) and "royal" or "silver"
	local rb = ui.slice(p, "panel_dark", 0, y, w - 60, 80, ui.WHITE, 16)
	widgets.reward_row(rb, { gold = boss.gold, diamonds = dia, chest = chest }, 0, 0, 40)
	y = y - 66
	local fl = ui.box(p, "icon_fire", -w / 2 + 70, y, 40, 40)
	ui.pulse(fl, 1.12, 0.4)
	ui.label(p, i18n.t("TRIAL_STREAK_HINT", { n = next_streak }), 20, y, 18, ui.GOLD, w - 160, { lines = 2 })
	ui.btn(p, "btn_crimson", 0, -h / 2 + 60, w - 140, 84, i18n.t("FIGHT"), 32, function()
		app.close_popup(true)
		app.start_trial()
	end, { icon = "icon_pvp", icon_size = 48, pulse = true, id = "fight" })
end

-- ---------------------------------------------------------------- trophy road
B.road = function(app, root)
	local d = progress.data
	local p, w, h = panel(root, app, 640, app.vh - 80, i18n.t("ROAD_TITLE"))
	close_btn(app, p, w, h)
	local _, lg = progress.league()
	ui.label(p, i18n.t("ROAD_SUB", { n = d.max_prestige or 0 }), 0, h / 2 - 80, 20, ui.PRESTIGE, w - 80)
	local view_h = h - 140
	local sc = ui.scroll(p, 0, -50, w - 40, view_h)
	local C = sc.content
	local row_h = 104
	local claimed = d.road_claimed or 0
	local focus_y = 0
	for i, m in ipairs(config.TROPHY_ROAD) do
		local y = -row_h / 2 - 10 - (i - 1) * (row_h + 10)
		local reached = (d.max_prestige or 0) >= m.at
		local is_claimed = i <= claimed
		local claimable = i == claimed + 1 and reached
		if i == claimed + 1 then focus_y = y end
		local box = ui.slice(C, claimable and "card_legendary" or (reached and "panel_stone" or "panel_dark"), 0, y, w - 60, row_h,
			is_claimed and V4(0.6, 0.62, 0.7, 1) or ui.WHITE, 18)
		ui.box(box, "league_badge", -(w - 60) / 2 + 50, 0, 64, 64, ui.hex(config.LEAGUES[config.league_index(m.at)].color))
		ui.text(box, tostring(m.at), -(w - 60) / 2 + 50, 0, 18, ui.INK, ui.WHITE)
		widgets.reward_row(box, m.reward, -20, 0, 34)
		local bx = (w - 60) / 2 - 80
		if is_claimed then
			ui.box(box, "icon_check", bx, 0, 46, 46)
		elseif claimable then
			ui.btn(box, "btn_gold", bx, 0, 130, 62, i18n.t("CLAIM"), 20, function()
				local reward, res = progress.claim_road()
				if reward then
					audio.play("quest")
					show_reward(app, reward, res, i18n.t("ROAD_TITLE"))
				end
			end, { pulse = true })
		elseif reached then
			-- Reached, claimable after the previous ones (claims go in order)
			local g = ui.box(box, "icon_gift", bx, 0, 46, 46)
			ui.pulse(g, 1.12, 0.5)
		else
			ui.box(box, "icon_lock", bx, 0, 36, 36)
		end
	end
	sc.set_height(#config.TROPHY_ROAD * (row_h + 10) + 20)
	sc.scroll:scroll_to(V3(0, focus_y, 0), true)
	local _ = lg
end

-- ---------------------------------------------------------------- daily calendar
B.daily = function(app, root)
	local d = progress.data
	local pending = quests.login_pending(d)
	local p, w, h = panel(root, app, 680, 640, i18n.t("DAILY_TITLE"))
	close_btn(app, p, w, h)
	local idx = quests.login_index(d)
	local cycle_done = ((d.login and d.login.count) or 0) % #config.DAILY_REWARDS
	local tw = (w - 60 - 3 * 12) / 4
	for i = 1, 7 do
		local row = i <= 4 and 0 or 1
		local col = i <= 4 and (i - 1) or (i - 5)
		local in_row = row == 0 and 4 or 3
		local x = (col - (in_row - 1) / 2) * (tw + 12)
		local y = h / 2 - 170 - row * 170
		local today = pending and i == idx
		local claimed = i <= cycle_done
		local box = ui.slice(p, today and "card_legendary" or (i == 7 and "card_epic" or "panel_dark"), x, y, tw, 156, claimed and V4(0.55, 0.57, 0.65, 1) or ui.WHITE, 16)
		ui.label(box, i18n.t("DAY_FMT", { n = i }), 0, 58, 17, today and ui.GOLD or ui.DIM, tw - 10)
		widgets.reward_row(box, config.DAILY_REWARDS[i], 0, -4, 34)
		if claimed then ui.box(box, "icon_check", 0, -4, 54, 54) end
		if today then
			ui.pulse(box, 1.05, 0.45)
			local gl = ui.glow(ui.box(box, "glow", 0, 0, tw * 1.6, 220, V4(0.4, 0.9, 1, 0.3)))
			ui.pulse(gl, 1.1, 0.5)
		end
	end
	if pending then
		ui.btn(p, "btn_gold", 0, -h / 2 + 64, w - 160, 80, i18n.t("CLAIM"), 30, function()
			local reward, _, chest_res = progress.claim_login()
			if reward then
				audio.play("quest")
				show_reward(app, reward, chest_res, i18n.t("DAY_FMT", { n = idx }))
			end
		end, { pulse = true })
	else
		ui.label(p, i18n.t("COME_BACK", { t = i18n.fmt_time(quests.seconds_to_reset()) }), 0, -h / 2 + 64, 21, ui.DIM, w - 60)
	end
end

-- ---------------------------------------------------------------- generic reward / level up / league / profile
B.reward = function(app, root, data)
	local p, w, h = panel(root, app, 560, 460, data.title or i18n.t("REWARD"))
	local rays = ui.glow(ui.box(p, "rays", 0, 30, 420, 420, V4(1, 0.85, 0.45, 0.35)))
	ui.spin(rays, 10)
	widgets.reward_row(p, data.reward or {}, 0, 40, 70)
	ui.burst(p, 0, 40, 14, ui.GOLD, 160, 26)
	audio.play("coin")
	ui.btn(p, "btn_gold", 0, -h / 2 + 64, w - 180, 78, i18n.t("CLAIM"), 28, function()
		app.close_popup()
		app.rebuild()
		local r = data.reward or {}
		if r.gold then hub_collect(app, "gold", app.vw / 2, app.vh / 2, 8) end
		if r.diamonds then hub_collect(app, "diamond", app.vw / 2, app.vh / 2, 6) end
	end, { pulse = true, id = "claim" })
end

B.levelup = function(app, root, data)
	local p, w, h = panel(root, app, 580, 620, i18n.t(data.kind == "moves" and "MOVES_UP" or "LEVEL_UP"))
	local rays = ui.glow(ui.box(p, "rays", 0, 80, 480, 480, V4(0.5, 1, 0.6, 0.35)))
	ui.spin(rays, 9)
	ui.confetti(app.popup_root, app.vw / 2, app.vh + 40, app.vw, 34)
	local d = progress.data
	if data.kind == "moves" then
		for i = 1, d.max_moves do
			local ox = (i - (d.max_moves + 1) / 2) * 56
			local o = ui.box(p, "icon_move_orb", ox, 110, 50, 50)
			ui.pop(o, 0.1, 1, 0.3, i * 0.06)
			if i == d.max_moves then ui.after(0.5, function() ui.burst(p, ox, 110, 12, ui.BLUE, 90, 24) end) end
		end
		ui.label(p, i18n.t("MOVES_FMT", { n = d.max_moves }), 0, 30, 30, ui.BONE, w - 60)
		local row = ui.slice(p, "panel_dark", 0, -40, w - 80, 60, ui.WHITE, 14)
		ui.icon(row, "icon_heart", -(w - 80) / 2 + 34, 0, 36)
		ui.label(row, i18n.t("CMD_HP", { n = progress.hero_hp() }), 20, 0, 22, ui.GREEN, w - 180)
	else
		local sq = squads.get(data.id)
		local c = d.cards[sq.id]
		local old = math.max(1, c.level - 1)
		local card = ui.slice(p, ui.RARITY_FRAME[sq.rarity], 0, 110, 170, 210, ui.WHITE, 18)
		ui.icon(card, sq.sprite, 0, 10, 140)
		ui.pop(card, 0.3, 1, 0.45)
		local rib = ui.slice(card, "panel_dark", 0, -105, 120, 36, ui.WHITE, 12)
		local lv = ui.text(rib, i18n.t("LVL_FMT", { n = old }), 0, 2, 22, ui.GOLD)
		ui.after(0.55, function()
			gui.set_text(lv, i18n.t("LVL_FMT", { n = c.level }))
			ui.pop(rib, 1.6, 1, 0.3)
			ui.burst(p, 0, 5, 16, ui.GOLD, 110, 26)
			audio.play("star", 0.9, 1.1)
		end)
		local rows = {
			{ "icon_sword", i18n.t("STAT_DMG"), squads.power(sq.id, old), squads.power(sq.id, c.level), ui.GOLD },
			{ "icon_heart", i18n.t("STAT_CMD_HP"), progress.hero_hp(math.max(1, d.commander_lvl - 1)), progress.hero_hp(), ui.GREEN },
		}
		for i, r in ipairs(rows) do
			local ry = -50 - (i - 1) * 66
			local rw = w - 80
			local row = ui.slice(p, "panel_dark", 0, ry, rw, 58, ui.WHITE, 14)
			ui.icon(row, r[1], -rw / 2 + 34, 0, 36)
			ui.label(row, r[2], -rw / 2 + 64, 0, 19, ui.DIM, 170, { pivot = gui.PIVOT_W })
			local val = ui.text(row, tostring(r[3]), rw / 2 - 60, 0, 26, ui.BONE)
			ui.count_up(val, r[3], r[4], 0.6)
			local vs = 26 / ui.FONT_SIZE
			ui.after(0.7, function() gui.set_color(val, r[5]); ui.pop(val, 1.4 * vs, vs, 0.25) end)
			ui.text(row, "+" .. (r[4] - r[3]), rw / 2 - 140, 0, 20, ui.GREEN)
		end
	end
	ui.btn(p, "btn_gold", 0, -h / 2 + 62, w - 180, 76, i18n.t("CONTINUE"), 26, function()
		app.close_popup()
		if data.kind == "card" and d.stats.upgrades == 1 then -- the first upgrade ends the tutorial: back to the fights
			app.set_tab("home")
		end
	end, { id = "continue" })
end

B.league = function(app, root)
	local _, lg = progress.league()
	local p, w, h = panel(root, app, 560, 520, i18n.t("LEAGUE_UP"))
	local rays = ui.glow(ui.box(p, "rays", 0, 40, 480, 480, ui.hex(lg.color, 0.4)))
	ui.spin(rays, 8)
	local b = ui.box(p, "league_badge", 0, 50, 200, 200, ui.hex(lg.color))
	ui.pop(b, 0.2, 1, 0.5)
	ui.burst(p, 0, 50, 20, ui.hex(lg.color), 200, 28)
	audio.play("levelup")
	ui.label(p, i18n.t("LEAGUE_" .. lg.id), 0, -100, 34, ui.hex(lg.color), w - 60)
	ui.btn(p, "btn_gold", 0, -h / 2 + 60, w - 200, 74, i18n.t("CONTINUE"), 26, function() app.close_popup() end)
end

B.profile = function(app, root)
	local d = progress.data
	local s = d.stats
	local p, w, h = panel(root, app, 560, 720, i18n.t("PROFILE"))
	close_btn(app, p, w, h)
	ui.box(p, "face_hero", 0, h / 2 - 140, 130, 130)
	ui.label(p, i18n.t("COMMANDER_LVL", { n = d.commander_lvl }), 0, h / 2 - 230, 26, ui.GOLD, w - 60)
	local rows = {
		{ "icon_sword", i18n.t("STAT_POWER"), progress.rating() },
		{ "icon_heart", i18n.t("STAT_HP"), progress.hero_hp() },
		{ "icon_pvp", i18n.t("STAT_BATTLES"), s.battles or 0 },
		{ "icon_trophy", i18n.t("STAT_WINS"), (s.wins or 0) .. ((s.battles or 0) > 0 and ("  (" .. math.floor((s.wins or 0) / s.battles * 100) .. "%)") or "") },
		{ "icon_fire", i18n.t("STAT_STREAK"), d.best_streak or 0 },
		{ "icon_star", i18n.t("STAT_STARS"), progress.total_stars() .. " / " .. campaign.COUNT * 3 * (progress.heroic_unlocked() and 2 or 1) },
		{ "icon_prestige", i18n.t("STAT_PRESTIGE"), d.max_prestige or 0 },
		{ "chest_wood", i18n.t("STAT_CHESTS"), s.chests or 0 },
	}
	for i, r in ipairs(rows) do
		local y = h / 2 - 290 - (i - 1) * 52
		ui.icon(p, r[1], -w / 2 + 70, y, 36)
		ui.label(p, r[2], -w / 2 + 100, y, 20, ui.DIM, w * 0.5, { pivot = gui.PIVOT_W })
		ui.label(p, tostring(r[3]), w / 2 - 50, y, 22, ui.BONE, w * 0.35, { pivot = gui.PIVOT_E })
	end
end

-- ---------------------------------------------------------------- settings / pause
local function settings_body(app, p, w, h, kind)
	local d = progress.data
	local y = h / 2 - 130
	local half = (w - 100) / 2
	ui.btn(p, "btn_dark", -half / 2 - 10, y, half, 70, i18n.t("SOUND"), 22, function()
		d.sound = not d.sound
		audio.set(d.sound, d.music)
		progress.save()
		app.open_popup(kind)
	end, { icon = d.sound and "icon_sound" or "icon_sound_off", icon_size = 40, id = "sound" })
	ui.btn(p, "btn_dark", half / 2 + 10, y, half, 70, i18n.t("MUSIC"), 22, function()
		d.music = not d.music
		audio.set(d.sound, d.music)
		progress.save()
		app.open_popup(kind)
	end, { icon = d.music and "icon_music" or "icon_music_off", icon_size = 40, id = "music" })
	ui.btn(p, "btn_dark", 0, y - 90, w - 80, 70, i18n.t("LANGUAGE") .. ": " .. i18n.NAMES[i18n.lang], 22, function()
		app.open_popup("language", { from = kind })
	end, { icon = "icon_globe", icon_size = 40, id = "language" })
	return y - 180
end

-- Language picker: 10 locales the bundled font can render (see main/modules/i18n.lua).
B.language = function(app, root, data)
	local p, w, h = panel(root, app, 620, 540, i18n.t("LANGUAGE"))
	local from = data.from or "settings"
	close_btn(app, p, w, h, function() app.open_popup(from) end)
	local cols, gap, bh = 2, 14, 68
	local bw = (w - 100 - gap) / cols
	local top = h / 2 - 96
	for i, code in ipairs(i18n.LANGS) do
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local x = (col == 0) and -(bw + gap) / 2 or (bw + gap) / 2
		local y = top - row * (bh + gap) - bh / 2
		local active = code == i18n.lang
		ui.btn(p, active and "btn_gold" or "btn_dark", x, y, bw, bh, i18n.NAMES[code], 22, function()
			if active then
				app.open_popup(from)
				return
			end
			progress.data.lang = code
			i18n.set(code)
			progress.save()
			-- Rebuild the screen under the popup so every label switches language.
			app.refresh_then_popup(from)
		end, { icon = active and "icon_check" or nil, icon_size = 34, id = "lang_" .. code })
	end
	return p
end

B.settings = function(app, root)
	local p, w, h = panel(root, app, 560, 400, i18n.t("SETTINGS"))
	close_btn(app, p, w, h)
	settings_body(app, p, w, h, "settings")
	ui.label(p, i18n.t("TITLE") .. " v" .. sys.get_config_string("project.version", "1.0"), 0, -h / 2 + 40, 15, ui.DIM, w - 60)
end

B.pause = function(app, root)
	local p, w, h = panel(root, app, 560, 600, i18n.t("PAUSED"))
	close_btn(app, p, w, h, function() app.resume_battle() end)
	local y = settings_body(app, p, w, h, "pause")
	ui.btn(p, "btn_gold", 0, y - 10, w - 80, 80, i18n.t("RESUME"), 28, function()
		app.resume_battle()
	end, { icon = "icon_play", icon_size = 40, id = "resume" })
	ui.btn(p, "btn_crimson", 0, y - 110, w - 80, 64, i18n.t("SURRENDER"), 22, function()
		app.close_popup(true)
		if app.session then app.session.status = "lose"; app.session.revived = true end
		app.on_battle_end(false)
	end, { id = "surrender" })
end

meta_popups.register(B, { panel = panel, close_btn = close_btn })

-- ---------------------------------------------------------------- entry points
function M.build(app, popup)
	local kind, data = popup.kind, popup.data or {}
	local root = backdrop(app, kind == "chest" and 0.9 or 0.8)
	if B[kind] then B[kind](app, root, data) else app.close_popup() end
end

-- ESC / Android back inside a popup
function M.on_back(app)
	local kind = app.popup and app.popup.kind
	if kind == "win" then
		if not progress.data.onboarding_done and progress.data.onboarding_step == 0 then
			app.next_stage(app.popup.data and app.popup.data.stage_id)
		else
			app.close_popup(true)
			app.show_hub("home")
		end
	elseif kind == "lose" then
		if not progress.data.onboarding_done and progress.data.onboarding_step == 0 then app.retry_battle() else app.leave_battle() end
	elseif kind == "pause" then
		app.resume_battle()
	elseif kind == "new_squad" then
		app.close_popup(true)
		app.after_new_squad()
	elseif kind == "relic" then
		if app.popup and app.popup.data and app.popup.data.campaign then
			app.close_popup(true)
		else
			app.close_popup(true)
			app.start_survival()
		end
	elseif kind == "language" then
		app.open_popup(app.popup.data and app.popup.data.from or "settings")
	elseif kind == "save_error" or kind == "chest" then
		return
	else
		app.close_popup()
	end
end

return M
