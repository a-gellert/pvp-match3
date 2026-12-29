-- Campaign (60 stages in 10 regions, bosses, stars, heroic mode), arena bots, daily trial, gauntlet
-- and the abyss ladder (pure Lua). Every enemy comes from one strength curve: see CURVE below.
local rng = require "main.modules.rng"
local config = require "main.modules.config"
local squads_db = require "main.modules.squads"

local M = {}

-- Biomes: arena tint + palette for the world map.
M.BIOMES = {
	{ id = "woods",  name_key = "BIOME_1", tint = "#9fe0a0", path = "#5fbf6a", arena = "arena_bg" },
	{ id = "crypt",  name_key = "BIOME_2", tint = "#a9c4ff", path = "#7f9bd9", arena = "arena_bg_void" },
	{ id = "ash",    name_key = "BIOME_3", tint = "#ffb38a", path = "#e0743f", arena = "arena_bg_lava" },
	{ id = "void",   name_key = "BIOME_4", tint = "#d2a6ff", path = "#a865f0", arena = "arena_bg_void" },
	{ id = "throne", name_key = "BIOME_5", tint = "#ff9a9a", path = "#e0445a", arena = "arena_bg_lava" },
	{ id = "frost",  name_key = "BIOME_6", tint = "#bfeaff", path = "#5cc8f0", arena = "arena_bg_void" },
	{ id = "tide",   name_key = "BIOME_7", tint = "#8ff0d8", path = "#35b79b", arena = "arena_bg" },
	{ id = "sands",  name_key = "BIOME_8", tint = "#ffe39a", path = "#d9a53a", arena = "arena_bg_lava" },
	{ id = "prism",  name_key = "BIOME_9", tint = "#f0b8ff", path = "#d06fe0", arena = "arena_bg_void" },
	{ id = "heart",  name_key = "BIOME_10", tint = "#c98a9a", path = "#a33350", arena = "arena_bg_lava" },
}
M.STAGES_PER_BIOME = 6

-- Guaranteed story unlocks: a new squad joins the collection after these campaign wins.
M.STORY_UNLOCKS = {
	[2] = "yellow_assassins",
	[4] = "purple_necro",
	[6] = "purple_banshee",
}

function M.story_unlocks(stage_id)
	local id = M.STORY_UNLOCKS[stage_id]
	return id and { id } or {}
end

local POOLS = {
	red = { "red_militia", "red_spearmen", "red_wolves", "red_pyromancer", "red_templar", "red_berserk", "red_drake" },
	yellow = { "yellow_archers", "yellow_falconer", "yellow_crossbow", "yellow_assassins", "yellow_valkyrie", "yellow_paladin", "yellow_thunder" },
	purple = { "purple_cultists", "purple_imps", "purple_necro", "purple_witch", "purple_banshee", "purple_golem", "purple_reaper" },
}

local BIOME_FACES = {
	{ "face_goblin", "face_goblin", "face_orc" },
	{ "face_skeleton", "face_necromancer", "face_skeleton" },
	{ "face_orc", "face_dragon", "face_orc" },
	{ "face_necromancer", "face_skeleton", "face_necromancer" },
	{ "face_dragon", "face_orc", "face_dragon" },
	{ "face_skeleton", "face_goblin", "face_necromancer" },
	{ "face_goblin", "face_necromancer", "face_orc" },
	{ "face_orc", "face_skeleton", "face_skeleton" },
	{ "face_necromancer", "face_dragon", "face_necromancer" },
	{ "face_dragon", "face_necromancer", "face_dragon" },
}

