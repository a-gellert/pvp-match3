-- Campaign (30 stages in 5 biomes, bosses, stars) and PvP bot matchmaking (pure Lua).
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
}

-- Hand-made onboarding stages (biome 1). HP / moves / levels come from the scaling model below
-- unless set explicitly.
local HAND = {
	{ name_key = "ENEMY_SCOUT", face = "face_goblin", hp = 105, moves = 1, tutorial = true,
	  squads = { red = "red_spearmen", yellow = "yellow_falconer", purple = "purple_imps" },
	  board_cfg = { force_cluster = { color = "red", cells = { { 3, 3 }, { 3, 4 }, { 3, 5 }, { 4, 3 }, { 4, 4 } } } } },
	{ name_key = "ENEMY_RAIDER", face = "face_goblin", hp = 125, moves = 1,
	  squads = { red = "red_wolves", yellow = "yellow_crossbow", purple = "purple_necro" } },
	{ name_key = "ENEMY_SHAMAN", face = "face_goblin", moves = 2,
	  squads = { red = "red_pyromancer", yellow = "yellow_archers", purple = "purple_cultists" } },
	{ name_key = "ENEMY_WARCHIEF", face = "face_orc",
	  squads = { red = "red_berserk", yellow = "yellow_assassins", purple = "purple_imps" } },
	{ name_key = "ENEMY_BONE", face = "face_skeleton",
	  squads = { red = "red_spearmen", yellow = "yellow_crossbow", purple = "purple_banshee" } },
	{ name_key = "ENEMY_HUNTER", face = "face_orc",
	  squads = { red = "red_wolves", yellow = "yellow_assassins", purple = "purple_cultists" } },
}

local ENEMY_KEYS = {
	"ENEMY_SCOUT", "ENEMY_RAIDER", "ENEMY_SHAMAN", "ENEMY_WARCHIEF", "ENEMY_BONE", "ENEMY_HUNTER",
	"ENEMY_WARLOCK", "ENEMY_LICH", "ENEMY_KNIGHT", "ENEMY_DARK", "ENEMY_DRAKE", "ENEMY_OVERLORD",
}
local BOSS_KEYS = { "ENEMY_HUNTER", "ENEMY_LICH", "ENEMY_DRAKE", "ENEMY_DARK", "ENEMY_OVERLORD" }
M.BOSS_MODS = {
	[6]  = "stone_wall",
	[12] = "frost_aura",
	[18] = "ash_bombs",
	[24] = "void_chains",
	[30] = "overlord_chaos",
}

-- Expected player build when first reaching stage n (avg card level, moves, commander HP).
-- Enemies are scaled against it; the simulation calibrates HP_K / BOSS_K.
function M.expected_build(n)
	local lvl = 1 + math.floor((n - 1) / 4)
	local moves = math.min(config.MAX_MOVES, config.START_MOVES + math.floor((n - 1) / 5))
	local cmd = 1 + 3 * (lvl - 1) + math.floor(n / 2)
	return lvl, moves, config.commander_hp(cmd, moves, 0)
end

M.HP_K = 0.66
M.BOSS_K = 1.20
-- Per-boss tuning from the headless sim: keeps every boss in the 35-65% band.
M.BOSS_TUNE = { [6] = 2.15, [12] = 1.25, [18] = 1.00, [24] = 1.95, [30] = 1.95 }
-- Gentle onboarding ramp: early enemies get less HP
local function hp_ramp(n)
	if n <= 6 then return 0.62 + n * 0.02 end
	if n <= 12 then return 0.9 end
	return 1
end

-- Early campaign pays noticeably better so the first upgrades land every 2 battles.
local function stage_gold(n)
	if n <= 6 then return 75 + n * 18 end
	return 40 + n * 12
end

-- Rarer squads hit much harder (legendary ~2x a common). Pick the level that gives roughly the
-- power of a reference common/rare squad at `lvl`, so variety does not spike difficulty.
local POWER_REF = { red = 7, yellow = 12, purple = 18 }
-- Traits and stronger skills of rare squads are worth extra power
local RARITY_K = { common = 1, rare = 1.08, epic = 1.25, legendary = 1.35 }
function M.level_for_power(id, col, lvl)
	local info = squads_db.get(id)
	local target = POWER_REF[col] * (1 + 0.22 * (lvl - 1))
	local eff = info.base_atk * (RARITY_K[info.rarity] or 1)
	return math.max(1, math.min(10, math.floor(1 + (target / eff - 1) / 0.22 + 0.5)))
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
	else cfg = { holes = { { 4, 4 } }, stones = { { 3, 3, 2 }, { 5, 5, 2 } }, ice = 2, curses = 2, empowered = 2, allow_empowered = true, freeze_chance = 0.30, curse_chance = 0.25 }
	end
	-- Chained crystals debut in the second biome (stage 7+): a 2-hit spatial puzzle.
	if n >= 7 then
		cfg.chains = (cfg.chains or 0) + ((n >= 19) and 3 or 2)
		cfg.chain_hp = n >= 19 and 3 or 2
	end
	return cfg
