-- Shop tab (Druid scroll): starter pack, free things, daily card deals, purchases from the portal catalog,
-- chests (with their odds), gold for diamonds, boosters and locked squads.
-- Real-money prices come only from the catalog of the portal; without it the sections are not drawn.
local ui = require "main.gui.ui"
local widgets = require "main.gui.widgets"
local config = require "main.modules.config"
local squads = require "main.modules.squads"
local progress = require "main.modules.progress"
local products = require "main.modules.products"
local quests = require "main.modules.quests"
local platform = require "main.modules.platform"
local iap = require "main.modules.iap"
local i18n = require "main.modules.i18n"
local audio = require "main.modules.audio"

local M = {}
local V4 = vmath.vector4

local function fail(app, key)
	audio.play("blocked")
	ui.toast(app, i18n.t(key))
end

local function price_btn(parent, x, y, w, sprite, icon, amount, fn, opts)
	return ui.btn(parent, sprite, x, y, w, 52, tostring(amount), 22, fn, { icon = icon, icon_size = 32, disabled = opts and opts.disabled, id = opts and opts.id })
end

local function buy_btn(app, parent, id, x, y, w, h)
	return ui.btn(parent, "btn_gold", x, y, w, h, iap.item(id).price, 24, function() app.buy_product(id) end, { id = "buy_" .. id })
end

-- One purchase with a state: sold / active / something to collect.
local function pack_card(app, C, id, x, y, w, h)
	local d = progress.data
	local ICON = { season_pass = "icon_star", gem_card = "icon_diamond", no_ads = "icon_ad", fund = "icon_trophy" }
	local FRAME = { season_pass = "card_legendary", gem_card = "card_epic", no_ads = "card_rare", fund = "card_epic" }
	local vars = { n = progress.pass_state().number, a = products.GEM_CARD.daily, b = products.GEM_CARD.days, c = products.get("gem_card").grant.diamonds,
		d = products.get("no_ads").grant.diamonds, e = products.FUND_TOTAL }
	local box = ui.slice(C, FRAME[id], x, y, w, h, ui.WHITE, 20)
	ui.icon(box, ICON[id], -w / 2 + 48, h / 2 - 52, 62)
	ui.label(box, i18n.t("IAP_" .. id), -w / 2 + 90, h / 2 - 34, 21, ui.GOLD, w - 104, { pivot = gui.PIVOT_W })
	ui.label(box, i18n.t("IAPD_" .. id, vars), 40, h / 2 - 82, 15, ui.BONE, w - 110, { lines = 3 })
	local by, bw = -h / 2 + 38, w - 28
	if id == "season_pass" and d.pass.premium then
		ui.btn(box, "btn_dark", 0, by, bw, 54, i18n.t("OPEN"), 20, function() app.open_popup("pass") end, { icon = "icon_check", icon_size = 30 })
	elseif id == "no_ads" and progress.no_ads() then
		ui.box(box, "icon_check", 0, by + 2, 44, 44)
	elseif id == "gem_card" and progress.gem_card_days() > 0 then
		local days = i18n.t("DAYS_LEFT", { n = progress.gem_card_days() })
		if progress.gem_card_ready() then
			ui.btn(box, "btn_purple", 0, by, bw, 54, i18n.t("CLAIM") .. " +" .. products.GEM_CARD.daily, 20, function()
				local rw = progress.claim_gem_card()
				if rw then app.open_popup("reward", { reward = rw, title = i18n.t("IAP_gem_card") }) end
			end, { pulse = true, icon = "icon_diamond", icon_size = 30, id = "gem_card_claim" })
		elseif iap.available(id) and progress.gem_card_days() <= 5 then
			buy_btn(app, box, id, bw / 4, by, bw / 2 - 6, 54)
			ui.label(box, days, -bw / 4, by, 16, ui.BONE, bw / 2 - 12)
		else
			ui.label(box, days, 0, by, 18, ui.BONE, bw)
		end
	elseif id == "fund" and progress.owns("fund") then
		local f = progress.fund_next()
		if progress.fund_ready() then
			ui.btn(box, "btn_purple", 0, by, bw, 54, i18n.t("CLAIM") .. " +" .. f.diamonds, 20, function()
				local rw = progress.claim_fund()
				if rw then app.open_popup("reward", { reward = rw, title = i18n.t("IAP_fund") }) end
			end, { pulse = true, icon = "icon_diamond", icon_size = 30, id = "fund_claim" })
		elseif f then
			ui.label(box, i18n.t("FUND_NEXT", { n = f.stage, d = f.diamonds }), 0, by, 17, ui.BONE, bw)
		end
	else
		buy_btn(app, box, id, 0, by, bw, 54)
	end
