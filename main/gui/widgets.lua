-- Shared composite widgets: squad card (Clash Royale style), chest slot, reward chips, section headers.
local ui = require "main.gui.ui"
local config = require "main.modules.config"
local squads = require "main.modules.squads"
local progress = require "main.modules.progress"
local quests = require "main.modules.quests"
local i18n = require "main.modules.i18n"

local M = {}
local V4 = vmath.vector4

-- Squad card in Clash Royale style: rarity frame, big art, colour gem (its lane), level ribbon and
-- the card-count bar under it (green + arrow when an upgrade is ready).
-- opts: tut (hand pointer), on_tap, deck (bigger fonts), hide_bar
function M.card_tile(parent, sq, x, y, w, h, opts)
	opts = opts or {}
	local d = progress.data
	local c = d.cards[sq.id]
	local unlocked = c.unlocked
	local req = squads.upgrade_req(sq.id, c.level)
	local can_up = progress.can_upgrade_card(sq.id)
	local bar_h = opts.hide_bar and 0 or math.max(22, math.floor(h * 0.1))
	local ch = h - bar_h - (bar_h > 0 and 6 or 0)
	local cy = y + (h - ch) / 2

	local holder = ui.pane(parent, x, cy)
	if can_up then
		local gl = ui.glow(ui.box(holder, "glow", 0, 0, w * 1.5, ch * 1.3, V4(0.3, 1, 0.5, 0.28)))
		ui.pulse(gl, 1.06, 0.6)
	end
	local frame = ui.RARITY_FRAME[sq.rarity] or "card_common"
	local card = ui.slice(holder, frame, 0, 0, w, ch, unlocked and ui.WHITE or V4(0.45, 0.47, 0.56, 1), 20)
	if opts.on_tap then ui.button(card, opts.on_tap, { id = "card_" .. sq.id }) end

	local art_size = math.min(w - 22, ch - 44)
	if unlocked then
		local col = ui.GEM_COLOR[sq.color] or ui.WHITE
		ui.box(card, "glow", 0, 8, art_size * 1.15, art_size * 1.15, V4(col.x, col.y, col.z, 0.2))
	end
	local art = ui.icon(card, sq.sprite, 0, 8, art_size, unlocked and ui.WHITE or V4(0.08, 0.09, 0.14, 0.9))
	if unlocked then ui.bob(art, 3, 1.3, math.random() * 0.6) end
	ui.box(card, ui.GEM_SPRITE[sq.color], -w / 2 + 20, ch / 2 - 20, 28, 28)
	if unlocked and sq.class and squads.CLASS_ICON[sq.class] then
		local cls_bg = ui.box(card, "badge_dot", -w / 2 + 50, ch / 2 - 20, 24, 24, ui.hex("#1b273b"))
		ui.icon(cls_bg, squads.CLASS_ICON[sq.class], 0, 0, 16, ui.GOLD)
	end

	if unlocked then
		local rw = math.min(w - 20, opts.deck and 120 or 96)
		local rib = ui.slice(card, "panel_dark", 0, -ch / 2 + 16, rw, opts.deck and 32 or 28, ui.WHITE, 12)
		ui.label(rib, i18n.t("LVL_FMT", { n = c.level }), 0, 2, opts.deck and 20 or 17, ui.RARITY_COLOR[sq.rarity] or ui.BONE, rw - 12)
	else
		ui.text(card, "?", 0, 8, art_size * 0.5, ui.DIM)
		local reg = squads.region(sq.id)
		if reg > progress.region() then
			ui.label(card, i18n.t("REGION_FMT", { n = reg }), 0, -ch / 2 + 18, 15, ui.DIM, w - 14)
		end
		ui.box(card, "icon_lock", w / 2 - 20, ch / 2 - 20, 24, 24)
	end
	if c.new then
		local tag = ui.slice(card, "btn_crimson", w / 2 - 30, ch / 2 - 16, 60, 26, ui.WHITE, 10)
		ui.text(tag, i18n.t("NEW"), 0, 2, 14, ui.WHITE)
		ui.pulse(tag, 1.1, 0.4)
	end

	if bar_h > 0 and unlocked then
		local by = y - h / 2 + bar_h / 2
		if req then
			local bar = ui.bar(parent, x, by, w - 4, bar_h, math.min(1, c.count / req), can_up and ui.GREEN or ui.BLUE,
				{ text = c.count .. "/" .. req, text_size = math.max(14, bar_h - 7) })
			if can_up then
				local arrow = ui.box(bar.bg, "icon_play", -(w - 4) / 2 + 2, 0, bar_h + 8, bar_h + 8, ui.GREEN)
				gui.set_euler(arrow, vmath.vector3(0, 0, 90))
				ui.bob(arrow, 3, 0.4)
			end
		else
			local mx = ui.slice(parent, "panel_dark", x, by, w - 4, bar_h, ui.WHITE, 8)
			ui.text(mx, i18n.t("MAX"), 0, 1, math.max(14, bar_h - 7), ui.GOLD)
		end
	end
	if opts.tut then
		local hand = ui.box(card, "icon_hand", 22, -16, 64, 64)
		ui.pulse(hand, 1.18, 0.45)
		local gl = ui.glow(ui.slice(card, "tab_active", 0, 0, w + 14, ch + 14, ui.GOLD, 18))
		ui.pulse(gl, 1.03, 0.4)
	end
	return card
