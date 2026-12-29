-- Balance constants and rules for Gem Vanguard (pure Lua).
local M = {}

-- Set to true to launch with a high-level video-recording profile (high level/HP,
-- 5 moves, upgraded legendary squads, full collection, currencies, boosters and chests).
M.VIDEO_MODE = false

-- Gameplay mechanic mode:
-- "match3" = classic swap Match-3
-- "blast"  = Toon Blast style tap-to-blast collapse (tap clusters of 2+, specials on 5/7/9, adjacent special combos)
M.GAME_MODE = "blast"
-- Direct boolean flag for convenience: set M.BLAST_MODE = true to activate Toon Blast mode
M.BLAST_MODE = true

function M.is_blast_mode()
	if M.BLAST_MODE or M.GAME_MODE == "blast" then return true end
	local s = rawget(_G, "sys")
	if s and s.get_config_int then
		local cfg = s.get_config_int("pvp.blast_mode", -1)
		if cfg == 1 then return true end
		if cfg == 0 then return false end
	end
	return false
end

M.GRID = 7
M.COLORS = { "red", "yellow", "purple", "green", "blue" }
M.COLOR_INDEX = { red = 1, yellow = 2, purple = 3, green = 4, blue = 5 }
M.ATTACK_COLORS = { "red", "yellow", "purple" }

M.BASE_HP = 160
M.HP_PER_COMMANDER_LVL = 32 -- early commander levels (up to level 8) feel much stronger
M.HP_PER_COMMANDER_LVL_LATE = 24
M.HP_EARLY_LEVELS = 8
M.MOVE_HP_BONUS = 0.12  -- every extra move per turn also gives +12% commander HP
M.SHIELD_CAP_RATIO = 0.40
M.HEAL_RATIO = 0.06     -- green 3-match heals 6% of max HP (at 3 moves per turn, see support_power)
M.SHIELD_RATIO = 0.07   -- blue 3-match gives 7% of max HP as shield
M.FURY_TURN = 8 -- from turn 8+, damage +20% per turn so battles always end

M.BIG_BLAST = 6 -- "blast 6+ gems in one move" of the daily and weekly quests

-- Commander ultimate ("Wrath of the Vanguard"): charges from big clusters, then hits all lanes
-- and skips the enemy's next turn.
M.ULT = {
	max = 100,
	cluster_charge = 12, -- clusters of 6+ gems
	prism_charge = 25,
	damage_mult = 2.0,   -- x total squad power
}

-- Gauntlet: 5 fights with carried HP and one relic choice after each win.
-- One run a day is free, one more for a video, further ones for diamonds.
M.SURVIVAL = {
	free_runs = 1,
	ad_runs = 1,
	extra_cost = 40,
	battles = 5,
	heal_ratio = 0.12,
	relic_choices = 3,
	gold = 350,
	diamonds = 15,
	chest = "royal",
}

-- Run-only relics. Effects live in main/modules/battle.lua (see the relic checks there).
M.RELICS = {
	{ id = "green_shield", sprite = "gem_green", name_key = "RELIC_green_shield", desc_key = "RELICD_green_shield" },
	{ id = "cross_rocket", sprite = "spec_line_h", name_key = "RELIC_cross_rocket", desc_key = "RELICD_cross_rocket" },
	{ id = "odd_move",     sprite = "icon_move_orb", name_key = "RELIC_odd_move", desc_key = "RELICD_odd_move" },
	{ id = "start_bomb",   sprite = "spec_bomb", name_key = "RELIC_start_bomb", desc_key = "RELICD_start_bomb" },
	{ id = "iron_skin",    sprite = "icon_shield", name_key = "RELIC_iron_skin", desc_key = "RELICD_iron_skin" },
	{ id = "bloodlust",    sprite = "icon_sword", name_key = "RELIC_bloodlust", desc_key = "RELICD_bloodlust" },
	{ id = "fury_start",   sprite = "icon_fire", name_key = "RELIC_fury_start", desc_key = "RELICD_fury_start" },
}
M.RELIC_BY_ID = {}
for _, r in ipairs(M.RELICS) do M.RELIC_BY_ID[r.id] = r end