-- Hand-made onboarding stages (biome 1). HP / moves / levels come from the scaling model below
-- unless set explicitly.
local HAND = {
	{ name_key = "ENEMY_SCOUT", face = "face_goblin", hp = 105, moves = 1, tutorial = true,
	  squads = { red = "red_spearmen", yellow = "yellow_falconer", purple = "purple_imps" },
	  board_cfg = { force_cluster = { color = "red", cells = { { 3, 3 }, { 3, 4 }, { 3, 5 }, { 4, 3 }, { 4, 4 } } } } },
	{ name_key = "ENEMY_RAIDER", face = "face_goblin", hp = 125, moves = 1,
	  squads = { red = "red_wolves", yellow = "yellow_crossbow", purple = "purple_necro" } },
	{ name_key = "ENEMY_SHAMAN", face = "face_goblin", hp = 240, moves = 2,
	  squads = { red = "red_pyromancer", yellow = "yellow_archers", purple = "purple_cultists" } },
	{ name_key = "ENEMY_WARCHIEF", face = "face_orc", hp = 450,
	  squads = { red = "red_berserk", yellow = "yellow_assassins", purple = "purple_imps" } },
	{ name_key = "ENEMY_BONE", face = "face_skeleton", hp = 640,
	  squads = { red = "red_spearmen", yellow = "yellow_crossbow", purple = "purple_banshee" } },
	{ name_key = "ENEMY_HUNTER", face = "face_orc",
	  squads = { red = "red_wolves", yellow = "yellow_assassins", purple = "purple_cultists" } },
}

local ENEMY_KEYS = {
	"ENEMY_SCOUT", "ENEMY_RAIDER", "ENEMY_SHAMAN", "ENEMY_WARCHIEF", "ENEMY_BONE", "ENEMY_HUNTER",
	"ENEMY_WARLOCK", "ENEMY_LICH", "ENEMY_KNIGHT", "ENEMY_DARK", "ENEMY_DRAKE", "ENEMY_OVERLORD",
}
local BOSS_KEYS = { "ENEMY_HUNTER", "ENEMY_LICH", "ENEMY_DRAKE", "ENEMY_DARK", "ENEMY_OVERLORD",
	"ENEMY_FROST", "ENEMY_TIDE", "ENEMY_SAND", "ENEMY_PRISM", "ENEMY_HEART" }
M.BOSS_MODS = { [6] = "stone_wall", [12] = "frost_aura", [18] = "ash_bombs", [24] = "void_chains", [30] = "overlord_chaos",
	[36] = "frost_aura", [42] = "stone_wall", [48] = "ash_bombs", [54] = "void_chains", [60] = "overlord_chaos" }

-- ---------------------------------------------------------------- strength curve
-- What a regular player looks like at each tier (tier = campaign stage number; heroic, arena, trial,
-- gauntlet and abyss use the same scale). lvl: card level, moves: per turn, cmd: commander level,
-- atk: talents, synergy and rarer squads on top of the card level.
-- Measured by tools/lua/economy.lua (30 days of play by the real rules), see docs/ECONOMY.md.
M.CURVE = {
	{ t = 1,   lvl = 1.0, moves = 3,   cmd = 1,   atk = 1.05 },
	{ t = 6,   lvl = 3.0, moves = 3.5, cmd = 15,  atk = 1.30 },
	{ t = 12,  lvl = 4.1, moves = 4,   cmd = 38,  atk = 1.60 },
	{ t = 18,  lvl = 4.4, moves = 4,   cmd = 57,  atk = 1.85 },
	{ t = 24,  lvl = 4.7, moves = 4.5, cmd = 74,  atk = 2.05 },
	{ t = 30,  lvl = 5.0, moves = 5,   cmd = 88,  atk = 2.20 },
	{ t = 42,  lvl = 5.8, moves = 5,   cmd = 108, atk = 2.35 },
	{ t = 60,  lvl = 7.0, moves = 5.5, cmd = 126, atk = 2.38 },
	{ t = 94,  lvl = 8.0, moves = 6.5, cmd = 148, atk = 2.45 },
	{ t = 130, lvl = 9.2, moves = 7,   cmd = 178, atk = 2.55 },
}

local function curve_at(t)
	local C = M.CURVE
	t = math.max(1, t)
	local i = 1
	while i < #C - 1 and t > C[i + 1].t do i = i + 1 end
	local a, b = C[i], C[i + 1]
	local k = (t - a.t) / (b.t - a.t) -- past the last point it keeps the last slope
	local function mix(f) return a[f] + (b[f] - a[f]) * k end
	return mix("lvl"), math.min(config.MAX_MOVES, mix("moves")), mix("cmd"), mix("atk")
end

-- Expected player build at tier t: card level, moves per turn, commander HP, attack multiplier.
function M.expected_build(t)
	local lvl, moves, cmd, atk = curve_at(t)
	local mv = math.floor(moves + 0.001)
	return math.max(1, math.floor(lvl + 0.5)), mv, config.commander_hp(math.floor(cmd + 0.5), mv, 0), atk * (1 + 0.22 * (lvl - 1))
