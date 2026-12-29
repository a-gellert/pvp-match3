-- Player persistence & economy: currencies, prestige/leagues, cards, chests, stars, trophy road,
-- free chest, talents, season pass, purchases, rewards and notification badges. Pure Lua.
local config = require "main.modules.config"
local squads = require "main.modules.squads"
local campaign = require "main.modules.campaign"
local quests = require "main.modules.quests"
local talents = require "main.modules.talents"
local season = require "main.modules.season"
local goals = require "main.modules.goals"
local products = require "main.modules.products"
local rng = require "main.modules.rng"

local M = {}

M.VERSION = 4
-- Where a save goes: set by the app (main/modules/save.lua). Tests and simulations leave it empty.
M.persist = nil

local function default_data()
	local cards = {}
	for _, s in ipairs(squads.LIST) do
		cards[s.id] = {
			unlocked = s.starter == true,
			level = 1,
			count = 0,
		}
	end
	return {
		version = M.VERSION,
		gold = 100,
		diamonds = 30,
		prestige = 0,
		max_prestige = 0,
		max_moves = config.START_MOVES,
		commander_lvl = 1,
		max_stage_unlocked = 1,
		onboarding_done = false,
		onboarding_step = 0, -- 0: first 3 battles, 1: upgrade a card in the hub, 2: done
		lang = "",
		sound = true,
		music = true,
		battle_speed = 2, -- web sessions default to the fast battle pace
		slots = {
			red = "red_militia",
			yellow = "yellow_archers",
			purple = "purple_cultists",
		},
		cards = cards,
		chests = {}, -- queue of rarities, the first 4 are shown in the hub
		boosters = { shuffle = 2, hammer = 2, extra_move = 1 },
		stars = {},          -- [stage_id] = 1..3
		star_chests = 0,     -- star chests claimed
		road_claimed = 0,    -- trophy road milestones claimed
		free_chest_at = 0,   -- os.time when the free chest is ready
		streak = 0,          -- current PvP win streak
		best_streak = 0,
		stats = { battles = 0, wins = 0, pvp_wins = 0, chests = 0, chests_earned = 0, upgrades = 0 },
		login = { last_day = 0, count = 0 },
		daily = nil,
		trial = { won_day = 0, streak = 0, best = 0 }, -- Daily Trial: day id of the last win, days in a row
		survival = { active = false, step = 0, hp = 0, relics = {}, best = 0, runs = 0 },
		heroic = {},         -- [stage] = stars, heroic stages are beaten in order
		abyss = 0,           -- abyss floors cleared
		talents = {},        -- [talent id] = rank
		ach = {},            -- [achievement id] = claimed tiers
		pass = { season = 0, xp = 0, free = 0, prem = 0, premium = false },
		season_best = 0,     -- best prestige of the current season
		owned = {},          -- one-time and permanent purchases
		iap_tokens = {},     -- purchases already granted: the same receipt never pays twice
		gem_card = { until_t = 0, day = 0 },
		fund_claimed = 0,
		rate_asked = 0,
		rev = 0,             -- save revision: the newer of the cloud and the local copy wins
	}
end

M.data = default_data()

local function video_data()
	local d = default_data()
	d.gold = 28500
	d.diamonds = 2400
	d.prestige = 2150
	d.max_prestige = 2150
	d.max_moves = 5
	d.commander_lvl = 24
	d.max_stage_unlocked = 18
	d.onboarding_done = true
	d.onboarding_step = 2
	d.slots = {
		red = "red_drake",
		yellow = "yellow_thunder",
		purple = "purple_reaper",
	}
	for _, s in ipairs(squads.LIST) do
		local c = d.cards[s.id]
		c.unlocked = true
		if s.rarity == "legendary" then
			c.level = 7
			c.count = s.id == "yellow_thunder" and 25 or 40
		elseif s.rarity == "epic" then
			c.level = 7
			c.count = 65
		elseif s.rarity == "rare" then
			c.level = 6
			c.count = 45
		else
			c.level = 7
			c.count = 120
		end
	end
	d.chests = { "royal", "silver", "royal", "wood" }
	d.boosters = { shuffle = 15, hammer = 15, extra_move = 15 }
	d.stars = { 3, 3, 2, 3, 3, 3, 2, 3, 3, 3, 2, 3, 3, 2, 3, 3, 3 }
	d.star_chests = 6
	d.road_claimed = 23
	d.free_chest_at = 0
	d.streak = 4
	d.best_streak = 7
	d.stats = { battles = 64, wins = 52, pvp_wins = 28, chests = 38, chests_earned = 38, upgrades = 23 }
	d.login = { last_day = quests.today(), count = 6 }
	return d
end

function M.save()
	if config.VIDEO_MODE then return end
	M.data.rev = (M.data.rev or 0) + 1
	if M.persist then M.persist(M.data) end
end

-- Whole non-negative number or nil: the only kind of number the save has.
local function whole(v)
	v = tonumber(v)
	if not v or v ~= v or v < 0 or v > 1e15 then return nil end
	return math.floor(v)
end

-- A save may be cut short, damaged or made by an older version: every field gets the type of its default,
-- what cannot be read becomes the default. A wrong field must never stop the game from starting.
local function repair(dst, def)
	for k, v in pairs(def) do
		local x = dst[k]
		if type(v) == "number" then dst[k] = whole(x) or v
		elseif type(x) ~= type(v) then dst[k] = v
		elseif type(v) == "table" then repair(x, v) end
	end
end

