-- Plays whole weeks by the real rules: progress.lua, quests, chests, upgrades and real fights.
--   luajit tools/lua/economy.lua [days] [archetype] [seed]
-- Archetypes: casual (5 fights a day), regular (14), grinder (35), payer (regular + purchases)
dofile("tools/lua/mock.lua")
local config = require "main.modules.config"
local squads = require "main.modules.squads"
local campaign = require "main.modules.campaign"
local progress = require "main.modules.progress"
local quests = require "main.modules.quests"
local goals = require "main.modules.goals"
local talents = require "main.modules.talents"
local season = require "main.modules.season"
local products = require "main.modules.products"
local fights = require "main.modules.fights"
local fight = require "tools.lua.fight"

local M = {}
M.TYPES = {
	casual  = { fights = 5,  gifts = 1, ads = 0 },
	regular = { fights = 14, gifts = 3, ads = 2 },
	grinder = { fights = 35, gifts = 5, ads = 3 },
	payer   = { fights = 14, gifts = 3, ads = 0, buys = { [1] = "starter", [2] = "season_pass", [3] = "gem_card", [5] = "fund", [14] = "gems_l", [33] = "gem_card", [31] = "season_pass" } },
}
local RAR = { common = 1, rare = 1.08, epic = 1.2, legendary = 1.3 }
local SEED = 1

-- start of a season, noon UTC: every run sees the same calendar
local START = season.EPOCH + season.FIRST * season.LENGTH + 43200
quests.clock = function() return START end -- the real clock would change chest rolls from run to run
local function set_day(day, hour) quests.time_offset = (day - 1) * 86400 + (hour or 0) * 3600 end

local function value(id)
	local c, s = progress.data.cards[id], squads.get(id)
	return squads.power(id, c.level) * RAR[s.rarity]
end

function M.manage(P)
	local d = progress.data
	while #d.chests > 0 do progress.open_chest(1) end
	while progress.pass_claimable() > 0 do
		local ok = progress.claim_pass("free")
		if d.pass.premium then ok = progress.claim_pass("prem") or ok end
		if not ok then break end
	end
	while progress.claim_road() do end
	while progress.claim_star_chest() do end
	while progress.claim_fund() do end
	progress.claim_gem_card()
	for i = 1, #d.daily.quests do progress.claim_quest(i) end
	progress.claim_quest_bonus()
	for i = 1, #d.weekly.quests do progress.claim_weekly(i) end
	for _, a in ipairs(goals.ACHIEVEMENTS) do while progress.claim_achievement(a.id) do end end
	-- spending: moves first, then equipped squads, talents, then the rest of the collection
	for _ = 1, 60 do
		local acted = progress.upgrade_moves()
		-- stuck on a stage with enough levels: save for the next move like a person would
		local f = d.fails
		if f and f.n >= 2 and d.max_moves < 5 and d.gold > 300 then break end
		for _, col in ipairs(config.ATTACK_COLORS) do
			for _, s in ipairs(squads.by_color(col)) do
				if d.cards[s.id].unlocked and value(s.id) > value(d.slots[col]) * 1.02 then progress.assign_slot(s.id) end
			end
			if progress.upgrade_card(d.slots[col]) then acted = true end
		end
		for _, id in ipairs({ "might", "vigor", "focus", "keen", "mend", "breaker", "guard", "wall", "trade", "rage" }) do
			if not acted and progress.learn_talent(id) then acted = true end
		end
		if not acted and d.gold > 250 then
			for _, s in ipairs(squads.LIST) do if progress.upgrade_card(s.id) then acted = true; break end end
		end
		if not acted then break end
	end
	-- diamonds: royal chests
	while d.diamonds >= config.CHESTS.royal.diamonds + 40 do progress.buy_chest("royal") end
	-- gold: saved for the next move first, then daily offers and chests
	local save = d.max_moves < config.MAX_MOVES and config.MOVE_COSTS[d.max_moves + 1] or 0
	if save > 2000 and d.gold > save * 0.4 then return end
	for i = 1, #d.daily.deals do if d.gold > d.daily.deals[i].price * 4 then progress.buy_deal(i) end end
	while d.gold > config.GOLD_CHEST.gold * 2 and progress.buy_gold_chest() do end
end

local function play(f)
	SEED = SEED + 1
	local s, won = fight.play(fights.battle_opts(f, SEED * 7919))
	local res = progress.apply_battle_result(fights.result(f, s, won))
	return won, s, res
end