end

-- One number for "how strong is this build": survivability x damage per turn.
function M.strength(hp, moves, dmg) return hp * moves * dmg end

-- Tier whose expected build is as strong as the given one (player_power()).
function M.tier_for(power)
	local want = M.strength(power.hp, power.moves, power.dmg)
	local lo, hi = 1, 260
	for _ = 1, 24 do
		local mid = (lo + hi) / 2
		local lvl, moves, cmd, atk = curve_at(mid)
		local have = M.strength(config.commander_hp(cmd, moves, 0), moves, atk * (1 + 0.22 * (lvl - 1)))
		if have < want then lo = mid else hi = mid end
	end
	return lo
end

-- Strength of a stage as the player sees it, next to progress.rating().
function M.rating(n, heroic) return (heroic and n + config.HEROIC.tier_shift or n) * 10 end
function M.abyss_rating(floor) return math.floor((config.ABYSS.start_tier + floor * config.ABYSS.tier_step) * 10 + 0.5) end

-- Enemy HP = turns the player needs x his damage per turn; enemy damage = share of the player's HP per
-- turn. Both sides of the fight therefore keep the same length at any tier.
M.ENEMY_HP = 200     -- per player move and unit of damage
M.MOVES_POW = 1.6    -- extra moves snowball (specials, skills, ultimate): enemy HP grows faster than moves
M.ENEMY_ATK = 0.95
M.ATK_LATE = 0.006   -- enemy damage grows a little faster than the player's HP
M.STAGE_HP = 0.90    -- ordinary stages
M.BOSS_HP = 1.25
M.BOSS_ATK = 1.06
-- Per-boss tuning from tools/lua/balance.lua
M.BOSS_TUNE = {
	[6] = 1.60, [12] = 1.42, [18] = 0.90, [24] = 1.25, [30] = 1.42, [36] = 1.25, [42] = 1.70, [48] = 1.20, [54] = 1.15, [60] = 0.86,
	[-6] = 1.45, [-12] = 1.04, [-18] = 1.07, [-24] = 0.97, [-30] = 1.50, [-36] = 0.90, [-42] = 1.50, [-48] = 0.78, [-54] = 0.73, [-60] = 0.80,
}
-- Enemy HP of ordinary stages that came out harder than their neighbours (balance.lua tune-stage)
M.STAGE_TUNE = {
	[23] = 0.89, [56] = 0.82, [57] = 0.67, [59] = 0.68,
	[-43] = 0.80, [-46] = 0.63, [-47] = 0.76, [-49] = 0.72, [-50] = 0.68, [-51] = 0.61, [-52] = 0.61, [-53] = 0.80,
	[-56] = 0.67, [-57] = 0.63, [-58] = 0.65, [-59] = 0.65,
}
-- Gentle onboarding ramp
local function ramp(n)
	if n <= 6 then return 0.62 + n * 0.03 end
	if n <= 12 then return 0.80 + (n - 6) * 0.03 end
	return 1
end

-- Campaign gold grows from stage to stage and never drops.
local function stage_gold(n)
	if n <= 6 then return 75 + n * 18 end
	return 183 + (n - 6) * 6
end

-- Rarer squads hit harder: k brings any squad to the exact strength of the stage, so variety of the
-- enemy line-up does not spike the difficulty. lvl is what the player sees.
local POWER_REF = { red = 7, yellow = 12, purple = 18 }
local RARITY_K = { common = 1, rare = 1.08, epic = 1.25, legendary = 1.35 }
local function squad_for(id, col, lvl, atk)
	local info = squads_db.get(id)
	local show = math.max(1, math.min(10, math.floor(lvl + 0.5)))
	local eff = info.base_atk * (RARITY_K[info.rarity] or 1) * (1 + 0.22 * (show - 1))
	return { id = id, lvl = show, k = POWER_REF[col] * atk / eff }
end

