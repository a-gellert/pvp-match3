-- Rules of the save, rewards, purchases and calendars. luajit tools/lua/test_progress.lua
local mock = dofile("tools/lua/mock.lua")
local config = require "main.modules.config"
local squads = require "main.modules.squads"
local campaign = require "main.modules.campaign"
local quests = require "main.modules.quests"
local season = require "main.modules.season"
local goals = require "main.modules.goals"
local products = require "main.modules.products"
local talents = require "main.modules.talents"
local progress = require "main.modules.progress"
local fights = require "main.modules.fights"

local passed, failed = 0, 0
local function test(name, fn)
	quests.time_offset = season.EPOCH + season.FIRST * season.LENGTH + 43200 - os.time()
	progress.load(nil)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function eq(a, b, what) if a ~= b then error((what or "value") .. ": got " .. tostring(a) .. ", want " .. tostring(b), 2) end end
local function days(n) quests.time_offset = quests.time_offset + n * 86400 end
local function win(stage, ratio, heroic)
	local st = campaign.get_stage(stage, heroic)
	return progress.apply_battle_result({ won = true, stage_id = stage, heroic = heroic, hp_ratio = ratio or 1, gold = st.gold, chest = st.chest, stats = {} })
end
local function lose(stage) return progress.apply_battle_result({ won = false, stage_id = stage, gold = 100 }) end
local function clear(n) for i = progress.data.max_stage_unlocked, n do win(i) end end

test("commander HP never drops", function()
	local prev = 0
	for lvl = 1, 200 do local hp = config.commander_hp(lvl, 3, 0); assert(hp > prev, "level " .. lvl); prev = hp end
end)

test("stage gold never drops, heroic pays more", function()
	for n = 2, campaign.COUNT do
		assert(campaign.get_stage(n).gold >= campaign.get_stage(n - 1).gold, "stage " .. n)
		assert(campaign.get_stage(n, true).gold > campaign.get_stage(n).gold, "heroic " .. n)
	end
end)

test("60 stages, 10 bosses, every enemy squad exists", function()
	eq(campaign.COUNT, 60)
	local bosses = 0
	for _, heroic in ipairs({ false, true }) do
		for n = 1, campaign.COUNT do
			local st = campaign.get_stage(n, heroic)
			if st.boss then bosses = bosses + 1; assert(st.boss_mod, "boss mod " .. n) end
			local sum = 0
			for _, w in ipairs(st.waves or { st }) do sum = sum + w.hp end
			eq(sum, st.hp, "wave HP of stage " .. n)
			for col, sq in pairs(st.squads) do eq(squads.get(sq.id).color, col) end
		end
	end
	eq(bosses, 20)
end)

test("the last boss pays its bonus once", function()
	clear(60)
	eq(progress.data.max_stage_unlocked, 61); assert(progress.campaign_done())
	eq(progress.data.stats.bosses, 10)
	local dia = progress.data.diamonds
	local r = win(60)
	eq(progress.data.diamonds, dia, "diamonds after a replay"); eq(r.first_clear, false); eq(r.prestige_delta, 0)
end)

test("replay pays half the gold and a chest only within the limit", function()
	clear(3)
	local r = win(1); eq(r.gold, math.floor(campaign.get_stage(1).gold * 0.5 + 0.5))
	for _ = 2, config.WIN_CHESTS_PER_DAY do assert(win(1).chest_rarity) end
	r = win(1); eq(r.chest_rarity, nil); eq(r.chest_limit, true)
	assert(win(4).chest_rarity, "a first clear always pays a chest")
	days(1); progress.tick_day()
	assert(win(1).chest_rarity, "the limit is daily")
end)

test("chests beyond the fourth wait in the queue", function()
	for _ = 1, 7 do progress.add_chest("wood") end
	eq(progress.chests_waiting(), 3)
	progress.add_chest("royal")
	for _ = 1, 7 do eq(progress.open_chest(1).rarity, "wood") end
	eq(progress.open_chest(1).rarity, "royal"); eq(progress.open_chest(1), nil)
end)

