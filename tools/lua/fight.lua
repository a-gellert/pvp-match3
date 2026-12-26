-- One fight played by the bot (ai.pick_move) through the same battle.lua the game uses.
local battle = require "main.modules.battle"
local ai = require "main.modules.ai"
local M = { max_turns = 40 }

function M.play(opts, skill)
	local s = battle.new(opts)
	while s.status == "play" and s.turn_num <= M.max_turns do
		if s.turn == "player" then
			if s.ult.charge >= s.ult.max then battle.use_ult(s) end
			if s.status == "play" then
				local m = ai.pick_move(s.board, s.player, skill or 2, s.rng)
				if not (m and battle.player_tap(s, m.r, m.c)) then require("main.modules.board").shuffle(s.board) end
			end
		else
			battle.step_enemy(s)
		end
		s.events = {}
	end
	return s, s.status == "win"
end

-- battle.new options from an enemy description (campaign stage, arena rival, ...)
function M.enemy(e, extra)
	local o = {
		enemy_hp = e.hp, enemy_moves = e.moves, enemy_diff = e.diff, enemy_squads = e.squads, waves = e.waves,
		board_cfg = e.board_cfg, boss_mod = e.boss_mod, boss_mod_level = e.boss_mod_level,
		enemy_boss = e.boss, enemy_elite = e.diff >= 2,
	}
	for k, v in pairs(extra or {}) do o[k] = v end
	return o
end

return M