local BASE_HP1 = config.commander_hp(1, config.START_MOVES, 0)
-- Numbers of an enemy army at tier t. ids: { red =, yellow =, purple = }, hp_k / atk_k: fight type.
-- moves: fixed enemy moves (its damage per turn stays the same, spread over more or fewer moves).
function M.army(t, ids, hp_k, atk_k, moves)
	local lvl, pm, hp, dmg = M.expected_build(t)
	local em = math.max(1, math.min(6, moves or pm))
	local atk = M.ENEMY_ATK * (1 + M.ATK_LATE * math.min(100, t)) * (hp / BASE_HP1) * (config.START_MOVES / em) * (atk_k or 1)
	local sq = {}
	for _, col in ipairs(config.ATTACK_COLORS) do sq[col] = squad_for(ids[col], col, lvl, atk) end
	return { hp = math.floor(M.ENEMY_HP * config.START_MOVES * (pm / config.START_MOVES) ^ M.MOVES_POW * dmg * (hp_k or 1) + 0.5), moves = em, squads = sq, lvl = lvl }
end

local function stage_board_cfg(n)
	if n <= 3 then return nil end
	local cfg
	if n == 4 then cfg = { empowered = 2, allow_empowered = true }
	elseif n == 5 then cfg = { holes = { { 4, 4 } }, empowered = 1, allow_empowered = true }
	elseif n == 6 then cfg = { holes = { { 4, 4 } }, stones = { { 2, 2, 1 }, { 6, 6, 1 } }, empowered = 2, allow_empowered = true }
	elseif n <= 8 then cfg = { ice = 2, empowered = 1, allow_empowered = true, freeze_chance = 0.25 }
	elseif n <= 10 then cfg = { holes = { { 4, 4 } }, ice = 2, curses = 1, allow_empowered = true }
	elseif n <= 12 then cfg = { stones = { { 3, 3, 2 }, { 5, 5, 2 } }, ice = 2, curses = 1, empowered = 2, allow_empowered = true, freeze_chance = 0.30 }
	elseif n <= 14 then cfg = { stones = { { 2, 4, 2 }, { 6, 4, 2 } }, empowered = 2, allow_empowered = true }
	elseif n <= 16 then cfg = { holes = { { 3, 4 }, { 5, 4 } }, stones = { { 4, 2, 1 }, { 4, 6, 1 } }, allow_empowered = true }
	elseif n <= 18 then cfg = { holes = { { 4, 4 } }, stones = { { 2, 2, 2 }, { 2, 6, 2 }, { 6, 2, 2 }, { 6, 6, 2 } }, empowered = 2, allow_empowered = true }
	elseif n <= 20 then cfg = { holes = { { 4, 4 } }, curses = 2, allow_empowered = true, curse_chance = 0.25 }
	elseif n <= 22 then cfg = { ice = 3, curses = 1, empowered = 2, allow_empowered = true, freeze_chance = 0.30 }
	elseif n <= 24 then cfg = { holes = { { 4, 3 }, { 4, 5 } }, stones = { { 2, 4, 2 }, { 6, 4, 2 } }, curses = 2, allow_empowered = true, freeze_chance = 0.25 }
	elseif n <= 27 then cfg = { holes = { { 4, 4 } }, stones = { { 2, 2, 2 }, { 6, 6, 2 } }, ice = 2, curses = 1, empowered = 2, allow_empowered = true, freeze_chance = 0.25 }
	elseif n <= 30 then cfg = { holes = { { 4, 4 } }, stones = { { 3, 3, 2 }, { 5, 5, 2 } }, ice = 2, curses = 2, empowered = 2, allow_empowered = true, freeze_chance = 0.30, curse_chance = 0.25 }
	else
		-- Regions 6-10: every region has its own board, the second half of it gets denser.
		local hard = (n - 1) % 6 >= 3
		local zone = math.floor((n - 1) / 6) + 1
		if zone == 6 then cfg = { ice = hard and 5 or 4, holes = hard and { { 2, 4 }, { 6, 4 } } or nil, freeze_chance = 0.35, empowered = 2 }
		elseif zone == 7 then cfg = { stones = hard and { { 3, 2, 2 }, { 3, 6, 2 }, { 5, 4, 2 } } or { { 4, 2, 2 }, { 4, 6, 2 } }, empowered = 3, curses = hard and 1 or nil }
		elseif zone == 8 then cfg = { curses = hard and 3 or 2, curse_chance = 0.30, holes = { { 4, 4 } }, empowered = 2 }
		elseif zone == 9 then cfg = { ice = 2, stones = { { 4, 4, 2 } }, empowered = 3, freeze_chance = 0.25, holes = hard and { { 1, 1 }, { 1, 7 } } or nil }
		else cfg = { holes = { { 3, 4 }, { 5, 4 } }, stones = hard and { { 4, 2, 2 }, { 4, 6, 2 } } or nil, ice = 2, curses = 2, empowered = 2, freeze_chance = 0.30, curse_chance = 0.25 } end
		cfg.allow_empowered = true
	end
	-- Chained crystals debut in the second biome (stage 7+): a 2-hit spatial puzzle.
	if n >= 7 then
		cfg.chains = (cfg.chains or 0) + ((n >= 19) and 3 or 2)
		cfg.chain_hp = n >= 19 and 3 or 2
	end
	return cfg