end

local function gen_stage(n, hand)
	local r = rng.new(n * 7919 + 17)
	local biome = math.floor((n - 1) / M.STAGES_PER_BIOME) + 1
	local in_biome = (n - 1) % M.STAGES_PER_BIOME + 1
	local boss = in_biome == M.STAGES_PER_BIOME
	local lvl, moves, hp = M.expected_build(n)
	local tier = math.min(7, 1 + math.floor((n + 2) / 5))
	local squads = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		local pool = POOLS[col]
		local pick = (hand and hand.squads[col]) or (boss and pool[tier]) or pool[r:int(math.max(1, tier - 2), tier)]
		squads[col] = { id = pick, lvl = M.level_for_power(pick, col, lvl + (boss and 1 or 0)) }
	end
	local faces = BIOME_FACES[biome]
	local chest = boss and "royal" or ((in_biome % 3 == 0) and "silver" or "wood")
	if boss and n == M.STAGES_PER_BIOME then chest = "silver" end
	local pre = hp_ramp(n)
	-- Valley after a boss: the first stage of each biome is a breather (-15% enemy HP).
	if not boss and in_biome == 1 and n > 1 then pre = pre * 0.85 end
	-- Extra moves per turn are a big power spike: scale late enemy HP with them.
	local move_k = 1 + 0.06 * math.max(0, moves - 5)
	local st = {
		name_key = boss and BOSS_KEYS[biome] or ENEMY_KEYS[r:int(5, 12)],
		face = boss and faces[3] or faces[r:int(1, 2)],
		hp = math.floor(hp * M.HP_K * pre * move_k * (boss and M.BOSS_K or 1) * ((boss and M.BOSS_TUNE[n]) or 1) + 0.5),
		moves = math.max(1, math.min(6, moves)),		diff = n <= 6 and 1 or (n < 14 and 2 or 3),
		chest = chest,
		gold = stage_gold(n),
		squads = squads,
		boss = boss,
		boss_mod = boss and M.BOSS_MODS[n] or nil,
		waves = nil,
		board_cfg = stage_board_cfg(n),
	}
	if hand then
		for k, v in pairs(hand) do
			if k ~= "squads" then st[k] = v end
		end
	end
	-- Key bosses arrive in 2-3 waves; the board is NOT reset between them.
	if boss then
		local wc = (n == 24 or n == 30) and 3 or ((n == 6 or n == 12 or n == 18) and 2 or 0)
		if wc > 0 then
			local total = math.floor(st.hp * (wc == 3 and 2.00 or 1.55) + 0.5)
			local fracs = wc == 3 and { 0.32, 0.33, 0.35 } or { 0.45, 0.55 }
			local waves = {}
			for i = 1, wc do
				waves[i] = {
					hp = math.floor(total * fracs[i] + 0.5),
					moves = math.max(1, st.moves - (wc - i)) + (i == wc and 1 or 0),
					squads = st.squads,
					name_key = st.name_key,
					face = st.face,
					boss = i == wc,
				}
			end
			st.hp = total
			st.waves = waves
		end
	elseif n >= 4 then
		-- From stage 4 every fight has reinforcements: two waves, same board, specials carried.
		local total = math.floor(st.hp * 1.12 + 0.5)
		local first = math.floor(total * 0.55 + 0.5)
		st.hp = total
		st.waves = {
			{ hp = first, moves = st.moves, squads = st.squads, name_key = st.name_key, face = st.face },
			{ hp = total - first, moves = st.moves, squads = st.squads, name_key = st.name_key, face = st.face },
		}
	end
	return st
end

function M.build()
	M.STAGES = {}
	for n = 1, M.STAGES_PER_BIOME * #M.BIOMES do
		local st = gen_stage(n, HAND[n])
		st.id = n
		st.zone = math.floor((n - 1) / M.STAGES_PER_BIOME) + 1
		M.STAGES[n] = st
	end
	M.COUNT = #M.STAGES
end
M.build()

