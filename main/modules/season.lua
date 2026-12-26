-- 28-day seasons: the Vanguard Pass (free + premium track) and the league reset. Pure Lua.
local M = {}

M.DAYS = 28
M.LENGTH = M.DAYS * 86400
M.EPOCH = 4 * 86400     -- 1970-01-05, a Monday: seasons and weeks start on Monday 00:00 UTC
M.FIRST = 743           -- index of the release season, shown as season 1

M.XP_PER_TIER = 160
M.XP = { quest = 30, bonus = 40, weekly = 150, win = 5 }
M.WIN_XP_PER_DAY = 60

function M.index(t) return math.floor((t - M.EPOCH) / M.LENGTH) end
function M.number(idx) return math.max(1, idx - M.FIRST + 1) end
function M.ends_in(t) return M.LENGTH - (t - M.EPOCH) % M.LENGTH end
function M.week(t) return math.floor((t - M.EPOCH) / (7 * 86400)) end
function M.week_ends_in(t) return 7 * 86400 - (t - M.EPOCH) % (7 * 86400) end

-- The squad of the season: its copies lie on both tracks.
M.HEROES = { "purple_reaper", "yellow_thunder", "red_drake" }
function M.hero(idx) return M.HEROES[(idx - M.FIRST) % #M.HEROES + 1] end

-- tier -> { free = reward, prem = reward }; cards = "hero" is replaced with the season squad
M.TIERS = {}
do
	local BOOST = { "shuffle", "hammer", "extra_move" }
	for i = 1, 30 do
		local free, prem
		if i % 10 == 0 then free = { chest = "royal" }
		elseif i % 5 == 0 then free = { diamonds = 15 }
		elseif i % 3 == 0 then free = { chest = "silver" }
		elseif i % 2 == 0 then free = { booster = BOOST[i / 2 % 3 + 1], count = 2 }
		else free = { gold = 100 + i * 20 } end
		if i == 1 then prem = { cards = "hero", count = 1 }
		elseif i == 30 then prem = { cards = "hero", count = 8 }
		elseif i % 10 == 0 then prem = { cards = "hero", count = i / 10 * 2 }
		elseif i % 5 == 0 then prem = { chest = "royal" }
		elseif i % 3 == 0 then prem = { diamonds = 50 }
		elseif i % 2 == 0 then prem = { gold = 300 + i * 40 }
		else prem = { chest = "silver" } end
		M.TIERS[i] = { free = free, prem = prem }
	end
end
M.COUNT = #M.TIERS

function M.tier(xp) return math.min(M.COUNT, math.floor((xp or 0) / M.XP_PER_TIER)) end

-- League rewards at the end of a season, by the best league reached in it.
M.LEAGUE_REWARDS = {
	{ diamonds = 10 },
	{ diamonds = 20, chest = "silver" },
	{ diamonds = 35, chest = "silver" },
	{ diamonds = 50, chest = "royal" },
	{ diamonds = 80, chest = "royal" },
	{ diamonds = 120, chest = "royal" },
}
-- Prestige above the gold league is halved, so every season has a climb.
M.KEEP_PRESTIGE = 700
function M.reset_prestige(p)
	if p <= M.KEEP_PRESTIGE then return p end
	return M.KEEP_PRESTIGE + math.floor((p - M.KEEP_PRESTIGE) / 2)
end

return M