end

-- Reward chips ({gold, diamonds, booster+count, cards+count, chest}) laid out horizontally around x.
function M.reward_row(parent, reward, x, y, size, color)
	local items = {}
	if reward.gold then items[#items + 1] = { "icon_gold", "+" .. reward.gold, ui.GOLD } end
	if reward.diamonds then items[#items + 1] = { "icon_diamond", "+" .. reward.diamonds, ui.DIAMOND } end
	if reward.booster then items[#items + 1] = { config.BOOSTERS[reward.booster].sprite, "x" .. (reward.booster_count or reward.count or 1), ui.BONE } end
	if reward.cards then items[#items + 1] = { squads.get(progress.reward_card(reward)).sprite, "x" .. (reward.count or 1), ui.BONE } end
	if reward.chest then items[#items + 1] = { config.CHESTS[reward.chest].sprite, "", ui.BONE } end
	size = size or 40
	-- measured layout: long numbers never run into the neighbour icon
	local gap, between, total = size * 0.14, size * 0.45, 0
	for _, it in ipairs(items) do
		it.icon = size * (it[2] == "" and 1.3 or 1)
		it.w = it.icon
		if it[2] ~= "" then
			it.node = ui.text(parent, it[2], 0, y, size * 0.55, color or it[3])
			it.tw = ui.text_width(it.node) * gui.get_scale(it.node).x
			it.w = it.w + gap + it.tw
		end
		total = total + it.w
	end
	local left = x - (total + between * (#items - 1)) / 2
	for _, it in ipairs(items) do
		ui.icon(parent, it[1], left + it.icon / 2, y, it.icon)
		if it.node then gui.set_position(it.node, vmath.vector3(left + it.icon + gap + it.tw / 2, y, 0)) end
		left = left + it.w + between
	end
end

function M.section(parent, title, x, y, w, icon)
	local bar = ui.slice(parent, "panel_dark", x, y, w, 46, V4(1, 1, 1, 0.9), 14)
	if icon then ui.icon(bar, icon, -w / 2 + 30, 0, 34) end
	ui.label(bar, title, icon and 14 or 0, 2, 22, ui.GOLD, w - 90)
	return bar
end

-- Active Class Synergy badge for the equipped 3-hero squad.
function M.synergy_pill(parent, syn, x, y, w, h)
	if not syn then return nil end
	h = h or 44
	local is_t2 = (syn.tier or 1) >= 2
	local box = ui.slice(parent, is_t2 and "card_rare" or "panel_dark", x, y, w, h, ui.WHITE, 14)
	local ic = (syn.class and squads.CLASS_ICON[syn.class]) or "icon_star"
	ui.icon(box, ic, -w / 2 + 24, 0, 26, is_t2 and ui.GOLD or ui.DIAMOND)
	local title = i18n.t("SYN_" .. syn.id)
	local desc = i18n.t("SYND_" .. syn.id)
	ui.label(box, title .. "  •  " .. desc, 14, 1, h >= 44 and 16 or 14, is_t2 and ui.GOLD or ui.BONE, w - 58)
	return box
end

-- Chest slot: the first 4 chests of the queue. more: chests waiting behind them (shown on the last slot).
function M.chest_slot(parent, app, i, x, y, w, h, more)
	local d = progress.data
	local rarity = d.chests[i]
	local box = ui.slice(parent, rarity and "card_rare" or "panel_dark", x, y, w, h, ui.WHITE, 18)
	if not rarity then
		gui.set_alpha(box, 0.7)
		ui.box(box, "chest_wood", 0, 10, math.min(w - 30, 70), math.min(w - 30, 70), V4(0.2, 0.22, 0.3, 0.6))
		ui.label(box, i18n.t("EMPTY_SLOT"), 0, -h / 2 + 22, 15, ui.DIM, w - 14)
		return
	end
	local size = math.min(w - 20, h - 64, 92)
	local rays = ui.glow(ui.box(box, "rays", 0, 14, size * 2, size * 2, V4(1, 0.85, 0.4, 0.45)))
	ui.spin(rays, 7)
	ui.bob(ui.icon(box, config.CHESTS[rarity].sprite, 0, 16, size), 6, 0.45)
	ui.button(box, function()
		local res = progress.open_chest(i)
		if res then app.open_popup("chest", res) end
	end, { id = "chest" .. i })
	local b = ui.slice(box, "btn_gold", 0, -h / 2 + 24, w - 16, 38, ui.WHITE, 14)
	ui.label(b, i18n.t("READY"), 0, 3, 17, ui.WHITE, w - 30)
	ui.pulse(b, 1.06, 0.4)
	if (more or 0) > 0 then
		local tag = ui.slice(box, "btn_crimson", w / 2 - 28, h / 2 - 14, 60, 32, ui.WHITE, 12)
		ui.text(tag, "+" .. more, 0, 2, 18, ui.WHITE)
	end
	if i == 1 and d.onboarding_step == 1 then
		local hand = ui.box(box, "icon_hand", 0, 24, 54, 54)
		ui.pulse(hand, 1.22, 0.4)
	end
end

-- List row: icon, title, progress bar or subtitle on the left, the action on the right (see quests and goals).
-- o: icon, title, value, target, reward, done, claimed, on_claim, id
function M.task_row(parent, x, y, w, h, o)
	local box = ui.slice(parent, o.claimed and "panel_dark" or (o.done and "card_rare" or "panel_stone"), x, y, w, h,
		o.claimed and V4(0.7, 0.72, 0.8, 1) or ui.WHITE, 20)
	ui.icon(box, o.icon, -w / 2 + 52, 4, math.min(64, h - 44))
	local tx, tw = -w / 2 + 100, w - 100 - 200
	ui.label(box, o.title, tx, h * 0.17, 19, ui.BONE, tw, { pivot = gui.PIVOT_W })
	ui.bar(box, tx + tw / 2, -h * 0.17, tw, 26, math.min(1, o.value / o.target), o.done and ui.GREEN or ui.BLUE,
		{ text = ui.short_num(math.min(o.value, o.target)) .. " / " .. ui.short_num(o.target), text_size = 16 })
	local bx = w / 2 - 94
	if o.claimed then
		ui.box(box, "icon_check", bx, 0, 52, 52)
	elseif o.done then
		M.reward_row(box, o.reward, bx, h * 0.29, 22)
		ui.btn(box, "btn_gold", bx, -h * 0.12, 160, 58, i18n.t("CLAIM"), 21, o.on_claim, { pulse = true, id = o.id })
	else
		M.reward_row(box, o.reward, bx, 0, 32)
	end
	return box
end

return M