-- Lists come back from the cloud as JSON: numeric keys may be strings and lists may have holes.
local function dense(t, map)
	local n, out = 0, {}
	for k in pairs(t or {}) do n = math.max(n, tonumber(k) or 0) end
	for i = 1, n do
		local v = t[i]
		if v == nil then v = t[tostring(i)] end
		v = map(v)
		if v ~= nil then out[#out + 1] = v end
	end
	return out
end

-- Tables whose keys are not in the default profile.
local function repair_lists(raw)
	local function star(v) return math.min(3, whole(v) or 0) end
	raw.stars = dense(raw.stars, star)
	raw.heroic = dense(raw.heroic, star)
	raw.chests = dense(raw.chests, function(v)
		local r = type(v) == "table" and v.rarity or v
		return config.CHESTS[r] and r or nil
	end)
	raw.iap_tokens = dense(raw.iap_tokens, function(v) return type(v) == "string" and v or nil end)
	for id, c in pairs(raw.cards) do
		if not squads.get(id) then raw.cards[id] = nil else c.level = math.max(1, c.level) end
	end
	for id, v in pairs(raw.owned) do if v ~= true then raw.owned[id] = nil end end
	for k, v in pairs(raw.stats) do raw.stats[k] = whole(v) or 0 end
	for id, v in pairs(raw.talents) do
		local t = talents.BY_ID[id]
		raw.talents[id] = t and math.min(t.max, whole(v) or 0) or nil
	end
	for id, v in pairs(raw.ach) do raw.ach[id] = goals.ACH_BY_ID[id] and whole(v) or nil end
	raw.pass.free, raw.pass.prem = math.min(season.COUNT, raw.pass.free), math.min(season.COUNT, raw.pass.prem)
	local sv = raw.survival
	for id, v in pairs(sv.relics) do if v ~= true or not config.RELIC_BY_ID[id] then sv.relics[id] = nil end end
	sv.choices = type(sv.choices) == "table" and dense(sv.choices, function(id) return config.RELIC_BY_ID[id] and id or nil end) or nil
	-- today's and this week's blocks are simply made anew
	if not quests.valid_daily(raw.daily) then raw.daily = nil end
	if not goals.valid_weekly(raw.weekly) then raw.weekly = nil end
	if type(raw.fight) ~= "table" then raw.fight = nil end
	local f = raw.fails
	if not (type(f) == "table" and type(f.key) == "string" and whole(f.n)) then raw.fails = nil end
end

local function valid(raw)
	return type(raw) == "table" and type(raw.cards) == "table" and type(raw.slots) == "table"
end
M.valid = valid

-- raw: saved table or nil for a new profile.
function M.load(raw)
	if config.VIDEO_MODE then
		M.data = video_data()
	elseif valid(raw) then
		local version = whole(raw.version) or 0
		repair(raw, default_data())
		repair_lists(raw)
		raw.max_moves = math.max(config.START_MOVES, math.min(config.MAX_MOVES, raw.max_moves))
		raw.max_prestige = math.max(raw.max_prestige, raw.prestige)
		-- before v4 the campaign had 30 stages and its counter stopped at 30 even after the last boss
		if version < 4 then
			if #raw.stars >= 30 and raw.max_stage_unlocked == 30 then raw.max_stage_unlocked = 31 end
			raw.stats.bosses = math.floor((raw.max_stage_unlocked - 1) / campaign.STAGES_PER_BIOME)
			raw.battle_speed = 2
		end
		raw.max_stage_unlocked = math.max(1, math.min(campaign.COUNT + 1, raw.max_stage_unlocked))
		raw.chest_toast = nil
		for _, col in ipairs(config.ATTACK_COLORS) do
			local sq = squads.get(raw.slots[col])
			if not (sq and sq.color == col and raw.cards[sq.id].unlocked) then raw.slots[col] = default_data().slots[col] end
		end
		-- Guaranteed story squads for already cleared stages (idempotent for older saves).
		for stage_id, id in pairs(campaign.STORY_UNLOCKS) do
			local c = raw.cards[id]
			if c and not c.unlocked and raw.max_stage_unlocked > stage_id then
				c.unlocked, c.new, c.level, c.count = true, true, 1, 0
			end
		end
		raw.version = M.VERSION
		M.data = raw
	else
		M.data = default_data()
	end
	M.roll_time()
end

-- Day, week and season rollover. Returns the season summary when a season has ended.
function M.roll_time()
	local d = M.data
	-- the device clock used to run ahead and is right again: do not lock daily things for weeks
	local today = quests.today()
	for _, x in ipairs({ { d.daily, "day" }, { d.login, "last_day" }, { d.trial, "won_day" }, { d.gem_card, "day" } }) do
		if x[1] and (x[1][x[2]] or 0) > today + 1 then x[1][x[2]] = today end
	end
	if d.free_chest_at > quests.now() + config.FREE_CHEST_INTERVAL then d.free_chest_at = quests.now() + config.FREE_CHEST_INTERVAL end
	local changed = quests.refresh(d)
	quests.ensure_daily(d)
	if goals.refresh_week(d, season.week(quests.now())) then changed = true end
	local idx = season.index(quests.now())
	if d.pass.season == 0 or d.pass.season > idx + 1 then
		d.pass.season = idx
		d.season_best = d.prestige
		changed = true
	elseif idx > d.pass.season then
		M.season_summary = M.close_season(idx)
		changed = true
	end
	return changed
end

-- Called on every hub visit.
function M.tick_day()
	if M.roll_time() then
		M.save()
		return true
	end
	return false
end

-- The season is over: unclaimed pass rewards and the league reward are handed out, prestige above the
-- gold league is halved. Chests go to the hub queue.
function M.close_season(idx)
	local d = M.data
	local p = d.pass
	local got = { gold = 0, diamonds = 0, chests = 0 }
	local function take(rw)
		if not rw then return end
		got.gold = got.gold + (rw.gold or 0)
		got.diamonds = got.diamonds + (rw.diamonds or 0)
		if rw.chest then got.chests = got.chests + 1 end
		M.grant_quiet(rw, p.season)
	end
	local reached = season.tier(p.xp)
	for i = p.free + 1, reached do take(season.TIERS[i].free) end
	if p.premium then for i = p.prem + 1, reached do take(season.TIERS[i].prem) end end
	local league = config.league_index(math.max(d.season_best or 0, d.prestige))
	take(season.LEAGUE_REWARDS[league])
	local before = d.prestige
	d.prestige = season.reset_prestige(d.prestige)
	d.season_best = d.prestige
	d.pass = { season = idx, xp = 0, free = 0, prem = 0, premium = false }
	return { league = league, reward = got, before = before, after = d.prestige }
end

-- ---------------------------------------------------------------- commander
function M.synergy()
	return squads.synergy(M.data.slots)
end

-- Base HP follows the best prestige ever reached: a season reset never weakens the commander.
function M.hero_hp(cmd_lvl)
	local d = M.data
	local base = config.commander_hp(cmd_lvl or d.commander_lvl, d.max_moves, d.max_prestige)
	return math.floor(base * M.synergy().hp_mult * (1 + talents.value(d.talents, "vigor")) + 0.5)
end

function M.heal_power()
	return config.support_power(M.hero_hp() * (1 + talents.value(M.data.talents, "mend")), M.data.max_moves, config.HEAL_RATIO)
end

function M.shield_power()
	return config.support_power(M.hero_hp() * (1 + talents.value(M.data.talents, "wall")), M.data.max_moves, config.SHIELD_RATIO)
end

function M.player_slots_for_battle()
	local out = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		local id = M.data.slots[col]
		local c = M.data.cards[id]
		out[col] = { id = id, level = c and c.level or 1 }
	end
	return out
end

-- Talents that work inside a fight.
function M.battle_mods()
	return talents.battle_mods(M.data.talents)
end

-- Build strength used by the arena, trial and gauntlet (campaign.tier_for). dmg = 1 is a level 1 squad.
local POWER_REF = { red = 7, yellow = 12, purple = 18 }
function M.player_power()
	local d, sum = M.data, 0
	for _, col in ipairs(config.ATTACK_COLORS) do
		sum = sum + squads.power(d.slots[col], d.cards[d.slots[col]].level) / POWER_REF[col]
	end
	local syn = M.synergy()
	local mods = M.battle_mods()
	local dmg = sum / 3 * syn.atk_mult * (1 + mods.atk) * (1 + 0.5 * mods.crit) * (1 + 0.35 * (syn.skill_mult * (1 + mods.skill) - 1))
	return { hp = M.hero_hp(), moves = d.max_moves, dmg = dmg }
end

-- Tier of the player on the campaign scale: shown as "your strength" next to a stage.
function M.player_tier() return campaign.tier_for(M.player_power()) end
function M.rating() return math.floor(M.player_tier() * 10 + 0.5) end

-- ---------------------------------------------------------------- talents
function M.talent_points() return talents.free(M.data.talents, M.data.commander_lvl) end

function M.learn_talent(id)
	local d = M.data
	local why = talents.blocker(d.talents, id, d.commander_lvl, d.gold)
	if why then return false, why end
	d.gold = d.gold - talents.cost(d.talents)
	d.talents[id] = talents.rank(d.talents, id) + 1
	M.save()
	return true
end

-- Gold spent on ranks comes back in full.
function M.reset_talents()
	local d = M.data
	if talents.spent(d.talents) == 0 or d.diamonds < talents.RESET_DIAMONDS then return false end
	d.diamonds = d.diamonds - talents.RESET_DIAMONDS
	d.gold = d.gold + talents.refund(d.talents)
	d.talents = {}
	M.save()
	return true
end

-- True when the cheapest open rank can be learned right now (badge on the Squads tab).
function M.can_learn_talent()
	local d = M.data
	if M.talent_points() <= 0 then return false end
	for _, t in ipairs(talents.LIST) do
		if not talents.blocker(d.talents, t.id, d.commander_lvl, d.gold) then return true end
	end
	return false
end

-- ---------------------------------------------------------------- cards
function M.assign_slot(id)
	local s = squads.get(id)
	local c = M.data.cards[id]
	if not (s and c and c.unlocked) then return false end
	M.data.slots[s.color] = id
	M.save()
	return true
end

function M.can_upgrade_card(id)
	local c = M.data.cards[id]
	if not (c and c.unlocked) then return false end
	local req = squads.upgrade_req(id, c.level)
	local gold = squads.upgrade_gold(id, c.level)
	if not req or not gold then return false end
	return c.count >= req and M.data.gold >= gold
end

function M.upgrade_card(id)
	if not M.can_upgrade_card(id) then return false end
	local c = M.data.cards[id]
	local req = squads.upgrade_req(id, c.level)
	local gold = squads.upgrade_gold(id, c.level)
	c.count = c.count - req
	c.level = c.level + 1
	M.data.gold = M.data.gold - gold
	M.data.commander_lvl = M.data.commander_lvl + 1
	M.data.stats.upgrades = (M.data.stats.upgrades or 0) + 1
	M.event("upgrades", 1)
	if M.data.onboarding_step and M.data.onboarding_step >= 1 then
		M.data.onboarding_step = 3
		M.data.onboarding_done = true
	end
	M.save()
	return true
end

function M.buy_locked_card(id)
	local c = M.data.cards[id]
	if not c or c.unlocked or squads.region(id) > M.region() then return false end
	local cost = squads.unlock_diamonds(id)
	if M.data.diamonds < cost then return false end
	M.data.diamonds = M.data.diamonds - cost
	c.unlocked = true
	c.new = true
	c.level = 1
	c.count = 0
	M.save()
	return true
end

function M.mark_seen(id)
	local c = M.data.cards[id]
	if c and c.new then
		c.new = nil
		M.save()
	end
end

-- Copies of a maxed card turn into gold. Returns newly unlocked, gold from surplus copies.
local function add_cards(id, cnt)
	local c = M.data.cards[id]
	local newly = not c.unlocked
	if newly then
		c.unlocked, c.new, c.level = true, true, 1
		c.count = c.count + math.max(0, cnt - 1)
	else
		c.count = c.count + cnt
	end
	return newly, M.sell_surplus(id)
end

function M.sell_surplus(id)
	local c = M.data.cards[id]
	if c.count <= 0 then return 0 end
	-- copies still needed up to the last level
	local need, lvl = 0, c.level
	while squads.upgrade_req(id, lvl) do
		need = need + squads.upgrade_req(id, lvl)
		lvl = lvl + 1
	end
	local extra = c.count - need
	if extra <= 0 then return 0 end
	c.count = need
	local gold = extra * config.SURPLUS_GOLD[squads.get(id).rarity]
	M.data.gold = M.data.gold + gold
	return gold
end

-- One place for quest stats: daily and weekly quests.
function M.event(stat, amount)
	if (amount or 0) <= 0 then return end
	quests.on_event(M.data, stat, amount)
	goals.on_event(M.data, stat, amount)
end

function M.move_upgrade_cost()
	local cur = M.data.max_moves or config.START_MOVES
	if cur >= config.MAX_MOVES then return nil end
	return config.MOVE_COSTS[cur + 1]
end

function M.upgrade_moves()
	local cost = M.move_upgrade_cost()
	if not cost or M.data.gold < cost then return false end
	M.data.gold = M.data.gold - cost
	M.data.max_moves = M.data.max_moves + 1
	M.save()
	return true
end

function M.buy_booster(kind)
	local b = config.BOOSTERS[kind]
	if not b or M.data.gold < b.gold_cost then return false end
	M.data.gold = M.data.gold - b.gold_cost
	M.data.boosters[kind] = (M.data.boosters[kind] or 0) + 1
	M.save()
	return true
end

-- ---------------------------------------------------------------- chests
-- Returns the place in the queue: 1..4 is a slot in the hub, further chests wait behind them.
function M.add_chest(rarity)
	local d = M.data
	d.chests[#d.chests + 1] = config.CHESTS[rarity] and rarity or "wood"
	d.stats.chests_earned = (d.stats.chests_earned or 0) + 1
	return #d.chests
end

function M.chests_waiting() return math.max(0, #M.data.chests - config.MAX_CHEST_SLOTS) end

function M.win_chests_left()
	local used = M.data.daily and M.data.daily.win_chests or 0
	return math.max(0, config.WIN_CHESTS_PER_DAY - used)
end

-- Region reached in the campaign: opens new squads in chests and daily offers.
function M.region() return squads.region_at(M.data.max_stage_unlocked) end

-- Honest chances of the chest for the regions already open: { common = 0.6, ... } per card.
function M.chest_odds(rarity)
	local def, out = config.CHESTS[rarity] or config.CHESTS.wood, { common = 0, rare = 0, epic = 0, legendary = 0 }
	local base = { rare = def.rare_chance, epic = def.epic_chance, legendary = def.legendary_chance }
	base.common = 1 - base.rare - base.epic - base.legendary
	for rar, p in pairs(base) do
		local _, real = squads.pool(rar, M.region())
		out[real] = out[real] + p
	end
	return out
end

-- Roll chest contents and grant them. Returns { rarity, gold, drops = { {id, count, unlocked_now} } }.
function M.roll_chest(rarity, seed)
	local def = config.CHESTS[rarity] or config.CHESTS.wood
	local r = rng.new(seed or (quests.now() + (M.data.gold or 0) * 13 + (M.data.stats.chests or 0) * 97))
	local fate = talents.value(M.data.talents, "fate")
	local gold = r:int(def.gold_min, def.gold_max)
	local total_cards = r:int(def.cards_min, def.cards_max)
	-- "Fate": +N% cards, the fraction is a chance for one more
	local bonus = total_cards * fate
	total_cards = total_cards + math.floor(bonus) + (r:float() < bonus % 1 and 1 or 0)
	local drops = {}
	local order = {}
	for _ = 1, total_cards do
		local roll = r:float()
		local lc = def.legendary_chance or 0
		local rar = roll < lc and "legendary"
			or (roll < lc + def.epic_chance and "epic"
			or (roll < lc + def.epic_chance + def.rare_chance and "rare" or "common"))
		local id = r:pick((squads.pool(rar, M.region())))
		if not drops[id] then order[#order + 1] = id end
		drops[id] = (drops[id] or 0) + 1
	end
	M.data.gold = M.data.gold + gold
	local drop_list = {}
	for _, id in ipairs(order) do
		local newly, sold = add_cards(id, drops[id])
		drop_list[#drop_list + 1] = { id = id, count = drops[id], unlocked_now = newly, sold = sold > 0 and sold or nil }
	end
	-- Rarest first for the reveal sequence
	local RANK = { legendary = 4, epic = 3, rare = 2, common = 1 }
	table.sort(drop_list, function(a, b)
		local ra, rb = RANK[squads.get(a.id).rarity], RANK[squads.get(b.id).rarity]
		if ra ~= rb then return ra < rb end
		return a.count < b.count
	end)
	M.data.stats.chests = (M.data.stats.chests or 0) + 1
	M.event("chests", 1)
	M.save()
	return { rarity = rarity, gold = gold, drops = drop_list }
end

function M.open_chest(slot)
	local rarity = M.data.chests[slot]
	if not rarity then return nil end
	table.remove(M.data.chests, slot)
	if M.data.onboarding_step == 1 then M.data.onboarding_step = 2 end
	return M.roll_chest(rarity)
end

function M.gold_chests_left()
	return math.max(0, config.GOLD_CHEST.per_day - (M.data.daily and M.data.daily.gold_chests or 0))
end
function M.buy_gold_chest()
	local d = M.data
	if M.gold_chests_left() <= 0 or d.gold < config.GOLD_CHEST.gold then return nil end
	d.gold = d.gold - config.GOLD_CHEST.gold
	d.daily.gold_chests = (d.daily.gold_chests or 0) + 1
	return M.roll_chest(config.GOLD_CHEST.rarity)
end

function M.buy_gold(i)
	local p = config.GOLD_PACKS[i]
	if not p or M.data.diamonds < p.diamonds then return false end
	M.data.diamonds = M.data.diamonds - p.diamonds
	M.data.gold = M.data.gold + p.gold
	M.save()
	return true
end

function M.buy_chest(rarity)
	local def = config.CHESTS[rarity]
	if not def or M.data.diamonds < def.diamonds then return nil end
	M.data.diamonds = M.data.diamonds - def.diamonds
	return M.roll_chest(rarity)
end

-- ---------------------------------------------------------------- free chest
function M.free_chest_remaining()
	return math.max(0, (M.data.free_chest_at or 0) - quests.now())
end

function M.claim_free_chest()
	if M.free_chest_remaining() > 0 then return nil end
	M.data.free_chest_at = quests.now() + config.FREE_CHEST_INTERVAL
	return M.roll_chest(config.FREE_CHEST_RARITY)
end

-- ---------------------------------------------------------------- rewards
-- Grants a reward table { gold, diamonds, booster+count, chest, cards+count }. Chests open instantly.
-- Returns the chest result (or nil) so the UI can play the opening sequence.
local function give(reward, season_idx)
	local d = M.data
	d.gold = d.gold + (reward.gold or 0)
	d.diamonds = d.diamonds + (reward.diamonds or 0)
	if reward.booster then
		d.boosters[reward.booster] = (d.boosters[reward.booster] or 0) + (reward.booster_count or reward.count or 1)
	end
	if reward.cards then add_cards(M.reward_card(reward, season_idx), reward.count or 1) end
end

-- "hero" means the squad of the season
function M.reward_card(reward, season_idx)
	if reward.cards == "hero" then return season.hero(season_idx or M.data.pass.season) end
	return reward.cards
end

function M.grant(reward)
	if not reward then return nil end
	give(reward)
	local chest_res = reward.chest and M.roll_chest(reward.chest) or nil
	M.save()
	return chest_res
end

-- Same, but a chest joins the hub queue instead of opening on the spot.
function M.grant_quiet(reward, season_idx)
	give(reward, season_idx)
	if reward.chest then M.add_chest(reward.chest) end
end

-- ---------------------------------------------------------------- season pass
function M.add_xp(n)
	M.data.pass.xp = M.data.pass.xp + n
end

function M.pass_state()
	local p = M.data.pass
	local tier = season.tier(p.xp)
	return { tier = tier, into = tier >= season.COUNT and season.XP_PER_TIER or p.xp % season.XP_PER_TIER, need = season.XP_PER_TIER,
		premium = p.premium, free = p.free, prem = p.prem, number = season.number(p.season), ends_in = season.ends_in(quests.now()) }
end

function M.pass_claimable()
	local p, tier = M.data.pass, season.tier(M.data.pass.xp)
	return (tier - p.free) + (p.premium and tier - p.prem or 0)
end

-- Rewards of a track are claimed in order. Returns reward, chest result.
function M.claim_pass(track)
	local p = M.data.pass
	if track == "prem" and not p.premium then return nil end
	local i = p[track] + 1
	if i > season.tier(p.xp) then return nil end
	p[track] = i
	local rw = season.TIERS[i][track]
	return rw, M.grant(rw)
end

-- Everything that is ready on both tracks at once. Chests join the hub queue.
-- Returns { gold, diamonds, chests, boosters, cards } or nil.
function M.claim_pass_all()
	local p = M.data.pass
	local tier = season.tier(p.xp)
	local sum, any = { gold = 0, diamonds = 0, chests = 0, boosters = 0, cards = 0 }, false
	for _, track in ipairs({ "free", "prem" }) do
		if track == "free" or p.premium then
			for i = p[track] + 1, tier do
				local rw = season.TIERS[i][track]
				sum.gold = sum.gold + (rw.gold or 0)
				sum.diamonds = sum.diamonds + (rw.diamonds or 0)
				if rw.chest then sum.chests = sum.chests + 1 end
				if rw.booster then sum.boosters = sum.boosters + rw.count end
				if rw.cards then sum.cards = sum.cards + rw.count end
				M.grant_quiet(rw)
				any = true
			end
			p[track] = tier
		end
	end
	if not any then return nil end
	M.save()
	return sum
end

-- ---------------------------------------------------------------- purchases (see products.lua, iap.lua)
function M.owns(id) return M.data.owned[id] == true end

-- Can this product be bought now?
function M.product_open(id)
	local p = products.get(id)
	if not p then return false end
	if p.kind ~= "use" then return not M.owns(id) end
	if id == "season_pass" then return not M.data.pass.premium end
	return true
end

-- Grants a paid product. token: receipt id, the same receipt is never paid twice.
function M.grant_product(id, token)
	local d, p = M.data, products.get(id)
	if not p then return false end
	if token then
		for _, t in ipairs(d.iap_tokens) do if t == token then return false end end
		d.iap_tokens[#d.iap_tokens + 1] = token
		if #d.iap_tokens > 40 then table.remove(d.iap_tokens, 1) end
	end
	if p.kind ~= "use" then
		if d.owned[id] then return false end
		d.owned[id] = true
	end
	if id == "season_pass" then
		-- bought twice (another device): the second one becomes diamonds instead of vanishing
		if d.pass.premium then d.diamonds = d.diamonds + 400 end
		d.pass.premium = true
	elseif id == "gem_card" then
		d.gem_card.until_t = math.max(quests.now(), d.gem_card.until_t) + products.GEM_CARD.days * 86400
	end
	give(p.grant)
	M.save()
	return true
end

function M.no_ads() return M.owns("no_ads") end

function M.gem_card_days() return math.max(0, math.ceil((M.data.gem_card.until_t - quests.now()) / 86400)) end
function M.gem_card_ready() return M.data.gem_card.until_t > quests.now() and M.data.gem_card.day < quests.today() end
function M.claim_gem_card()
	if not M.gem_card_ready() then return nil end
	M.data.gem_card.day = quests.today()
	local rw = { diamonds = products.GEM_CARD.daily }
	M.grant(rw)
	return rw
end

function M.fund_next() return products.FUND[M.data.fund_claimed + 1] end
function M.fund_ready()
	local f = M.fund_next()
	return M.owns("fund") and f ~= nil and M.data.max_stage_unlocked > f.stage
end
function M.claim_fund()
	if not M.fund_ready() then return nil end
	local rw = { diamonds = M.fund_next().diamonds }
	M.data.fund_claimed = M.data.fund_claimed + 1
	M.grant(rw)
	return rw
end

-- ---------------------------------------------------------------- weekly quests and achievements
function M.claim_weekly(i)
	local q = M.data.weekly.quests[i]
	if not (q and goals.weekly_ready(q)) then return nil end
	q.claimed = true
	M.add_xp(season.XP.weekly)
	local rw = { diamonds = goals.WEEKLY_DIAMONDS }
	M.grant(rw)
	return rw
end

function M.claim_achievement(id)
	local rw = goals.claim_ach(M.data, id)
	if rw then M.grant(rw) end
	return rw
end

-- ---------------------------------------------------------------- leagues & trophy road
function M.league()
	local idx = config.league_index(M.data.prestige)
	return idx, config.LEAGUES[idx], config.LEAGUES[idx + 1]
end

function M.road_next()
	local idx = (M.data.road_claimed or 0) + 1
	return idx, config.TROPHY_ROAD[idx]
end

function M.road_claimable()
	local _, m = M.road_next()
	return m ~= nil and (M.data.max_prestige or 0) >= m.at
end

function M.claim_road()
	if not M.road_claimable() then return nil end
	local idx, m = M.road_next()
	M.data.road_claimed = idx
	local res = M.grant(m.reward)
	M.save()
	return m.reward, res
end

-- ---------------------------------------------------------------- campaign stars
function M.stage_stars(id)
	return (M.data.stars and M.data.stars[id]) or 0
end

function M.total_stars()
	local n = 0
	for _, v in ipairs(M.data.stars) do n = n + v end
	for _, v in ipairs(M.data.heroic) do n = n + v end
	return n
end

function M.star_chest_progress()
	local need = ((M.data.star_chests or 0) + 1) * config.STAR_CHEST_EVERY
	return M.total_stars(), need
end

function M.star_chest_ready()
	local have, need = M.star_chest_progress()
	return have >= need
end

function M.claim_star_chest()
	if not M.star_chest_ready() then return nil end
	M.data.star_chests = (M.data.star_chests or 0) + 1
	local rarity = (M.data.star_chests % 3 == 0) and "royal" or "silver"
	return M.roll_chest(rarity)
end

-- ---------------------------------------------------------------- daily (quests / login / deals / ads)
function M.claim_quest(idx)
	local reward = quests.claim(M.data, idx)
	if not reward then return nil end
	M.add_xp(season.XP.quest)
	M.grant(reward)
	return reward
end

function M.claim_quest_bonus()
	local reward = quests.claim_bonus(M.data)
	if not reward then return nil end
	M.add_xp(season.XP.bonus)
	return M.grant(reward), reward
end

function M.claim_login()
	local reward, idx = quests.claim_login(M.data)
	if not reward then return nil end
	local chest_res = M.grant(reward)
	return reward, idx, chest_res
end

function M.buy_deal(i)
	local deal = M.data.daily and M.data.daily.deals and M.data.daily.deals[i]
	if not deal or deal.bought or M.data.gold < deal.price then return false end
	M.data.gold = M.data.gold - deal.price
	deal.bought = true
	add_cards(deal.id, deal.count)
	M.save()
	return true
end

-- Free daily card deal (zero cost): the only reason the Shop tab shows a red dot.
function M.free_deal_available()
	local fd = M.data.daily and M.data.daily.free_deal
	return fd ~= nil and not fd.claimed
end

function M.claim_free_deal()
	local fd = M.data.daily and M.data.daily.free_deal
	if not (fd and not fd.claimed) then return nil end
	fd.claimed = true
	add_cards(fd.id, fd.count)
	M.save()
	return fd
end

function M.ad_diamonds_left()
	local used = M.data.daily and M.data.daily.ad_diamonds or 0
	return math.max(0, config.AD_DIAMONDS_PER_DAY - used)
end

function M.claim_ad_diamonds()
	if M.ad_diamonds_left() <= 0 then return false end
	M.data.daily.ad_diamonds = (M.data.daily.ad_diamonds or 0) + 1
	M.data.diamonds = M.data.diamonds + config.AD_DIAMONDS
	M.save()
	return true
end

-- ---------------------------------------------------------------- battle results
-- A fight that costs prestige is written down when it starts: closing the page is a defeat, not a way out.
function M.fight_started(info)
	M.data.fight = info
	M.save()
end

-- On launch: settle the fight the player never came back to. Returns the result of the defeat or nil.
function M.settle_abandoned()
	local f = M.data.fight
	if not f then return nil end
	M.data.fight = nil
	if f.mode ~= "pvp" then M.save(); return nil end
	return M.apply_battle_result({ won = false, is_pvp = true, gold = 0 })
end

-- What a defeat costs / a win pays in prestige
function M.prestige_delta(won, mode)
	if mode == "pvp" then return won and config.PVP_PRESTIGE_WIN or -config.PVP_PRESTIGE_LOSE end
	if mode == "campaign" then return won and config.PRESTIGE_WIN or 0 end
	return 0
end

local function set_prestige(delta)
	local d = M.data
	d.prestige = math.max(0, d.prestige + delta)
	d.max_prestige = math.max(d.max_prestige, d.prestige)
	d.season_best = math.max(d.season_best or 0, d.prestige)
end

-- Repeatable wins pay a chest only while the daily limit lasts.
local function repeat_chest(rarity)
	local daily = M.data.daily
	if not daily or M.win_chests_left() <= 0 then return nil end
	daily.win_chests = (daily.win_chests or 0) + 1
	return rarity
end

-- Defeats in a row on the frontier stage: the enemy comes back weaker.
local function fail_key(id, heroic) return (heroic and "h" or "s") .. id end
function M.weaken(id, heroic)
	local f = M.data.fails
	if not f or f.key ~= fail_key(id, heroic) then return 0 end
	return math.min(config.WEAKEN.max, f.n) * config.WEAKEN.step
end
-- What the next try will look like after one more defeat
function M.weaken_next(id, heroic)
	local frontier = heroic and #M.data.heroic + 1 or M.data.max_stage_unlocked
	if id ~= frontier then return nil end
	return math.min(config.WEAKEN.max * config.WEAKEN.step, M.weaken(id, heroic) + config.WEAKEN.step)
end
function M.count_fail(id, heroic, won)
	local d, key = M.data, fail_key(id, heroic)
	local frontier = heroic and #d.heroic + 1 or d.max_stage_unlocked
	if won then d.fails = nil
	elseif id == frontier then
		d.fails = { key = key, n = (d.fails and d.fails.key == key and d.fails.n or 0) + 1 }
	end
end

-- opts: won, is_pvp | is_trial | is_survival | is_abyss, stage_id, heroic, floor, gold, chest, diamonds,
-- stats (battle.stats), hp_ratio
function M.apply_battle_result(opts)
	local d = M.data
	local won = opts.won
	local mode = opts.is_pvp and "pvp" or opts.is_trial and "trial" or opts.is_survival and "survival"
		or opts.is_abyss and "abyss" or "campaign"
	local res = {
		won = won, is_pvp = opts.is_pvp, is_trial = opts.is_trial, is_survival = opts.is_survival == true, is_abyss = opts.is_abyss,
		stage_id = opts.stage_id, heroic = opts.heroic, floor = opts.floor, first_clear = false, new_stars = 0,
	}
	d.fight = nil
	local first = false
	if won and mode == "campaign" and opts.stage_id then
		if opts.heroic then first = opts.stage_id == #d.heroic + 1 else first = opts.stage_id >= d.max_stage_unlocked end
	end
	res.first_clear = first

	if mode == "campaign" and opts.stage_id and (first or not won) then M.count_fail(opts.stage_id, opts.heroic, won) end

	-- gold
	local base_gold = opts.gold or 40
	local gold = won and base_gold or math.floor(base_gold * 0.25)
	if won and mode == "campaign" and not first then gold = math.floor(gold * config.REPLAY_GOLD + 0.5) end
	res.streak_bonus = 0
	if mode == "pvp" then
		if won then
			d.streak = math.min(config.STREAK_MAX, (d.streak or 0) + 1)
			d.best_streak = math.max(d.best_streak or 0, d.streak)
			res.streak_bonus = math.floor(base_gold * config.STREAK_GOLD_BONUS * (d.streak - 1) + 0.5)
			gold = gold + res.streak_bonus
		else
			d.streak = 0
		end
	end
	gold = math.floor(gold * (1 + talents.value(d.talents, "trade")) + 0.5)
	d.gold = d.gold + gold

	-- prestige: only the first clear of a stage counts, replays are for stars
	local delta = M.prestige_delta(won, mode)
	if mode == "campaign" and won and not first then delta = 0 end
	local old_league = config.league_index(d.prestige)
	set_prestige(delta)
	local new_league = config.league_index(d.prestige)
	res.gold, res.streak, res.prestige_delta, res.prestige = gold, d.streak, delta, d.prestige
	res.league_up, res.league_down = new_league > old_league, new_league < old_league

	-- quest stats
	d.stats.battles = (d.stats.battles or 0) + 1
	local bs = opts.stats
	if bs then
		for col, cnt in pairs(bs.gems or {}) do M.event("gems_" .. col, cnt) end
		for _, k in ipairs({ "combos", "skills", "specials", "damage", "boosters" }) do M.event(k, bs[k]) end
	end

	local chest, diamonds = nil, 0
	if won then
		d.stats.wins = (d.stats.wins or 0) + 1
		M.event("wins", 1)
		local xp = math.min(season.XP.win, math.max(0, season.WIN_XP_PER_DAY - (d.daily and d.daily.win_xp or 0)))
		if d.daily then d.daily.win_xp = (d.daily.win_xp or 0) + xp end
		M.add_xp(xp)
		res.pass_xp = xp

		if mode == "pvp" then
			d.stats.pvp_wins = (d.stats.pvp_wins or 0) + 1
			M.event("pvp_wins", 1)
			chest = repeat_chest(opts.chest or "wood")
		elseif mode == "trial" then
			if M.trial_available() then
				local t = d.trial
				t.streak = (t.won_day == quests.yesterday()) and (t.streak or 0) + 1 or 1
				t.best = math.max(t.best or 0, t.streak)
				t.won_day = quests.today()
				diamonds = (opts.diamonds or 8) + math.min(t.streak - 1, 6) * 2
				res.trial = { diamonds = diamonds, streak = t.streak }
				chest = (t.streak % 3 == 0) and "royal" or "silver"
				M.event("trials", 1)
			else
				chest = repeat_chest("wood")
			end
		elseif mode == "survival" then
			chest, diamonds = opts.chest, opts.diamonds or 0
			M.event("gauntlet", 1)
		elseif mode == "abyss" then
			if opts.floor == d.abyss + 1 then
				d.abyss = opts.floor
				chest, diamonds = opts.chest, opts.diamonds or 0
			end
		elseif opts.stage_id then
			local id = opts.stage_id
			local boss = campaign.get_stage(id).boss
			local stars = campaign.stars_for(opts.hp_ratio or 0, 1)
			local list = opts.heroic and d.heroic or d.stars
			local old = list[id] or 0
			if stars > old then
				list[id] = stars
				res.new_stars = stars - old
				M.event("stars", res.new_stars)
			end
			res.stars = stars
			if first then
				chest = opts.chest or "wood"
				if opts.heroic then
					diamonds = boss and config.HEROIC.boss_diamonds or config.HEROIC.first_diamonds
				else
					d.max_stage_unlocked = id + 1
					if boss then
						diamonds = config.BOSS_DIAMONDS
						d.stats.bosses = (d.stats.bosses or 0) + 1
					end
					for _, s in ipairs(squads.LIST) do -- squads the new region adds to chests
						if squads.region(s.id) == M.region() and squads.region_at(id) < M.region() then
							res.opened = res.opened or {}
							res.opened[#res.opened + 1] = s.id
						end
					end
					for _, sid in ipairs(campaign.story_unlocks(id)) do
						if add_cards(sid, 1) then
							res.unlocks = res.unlocks or {}
							res.unlocks[#res.unlocks + 1] = sid
						end
					end
				end
			else
				chest = repeat_chest("wood")
			end
			if not d.onboarding_done then
				if id == 1 and first then
					-- Onboarding: starter copies, so 1-2 upgrades wait in the hub after battle 3.
					res.bonus_cards = {}
					for _, sid in ipairs({ "red_militia", "yellow_archers", "purple_cultists" }) do
						d.cards[sid].count = d.cards[sid].count + 2
						res.bonus_cards[#res.bonus_cards + 1] = { id = sid, count = 2 }
					end
				end
				if id >= config.ONBOARDING_BATTLES and d.onboarding_step == 0 then d.onboarding_step = 1 end
				res.speed_tip = id == 2
			end
		end
		d.diamonds = d.diamonds + diamonds
		res.diamonds = diamonds
		if chest then
			res.chest_rarity = chest
			res.chest_slot = M.add_chest(chest)
		else
			res.chest_limit = mode == "pvp" or mode == "campaign" or mode == "trial"
		end
	end
	M.save()
	return res
end

-- ---------------------------------------------------------------- heroic campaign and the abyss
-- Heroic stage n opens after the normal boss of its region and the previous heroic stage.
function M.heroic_open(n)
	local boss = math.ceil(n / campaign.STAGES_PER_BIOME) * campaign.STAGES_PER_BIOME
	return M.data.max_stage_unlocked > boss and n <= #M.data.heroic + 1
end
function M.heroic_unlocked() return M.data.max_stage_unlocked > campaign.STAGES_PER_BIOME end
function M.abyss_unlocked() return M.data.max_stage_unlocked >= config.ABYSS.unlock_stage end
function M.campaign_done() return M.data.max_stage_unlocked > campaign.COUNT end

-- ---------------------------------------------------------------- daily trial
function M.trial_unlocked()
	return M.data.onboarding_done == true
end

-- Today's trial reward is still available.
function M.trial_available()
	return M.trial_unlocked() and (M.data.trial.won_day or 0) < quests.today()
end

-- Current streak as shown in the UI (drops to 0 once a day was missed).
function M.trial_streak()
	local t = M.data.trial
	if t.won_day == quests.today() or t.won_day == quests.yesterday() then return t.streak or 0 end
	return 0
end

function M.trial_boss()
	return campaign.trial_boss(quests.today(), M.data.max_stage_unlocked or 1, M.player_power())
end

-- ---------------------------------------------------------------- survival gauntlet
function M.survival_active()
	local sv = M.data.survival
	return sv ~= nil and sv.active == true
end

function M.survival_step()
	local sv = M.data.survival
	if not (sv and sv.active) then return 0 end
	return math.max(1, sv.step or 1)
end

-- Runs left today. extra: a run for diamonds, always possible.
function M.survival_runs_left()
	local daily = M.data.daily or {}
	return math.max(0, config.SURVIVAL.free_runs + (daily.gauntlet_ads or 0) - (daily.gauntlet_runs or 0))
end
function M.survival_ad_left()
	return math.max(0, config.SURVIVAL.ad_runs - (M.data.daily and M.data.daily.gauntlet_ads or 0))
end
function M.survival_add_ad_run()
	if M.survival_ad_left() <= 0 then return false end
	M.data.daily.gauntlet_ads = (M.data.daily.gauntlet_ads or 0) + 1
	M.save()
	return true
end

-- pay: spend diamonds on a run above the daily limit.
function M.survival_start(pay)
	local d = M.data
	if M.survival_runs_left() > 0 then
		d.daily.gauntlet_runs = (d.daily.gauntlet_runs or 0) + 1
	elseif pay and d.diamonds >= config.SURVIVAL.extra_cost then
		d.diamonds = d.diamonds - config.SURVIVAL.extra_cost
	else
		return false
	end
	local sv = d.survival
	sv.active = true
	sv.step = 1
	sv.hp = M.hero_hp()
	sv.relics, sv.choices = {}, nil
	M.save()
	return true
end

function M.survival_has_relic(id)
	local sv = M.data.survival
	return sv and sv.relics and sv.relics[id] == true or false
end

function M.survival_relic_ids()
	local out = {}
	for _, r in ipairs(config.RELICS) do
		if M.survival_has_relic(r.id) then out[#out + 1] = r.id end
	end
	return out
end

function M.propose_relics(n)
	local pool = {}
	for _, r in ipairs(config.RELICS) do
		if not M.survival_has_relic(r.id) then pool[#pool + 1] = r.id end
	end
	local rr = rng.new(quests.now() + (M.data.survival.step or 1) * 977 + (M.data.stats.chests or 0) * 13)
	rr:shuffle(pool)
	local out = {}
	for i = 1, math.min(n or config.SURVIVAL.relic_choices, #pool) do out[#out + 1] = pool[i] end
	return out
end

-- The choice waits in the save: reloading the page neither skips it nor offers other relics.
function M.offer_relics()
	M.data.survival.choices = M.propose_relics(config.SURVIVAL.relic_choices)
	M.save()
end
function M.relics_offered()
	local list = M.survival_active() and M.data.survival.choices
	return list and #list > 0 and list or nil
end
-- id: nil when the player skips the choice
function M.pick_relic(id)
	local sv = M.data.survival
	sv.choices = nil
	if id then sv.relics[id] = true end
	M.save()
end

-- The run remembers damage at once: reloading the page in the middle of a fight does not heal.
function M.survival_damage(hp)
	local sv = M.data.survival
	hp = math.floor(hp)
	if not sv.active or hp < 1 or hp >= sv.hp then return end
	sv.hp = hp
	M.save()
end

-- After a won fight: carry the remaining HP (plus a small heal) into the next battle.
function M.survival_step_done(hp)
	local sv = M.data.survival
	local mx = M.hero_hp()
	sv.hp = math.min(mx, math.max(1, math.floor(hp or sv.hp or 1)) + math.floor(mx * config.SURVIVAL.heal_ratio))
	sv.step = (sv.step or 1) + 1
	M.save()
end

function M.survival_finish()
	local sv = M.data.survival
	sv.runs = (sv.runs or 0) + 1
	M.data.stats.gauntlets = (M.data.stats.gauntlets or 0) + 1
	sv.best = math.max(sv.best or 0, config.SURVIVAL.battles)
	sv.active = false
	sv.step = 0
	sv.hp = 0
	sv.relics, sv.choices = {}, nil
	M.save()
end

function M.survival_fail()
	local sv = M.data.survival
	sv.best = math.max(sv.best or 0, math.max(0, (sv.step or 1) - 1))
	sv.active = false
	sv.step = 0
	sv.hp = 0
	sv.relics, sv.choices = {}, nil
	M.save()
end

-- ---------------------------------------------------------------- badges (red dots)
-- ---------------------------------------------------------------- progressive disclosure
-- Simplified for web: open core tabs right after the 3 onboarding fights.
function M.tab_unlocked(id)
	if id == "home" then return true end
	local wins = M.data.stats.wins or 0
	local done = M.data.onboarding_done == true
	if id == "cards" or id == "tower" or id == "map" then return wins >= 3 or done end
	if id == "shop" or id == "quests" then return wins >= 4 or done end
	return true
end

-- PvP opens together with the Shop after 4 wins (or onboarding).
function M.pvp_unlocked()
	return (M.data.stats.wins or 0) >= 4 or M.data.onboarding_done == true
end

-- Only show the Tower hint once if the player hasn't visited Tower yet and isn't in onboarding card step.
function M.tower_hint_ready()
	return M.tab_unlocked("tower") and M.data.onboarding_done == true and not M.data.tower_hint_seen
end

function M.badges()
	local d = M.data
	local b = { cards = 0, quests = 0, shop = 0, map = 0, home = 0, tower = 0, pass = 0 }
	for _, s in ipairs(squads.LIST) do
		if M.can_upgrade_card(s.id) then b.cards = b.cards + 1 end
	end
	if M.can_learn_talent() then b.cards = b.cards + 1 end
	b.quests = quests.claimable_count(d) + goals.claimable(d) + (quests.login_pending(d) and 1 or 0)
	b.pass = M.pass_claimable()
	if M.star_chest_ready() then b.map = 1 end
	b.home = math.min(config.MAX_CHEST_SLOTS, #d.chests)
	if d.onboarding_done then
		if M.survival_active() or M.survival_runs_left() > 0 then b.tower = 1 end
		b.shop = (M.free_deal_available() and 1 or 0) + (M.gem_card_ready() and 1 or 0) + (M.fund_ready() and 1 or 0)
	end
	return b
end

return M