-- Healing and shield of one 3-gem match. Extra moves also mean more green and blue matches per turn,
-- so a single match gives less: otherwise late fights turn into endless healing.
function M.support_power(hp, moves, ratio)
	return math.max(4, math.floor(hp * ratio * (M.START_MOVES / math.max(M.START_MOVES, moves or 1)) ^ M.SUPPORT_POW + 0.5))
end
M.SUPPORT_POW = 0.8

M.HP_SCALE = 1.35 -- global HP scale for both sides (battle length; enemies derive from commander_hp)

M.PRESTIGE_HP_STEPS = 50 -- +6 HP per 40 prestige, at most 50 steps (2000 prestige)

-- Commander max HP from commander level (card upgrades), moves per turn and prestige.
function M.commander_hp(cmd_lvl, moves, prestige)
	local lvl = math.max(1, cmd_lvl or 1)
	-- Piecewise: every level adds HP on top of the previous ones (level 9 must never lose HP).
	local early = math.min(lvl, M.HP_EARLY_LEVELS) - 1
	local late = math.max(0, lvl - M.HP_EARLY_LEVELS)
	local base = M.BASE_HP + early * M.HP_PER_COMMANDER_LVL + late * M.HP_PER_COMMANDER_LVL_LATE
		+ math.min(M.PRESTIGE_HP_STEPS, math.floor((prestige or 0) / 40)) * 6
	return math.floor(base * M.HP_SCALE * (1 + M.MOVE_HP_BONUS * ((moves or 1) - 1)) + 0.5)
end

M.MIN_MOVES = 2
M.START_MOVES = 3
M.MAX_MOVES = 7
M.ONBOARDING_BATTLES = 3
-- Gold cost to upgrade max_moves from (n-1) to n
M.MOVE_COSTS = { 0, 0, 0, 300, 1500, 6500, 18000 }

M.PRESTIGE_WIN = 25
M.PRESTIGE_LOSE = 12
M.PVP_PRESTIGE_WIN = 32
M.PVP_PRESTIGE_LOSE = 18
M.STREAK_GOLD_BONUS = 0.10 -- +10% gold per PvP win in a row
M.STREAK_MAX = 5

-- Chests open instantly. The first 4 are shown in the hub, the rest wait in the queue: nothing is lost.
M.MAX_CHEST_SLOTS = 4
M.CHEST_ORDER = { "wood", "silver", "royal" }
-- Repeatable fights (arena, replays, trial retries) pay a chest only for the first wins of the day.
-- Later wins still pay gold, prestige and pass points.
M.WIN_CHESTS_PER_DAY = 8
M.REPLAY_GOLD = 0.5
M.CHESTS = {
	wood = {
		id = "wood",
		gold_min = 35,
		gold_max = 55,
		cards_min = 2,
		cards_max = 4,
		rare_chance = 0.22,
		epic_chance = 0.04,
		legendary_chance = 0.005,
		sprite = "chest_wood",
		diamonds = 30,         -- shop price
	},
	silver = {
		id = "silver",
		gold_min = 95,
		gold_max = 145,
		cards_min = 6,
		cards_max = 9,
		rare_chance = 0.50,
		epic_chance = 0.16,
		legendary_chance = 0.03,
		sprite = "chest_silver",
		diamonds = 60,
	},
	royal = {
		id = "royal",
		gold_min = 280,
		gold_max = 420,
		cards_min = 14,
		cards_max = 20,
		rare_chance = 0.50,
		epic_chance = 0.36,
		legendary_chance = 0.14,
		sprite = "chest_royal",
		diamonds = 150,
	},
}

-- Free gift chest in the Hub (does not use a slot, opens instantly).
M.FREE_CHEST_INTERVAL = 4 * 3600
M.FREE_CHEST_RARITY = "wood"

-- Rewarded-ad diamonds in the shop.
M.AD_DIAMONDS = 5
M.AD_DIAMONDS_PER_DAY = 3

-- Clash Royale style upgrade requirements by level (level -> next)
M.CARD_REQ = {
	common    = { 2, 4, 10, 20, 40, 70, 110, 160, 240 },
	rare      = { 2, 4, 8, 16, 30, 50, 80, 120, 180 },
	epic      = { 1, 2, 4, 8, 15, 25, 40, 60, 90 },
	legendary = { 1, 2, 4, 7, 10, 15, 22, 30 },
}
M.CARD_GOLD = {
	common    = { 25, 60, 130, 260, 500, 900, 1600, 2800, 4500 },
	rare      = { 45, 110, 230, 450, 850, 1500, 2600, 4200, 6500 },
	epic      = { 90, 200, 420, 800, 1500, 2600, 4400, 7000, 10000 },
	legendary = { 150, 350, 750, 1400, 2600, 4500, 7500, 12000 },
}