end

local function pack_visible(id)
	if iap.available(id) then return true end
	if id == "season_pass" then return progress.data.pass.premium end
	if id == "gem_card" then return progress.gem_card_days() > 0 end
	if id == "fund" then return progress.owns("fund") and progress.fund_next() ~= nil end
	return progress.no_ads()
end

function M.build(app, parent, R, hub_st)
	local d = progress.data
	local land = app.orient == "landscape"
	local w = math.min(R.w, land and 1240 or 720)
	local sc = ui.scroll(parent, R.cx, R.cy, R.w, R.h, "shop")
	local C = sc.content
	local cols = math.max(3, math.min(5, math.floor(w / 230)))
	local tw = (w - 20 - (cols - 1) * 14) / cols
	local function col_x(i) return -w / 2 + 10 + tw / 2 + (i - 1) * (tw + 14) end
	local y = -10

	-- Starter pack: once, while it is not bought
	if iap.available("starter") then
		local h = 176
		local g = products.get("starter").grant
		local box = ui.slice(C, "card_legendary", 0, y - h / 2, w - 8, h, ui.WHITE, 22)
		local sq = squads.get(g.cards)
		local gl = ui.glow(ui.box(box, "rays", -w / 2 + 100, 0, 240, 240, V4(1, 0.8, 0.4, 0.3)))
		ui.spin(gl, 11)
		ui.bob(ui.icon(box, sq.sprite, -w / 2 + 100, 0, 136), 5, 0.8)
		local cx, cw = 86, w - 230
		ui.label(box, i18n.t("IAP_starter"), cx, h / 2 - 32, 25, ui.GOLD, cw)
		widgets.reward_row(box, { diamonds = g.diamonds, gold = g.gold, booster = g.booster, booster_count = g.booster_count, cards = g.cards, count = g.count }, cx, 10, math.min(38, cw / 11))
		buy_btn(app, box, "starter", cx, -h / 2 + 40, math.min(300, cw), 58)
		y = y - h - 18
	end

	-- 1. Free stuff
	y = y - 26
	widgets.section(C, i18n.t("SHOP_FREE"), 0, y, w, "icon_gift")
	y = y - 36 - 110
	do
		local left = progress.ad_diamonds_left()
		local box = ui.slice(C, left > 0 and "card_legendary" or "panel_dark", col_x(1), y, tw, 220, ui.WHITE, 20)
		local ic = ui.icon(box, "icon_diamond", 0, 40, 84)
		if left > 0 then ui.bob(ic, 5, 0.6) end
		ui.text(box, "+" .. config.AD_DIAMONDS, 0, -18, 28, ui.DIAMOND)
		if left > 0 then ui.label(box, i18n.t("ADS_LEFT", { n = left }), 0, -46, 15, ui.DIM, tw - 16) end
		if left <= 0 then
			ui.label(box, i18n.t("ADS_DONE"), 0, -74, 16, ui.BONE, tw - 16, { lines = 3 })
		elseif platform.rewarded_supported() then
			ui.btn(box, "btn_purple", 0, -82, tw - 20, 52, i18n.t("WATCH"), 20, function()
				if progress.ad_diamonds_left() > 0 then app.reward_diamonds() end
			end, { icon = "icon_ad", icon_size = 28, id = "ad_diamonds" })
		else
			ui.label(box, i18n.t("ADS_NONE"), 0, -82, 15, ui.DIM, tw - 16, { lines = 2 })
		end

		local rem = progress.free_chest_remaining()
		local gb = ui.slice(C, rem <= 0 and "card_epic" or "panel_dark", col_x(2), y, tw, 220, ui.WHITE, 20)
		local gi = ui.icon(gb, "icon_gift", 0, 40, 84)
		if rem <= 0 then ui.bob(gi, 5, 0.5) end
		ui.label(gb, i18n.t("FREE_GIFT"), 0, -24, 18, ui.GOLD, tw - 16)
		local lbl = ui.label(gb, rem <= 0 and i18n.t("READY") or i18n.fmt_time(rem), 0, -84, 18, ui.BONE, tw - 16)
		if rem > 0 then hub_st.timers[#hub_st.timers + 1] = { node = lbl, fn = function() return i18n.fmt_time(progress.free_chest_remaining()) end } end
		ui.button(gb, function()
			local res = progress.claim_free_chest()
			if res then app.open_popup("chest", res) else fail(app, "FREE_GIFT_WAIT") end
		end)

		local sb = ui.slice(C, "panel_dark", col_x(3), y, tw, 220, ui.WHITE, 20)
		ui.icon(sb, "icon_quest", 0, 40, 80)
		ui.label(sb, i18n.t("TAB_QUESTS"), 0, -24, 18, ui.GOLD, tw - 16)
		ui.label(sb, i18n.t("QUESTS_HINT"), 0, -70, 14, ui.DIM, tw - 20, { lines = 2 })
		ui.button(sb, function() app.set_tab("quests") end)
	end
	y = y - 110 - 24

	-- 2. Daily deals
	y = y - 26
	local hdr = widgets.section(C, i18n.t("SHOP_DEALS"), 0, y, w, "icon_cards")
	local tl = ui.text(hdr, i18n.fmt_time(quests.seconds_to_reset()), w / 2 - 90, 2, 18, ui.DIM)
	hub_st.timers[#hub_st.timers + 1] = { node = tl, fn = function() return i18n.fmt_time(quests.seconds_to_reset()) end }
	y = y - 36
	-- Free daily card gift (zero cost) - the Shop badge points here.
	local fd = d.daily and d.daily.free_deal
	if fd then
		local sq = squads.get(fd.id)
		local fh = 104
		local fcy = y - fh / 2
		local box = ui.slice(C, fd.claimed and "panel_dark" or "card_epic", 0, fcy, w - 8, fh,
			fd.claimed and V4(0.6, 0.62, 0.7, 1) or ui.WHITE, 18)
		ui.icon(box, sq.sprite, -w / 2 + 82, 0, 78, fd.claimed and V4(0.4, 0.4, 0.45, 1) or ui.WHITE)
		ui.box(box, ui.GEM_SPRITE[sq.color], -w / 2 + 46, 34, 24, 24)
		ui.label(box, i18n.t("FREE_DEAL"), -w / 2 + 130, 20, 15, ui.GOLD, w * 0.4, { pivot = gui.PIVOT_W })
		ui.label(box, i18n.t("SQ_" .. sq.id) .. "  x" .. fd.count, -w / 2 + 130, -8, 20, ui.BONE, w * 0.45, { pivot = gui.PIVOT_W })
		if fd.claimed then
			ui.box(box, "icon_check", w / 2 - 90, 0, 44, 44)
		else
			ui.btn(box, "btn_gold", w / 2 - 90, 0, 150, 62, i18n.t("CLAIM"), 20, function()
				if progress.claim_free_deal() then
					audio.play("quest")
					app.rebuild()
				end
			end, { pulse = true, icon = "icon_gift", icon_size = 30 })
		end
		y = y - fh - 16
	end
	y = y - 140
	for i, deal in ipairs(d.daily and d.daily.deals or {}) do
		local sq = squads.get(deal.id)
		local x = col_x(((i - 1) % cols) + 1)
		local box = ui.slice(C, ui.RARITY_FRAME[sq.rarity], x, y, tw, 270, deal.bought and V4(0.5, 0.5, 0.55, 1) or ui.WHITE, 20)
		ui.icon(box, sq.sprite, 0, 48, math.min(tw - 40, 110), deal.bought and V4(0.4, 0.4, 0.45, 1) or ui.WHITE)
		ui.label(box, i18n.t("SQ_" .. sq.id), 0, -26, 17, ui.BONE, tw - 16)
		ui.text(box, "x" .. deal.count, 0, -56, 26, ui.RARITY_COLOR[sq.rarity])
		if deal.bought then
			ui.box(box, "icon_check", 0, -100, 40, 40)
		else
			price_btn(box, 0, -100, tw - 20, d.gold >= deal.price and "btn_gold" or "btn_dark", "icon_gold", deal.price, function()
				if progress.buy_deal(i) then
					audio.play("upgrade")
					app.rebuild()
				else
					fail(app, "NEED_GOLD")
				end
			end)
		end
	end
	y = y - 140 - 24

	-- 3. Purchases: passes and packs in two columns, then diamonds
	local packs = {}
	for _, id in ipairs({ "season_pass", "gem_card", "fund", "no_ads" }) do
		if pack_visible(id) then packs[#packs + 1] = id end
	end
	if #packs > 0 then
		y = y - 26
		widgets.section(C, i18n.t("SHOP_PACKS"), 0, y, w, "icon_star")
		y = y - 36
		local pc = land and 4 or 2
		local pw, ph = (w - 8 - (pc - 1) * 14) / pc, 196
		for i, id in ipairs(packs) do
			local col, row = (i - 1) % pc, math.floor((i - 1) / pc)
			pack_card(app, C, id, -w / 2 + 4 + pw / 2 + col * (pw + 14), y - ph / 2 - row * (ph + 14), pw, ph)
		end
		y = y - math.ceil(#packs / pc) * (ph + 14) - 10
	end
	local gems = {}
	for _, id in ipairs({ "gems_s", "gems_m", "gems_l", "gems_xl" }) do if iap.available(id) then gems[#gems + 1] = id end end
	if #gems > 0 then
		y = y - 26
		widgets.section(C, i18n.t("SHOP_GEMS"), 0, y, w, "icon_diamond")
		y = y - 36
		local gc = 4
		local gw, gh = (w - 8 - (gc - 1) * 12) / gc, 210
		for i, id in ipairs(gems) do
			local n = products.get(id).grant.diamonds
			local box = ui.slice(C, i >= 3 and "card_legendary" or "card_common", -w / 2 + 4 + gw / 2 + (i - 1) * (gw + 12), y - gh / 2, gw, gh, ui.WHITE, 20)
			ui.icon(box, "icon_diamond", 0, 46, math.min(gw - 40, 60 + i * 10))
			ui.label(box, ui.short_num(n), 0, -22, 28, ui.DIAMOND, gw - 16)
			ui.btn(box, "btn_gold", 0, -gh / 2 + 38, gw - 18, 54, iap.item(id).price, 20, function() app.buy_product(id) end, { id = "buy_" .. id })
		end
		y = y - gh - 24
	end

	-- 4. Chests for diamonds and one for gold
	y = y - 26
	widgets.section(C, i18n.t("SHOP_CHESTS"), 0, y, w, "chest_royal")
	y = y - 36 - 125
	for i, rar in ipairs(config.CHEST_ORDER) do
		local def = config.CHESTS[rar]
		local box = ui.slice(C, i == 3 and "card_legendary" or (i == 2 and "card_rare" or "card_common"), col_x(i), y, tw, 250, ui.WHITE, 20)
		if i == 3 then
			local rays = ui.glow(ui.box(box, "rays", 0, 40, 200, 200, V4(0.5, 0.9, 1, 0.3)))
			ui.spin(rays, 10)
		end
		ui.icon(box, def.sprite, 0, 44, math.min(tw - 30, 110))
		ui.label(box, i18n.t("CHEST_" .. rar), 0, -30, 17, ui.BONE, tw - 16)
		ui.label(box, i18n.t("CARDS_RANGE", { a = def.cards_min, b = def.cards_max }), 0, -56, 15, ui.DIM, tw - 16)
		price_btn(box, 0, -96, tw - 20, d.diamonds >= def.diamonds and "btn_purple" or "btn_dark", "icon_diamond", def.diamonds, function()
			local res = progress.buy_chest(rar)
			if res then app.open_popup("chest", res) else fail(app, "NEED_DIAMONDS") end
		end, { id = "chest_" .. rar })
		ui.btn(box, "btn_round", tw / 2 - 26, 100, 44, 44, "?", 24, function() app.open_popup("chest_info", { rarity = rar }) end, { id = "odds_" .. rar })
	end
	y = y - 125 - 16
	do
		local gc, left = config.GOLD_CHEST, progress.gold_chests_left()
		local h = 104
		local box = ui.slice(C, left > 0 and "panel_stone" or "panel_dark", 0, y - h / 2, w - 8, h, ui.WHITE, 18)
		ui.icon(box, config.CHESTS[gc.rarity].sprite, -w / 2 + 70, 0, 80)
		ui.label(box, i18n.t("GOLD_CHEST"), -w / 2 + 124, 16, 20, ui.GOLD, w - 370, { pivot = gui.PIVOT_W })
		ui.label(box, i18n.t("ADS_LEFT", { n = left }), -w / 2 + 124, -16, 16, ui.DIM, w - 370, { pivot = gui.PIVOT_W })
		price_btn(box, w / 2 - 120, 0, 200, left > 0 and d.gold >= gc.gold and "btn_gold" or "btn_dark", "icon_gold", gc.gold, function()
			if left <= 0 then return fail(app, "ADS_DONE") end
			local res = progress.buy_gold_chest()
			if res then app.open_popup("chest", res) else fail(app, "NEED_GOLD") end
		end, { id = "gold_chest" })
		y = y - h - 24
	end

	-- 5. Gold for diamonds
	y = y - 26
	widgets.section(C, i18n.t("SHOP_GOLD"), 0, y, w, "icon_gold")
	y = y - 36 - 95
	for i, pk in ipairs(config.GOLD_PACKS) do
		local box = ui.slice(C, "panel_stone", col_x(i), y, tw, 190, ui.WHITE, 20)
		ui.icon(box, "icon_gold", 0, 40, 60 + i * 10)
		ui.label(box, ui.short_num(pk.gold), 0, -20, 24, ui.GOLD, tw - 16)
		price_btn(box, 0, -62, tw - 20, d.diamonds >= pk.diamonds and "btn_purple" or "btn_dark", "icon_diamond", pk.diamonds, function()
			if progress.buy_gold(i) then audio.play("coin"); app.rebuild() else fail(app, "NEED_DIAMONDS") end
		end, { id = "gold" .. i })
	end
	y = y - 95 - 24

	-- 6. Boosters for gold
	y = y - 26
	widgets.section(C, i18n.t("SHOP_BOOSTERS"), 0, y, w, "boost_hammer")
	y = y - 36 - 110
	for i, kind in ipairs(config.BOOSTER_ORDER) do
		local b = config.BOOSTERS[kind]
		local box = ui.slice(C, "panel_stone", col_x(i), y, tw, 220, ui.WHITE, 20)
		ui.icon(box, b.sprite, 0, 44, 84)
		ui.label(box, i18n.t("BOOST_" .. kind), 0, -14, 18, ui.BONE, tw - 16)
		ui.label(box, i18n.t("OWNED_FMT", { n = d.boosters[kind] or 0 }), 0, -40, 15, ui.DIM, tw - 16)
		price_btn(box, 0, -82, tw - 20, d.gold >= b.gold_cost and "btn_gold" or "btn_dark", "icon_gold", b.gold_cost, function()
			if progress.buy_booster(kind) then
				audio.play("coin")
				app.rebuild()
			else
				fail(app, "NEED_GOLD")
			end
		end)
	end
	y = y - 110 - 24

	-- 7. Locked squads that can be opened now
	local locked = {}
	for _, sq in ipairs(squads.LIST) do
		if not d.cards[sq.id].unlocked and squads.region(sq.id) <= progress.region() then locked[#locked + 1] = sq end
	end
	if #locked > 0 then
		y = y - 26
		widgets.section(C, i18n.t("SHOP_SQUADS"), 0, y, w, "icon_lock")
		y = y - 36
		local ch = 250
		for idx, sq in ipairs(locked) do
			local r = math.floor((idx - 1) / cols)
			local c = (idx - 1) % cols
			local cy = y - ch / 2 - r * (ch + 14)
			widgets.card_tile(C, sq, col_x(c + 1), cy, tw, ch, { on_tap = function() app.open_popup("card", { id = sq.id }) end })
		end
		y = y - math.ceil(#locked / cols) * (ch + 14)
	end
	sc.set_height(-y + 30)
end

return M
