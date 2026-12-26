-- Popups of the long game: season pass, commander talents, leaderboard, season results, purchases,
-- an arena fight that was left, and the cloud save error. Registered into popups.lua.
local ui = require "main.gui.ui"
local widgets = require "main.gui.widgets"
local config = require "main.modules.config"
local progress = require "main.modules.progress"
local season = require "main.modules.season"
local talents = require "main.modules.talents"
local products = require "main.modules.products"
local iap = require "main.modules.iap"
local leaderboard = require "main.modules.leaderboard"
local i18n = require "main.modules.i18n"
local audio = require "main.modules.audio"

local M = {}
local V4 = vmath.vector4

local DIMMED = V4(0.55, 0.57, 0.65, 1)

function M.register(B, h)
	local panel, close_btn = h.panel, h.close_btn

	-- ---------------------------------------------------------------- season pass
	-- One cell of a track: claimed / ready / closed.
	local function pass_cell(C, x, y, w, hh, rw, state, prem)
		local box = ui.slice(C, state == "ready" and (prem and "card_epic" or "card_rare") or "panel_dark", x, y, w, hh,
			state == "claimed" and DIMMED or ui.WHITE, 16)
		widgets.reward_row(box, rw, 0, 0, 34)
		if state == "claimed" then ui.box(box, "icon_check", w / 2 - 26, 0, 32, 32) end
		if state == "premium" then ui.box(box, "icon_lock", w / 2 - 24, 0, 24, 24) end
	end

	B.pass = function(app, root)
		local st = progress.pass_state()
		local ready = progress.pass_claimable()
		local sell = not st.premium and iap.available("season_pass")
		local p, w, hh = panel(root, app, 680, app.vh - 60, i18n.t("PASS_TITLE", { n = st.number }))
		close_btn(app, p, w, hh)
		local y = hh / 2 - 70
		ui.label(p, i18n.t("PASS_ENDS", { t = i18n.fmt_long(st.ends_in) }), 0, y, 17, ui.DIM, w - 120)
		y = y - 40
		local bar = ui.bar(p, 20, y, w - 160, 32, st.into / st.need, ui.GOLD, { text = st.into .. " / " .. st.need, text_size = 18 })
		local tier = ui.box(bar.bg, "badge_dot", -(w - 160) / 2 - 20, 0, 54, 54, ui.hex("#2b6bd6"))
		ui.text(tier, tostring(st.tier), 0, 1, 24, ui.WHITE)
		y = y - 34
		ui.label(p, i18n.t("PASS_HINT", { a = season.XP.quest, b = season.XP.weekly, c = season.XP.win }), 0, y, 15, ui.DIM, w - 60)
		y = y - 44
		-- track headers: the free one and the premium one with its price
		local cw = (w - 60 - 70) / 2
		local fx, px = -35 - cw / 2, 35 + cw / 2
		local fh = ui.slice(p, "panel_dark", fx, y, cw, 54, ui.WHITE, 14)
		ui.label(fh, i18n.t("PASS_FREE"), 0, 1, 20, ui.BONE, cw - 20)
		if sell then
			ui.btn(p, "btn_gold", px, y, cw, 58, i18n.t("PASS_PREMIUM") .. ": " .. iap.item("season_pass").price, 19,
				function() app.buy_product("season_pass") end, { icon = "icon_star", icon_size = 32, id = "buy_season_pass" })
		else
			local ph = ui.slice(p, st.premium and "card_epic" or "panel_dark", px, y, cw, 54, ui.WHITE, 14)
			ui.label(ph, i18n.t("PASS_PREMIUM"), 0, 1, 20, st.premium and ui.GOLD or ui.DIM, cw - 20)
		end
		y = y - 40
		local bottom = -hh / 2 + (ready > 0 and 108 or 20)
		local sc = ui.scroll(p, 0, (y + bottom) / 2, w - 40, y - bottom)
		local C = sc.content
		local row_h = 80
		for i, t in ipairs(season.TIERS) do
			local ry = -row_h / 2 - 6 - (i - 1) * (row_h + 8)
			local reached = i <= st.tier
			local line = ui.box(C, "square", 0, ry - row_h / 2, 6, row_h + 8, reached and ui.GOLD or V4(0.3, 0.34, 0.45, 1))
			if i == season.COUNT then gui.set_visible(line, false) end
			local n = ui.box(C, "badge_dot", 0, ry, 48, 48, reached and ui.GOLD or V4(0.3, 0.34, 0.45, 1))
			ui.text(n, tostring(i), 0, 1, 20, reached and ui.INK or ui.WHITE, reached and ui.WHITE or nil)
			pass_cell(C, fx, ry, cw - 6, row_h, t.free, i <= st.free and "claimed" or (reached and "ready" or "closed"))
			pass_cell(C, px, ry, cw - 6, row_h, t.prem,
				i <= st.prem and "claimed" or (not st.premium and "premium" or (reached and "ready" or "closed")), true)
		end
		sc.set_height(season.COUNT * (row_h + 8) + 12)
		sc.scroll:scroll_to(vmath.vector3(0, -math.max(0, st.tier - 2) * (row_h + 8), 0), true)
		if ready > 0 then
			ui.btn(p, "btn_gold", 0, -hh / 2 + 56, w - 160, 78, i18n.t("CLAIM_ALL", { n = ready }), 26, function()
				local sum = progress.claim_pass_all()
				if not sum then return end
				audio.play("quest")
				app.refresh_then_popup("pass_rewards", sum)
			end, { pulse = true, id = "claim_all" })
		end
	end

	-- Sums as a column of rows: { icon, number }
	local function sum_rows(p, y, w, got)
		local rows = {}
		local function add(icon, n, key) if (n or 0) > 0 then rows[#rows + 1] = { icon, n, key } end end
		add("icon_gold", got.gold)
		add("icon_diamond", got.diamonds)
		add("icon_cards", got.cards)
		add("boost_hammer", got.boosters)
		add("chest_silver", got.chests)
		local step = math.min(120, (w - 60) / math.max(1, #rows))
		for i, r in ipairs(rows) do
			local x = (i - (#rows + 1) / 2) * step
			ui.icon(p, r[1], x, y + 18, 62)
			ui.text(p, "+" .. r[2], x, y - 32, 24, ui.BONE)
		end
	end

	B.pass_rewards = function(app, root, data)
		local p, w, hh = panel(root, app, 620, 440, i18n.t("REWARD"))
		ui.spin(ui.glow(ui.box(p, "rays", 0, 30, 420, 420, V4(1, 0.85, 0.45, 0.35))), 10)
		sum_rows(p, 40, w, data)
		if (data.chests or 0) > 0 then ui.label(p, i18n.t("CHESTS_IN_HUB"), 0, -60, 17, ui.DIM, w - 60) end
		ui.btn(p, "btn_gold", 0, -hh / 2 + 62, w - 180, 76, i18n.t("CONTINUE"), 26, function() app.open_popup("pass") end, { id = "continue" })
	end

	-- ---------------------------------------------------------------- commander talents
	local function talent_value(t, rank)
		local v = t.per * rank
		return "+" .. (t.fmt == "pct" and math.floor(v * 100 + 0.5) .. "%" or tostring(v))
	end

	B.talents = function(app, root, data)
		local d = progress.data
		local free = progress.talent_points()
		local p, w, hh = panel(root, app, 680, 850, i18n.t("TALENTS"))
		close_btn(app, p, w, hh)
		local y = hh / 2 - 74
		ui.label(p, i18n.t("TALENT_POINTS", { n = free }), 0, y, 22, free > 0 and ui.GREEN or ui.BONE, w - 120)
		ui.label(p, i18n.t("TALENT_HINT", { n = talents.LEVELS_PER_POINT }), 0, y - 28, 15, ui.DIM, w - 60)
		y = y - 66
		local cw, chh = (w - 60) / 3, 100
		local sel = data.sel or app.talent_sel
		if not sel then
			sel = "might"
			for _, t in ipairs(talents.LIST) do
				if not talents.blocker(d.talents, t.id, d.commander_lvl, d.gold) then sel = t.id; break end
			end
		end
		app.talent_sel = sel
		for bi, branch in ipairs(talents.BRANCHES) do
			local x = (bi - 2) * cw
			local head = ui.slice(p, "panel_dark", x, y, cw - 8, 38, ui.WHITE, 12)
			ui.label(head, i18n.t("BRANCH_" .. branch) .. "  " .. talents.spent(d.talents, branch), 0, 1, 18, ui.GOLD, cw - 24)
			local row = 0
			for _, t in ipairs(talents.LIST) do
				if t.branch == branch then
					row = row + 1
					local rank = talents.rank(d.talents, t.id)
					local open = talents.spent(d.talents, branch) >= t.req
					local cy = y - 28 - chh / 2 - (row - 1) * (chh + 8)
					if t.id == sel then ui.slice(p, "card_common", x, cy, cw + 4, chh + 12, ui.GOLD, 18) end
					local box = ui.slice(p, rank > 0 and "card_epic" or (open and "panel_stone" or "panel_dark"), x, cy, cw - 8, chh,
						open and ui.WHITE or V4(0.7, 0.72, 0.8, 1), 16)
					ui.icon(box, t.icon, -cw / 2 + 48, 14, 48, open and ui.WHITE or V4(0.4, 0.42, 0.5, 1))
					if open then
						ui.text(box, rank .. "/" .. t.max, 32, 14, 24, rank >= t.max and ui.GOLD or ui.BONE)
					else
						ui.box(box, "icon_lock", 32, 14, 30, 30)
					end
					ui.label(box, i18n.t("TAL_" .. t.id), 0, -32, 16, open and ui.BONE or ui.DIM, cw - 24)
					ui.button(box, function() app.open_popup("talents", { sel = t.id }) end, { id = "talent_" .. t.id })
				end
			end
		end
		y = y - 28 - 4 * (chh + 8) - 6
		-- chosen talent: what it gives now and after one more rank
		local t = talents.BY_ID[sel]
		local rank = talents.rank(d.talents, sel)
		local why = talents.blocker(d.talents, sel, d.commander_lvl, d.gold)
		local box = ui.slice(p, "panel_dark", 0, y - 56, w - 50, 108, ui.WHITE, 16)
		ui.icon(box, t.icon, -w / 2 + 74, 0, 62)
		ui.label(box, i18n.t("TAL_" .. sel), 40, 30, 21, ui.GOLD, w - 200)
		ui.label(box, i18n.t("TALD_" .. sel), 40, 2, 17, ui.BONE, w - 200)
		local val = rank > 0 and talent_value(t, rank) or "0"
		if rank < t.max then val = val .. "  »  " .. talent_value(t, rank + 1) end
		ui.label(box, val, 40, -28, 21, ui.GREEN, w - 200)
		local by = -hh / 2 + 52
		local cost = talents.cost(d.talents)
		if why == "max" then
			ui.label(p, i18n.t("MAX"), 90, by, 26, ui.GOLD, 200)
		elseif why == "branch" or why == "points" then
			ui.label(p, i18n.t(why == "branch" and "TALENT_BRANCH" or "TALENT_NO_POINTS", { n = t.req - talents.spent(d.talents, t.branch), b = i18n.t("BRANCH_" .. t.branch) }),
				90, by, 18, ui.DIM, w - 280, { lines = 2 })
		else
			ui.btn(p, why and "btn_dark" or "btn_gold", 90, by, w - 280, 72, i18n.t("TALENT_LEARN", { g = cost }), 24, function()
				if progress.learn_talent(sel) then
					audio.play("levelup")
					app.refresh_then_popup("talents", { sel = sel })
				else
					audio.play("blocked")
					ui.toast(app, i18n.t("NEED_GOLD"))
				end
			end, { icon = "icon_gold", icon_size = 36, id = "learn" })
		end
		if talents.spent(d.talents) > 0 then
			ui.btn(p, "btn_dark", -w / 2 + 110, by, 160, 60, tostring(talents.RESET_DIAMONDS), 20, function()
				if d.diamonds < talents.RESET_DIAMONDS then
					audio.play("blocked")
					ui.toast(app, i18n.t("NEED_DIAMONDS"))
				else
					app.open_popup("talent_reset")
				end
			end, { icon = "icon_diamond", icon_size = 30, id = "talent_reset" })
			ui.label(p, i18n.t("TALENT_RESET"), -w / 2 + 110, by + 42, 15, ui.DIM, 170)
		end
	end

	B.talent_reset = function(app, root)
		local p, w, hh = panel(root, app, 580, 400, i18n.t("TALENT_RESET"))
		ui.label(p, i18n.t("TALENT_RESET_ASK", { d = talents.RESET_DIAMONDS, g = talents.refund(progress.data.talents) }), 0, 40, 21, ui.BONE, w - 80, { lines = 3 })
		local half = (w - 100) / 2
		ui.btn(p, "btn_dark", -half / 2 - 10, -hh / 2 + 66, half, 74, i18n.t("CANCEL"), 23, function() app.open_popup("talents") end, { id = "cancel" })
		ui.btn(p, "btn_purple", half / 2 + 10, -hh / 2 + 66, half, 74, i18n.t("TALENT_RESET"), 23, function()
			if progress.reset_talents() then audio.play("shield") end
			app.refresh_then_popup("talents")
		end, { icon = "icon_diamond", icon_size = 34, id = "confirm" })
	end

	-- ---------------------------------------------------------------- leaderboard
	B.leaders = function(app, root, data)
		local p, w, hh = panel(root, app, 620, math.min(1000, app.vh - 80), i18n.t("LEADERS"))
		close_btn(app, p, w, hh)
		ui.label(p, i18n.t("LEADERS_SUB", { n = progress.data.max_prestige }), 0, hh / 2 - 74, 18, ui.PRESTIGE, w - 100)
		local guest = leaderboard.can_authorize()
		local bottom = -hh / 2 + (guest and 130 or 24)
		local top = hh / 2 - 100
		if not data.done then
			ui.label(p, i18n.t("LOADING"), 0, 0, 22, ui.DIM, w - 80)
			local popup = app.popup
			leaderboard.fetch(function(list)
				-- the player may have closed the window meanwhile
				if app.popup == popup then app.open_popup("leaders", { done = true, list = list }) end
			end)
		elseif not data.list or #data.list == 0 then
			ui.label(p, i18n.t(data.list and "LEADERS_EMPTY" or "LEADERS_ERROR"), 0, 0, 21, ui.DIM, w - 80, { lines = 2 })
		else
			local sc = ui.scroll(p, 0, (top + bottom) / 2, w - 40, top - bottom)
			local rh = 60
			for i, e in ipairs(data.list) do
				local box = ui.slice(sc.content, e.me and "card_legendary" or "panel_dark", 0, -rh / 2 - 4 - (i - 1) * (rh + 6), w - 60, rh, ui.WHITE, 14)
				ui.text(box, tostring(e.rank), -w / 2 + 64, 0, 22, e.rank <= 3 and ui.GOLD or ui.DIM)
				local name = (e.name and e.name ~= "") and e.name or i18n.t("LEADERS_HIDDEN")
				ui.label(box, name, -w / 2 + 104, 0, 20, ui.BONE, w - 320, { pivot = gui.PIVOT_W })
				ui.box(box, "icon_prestige", w / 2 - 150, 0, 32, 32)
				ui.label(box, tostring(e.score), w / 2 - 50, 0, 22, ui.PRESTIGE, 90, { pivot = gui.PIVOT_E })
			end
			sc.set_height(#data.list * (rh + 6) + 8)
		end
		if guest then
			ui.label(p, i18n.t("LEADERS_LOGIN_NOTE"), 0, -hh / 2 + 104, 16, ui.DIM, w - 60)
			ui.btn(p, "btn_purple", 0, -hh / 2 + 54, w - 160, 66, i18n.t("LOGIN"), 23, function()
				leaderboard.authorize(function(ok)
					if ok then
						leaderboard.submit(progress.data.max_prestige)
						app.open_popup("leaders")
					end
				end)
			end, { id = "login" })
		end
	end

	-- ---------------------------------------------------------------- season results
	B.season = function(app, root, data)
		local lg = config.LEAGUES[data.league]
		local reset = data.before ~= data.after
		local p, w, hh = panel(root, app, 600, 700, i18n.t("SEASON_OVER"))
		ui.spin(ui.glow(ui.box(p, "rays", 0, hh / 2 - 190, 420, 420, ui.hex(lg.color, 0.35))), 10)
		ui.pop(ui.box(p, "league_badge", 0, hh / 2 - 170, 170, 170, ui.hex(lg.color)), 0.3, 1, 0.4)
		ui.label(p, i18n.t("LEAGUE_" .. lg.id), 0, hh / 2 - 284, 30, ui.hex(lg.color), w - 60)
		ui.label(p, i18n.t("SEASON_REWARD"), 0, hh / 2 - 326, 18, ui.DIM, w - 60)
		sum_rows(p, hh / 2 - 396, w, data.reward)
		if data.reward.chests > 0 then ui.label(p, i18n.t("CHESTS_IN_HUB"), 0, hh / 2 - 458, 16, ui.DIM, w - 60) end
		if reset then
			ui.label(p, i18n.t("SEASON_RESET", { a = data.before, b = data.after }), 0, hh / 2 - 510, 17, ui.BONE, w - 60, { lines = 2 })
		end
		audio.play("levelup")
		ui.btn(p, "btn_gold", 0, -hh / 2 + 66, w - 180, 78, i18n.t("CONTINUE"), 27, function()
			app.close_popup()
			app.rebuild()
		end, { pulse = true, id = "continue" })
	end

	-- ---------------------------------------------------------------- purchases
	-- data: { ids = { product ids }, restored = true when they were paid earlier }
	B.purchase = function(app, root, data)
		local ids = data.ids
		local p, w, hh = panel(root, app, 600, 330 + #ids * 130, i18n.t(data.restored and "PURCHASE_RESTORED" or "PURCHASE_DONE"))
		ui.spin(ui.glow(ui.box(p, "rays", 0, 20, 460, 460, V4(1, 0.85, 0.45, 0.3))), 10)
		ui.confetti(app.popup_root, app.vw / 2, app.vh + 40, app.vw, 36)
		local tab
		for i, id in ipairs(ids) do
			local g = products.get(id).grant
			local y = hh / 2 - 120 - (i - 1) * 130
			local box = ui.slice(p, "panel_dark", 0, y, w - 60, 118, ui.WHITE, 16)
			ui.label(box, i18n.t("IAP_" .. id), 0, 34, 22, ui.GOLD, w - 90)
			if next(g) then
				widgets.reward_row(box, { diamonds = g.diamonds, gold = g.gold, booster = g.booster, booster_count = g.booster_count, cards = g.cards, count = g.count }, 0, -4, 38)
			end
			if id == "season_pass" or id == "fund" or id == "gem_card" or id == "no_ads" then
				ui.label(box, i18n.t("BOUGHT_" .. id, { a = products.GEM_CARD.daily, b = progress.gem_card_days() }), 0, next(g) and -40 or -12, 16, ui.BONE, w - 90, { lines = 2 })
			end
			if id == "season_pass" and progress.pass_claimable() > 0 then tab = "pass" end
			if id == "fund" and progress.fund_ready() and not tab then tab = "shop" end
		end
		ui.btn(p, "btn_gold", 0, -hh / 2 + 66, w - 180, 78, i18n.t(tab and "OPEN" or "CONTINUE"), 27, function()
			app.close_popup()
			if app.popup then return end
			app.rebuild()
			if tab == "pass" then app.open_popup("pass") elseif tab then app.set_tab(tab) end
		end, { pulse = true, id = "continue" })
	end

	-- ---------------------------------------------------------------- notices
	local function notice(app, root, title, text, button, fn, sprite)
		local p, w, hh = panel(root, app, 580, 420, title)
		ui.icon(p, sprite, 0, hh / 2 - 112, 96)
		ui.label(p, text, 0, -14, 21, ui.BONE, w - 80, { lines = 3 })
		ui.btn(p, "btn_gold", 0, -hh / 2 + 66, w - 180, 76, button, 26, fn, { id = "continue" })
	end

	B.abandoned = function(app, root, data)
		notice(app, root, i18n.t("ABANDONED"), i18n.t("ABANDONED_TEXT", { n = math.abs(data.prestige_delta or 0) }), i18n.t("CONTINUE"),
			function() app.close_popup() end, "icon_pvp")
	end

	B.save_error = function(app, root, data)
		notice(app, root, i18n.t("SAVE_ERROR"), i18n.t("SAVE_ERROR_TEXT"), i18n.t("RETRY"), function() data.retry() end, "icon_globe")
	end
end

return M