function M.day(P, day, log)
	local d = progress.data
	set_day(day)
	progress.tick_day()
	if P.buys and P.buys[day] then progress.grant_product(P.buys[day], "sim" .. day) end
	progress.claim_login()
	progress.claim_free_deal()
	for h = 1, P.gifts do set_day(day, h * 4 - 4); progress.claim_free_chest() end
	set_day(day)
	for _ = 1, P.ads do progress.claim_ad_diamonds() end
	M.manage(P)
	local left, camp_fails = P.fights, 0
	local function count(key, won)
		log[key] = log[key] or { 0, 0 }
		log[key][1] = log[key][1] + (won and 1 or 0)
		log[key][2] = log[key][2] + 1
	end
	while left > 0 do
		if d.onboarding_done and progress.trial_available() and (d.trial.try_day or 0) ~= day then
			local won = play(fights.trial())
			if not won then d.trial.try_day = day end
			count("trial", won)
			left = left - 1
		elseif d.onboarding_done and left >= 5 and progress.survival_start() then
			while progress.survival_active() do
				local f = fights.survival(SEED * 31)
				local won, s = play(f)
				left = left - 1
				if not won then progress.survival_fail(); count("gauntlet", false)
				elseif f.step >= config.SURVIVAL.battles then progress.survival_finish(); count("gauntlet", true)
				else
					progress.survival_step_done(s.player.hp)
					progress.offer_relics()
					progress.pick_relic((progress.relics_offered() or {})[1])
				end
			end
		elseif camp_fails < 2 and not progress.campaign_done() then
			local n = d.max_stage_unlocked
			local won, s, res = play(fights.campaign(n))
			count(campaign.get_stage(n).boss and "boss" or "stage", won)
			if won then
				local lvl = 0
				for _, col in ipairs(config.ATTACK_COLORS) do lvl = lvl + d.cards[d.slots[col]].level / 3 end
				log.reach[n] = { day = day, lvl = lvl, moves = d.max_moves, cmd = d.commander_lvl, dmg = progress.player_power().dmg, tier = progress.player_tier(), stars = res.stars }
			else camp_fails = camp_fails + 1 end
			left = left - 1
		elseif camp_fails < 4 and progress.heroic_open(#d.heroic + 1) and #d.heroic < campaign.COUNT then
			local won = play(fights.campaign(#d.heroic + 1, true))
			count("heroic", won)
			if not won then camp_fails = camp_fails + 1 end
			left = left - 1
		elseif camp_fails < 6 and progress.abyss_unlocked() then
			local won = play(fights.abyss())
			count("abyss", won)
			if not won then camp_fails = camp_fails + 1 end
			left = left - 1
		else
			local won = play(fights.pvp(SEED * 17))
			count("arena", won)
			left = left - 1
		end
		M.manage(P)
	end
end

function M.run(name, days, on_day, seed)
	local P = M.TYPES[name]
	set_day(1)
	SEED = (seed or 0) * 100003 + 1
	progress.load(nil)
	local log = { reach = {} }
	for day = 1, days do
		M.day(P, day, log)
		if on_day then on_day(day, log) end
	end
	return progress.data, log
end

if arg and arg[0] and arg[0]:find("economy") then
	local days = tonumber(arg[1]) or 30
	if arg[2] == "fit" then
		-- real build of the regular player day by day: the source of campaign.CURVE
		local _, log = M.run(arg[3] or "regular", days, function(day)
			local d, lvl = progress.data, 0
			for _, col in ipairs(config.ATTACK_COLORS) do lvl = lvl + d.cards[d.slots[col]].level / 3 end
			local pw = progress.player_power()
			local total = 0
			for _, s in ipairs(squads.LIST) do if d.cards[s.id].unlocked then total = total + 1 end end
			print(string.format("day %2d stage %2d h %2d ab %3d sq %d lvl %.1f moves %d cmd %3d atk %.2f hp %5d gold %d", day, d.max_stage_unlocked - 1, #d.heroic, d.abyss, total, lvl, d.max_moves, d.commander_lvl, pw.dmg / (1 + 0.22 * (lvl - 1)), pw.hp, d.gold))
		end)
		for n = 1, campaign.COUNT do
			local x = log.reach[n]
			if x and (n <= 12 or n % 6 == 0) then
				print(string.format("stage %2d day %2d lvl %.1f moves %d cmd %3d atk %.2f tier %.0f stars %d", n, x.day, x.lvl, x.moves, x.cmd, x.dmg / (1 + 0.22 * (x.lvl - 1)), x.tier, x.stars))
			end
		end
		return
	end
	for _, name in ipairs(arg[2] and { arg[2] } or { "casual", "regular", "grinder", "payer" }) do
		print("== " .. name)
		local _, log = M.run(name, days, function(day, log)
			if day <= 3 or day == 7 or day % 10 == 0 or day == days then
				local d = progress.data
				local lv = {}
				for _, col in ipairs(config.ATTACK_COLORS) do lv[#lv + 1] = d.cards[d.slots[col]].level end
				print(string.format("day %2d  stage %2d heroic %2d abyss %2d  lvl %s moves %d cmd %3d hp %4d tier %.0f  gold %d dia %d  prestige %d  pass %d  stars %d",
					day, d.max_stage_unlocked - 1, #d.heroic, d.abyss, table.concat(lv, "/"), d.max_moves, d.commander_lvl, progress.hero_hp(),
					progress.player_tier(), d.gold, d.diamonds, d.prestige, season.tier(d.pass.xp), progress.total_stars()))
			end
		end, tonumber(arg[3]))
		local w = {}
		for _, k in ipairs({ "stage", "boss", "heroic", "abyss", "arena", "trial", "gauntlet" }) do
			if log[k] then w[#w + 1] = string.format("%s %d%% of %d", k, log[k][1] * 100 / log[k][2] + 0.5, log[k][2]) end
		end
		print("wins: " .. table.concat(w, ", "))
		local r = {}
		for _, n in ipairs({ 6, 12, 18, 24, 30, 36, 42, 48, 54, 60 }) do
			local x = log.reach[n]
			if x then r[#r + 1] = string.format("%d: day %d lvl %.1f mv %d cmd %d dmg %.2f tier %.0f", n, x.day, x.lvl, x.moves, x.cmd, x.dmg, x.tier) end
		end
		print("bosses  " .. table.concat(r, "\n        "))
	end
end

return M