end

-- Fights arrive in waves on the same board; prepared specials stay.
local function make_waves(st, fracs)
	local waves, left = {}, st.hp
	for i, f in ipairs(fracs) do
		local last = i == #fracs
		local hp = last and left or math.floor(st.hp * f + 0.5)
		left = left - hp
		waves[i] = {
			hp = hp, moves = st.moves, squads = st.squads, name_key = st.name_key, face = st.face,
			boss = st.boss and last or nil,
		}
	end
	return waves
end

-- heroic: the same stage at tier n + shift, the board stays as in the normal mode of that stage or harder.
local function gen_stage(n, hand, heroic)
	local r = rng.new(n * 7919 + 17)
	local biome = math.floor((n - 1) / M.STAGES_PER_BIOME) + 1
	local in_biome = (n - 1) % M.STAGES_PER_BIOME + 1
	local boss = in_biome == M.STAGES_PER_BIOME
	local t = heroic and n + config.HEROIC.tier_shift or n
	if heroic then hand = nil end
	local top = math.min(7, 1 + math.floor((t + 2) / 5))
	local ids = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		local pool = POOLS[col]
		ids[col] = (hand and hand.squads[col]) or (boss and pool[top]) or pool[r:int(math.max(1, top - 3), top)]
	end
	local faces = BIOME_FACES[biome]
	local chest = boss and "royal" or ((in_biome % 3 == 0) and "silver" or "wood")
	if boss and n == M.STAGES_PER_BIOME and not heroic then chest = "silver" end
	local pre = heroic and 1 or ramp(n)
	-- Valley after a boss: the first stage of each region is a breather.
	if not boss and in_biome == 1 and n > 1 then pre = pre * 0.85 end
	local tune = boss and (M.BOSS_HP * (M.BOSS_TUNE[heroic and -n or n] or 1)) or (n > 6 and M.STAGE_HP or 1) * (M.STAGE_TUNE[heroic and -n or n] or 1)
	local a = M.army(t, ids, pre * tune, (heroic and 1 or math.min(1, n <= 5 and 0.3 + n * 0.12 or 0.8 + n * 0.02)) * (boss and M.BOSS_ATK or 1), hand and hand.moves)
	local gold = stage_gold(n)
	local st = {
		name_key = boss and BOSS_KEYS[biome] or ENEMY_KEYS[r:int(5, 12)],
		face = boss and faces[3] or faces[r:int(1, 2)],
		hp = a.hp,
		moves = a.moves,
		squads = a.squads,
		lvl = a.lvl,
		diff = t <= 6 and 1 or (t < 14 and 2 or 3),
		chest = chest,
		gold = heroic and math.floor(gold * config.HEROIC.gold_mult + 0.5) or gold,
		boss = boss,
		boss_mod = boss and M.BOSS_MODS[n] or nil,
		boss_mod_level = (heroic or n > 30) and 2 or 1,
		board_cfg = stage_board_cfg(heroic and math.min(60, n + 12) or n),
		heroic = heroic or nil,
	}
	if hand then
		for k, v in pairs(hand) do
			if k ~= "squads" then st[k] = v end
		end
	end
	if boss then
		st.waves = make_waves(st, (n % 12 == 0 or n >= 30) and { 0.30, 0.33, 0.37 } or { 0.45, 0.55 })
	elseif n >= 4 or heroic then
		st.waves = make_waves(st, { 0.5, 0.5 })
	end
	return st
end

