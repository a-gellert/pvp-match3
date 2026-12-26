-- Fights of every mode played by the bot: they end, never leave broken numbers and repeat with one seed.
-- luajit tools/lua/test_battle.lua
dofile("tools/lua/mock.lua")
local config = require "main.modules.config"
local campaign = require "main.modules.campaign"
local progress = require "main.modules.progress"
local fights = require "main.modules.fights"
local fight = require "tools.lua.fight"

local passed, failed = 0, 0
local function test(name, fn)
	progress.load(nil)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function number_ok(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end

local function check(f, seed)
	local s = fight.play(fights.battle_opts(f, seed))
	assert(s.status == "win" or s.status == "lose", "the fight did not end: " .. tostring(s.status))
	assert(number_ok(s.player.hp) and number_ok(s.enemy.hp), "broken HP")
	assert(s.player.hp <= s.player.max_hp and s.player.hp >= 0, "HP out of range " .. s.player.hp)
	local g = s.board.grid or s.board
	assert(g, "no board")
	return s
end

test("onboarding is won by a weak player", function()
	for stage = 1, 3 do
		local wins = 0
		for seed = 1, 30 do
			local s, won = fight.play(fights.battle_opts(fights.campaign(stage), seed * 131), 1)
			if won then wins = wins + 1 end
		end
		assert(wins >= 29, "stage " .. stage .. ": " .. wins .. " of 30")
	end
end)

test("every stage ends in both modes", function()
	for n = 1, campaign.COUNT do
		progress.data.commander_lvl = 1 + n * 2
		check(fights.campaign(n), n * 7); check(fights.campaign(n, true), n * 11)
	end
end)

test("arena, trial, gauntlet and abyss", function()
	progress.data.onboarding_done = true; progress.data.max_stage_unlocked = 40; progress.data.commander_lvl = 60
	for seed = 1, 15 do
		progress.data.prestige = seed * 250
		check(fights.pvp(seed), seed); check(fights.trial(), seed); check(fights.abyss(seed * 3), seed)
	end
	progress.survival_start()
	for step = 1, 5 do progress.data.survival.step = step; check(fights.survival(step * 3), step) end
end)

test("one seed, one fight", function()
	for seed = 1, 8 do
		local a, b = check(fights.campaign(12), seed), check(fights.campaign(12), seed)
		assert(a.turn_num == b.turn_num and a.player.hp == b.player.hp and a.enemy.hp == b.enemy.hp)
	end
end)

test("the gauntlet carries HP", function()
	progress.data.onboarding_done = true
	progress.survival_start(); progress.data.survival.hp = 77
	local battle = require "main.modules.battle"
	local s = battle.new(fights.battle_opts(fights.survival(3), 5))
	assert(s.player.hp == 77 and s.player.max_hp == progress.hero_hp())
end)

print(string.format("test_battle: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
