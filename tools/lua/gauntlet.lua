-- Share of completed gauntlet runs (5 fights in a row, carried health, a relic between fights).
--   luajit tools/lua/gauntlet.lua [runs] [GAUNTLET_HP] [GAUNTLET_ATK]
dofile("tools/lua/mock.lua")
local campaign = require "main.modules.campaign"
local config = require "main.modules.config"
local progress = require "main.modules.progress"
local quests = require "main.modules.quests"
local fights = require "main.modules.fights"
local fight = require "tools.lua.fight"

local RUNS = tonumber(arg[1]) or 60
campaign.GAUNTLET_HP = tonumber(arg[2]) or campaign.GAUNTLET_HP
campaign.GAUNTLET_ATK = tonumber(arg[3]) or campaign.GAUNTLET_ATK
local clock = 1.8e9
quests.clock = function() return clock end

local out, all = {}, 0
local TIERS = { 8, 20, 40, 75 }
for _, t in ipairs(TIERS) do
	progress.load(nil)
	local d = progress.data
	local lvl, moves = campaign.expected_build(t)
	d.onboarding_done, d.max_stage_unlocked, d.max_moves = true, math.min(60, t), moves
	for _, c in ipairs(campaign.CURVE) do if c.t <= t then d.commander_lvl = c.cmd end end
	for _, id in pairs(d.slots) do if d.cards[id] then d.cards[id].level = lvl end end
	local done, steps = 0, 0
	for i = 1, RUNS do
		clock = clock + 7 -- other relics every run
		d.daily.gauntlet_runs = 0
		assert(progress.survival_start())
		while progress.survival_active() do
			local s, won = fight.play(fights.battle_opts(fights.survival(t * 7919 + i * 101 + progress.survival_step()), i * 37 + progress.survival_step()))
			if not won then progress.survival_fail()
			elseif progress.survival_step() >= config.SURVIVAL.battles then done = done + 1; steps = steps + 1; progress.survival_finish()
			else
				steps = steps + 1
				progress.survival_step_done(s.player.hp)
				progress.offer_relics()
				progress.pick_relic((progress.relics_offered() or {})[1])
			end
		end
	end
	all = all + done / RUNS / #TIERS
	out[#out + 1] = string.format("tier %d: %d%% (%.1f fights)", t, done * 100 / RUNS + 0.5, steps / RUNS)
end
print(string.format("hp %.2f atk %.2f  runs %d%%  %s", campaign.GAUNTLET_HP, campaign.GAUNTLET_ATK, all * 100 + 0.5, table.concat(out, ", ")))