M.UNLOCK_DIAMONDS = {
	common = 15,
	rare = 35,
	epic = 80,
	legendary = 150,
}

M.BOOSTERS = {
	shuffle = { id = "shuffle", sprite = "boost_shuffle", gold_cost = 60 },
	hammer = { id = "hammer", sprite = "boost_hammer", gold_cost = 80 },
	extra_move = { id = "extra_move", sprite = "boost_moves", gold_cost = 100 },
}
M.BOOSTER_ORDER = { "shuffle", "hammer", "extra_move" }

-- Interstitials: only on the way into a fight, never in the first battles.
M.INTERSTITIAL = { first_battle = 6, gap = 180 }

-- Campaign stars: remaining HP ratio needed for 2 and 3 stars (1 star = any win).
M.STAR_HP = { 0.0, 0.55, 0.85 }
M.STAR_CHEST_EVERY = 6 -- every 6 campaign stars -> a bonus chest

-- 7-day login calendar (loops). A missed day does not reset the streak.
M.DAILY_REWARDS = {
	{ gold = 120 },
	{ diamonds = 10 },
	{ booster = "hammer", count = 2 },
	{ gold = 300 },
	{ chest = "silver" },
	{ diamonds = 25 },
	{ chest = "royal" },
}

-- Prestige leagues (PvP ladder).
M.LEAGUES = {
	{ id = "bronze",   min = 0,    color = "#d08a52" },
	{ id = "silver",   min = 300,  color = "#c9d6ee" },
	{ id = "gold",     min = 700,  color = "#ffd644" },
	{ id = "crystal",  min = 1200, color = "#59d8ff" },
	{ id = "master",   min = 2000, color = "#d26eff" },
	{ id = "champion", min = 3000, color = "#ff4a64" },
}

function M.league_index(prestige)
	local idx = 1
	for i, lg in ipairs(M.LEAGUES) do
		if (prestige or 0) >= lg.min then idx = i end
	end
	return idx
end

-- Trophy road: milestone list generated once (prestige -> reward).
M.TROPHY_ROAD = {}
do
	local at = 0
	for i = 1, 40 do
		at = at + (i <= 10 and 50 or (i <= 25 and 100 or 150))
		local reward
		if i % 10 == 0 then
			reward = { chest = "royal" }
		elseif i % 5 == 0 then
			reward = { diamonds = 20 + i }
		elseif i % 3 == 0 then
			reward = { chest = "silver" }
		elseif i % 2 == 0 then
			reward = { booster = M.BOOSTER_ORDER[(i / 2) % 3 + 1], count = 2 }
		else
			reward = { gold = 80 + i * 30 }
		end
		M.TROPHY_ROAD[i] = { at = at, reward = reward }
	end
end

-- Copies of a card that has reached its last level turn into gold.
M.SURPLUS_GOLD = { common = 5, rare = 15, epic = 60, legendary = 250 }

-- Silver chest for gold: a daily place to spend gold once upgrades wait for cards.
M.GOLD_CHEST = { rarity = "silver", gold = 1200, per_day = 3 }

-- Diamonds -> gold exchange in the shop.
M.GOLD_PACKS = {
	{ id = "gold_small", diamonds = 30,  gold = 600 },
	{ id = "gold_mid",   diamonds = 120, gold = 2700 },
	{ id = "gold_big",   diamonds = 300, gold = 7500 },
}

-- Every defeat on a campaign stage takes 6% off the enemy's HP on the next try, so nobody is stuck.
M.WEAKEN = { step = 0.06, max = 7 }

-- Heroic campaign: the same stages against far stronger armies.
M.BOSS_DIAMONDS = 15 -- first win over a campaign boss
M.HEROIC = { tier_shift = 34, first_diamonds = 6, boss_diamonds = 25, gold_mult = 1.6 }

-- Abyss: endless ladder of single fights, every floor pays once.
M.ABYSS = { unlock_stage = 13, start_tier = 10, tier_step = 1.5 }

return M
