-- Builds battle.new options for every mode and the result options for progress.apply_battle_result.
-- Pure Lua, shared by the game (game.gui_script) and the simulations (tools/lua).
-- A fight description: { mode, stage_id, heroic, floor, step, opp } where opp is the enemy army.
local config = require "main.modules.config"
local campaign = require "main.modules.campaign"
local progress = require "main.modules.progress"

local M = {}

function M.campaign(stage_id, heroic)
	local e = campaign.get_stage(stage_id, heroic)
	local weak = progress.weaken(e.id, heroic)
	if weak > 0 then
		local k, copy = 1 - weak, {}
		for key, v in pairs(e) do copy[key] = v end
		copy.hp = math.floor(e.hp * k + 0.5)
		if e.waves then
			copy.waves = {}
			for i, w in ipairs(e.waves) do
				local cw = {}
				for key, v in pairs(w) do cw[key] = v end
				cw.hp = math.floor(w.hp * k + 0.5)
				copy.waves[i] = cw
			end
		end
		e = copy
	end
	return { mode = "campaign", stage_id = e.id, heroic = heroic or nil, weak = weak > 0 and weak or nil, opp = e }
end
function M.pvp(seed, opp)
	return { mode = "pvp", opp = opp or campaign.pvp_opponent(progress.data.prestige, seed, progress.player_power()) }
end
function M.trial() return { mode = "trial", opp = progress.trial_boss() } end
function M.survival(seed)
	local step = progress.survival_step()
	return { mode = "survival", step = step, opp = campaign.gauntlet_enemy(step, progress.player_power(), seed) }
end
function M.abyss(floor)
	floor = floor or progress.data.abyss + 1
	return { mode = "abyss", floor = floor, opp = campaign.abyss_enemy(floor) }
end

function M.battle_opts(f, seed)
	local d, e = progress.data, f.opp
	local o = {
		mode = f.mode,
		stage_id = f.stage_id or 0,
		heroic = f.heroic,
		seed = seed,
		player_hp = progress.hero_hp(),
		player_moves = d.max_moves,
		heal_power = progress.heal_power(),
		shield_power = progress.shield_power(),
		player_squads = progress.player_slots_for_battle(),
		boosters = d.boosters,
		mods = progress.battle_mods(),
		enemy_name = e.name,
		enemy_name_key = e.name_key,
		enemy_face = e.face,
		enemy_hp = e.hp,
		enemy_moves = e.moves,
		enemy_diff = e.diff,
		enemy_boss = e.boss or f.mode == "trial",
		enemy_elite = e.diff >= 2,
		enemy_squads = e.squads,
		waves = e.waves,
		board_cfg = e.board_cfg,
		boss_mod = e.boss_mod,
		boss_mod_level = e.boss_mod_level,
		arena = e.arena,
	}
	if f.mode == "campaign" then
		o.arena = campaign.biome(f.stage_id).arena
		o.tint = campaign.biome(f.stage_id).tint
		o.tutorial = e.tutorial and not d.onboarding_done
	elseif f.mode == "pvp" then
		o.tint = config.LEAGUES[config.league_index(d.prestige)].color
	elseif f.mode == "trial" then
		o.tint = campaign.BIOMES[e.biome].tint
	elseif f.mode == "abyss" then
		o.tint = "#b59aff"
		o.floor = f.floor
	else
		-- the run may outlive an upgrade: max HP is today's, the carried HP stays
		o.player_hp_now = d.survival.hp
		o.relics = d.survival.relics
		o.survival_step = f.step
		o.survival_total = config.SURVIVAL.battles
	end
	return o
end

-- s: finished battle session
function M.result(f, s, won)
	local e = f.opp
	local o = {
		won = won,
		stats = s.stats,
		hp_ratio = s.player.hp / math.max(1, s.player.max_hp),
		gold = e.gold,
		chest = e.chest,
		diamonds = e.diamonds,
		is_pvp = f.mode == "pvp" or nil,
		is_trial = f.mode == "trial" or nil,
		is_survival = f.mode == "survival" or nil,
		is_abyss = f.mode == "abyss" or nil,
		stage_id = f.stage_id,
		heroic = f.heroic,
		floor = f.floor,
	}
	if f.mode == "abyss" then
		local rw = campaign.abyss_reward(f.floor)
		o.gold, o.chest, o.diamonds = rw.gold, rw.chest, rw.diamonds
	elseif f.mode == "survival" then
		local final = f.step >= config.SURVIVAL.battles
		o.gold = e.gold + (final and config.SURVIVAL.gold or 0)
		o.diamonds = final and config.SURVIVAL.diamonds or nil
		o.chest = final and config.SURVIVAL.chest or nil
	end
	return o
end

return M
