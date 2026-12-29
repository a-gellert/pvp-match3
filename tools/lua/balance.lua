-- Win rate of the reference player (campaign.CURVE) on every stage.
--   luajit tools/lua/balance.lua [fights per stage] [from] [to] [heroic]
--   luajit tools/lua/balance.lua tune [normal|heroic] [from region] [to region]   prints BOSS_TUNE
--   that brings every boss to its target; run the parts side by side (tools/lua/run_all.sh tune)
--   luajit tools/lua/balance.lua tune-stage <goal> <stage> [stage ...]   the same for STAGE_TUNE, -n = heroic
dofile("tools/lua/mock.lua")
local campaign = require "main.modules.campaign"
local config = require "main.modules.config"
local fight = require "tools.lua.fight"

local M = {}
local IDS = {
	{ red = "red_militia", yellow = "yellow_archers", purple = "purple_cultists" },
	{ red = "red_spearmen", yellow = "yellow_assassins", purple = "purple_necro" },
	{ red = "red_berserk", yellow = "yellow_crossbow", purple = "purple_banshee" },
}

function M.stage(n, N, heroic, hp_k)
	local st = campaign.get_stage(n, heroic)
	local t = heroic and n + config.HEROIC.tier_shift or n
	local lvl, moves, hp, dmg = campaign.expected_build(t)
	local wins, turns, left = 0, 0, 0
	for i = 1, N do
		local ids = IDS[t < 6 and 1 or (i % #IDS) + 1]
		local sq = {}
		for col, id in pairs(ids) do sq[col] = { id = id, level = lvl } end
		local o = fight.enemy(st, {
			seed = n * 1009 + i * 37 + (heroic and 5 or 0), player_hp = hp, player_moves = moves, player_squads = sq,
			mods = { atk = dmg / (1 + 0.22 * (lvl - 1)) - 1 },
		})
		if hp_k then
			o.enemy_hp = o.enemy_hp * hp_k
			local w = {}
			for k, x in ipairs(o.waves or {}) do local c = {}; for a, b in pairs(x) do c[a] = b end; c.hp = math.floor(x.hp * hp_k + 0.5); w[k] = c end
			if o.waves then o.waves = w end
		end
		local s, won = fight.play(o)
		if won then wins = wins + 1; left = left + s.player.hp / s.player.max_hp end
		turns = turns + s.turn_num
	end
	return wins / N, turns / N, wins > 0 and left / wins or 0, st
end

if arg and arg[0] and arg[0]:find("balance") then
	if arg[1] == "tune" then
		local target = { [6] = 0.72, [12] = 0.62, [18] = 0.6 }
		local modes = arg[2] == "normal" and { false } or arg[2] == "heroic" and { true } or { false, true }
		for _, heroic in ipairs(modes) do
			for n = (tonumber(arg[3]) or 1) * 6, (tonumber(arg[4]) or 10) * 6, 6 do
				local goal = heroic and 0.5 or target[n] or 0.55
				local lo, hi = 0.35, 2.6
				for _ = 1, 6 do
					local k = (lo + hi) / 2
					if M.stage(n, 50, heroic, k) > goal then lo = k else hi = k end
				end
				io.write(string.format("[%d] = %.2f, ", heroic and -n or n, (lo + hi) / 2 * (campaign.BOSS_TUNE[heroic and -n or n] or 1)))
			end
		end
		print()
		return
	end
	if arg[1] == "tune-stage" then
		for i = 3, #arg do
			local n = tonumber(arg[i])
			local lo, hi = 0.6, 1.2
			for _ = 1, 5 do
				local k = (lo + hi) / 2
				if M.stage(math.abs(n), 200, n < 0, k) > tonumber(arg[2]) then lo = k else hi = k end
			end
			io.write(string.format("[%d] = %.2f, ", n, (lo + hi) / 2 * (campaign.STAGE_TUNE[n] or 1)))
		end
		print()
		return
	end
	local N, a, b, heroic = tonumber(arg[1]) or 40, tonumber(arg[2]) or 1, tonumber(arg[3]) or campaign.COUNT, arg[4] == "heroic"
	for n = a, b do
		local w, t, left, st = M.stage(n, N, heroic)
		print(string.format("%3d%s win %3d%%  turns %4.1f  hp left %2d%%  enemy hp %4d moves %d", n, st.boss and "B" or " ", w * 100 + 0.5, t, left * 100, st.hp, st.moves))
	end
end

return M
