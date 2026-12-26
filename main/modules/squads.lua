-- Squad card catalog (21 squads across 4 rarities, 3 hero classes), Clash Royale scaling,
-- color-charged Hero Skills, and assembled-squad Class Synergy bonuses (pure Lua).
local config = require "main.modules.config"

local M = {}

M.CLASSES = { "warrior", "ranger", "mage" }

M.CLASS_ICON = {
	warrior = "icon_shield",
	ranger  = "proj_arrow",
	mage    = "proj_spell",
}

M.SKILL_COST_BY_RARITY = {
	common    = 7,
	rare      = 8,
	epic      = 8,
	legendary = 9,
}

M.LIST = {
	-- RED (Damage tier 1 — 7 squads)
	{
		id = "red_militia",
		color = "red",
		class = "warrior",
		rarity = "common",
		units = 4,
		base_atk = 6,
		sprite = "squad_red_militia",
		style = "melee",
		fx = "fx_slash",
		trait = "none",
		runes = { "red", "red" },
		skill_cost = 7,
		skill = { id = "shield_bash", mult = 1.55, effect = "shield", val = 6, fx = "fx_slash" },
		starter = true,
	},
	{
		id = "red_spearmen",
		color = "red",
		class = "warrior",
		rarity = "common",
		units = 3,
		base_atk = 7,
		sprite = "squad_red_spearmen",
		style = "melee",
		fx = "fx_slash",
		trait = "pierce",
		runes = { "red", "blue" },
		skill_cost = 7,
		skill = { id = "phalanx", mult = 1.65, effect = "pierce_shield", val = 6, pierce = 1.0, fx = "fx_slash" },
	},
	{
		id = "red_wolves",
		color = "red",
		class = "ranger",
		rarity = "rare",
		units = 3,
		base_atk = 8,
		sprite = "squad_red_wolves",
		style = "melee",
		fx = "fx_slash",
		trait = "crit",
		runes = { "red", "red" },
		skill_cost = 8,
		skill = { id = "pack_frenzy", mult = 1.60, effect = "burn", val = 6, dur = 2, fx = "fx_slash" },
	},
	{
		id = "red_pyromancer",
		color = "red",
		class = "mage",
		rarity = "rare",
		units = 2,
		base_atk = 9,
		sprite = "squad_red_pyromancer",
		style = "magic",
		fx = "proj_fire",
		trait = "none",
		runes = { "red", "yellow" },
		skill_cost = 8,
		skill = { id = "molten_bomb", mult = 1.75, effect = "burn", val = 8, dur = 2, fx = "proj_fire" },
	},
	{
		id = "red_berserk",
		color = "red",
		class = "warrior",
		rarity = "epic",
		units = 4,
		base_atk = 10,
		sprite = "squad_red_berserk",
		style = "melee",
		fx = "fx_slash",
		trait = "fury",
		runes = { "red", "green" },
		skill_cost = 8,
		skill = { id = "whirlwind", mult = 1.85, effect = "fury_heal", val = 0.25, fx = "fx_slash" },
	},
	{
		id = "red_drake",
		color = "red",
		class = "mage",
		rarity = "legendary",
		units = 1,
		base_atk = 13,
		sprite = "squad_red_drake",
		style = "magic",
		fx = "proj_fire",
		trait = "crit",
		runes = { "red", "purple" },
		skill_cost = 9,
		skill = { id = "inferno", mult = 2.25, effect = "burn", val = 11, dur = 2, fx = "proj_fire" },
	},

	-- YELLOW (Damage tier 2 — 7 squads)
	{
		id = "yellow_archers",
		color = "yellow",
		class = "ranger",
		rarity = "common",
		units = 4,
		base_atk = 11,
		sprite = "squad_yellow_archers",
		style = "ranged",
		fx = "proj_arrow",
		trait = "none",
		runes = { "yellow", "yellow" },
		skill_cost = 7,
		skill = { id = "arrow_hail", mult = 1.65, effect = "pierce", pierce = 0.4, fx = "proj_arrow" },
		starter = true,
	},
	{
		id = "yellow_falconer",
		color = "yellow",
		class = "ranger",
		rarity = "common",
		units = 3,
		base_atk = 11,
		sprite = "squad_yellow_falconer",
		style = "ranged",
		fx = "proj_arrow",
		trait = "none",
		runes = { "yellow", "green" },
		skill_cost = 7,
		skill = { id = "falcon_hunt", mult = 1.55, effect = "heal", val = 8, fx = "proj_arrow" },
	},
	{
		id = "yellow_crossbow",
		color = "yellow",
		class = "ranger",
		rarity = "rare",
		units = 3,
		base_atk = 13,
		sprite = "squad_yellow_crossbow",
		style = "ranged",
		fx = "proj_bolt",
		trait = "pierce",
		runes = { "yellow", "red" },
		skill_cost = 8,
		skill = { id = "snipe", mult = 1.85, effect = "pierce", pierce = 1.0, fx = "proj_bolt" },
	},
	{
		id = "yellow_assassins",
		color = "yellow",
		class = "ranger",
		rarity = "rare",
		units = 2,
		base_atk = 13,
		sprite = "squad_yellow_assassins",
		style = "ranged",
		fx = "proj_venom",
		trait = "crit",
		runes = { "yellow", "green" },
		skill_cost = 8,
		skill = { id = "venom_darts", mult = 1.60, effect = "poison", val = 7, dur = 3, fx = "proj_venom" },
	},
	{
		id = "yellow_paladin",
		color = "yellow",
		class = "warrior",
		rarity = "epic",
		units = 2,
		base_atk = 15,
		sprite = "squad_yellow_paladin",
		style = "melee",
		fx = "fx_slash",
		trait = "bastion",
		runes = { "yellow", "blue" },
		skill_cost = 8,
		skill = { id = "judgment", mult = 1.55, effect = "shield_slam", val = 0.6, fx = "fx_slash" },
	},
	{
		id = "yellow_thunder",
		color = "yellow",
		class = "mage",
		rarity = "legendary",
		units = 1,
		base_atk = 18,
		sprite = "squad_yellow_thunder",
		style = "magic",
		fx = "proj_lightning",
		trait = "pierce",
		runes = { "yellow", "blue" },
		skill_cost = 9,
		skill = { id = "tempest", mult = 2.15, effect = "shatter", val = 0.6, fx = "proj_lightning" },
	},

	-- PURPLE (Damage tier 3 — 7 squads)
	{
		id = "purple_cultists",
		color = "purple",
		class = "mage",
		rarity = "common",
		units = 3,
		base_atk = 17,
		sprite = "squad_purple_cultists",
		style = "magic",
		fx = "proj_spell",
		trait = "none",
		runes = { "purple", "purple" },
		skill_cost = 7,
		skill = { id = "void_bolts", mult = 1.70, effect = "none", fx = "proj_spell" },
		starter = true,
	},
	{
		id = "purple_imps",
		color = "purple",
		class = "ranger",
		rarity = "common",
		units = 4,
		base_atk = 16,
		sprite = "squad_purple_imps",
		style = "melee",
		fx = "fx_slash",
		trait = "crit",
		runes = { "purple", "red" },
		skill_cost = 7,
		skill = { id = "imp_ambush", mult = 1.65, effect = "burn", val = 6, dur = 2, fx = "fx_slash" },
	},
	{
		id = "purple_necro",
		color = "purple",
		class = "mage",
		rarity = "rare",
		units = 2,
		base_atk = 19,
		sprite = "squad_purple_necro",
		style = "magic",
		fx = "proj_spell",
		trait = "drain",
		runes = { "purple", "green" },
		skill_cost = 8,
		skill = { id = "siphon", mult = 1.70, effect = "lifesteal", val = 0.45, fx = "proj_spell" },
	},
	{
		id = "purple_banshee",
		color = "purple",
		class = "mage",
		rarity = "rare",
		units = 2,
		base_atk = 18,
		sprite = "squad_purple_banshee",
		style = "magic",
		fx = "proj_spell",
		trait = "none",
		runes = { "purple", "blue" },
		skill_cost = 8,
		skill = { id = "frost_wail", mult = 1.55, effect = "freeze", val = 1, fx = "proj_spell" },
	},
	{
		id = "purple_golem",
		color = "purple",
		class = "warrior",
		rarity = "epic",
		units = 1,
		base_atk = 23,
		sprite = "squad_purple_golem",
		style = "melee",
		fx = "fx_slash",
		trait = "crush",
		runes = { "purple", "blue" },
		skill_cost = 8,
		skill = { id = "quake", mult = 1.75, effect = "crush", val = 1.5, fx = "fx_slash" },
	},
	{
		id = "purple_reaper",
		color = "purple",
		class = "ranger",
		rarity = "legendary",
		units = 1,
		base_atk = 25,
		sprite = "squad_purple_reaper",
		style = "melee",
		fx = "fx_reap",
		trait = "fury",
		runes = { "purple", "red" },
		skill_cost = 9,
		skill = { id = "execution", mult = 2.05, effect = "execute", val = 1.65, fx = "fx_reap" },
	},
	{
		id = "red_templar",
		color = "red",
		class = "warrior",
		rarity = "epic",
		units = 2,
		base_atk = 10,
		sprite = "squad_red_templar",
		style = "melee",
		fx = "fx_slash",
		trait = "bastion",
		runes = { "red", "yellow" },
		skill_cost = 8,
		skill = { id = "cleanse_smite", mult = 1.80, effect = "cleanse_burn", val = 7, dur = 2, fx = "fx_slash" },
	},
	{
		id = "yellow_valkyrie",
		color = "yellow",
		class = "warrior",
		rarity = "epic",
		units = 2,
		base_atk = 15,
		sprite = "squad_yellow_valkyrie",
		style = "melee",
		fx = "proj_lightning",
		trait = "fury",
		runes = { "yellow", "purple" },
		skill_cost = 8,
		skill = { id = "radiant_rally", mult = 1.75, effect = "rally_charge", val = 9, fx = "proj_lightning" },
	},
	{
		id = "purple_witch",
		color = "purple",
		class = "mage",
		rarity = "rare",
		units = 2,
		base_atk = 19,
		sprite = "squad_purple_witch",
		style = "magic",
		fx = "proj_spell",
		trait = "drain",
		runes = { "purple", "green" },
		skill_cost = 8,
		skill = { id = "curse_hex", mult = 1.75, effect = "hex", val = 6, dur = 3, fx = "proj_spell" },
	},
}