function M.build()
	M.STAGES, M.HEROIC = {}, {}
	for n = 1, M.STAGES_PER_BIOME * #M.BIOMES do
		for mode, list in pairs({ normal = M.STAGES, heroic = M.HEROIC }) do
			local st = gen_stage(n, HAND[n], mode == "heroic")
			st.id = n
			st.zone = math.floor((n - 1) / M.STAGES_PER_BIOME) + 1
			list[n] = st
		end
	end
	M.COUNT = #M.STAGES
end
M.build()

function M.get_stage(id, heroic)
	local list = heroic and M.HEROIC or M.STAGES
	return list[math.max(1, math.min(M.COUNT, id or 1))]
end

function M.biome(stage_id)
	local st = M.get_stage(stage_id)
	return M.BIOMES[st.zone] or M.BIOMES[1]
end

-- 1..3 stars from remaining HP ratio (only for wins).
function M.stars_for(hp, max_hp)
	local ratio = (hp or 0) / math.max(1, max_hp or 1)
	local stars = 1
	for i = 2, 3 do
		if ratio >= config.STAR_HP[i] then stars = i end
	end
	return stars
end

local PVP_NAMES = {
	"ShadowFang", "Valkor", "GrimHelm", "AshBorn", "Kragor", "NightVeil", "IronCrow", "Morwen",
	"DreadSpark", "Zarek", "Brannoc", "Ysolde", "Kaelthar", "Vexis", "Thorn", "Mirelle",
	"Oskar_77", "RuneLord", "Gemsmith", "Hexa", "Darkwind", "Pyrra", "Stormjaw", "Lunaria",
}
local PVP_FACES = { "face_orc", "face_skeleton", "face_necromancer", "face_goblin", "face_dragon" }

local POOL_TOP = 7
local ARENAS = { "arena_bg", "arena_bg_void", "arena_bg_lava" }