function M.get_stage(id)
	return M.STAGES[math.max(1, math.min(#M.STAGES, id or 1))]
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

function M.pvp_opponent(prestige, seed, player_power)
	local r = rng.new(seed or 1337)
	prestige = prestige or 0
	local tier = math.floor(prestige / 75)
	-- Prestige maps to an "equivalent campaign stage"; then blend toward the player's own build
	-- so the bot is a fair mirror (losing streaks lower prestige -> easier bots).
	local eq = math.max(2, math.min(M.COUNT, 2 + math.floor(prestige / 60)))
	local lvl, moves, hp = M.expected_build(eq)
	hp = hp * M.HP_K
	if player_power then
		hp = (hp + player_power.hp) / 2
		moves = (moves + player_power.moves) / 2
		lvl = (lvl + player_power.avg_lvl) / 2
	end
	hp = math.floor(hp * (0.82 + r:float() * 0.16) + 0.5)
	moves = math.max(1, math.min(6, math.floor(moves + 0.5)))
	lvl = math.max(1, math.min(9, math.floor(lvl + 0.5)))
	local diff = tier >= 4 and 3 or (tier >= 2 and 2 or 1)
	local roll = r:float()
	local chest = roll < 0.10 and "royal" or (roll < 0.42 and "silver" or "wood")
	local pool_top = math.max(2, math.min(7, 2 + math.floor(tier / 2)))
	local sq = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		local id = POOLS[col][r:int(1, pool_top)]
		sq[col] = { id = id, lvl = M.level_for_power(id, col, lvl) }
	end
	local arena_list = { "arena_bg", "arena_bg_void", "arena_bg_lava" }
	return {
		is_pvp = true,
		name = r:pick(PVP_NAMES),
		face = r:pick(PVP_FACES),
		prestige = math.max(0, prestige + r:int(-20, 25)),
		hp = hp,
		moves = moves,
		diff = diff,
		chest = chest,
		gold = 45 + tier * 18,
		squads = sq,
		arena = arena_list[(tier % #arena_list) + 1],
		board_cfg = { empowered = 2, allow_empowered = true, holes = tier >= 2 and { { 4, 4 } } or nil },
	}
end

-- Daily Trial: one boss of an already reached biome per calendar day, rotating by day id.
-- Its strength blends the campaign curve with the player's build (like PvP bots), a bit
-- tougher than a PvP bot, so it stays a fair "boss of the day" at any progress level.
function M.trial_boss(day, max_unlocked, player_power)
	local r = rng.new((day or 1) * 4721 + 3)
	local reached = math.max(1, math.min(#M.BIOMES, math.ceil((max_unlocked or 1) / M.STAGES_PER_BIOME)))
	local biome_i = (day or 1) % reached + 1
	local boss = M.get_stage(biome_i * M.STAGES_PER_BIOME)
	local eq = math.max(3, math.min(M.COUNT, max_unlocked or 1))
	local lvl, moves, hp = M.expected_build(eq)
	hp = hp * M.HP_K
	if player_power then
		hp = (hp + player_power.hp) / 2
		moves = (moves + player_power.moves) / 2
		lvl = (lvl + player_power.avg_lvl) / 2
	end
	hp = math.floor(hp * (1.0 + r:float() * 0.1) + 0.5)
	moves = math.max(1, math.min(6, math.floor(moves + 0.5)))
	lvl = math.max(1, math.min(9, math.floor(lvl + 0.5)))
	local sq = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		local id = boss.squads[col].id
		sq[col] = { id = id, lvl = M.level_for_power(id, col, lvl) }
	end
	return {
		is_trial = true,
		biome = biome_i,
		name_key = boss.name_key,
		face = boss.face,
		hp = hp,
		moves = moves,
		diff = math.max(2, boss.diff),
		gold = 80 + eq * 14,
		diamonds = 10,
		chest = "silver",
		squads = sq,
		arena = M.BIOMES[biome_i].arena,
		board_cfg = boss.board_cfg,
		boss_mod = boss.boss_mod,
	}
end

-- Endless Gauntlet: a 5-step run. Enemies scale with the step and blend with the player's build.
function M.gauntlet_enemy(step, player_power, seed)
	step = math.max(1, math.min(config.SURVIVAL.battles, step or 1))
	local r = rng.new(seed or (step * 913 + 5))
	local eq = math.min(M.COUNT, 2 + step * 4)
	local lvl, moves, hp = M.expected_build(eq)
	hp = hp * M.HP_K
	if player_power then
		hp = (hp + player_power.hp) / 2
		moves = (moves + player_power.moves) / 2
		lvl = (lvl + player_power.avg_lvl) / 2
	end
	local boss = step == config.SURVIVAL.battles
	local scale = 0.82 + step * 0.11
	hp = math.floor(hp * scale * (boss and 1.18 or 1) * (0.92 + r:float() * 0.16) + 0.5)
	moves = math.max(1, math.min(6, math.floor(moves + 0.5)))
	lvl = math.max(1, math.min(9, math.floor(lvl + 0.5)))
	local tier = math.max(1, math.min(7, 2 + step))
	local sq = {}
	for _, col in ipairs(config.ATTACK_COLORS) do
		local pool = POOLS[col]
		local id = boss and pool[7] or pool[r:int(math.max(1, tier - 2), math.min(7, tier))]
		sq[col] = { id = id, lvl = M.level_for_power(id, col, lvl + (boss and 1 or 0)) }
	end
	local arenas = { "arena_bg", "arena_bg_void", "arena_bg_lava" }
	return {
		is_survival = true,
		step = step,
		name_key = boss and "ENEMY_OVERLORD" or ENEMY_KEYS[math.min(#ENEMY_KEYS, 3 + step)],
		face = boss and "face_dragon" or r:pick(PVP_FACES),
		hp = hp,
		moves = moves,
		diff = math.min(3, 1 + math.floor(step / 2)),
		gold = 55 + step * 22,
		squads = sq,
		arena = arenas[((step - 1) % #arenas) + 1],
		board_cfg = stage_board_cfg(eq),
		boss = boss,
		boss_mod = boss and "ash_bombs" or nil,
	}
end

return M