M.BY_ID = {}
for _, s in ipairs(M.LIST) do M.BY_ID[s.id] = s end

-- Campaign region that adds the squad to chests and daily offers. Not listed = region 1.
-- Packs and the season pass may give a squad earlier.
M.REGION = {
	yellow_crossbow = 2, purple_banshee = 2, red_berserk = 2,
	red_pyromancer = 3, purple_witch = 3, yellow_paladin = 3,
	purple_golem = 4, red_drake = 4,
	red_templar = 5,
	yellow_thunder = 6,
	yellow_valkyrie = 7,
	purple_reaper = 8,
}
function M.region(id) return M.REGION[id] or 1 end
-- Region reached with this first uncleared stage (6 stages per region, 10 regions).
function M.region_at(stage) return math.max(1, math.min(10, math.ceil((stage or 1) / 6))) end

local BELOW = { legendary = "epic", epic = "rare", rare = "common" }
-- Squads of a rarity open in this region. When there are none yet, the rarity below takes the place.
function M.pool(rarity, region)
	while true do
		local out = {}
		for _, s in ipairs(M.LIST) do
			if s.rarity == rarity and M.region(s.id) <= region then out[#out + 1] = s.id end
		end
		if #out > 0 or not BELOW[rarity] then return out, rarity end
		rarity = BELOW[rarity]
	end
end

function M.get(id)
	return M.BY_ID[id]
end

function M.by_color(color)
	local out = {}
	for _, s in ipairs(M.LIST) do
		if s.color == color then out[#out + 1] = s end
	end
	return out
end

function M.power(id, level)
	local s = M.BY_ID[id]
	if not s then return 6 end
	local lvl = math.max(1, level or 1)
	return math.floor(s.base_atk * (1 + 0.22 * (lvl - 1)) + 0.5)
end

function M.skill_power(id, level)
	local s = M.BY_ID[id]
	if not (s and s.skill) then return M.power(id, level) end
	local base = M.power(id, level)
	local lvl_bonus = 1 + 0.05 * math.max(0, (level or 1) - 1)
	return math.floor(base * s.skill.mult * lvl_bonus + 0.5)
end

-- Flat numbers of a skill or trait (burn, heal, shield) grow with the level, otherwise they stop
-- mattering once the commander has thousands of HP.
function M.flat_scale(level)
	return 1 + 0.35 * (math.max(1, level or 1) - 1)
end

-- Locale lines carry the level 1 number ("+6 shield", "burn 6x2"): show the value of this level.
local function scaled(str, base, level)
	if not (str and base) then return str end
	return (string.gsub(str, "%f[%d]" .. base .. "%f[%D]", tostring(math.floor(base * M.flat_scale(level) + 0.5)), 1))
end
local FLAT = { shield = true, pierce_shield = true, burn = true, heal = true, poison = true, cleanse_burn = true, rally_charge = true, hex = true }

function M.skill_text(id, level, str)
	local s = M.BY_ID[id]
	return scaled(str, s and s.skill and FLAT[s.skill.effect] and s.skill.val or nil, level)
end

function M.trait_text(id, level, str)
	local s = M.BY_ID[id]
	if s and s.trait == "bastion" then return scaled(str, 4, level) end
	return str
end

function M.upgrade_req(id, level)
	local s = M.BY_ID[id]
	if not s then return nil end
	return config.CARD_REQ[s.rarity][level]
end

function M.upgrade_gold(id, level)
	local s = M.BY_ID[id]
	if not s then return nil end
	return config.CARD_GOLD[s.rarity][level]
end

function M.unlock_diamonds(id)
	local s = M.BY_ID[id]
	if not s then return 50 end
	return config.UNLOCK_DIAMONDS[s.rarity]
end

function M.skill_cost(id)
	local s = M.BY_ID[id]
	if not s then return 8 end
	return s.skill_cost or M.SKILL_COST_BY_RARITY[s.rarity] or 8
end

local SYNERGIES = {
	warrior_2 = { id = "warrior_2", class = "warrior", tier = 1, count = 2, hp_mult = 1.12, shield_mult = 1.15, atk_mult = 1.00, skill_mult = 1.00, charge_bonus = 0 },
	warrior_3 = { id = "warrior_3", class = "warrior", tier = 2, count = 3, hp_mult = 1.22, shield_mult = 1.25, atk_mult = 1.05, skill_mult = 1.00, charge_bonus = 0 },
	ranger_2  = { id = "ranger_2",  class = "ranger",  tier = 1, count = 2, hp_mult = 1.00, shield_mult = 1.00, atk_mult = 1.12, skill_mult = 1.00, charge_bonus = 0 },
	ranger_3  = { id = "ranger_3",  class = "ranger",  tier = 2, count = 3, hp_mult = 1.00, shield_mult = 1.00, atk_mult = 1.22, skill_mult = 1.10, charge_bonus = 0 },
	mage_2    = { id = "mage_2",    class = "mage",    tier = 1, count = 2, hp_mult = 1.00, shield_mult = 1.00, atk_mult = 1.00, skill_mult = 1.18, charge_bonus = 1 },
	mage_3    = { id = "mage_3",    class = "mage",    tier = 2, count = 3, hp_mult = 1.00, shield_mult = 1.00, atk_mult = 1.05, skill_mult = 1.32, charge_bonus = 1 },
	triad     = { id = "triad",     class = "triad",   tier = 1, count = 3, hp_mult = 1.08, shield_mult = 1.08, atk_mult = 1.08, skill_mult = 1.08, charge_bonus = 0 },
}

-- Compute active Class Synergy bonus from an equipped 3-slot squad table ({ red = id|{id=...}, ... }).
function M.synergy(slots)
	local counts = { warrior = 0, ranger = 0, mage = 0 }
	if slots then
		for _, col in ipairs(config.ATTACK_COLORS) do
			local v = slots[col]
			local id = type(v) == "table" and v.id or v
			local sq = id and M.BY_ID[id]
			if sq and sq.class and counts[sq.class] ~= nil then
				counts[sq.class] = counts[sq.class] + 1
			end
		end
	end
	for _, cls in ipairs(M.CLASSES) do
		if counts[cls] >= 3 then return SYNERGIES[cls .. "_3"] end
	end
	for _, cls in ipairs(M.CLASSES) do
		if counts[cls] == 2 then return SYNERGIES[cls .. "_2"] end
	end
	return SYNERGIES.triad
end

return M