-- Arena rival: a computer-led army close to the player's own strength. Leagues make it stronger, a
-- losing streak lowers prestige and the rivals with it.
function M.pvp_opponent(prestige, seed, power)
	local r = rng.new(seed or 1337)
	prestige = prestige or 0
	local league = config.league_index(prestige)
	local t = power and M.tier_for(power) or (2 + prestige / 60)
	local ladder = math.floor(prestige / 75)
	local diff = ladder >= 4 and 3 or (ladder >= 2 and 2 or 1)
	local roll = r:float()
	local chest = roll < 0.08 and "royal" or (roll < 0.36 and "silver" or "wood")
	local top = math.max(2, math.min(POOL_TOP, 2 + math.floor(ladder / 2)))
	local ids = {}
	for _, col in ipairs(config.ATTACK_COLORS) do ids[col] = POOLS[col][r:int(1, top)] end
	local a = M.army(t, ids, (M.ARENA_HP + league * M.ARENA_STEP) * (0.94 + r:float() * 0.12), M.ARENA_ATK + league * M.ARENA_STEP)
	return {
		is_pvp = true,
		name = r:pick(PVP_NAMES),
		face = r:pick(PVP_FACES),
		prestige = math.max(0, prestige + r:int(-20, 25)),
		hp = a.hp,
		moves = a.moves,
		squads = a.squads,
		diff = diff,
		chest = chest,
		gold = 45 + math.min(20, ladder) * 4,
		arena = ARENAS[(ladder % #ARENAS) + 1],
		board_cfg = { empowered = 2, allow_empowered = true, holes = ladder >= 2 and { { 4, 4 } } or nil },
	}
end
M.ARENA_HP, M.ARENA_ATK, M.ARENA_STEP = 0.78, 0.84, 0.03

-- Daily Trial: one boss of an already reached region per calendar day, a bit tougher than an arena rival.
function M.trial_boss(day, max_unlocked, power)
	local r = rng.new((day or 1) * 4721 + 3)
	local reached = math.max(1, math.min(#M.BIOMES, math.ceil((max_unlocked or 1) / M.STAGES_PER_BIOME)))
	local biome_i = (day or 1) % reached + 1
	local boss = M.get_stage(biome_i * M.STAGES_PER_BIOME)
	local ids = {}
	for _, col in ipairs(config.ATTACK_COLORS) do ids[col] = boss.squads[col].id end
	local a = M.army(power and M.tier_for(power) or max_unlocked or 1, ids, M.TRIAL_HP * (1 + r:float() * 0.1), M.TRIAL_ATK)
	return {
		is_trial = true,
		biome = biome_i,
		name_key = boss.name_key,
		face = boss.face,
		hp = a.hp,
		moves = a.moves,
		squads = a.squads,
		diff = math.max(2, boss.diff),
		gold = 100 + math.min(60, max_unlocked or 1) * 5,
		diamonds = 8,
		chest = "silver",
		arena = M.BIOMES[biome_i].arena,
		board_cfg = boss.board_cfg,
		boss_mod = boss.boss_mod,
		boss_mod_level = boss.boss_mod_level,
	}
end
M.TRIAL_HP, M.TRIAL_ATK = 1.05, 0.95

-- Gauntlet: a 5-step run with carried HP, rivals follow the player's strength.
function M.gauntlet_enemy(step, power, seed)
	step = math.max(1, math.min(config.SURVIVAL.battles, step or 1))
	local r = rng.new(seed or (step * 913 + 5))
	local boss = step == config.SURVIVAL.battles
	local tier = math.max(1, math.min(POOL_TOP, 2 + step))
	local ids = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		ids[col] = boss and POOLS[col][POOL_TOP] or POOLS[col][r:int(math.max(1, tier - 2), tier)]
	end
	local t = power and M.tier_for(power) or (2 + step * 4)
	local hp_k = (M.GAUNTLET_HP + step * 0.07) * (boss and 1.15 or 1) * (0.95 + r:float() * 0.1)
	local a = M.army(t, ids, hp_k, M.GAUNTLET_ATK + step * 0.04)
	return {
		is_survival = true,
		step = step,
		name_key = boss and "ENEMY_OVERLORD" or ENEMY_KEYS[math.min(#ENEMY_KEYS, 3 + step)],
		face = boss and "face_dragon" or r:pick(PVP_FACES),
		hp = a.hp,
		moves = a.moves,
		squads = a.squads,
		diff = math.min(3, 1 + math.floor(step / 2)),
		gold = 55 + step * 22,
		arena = ARENAS[((step - 1) % #ARENAS) + 1],
		board_cfg = stage_board_cfg(math.min(24, 2 + step * 4)),
		boss = boss,
		boss_mod = boss and "ash_bombs" or nil,
	}
end
M.GAUNTLET_HP, M.GAUNTLET_ATK = 0.78, 0.62 -- tools/lua/gauntlet.lua: the bot completes about 7 runs of 10

-- Abyss: endless ladder. Floors do not adapt to the player: every floor is a fixed wall to grow over.
function M.abyss_enemy(floor)
	floor = math.max(1, floor or 1)
	local r = rng.new(floor * 3301 + 7)
	local t = config.ABYSS.start_tier + floor * config.ABYSS.tier_step
	local boss = floor % 10 == 0
	local ids = {}
	for _, col in ipairs(config.ATTACK_COLORS) do ids[col] = POOLS[col][boss and POOL_TOP or r:int(2, POOL_TOP)] end
	local a = M.army(t, ids, boss and 1.2 or 1, 1)
	local mods = { "frost_aura", "ash_bombs", "void_chains", "stone_wall", "overlord_chaos" }
	return {
		is_abyss = true,
		floor = floor,
		name_key = boss and BOSS_KEYS[(floor / 10 - 1) % #BOSS_KEYS + 1] or ENEMY_KEYS[r:int(5, 12)],
		face = r:pick(PVP_FACES),
		hp = a.hp,
		moves = a.moves,
		squads = a.squads,
		diff = 3,
		arena = ARENAS[floor % #ARENAS + 1],
		board_cfg = stage_board_cfg(12 + (floor * 5) % 40),
		boss = boss,
		boss_mod = boss and mods[(floor / 10 - 1) % #mods + 1] or nil,
		boss_mod_level = floor > 20 and 2 or 1,
	}
end

-- One-time reward of an abyss floor.
function M.abyss_reward(floor)
	local rw = { gold = 100 + math.min(60, floor) * 5 }
	if floor % 10 == 0 then rw.diamonds, rw.chest = 25, "royal"
	elseif floor % 5 == 0 then rw.diamonds, rw.chest = 10, "silver"
	else rw.chest = "wood" end
	return rw
end

return M