test("odds add up to 1 and match the drops", function()
	for _, stage in ipairs({ 1, 13, 25, 43 }) do
		progress.data.max_stage_unlocked = stage
		for id in pairs(config.CHESTS) do
			local sum = 0
			for _, p in pairs(progress.chest_odds(id)) do sum = sum + p end
			assert(math.abs(sum - 1) < 1e-9)
		end
		local seen = {}
		for i = 1, 400 do for _, d in ipairs(progress.roll_chest(i % 2 == 0 and "royal" or "silver", i * 71).drops) do seen[d.id] = true end end
		for id in pairs(seen) do assert(squads.region(id) <= progress.region(), id .. " dropped before its region") end
		for _, s in ipairs(squads.LIST) do if squads.region(s.id) <= progress.region() then assert(seen[s.id], s.id .. " never drops") end end
	end
end)

test("a locked squad of a later region is not sold", function()
	progress.data.diamonds = 9999
	eq(progress.buy_locked_card("purple_reaper"), false)
	progress.data.max_stage_unlocked = 45
	eq(progress.buy_locked_card("purple_reaper"), true)
end)

test("copies above the last level turn into gold", function()
	local c = progress.data.cards.red_militia
	c.level = 10
	local gold = progress.data.gold
	progress.grant({ cards = "red_militia", count = 10 })
	eq(c.count, 0); eq(progress.data.gold, gold + 10 * config.SURPLUS_GOLD.common)
end)

test("defeats weaken the frontier stage, a win resets it", function()
	clear(8)
	local full = fights.campaign(9).opp.hp
	lose(9); lose(9)
	eq(progress.weaken(9), 0.12); eq(fights.campaign(9).opp.hp, math.floor(full * 0.88 + 0.5))
	eq(campaign.get_stage(9).hp, full, "the stage itself is untouched")
	for _ = 1, 20 do lose(9) end
	eq(progress.weaken(9), config.WEAKEN.step * config.WEAKEN.max)
	lose(3); eq(progress.weaken(9) > 0, true, "an old stage does not reset it")
	win(9); eq(progress.weaken(9), 0); eq(progress.weaken(10), 0)
end)

test("leaving an arena fight is a defeat", function()
	progress.data.prestige = 100
	progress.fight_started({ mode = "pvp" })
	progress.load(mock.copy(progress.data))
	local r = progress.settle_abandoned()
	eq(r.won, false); eq(progress.data.prestige, 100 - config.PVP_PRESTIGE_LOSE); eq(progress.settle_abandoned(), nil)
end)

test("clock moved back does not repeat daily rewards", function()
	assert(progress.claim_login()); eq(progress.claim_login(), nil)
	days(1); progress.tick_day(); assert(progress.claim_login())
	assert(progress.claim_free_chest())
	days(-1); progress.tick_day()
	eq(progress.claim_login(), nil, "login"); eq(progress.claim_free_chest(), nil, "free chest")
end)

test("a clock that ran ahead does not lock the player for weeks", function()
	days(60); progress.tick_day(); progress.claim_login(); progress.claim_free_chest()
	days(-60); progress.tick_day()
	assert(progress.free_chest_remaining() <= config.FREE_CHEST_INTERVAL)
	days(2); progress.tick_day()
	assert(progress.claim_login()); assert(progress.claim_free_chest())
end)

test("every product is granted, a receipt pays once", function()
	for _, p in ipairs(products.LIST) do
		progress.load(nil)
		local dia = progress.data.diamonds
		assert(progress.product_open(p.id)); assert(progress.grant_product(p.id, "t1"), p.id)
		eq(progress.data.diamonds, dia + (p.grant.diamonds or 0), p.id)
		eq(progress.grant_product(p.id, "t1"), false, "same receipt " .. p.id)
		eq(progress.product_open(p.id), p.kind == "use" and p.id ~= "season_pass", "can buy again " .. p.id)
	end
	progress.load(nil); progress.grant_product("starter", "x")
	assert(progress.data.cards.red_berserk.unlocked)
	eq(progress.grant_product("starter", "y"), false, "one-time pack")
end)

test("gem card pays once a day for 30 days", function()
	progress.grant_product("gem_card", "a")
	local n = 0
	for _ = 1, 40 do if progress.claim_gem_card() then n = n + 1 end; eq(progress.claim_gem_card(), nil); days(1); progress.tick_day() end
	eq(n, 30)
end)

test("fund pays for beaten bosses only", function()
	progress.grant_product("fund", "a"); eq(progress.claim_fund(), nil)
	clear(12)
	local sum = 0
	while true do local r = progress.claim_fund(); if not r then break end; sum = sum + r.diamonds end
	eq(sum, products.FUND[1].diamonds + products.FUND[2].diamonds)
end)

test("pass: tiers in order, premium after purchase includes earlier tiers", function()
	progress.add_xp(season.XP_PER_TIER * 5)
	eq(progress.claim_pass("prem"), nil)
	for _ = 1, 5 do assert(progress.claim_pass("free")) end
	eq(progress.claim_pass("free"), nil)
	progress.grant_product("season_pass", "p")
	for _ = 1, 5 do assert(progress.claim_pass("prem")) end
	eq(progress.claim_pass("prem"), nil); eq(progress.pass_claimable(), 0)
end)

test("season end: rewards are not lost, prestige is halved above 700", function()
	progress.add_xp(season.XP_PER_TIER * 10)
	progress.data.prestige, progress.data.season_best = 1700, 1900
	local dia = progress.data.diamonds
	days(28); progress.tick_day()
	local s = progress.season_summary
	assert(s); eq(s.after, 1200); eq(progress.data.prestige, 1200); eq(progress.data.pass.xp, 0)
	assert(progress.data.diamonds > dia); assert(#progress.data.chests > 0)
end)

test("weekly quests: three, paid once", function()
	eq(#progress.data.weekly.quests, 3)
	local q = progress.data.weekly.quests[1]
	progress.event(goals.WEEKLY_BY_ID[q.id].stat, 1000)
	assert(progress.claim_weekly(1)); eq(progress.claim_weekly(1), nil)
	local week = progress.data.weekly.week
	days(7); progress.tick_day(); assert(progress.data.weekly.week > week)
end)

test("achievements: tiers one by one", function()
	progress.data.stats.wins = 60
	assert(progress.claim_achievement("wins")); assert(progress.claim_achievement("wins")); eq(progress.claim_achievement("wins"), nil)
end)

test("talents: points, branch gates, full refund", function()
	local d = progress.data
	d.commander_lvl, d.gold, d.diamonds = 60, 100000, 100
	eq(progress.learn_talent("breaker"), false)
	for _ = 1, 10 do assert(progress.learn_talent("might")) end
	eq(progress.learn_talent("might"), false)
	local hp = progress.hero_hp(); assert(progress.learn_talent("vigor")); assert(progress.hero_hp() > hp)
	assert(progress.reset_talents()); eq(d.gold, 100000); eq(talents.spent(d.talents), 0)
end)

test("heroic: opens by regions, in order", function()
	eq(progress.heroic_open(1), false)
	clear(6); eq(progress.heroic_open(1), true); eq(progress.heroic_open(2), false)
	win(1, 1, true); eq(#progress.data.heroic, 1); eq(progress.heroic_open(2), true)
	for i = 2, 6 do win(i, 1, true) end
	eq(progress.heroic_open(7), false, "region 2 boss is not beaten yet")
end)

test("abyss floors pay once", function()
	progress.data.max_stage_unlocked = 20
	local function floor(n) return progress.apply_battle_result({ won = true, is_abyss = true, floor = n, gold = 10, diamonds = 5, chest = "wood" }) end
	floor(1); eq(progress.data.abyss, 1)
	local dia = progress.data.diamonds; floor(1); eq(progress.data.diamonds, dia)
end)

test("gauntlet: a free run, one for a video, then diamonds", function()
	progress.data.onboarding_done = true; progress.data.diamonds = 45
	assert(progress.survival_start()); progress.survival_fail()
	eq(progress.survival_start(), false)
	assert(progress.survival_add_ad_run()); eq(progress.survival_add_ad_run(), false)
	assert(progress.survival_start()); progress.survival_fail()
	eq(progress.survival_start(), false); assert(progress.survival_start(true)); eq(progress.data.diamonds, 5)
	progress.survival_fail(); eq(progress.survival_start(true), false)
end)

test("old saves: queue, stars, 30 stages", function()
	local raw = mock.copy(progress.data)
	raw.version = 3; raw.heroic, raw.abyss, raw.pass, raw.talents, raw.owned, raw.weekly = nil
	raw.chests = { ["1"] = { rarity = "silver", duration = 100 }, ["3"] = { rarity = "royal" } }
	raw.stars = {}; for i = 1, 30 do raw.stars[tostring(i)] = 2 end
	raw.max_stage_unlocked = 30; raw.gold = 777
	progress.load(raw)
	local d = progress.data
	eq(d.gold, 777); eq(#d.chests, 2); eq(d.chests[2], "royal"); eq(d.max_stage_unlocked, 31); eq(d.stats.bosses, 5); eq(progress.total_stars(), 60)
end)

test("broken saves fall back to a new profile", function()
	for _, raw in ipairs({ {}, { cards = 1 }, "x", { cards = {}, slots = {} } }) do
		progress.load(raw)
		assert(progress.data.cards.red_militia.unlocked); assert(progress.hero_hp() > 0); progress.badges()
	end
end)

test("badges do not fail on any profile", function()
	progress.badges(); progress.data.onboarding_done = true; progress.data.max_stage_unlocked = 40; progress.badges()
end)

test("season pass: claim all pays both tracks once", function()
	local d = progress.data
	d.pass.xp, d.pass.premium = season.TIERS and 5 * 160 or 0, true
	local gold, dia = d.gold, d.diamonds
	local sum = progress.claim_pass_all()
	assert(sum); eq(d.pass.free, season.tier(d.pass.xp)); eq(d.pass.prem, d.pass.free)
	assert(d.gold >= gold + sum.gold and d.diamonds >= dia + sum.diamonds)
	eq(progress.claim_pass_all(), nil)
end)

test("weaken: grows with defeats up to the limit, only on the frontier", function()
	local d = progress.data
	d.max_stage_unlocked = 5
	eq(progress.weaken_next(4), nil)
	for _ = 1, 20 do
		local promised = progress.weaken_next(5)
		progress.count_fail(5, false, false)
		assert(math.abs(progress.weaken(5) - promised) < 1e-9)
	end
	assert(math.abs(progress.weaken(5) - config.WEAKEN.max * config.WEAKEN.step) < 1e-9)
	progress.count_fail(5, false, true); eq(progress.weaken(5), 0)
end)

test("strength: grows with upgrades and stages", function()
	local before = progress.rating()
	assert(before >= 10)
	for _, id in pairs(progress.data.slots) do progress.data.cards[id].level = 6 end
	progress.data.commander_lvl = 40
	assert(progress.rating() > before)
	for n = 2, campaign.COUNT do assert(campaign.rating(n) > campaign.rating(n - 1)); assert(campaign.rating(n, true) > campaign.rating(n)) end
end)

test("locales: every goal has its text in every language", function()
	local i18n = require "main.modules.i18n"
	local goals = require "main.modules.goals"
	for _, code in ipairs(i18n.LANGS) do
		i18n.set(code)
		for _, list in ipairs({ goals.WEEKLY, goals.ACHIEVEMENTS }) do
			for _, g in ipairs(list) do assert(i18n.t(g.key, { n = 1 }) ~= g.key, code .. " " .. tostring(g.key)) end
		end
	end
	i18n.set("en")
end)

print(string.format("test_progress: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
