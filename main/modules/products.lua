-- In-app products. Prices live in the Yandex console: the game shows only what the catalog returns.
-- kind: "use" (consumable), "once" (one-time pack, granted a single time), "forever" (non-consumable).
-- yan: the price suggested for the console, used by tests and docs, never shown to the player.
local M = {}

M.LIST = {
	{ id = "starter",     kind = "once",    yan = 99,  grant = { diamonds = 250, gold = 2000, cards = "red_berserk", count = 6, booster = "hammer", booster_count = 5 } },
	{ id = "no_ads",      kind = "forever", yan = 199, grant = { diamonds = 100 } },
	{ id = "season_pass", kind = "use",     yan = 249, grant = {} },
	{ id = "gem_card",    kind = "use",     yan = 199, grant = { diamonds = 120 } },
	{ id = "fund",        kind = "forever",   yan = 299, grant = {} },
	{ id = "gems_s",      kind = "use",     yan = 59,  grant = { diamonds = 100 } },
	{ id = "gems_m",      kind = "use",     yan = 179, grant = { diamonds = 340 } },
	{ id = "gems_l",      kind = "use",     yan = 449, grant = { diamonds = 950 } },
	{ id = "gems_xl",     kind = "use",     yan = 999, grant = { diamonds = 2400 } },
}
M.BY_ID = {}
for _, p in ipairs(M.LIST) do M.BY_ID[p.id] = p end
function M.get(id) return M.BY_ID[id] end

M.GEM_CARD = { days = 30, daily = 25 }

-- Commander fund: diamonds for campaign bosses already beaten or beaten later.
M.FUND = {
	{ stage = 6,  diamonds = 80 },
	{ stage = 12, diamonds = 120 },
	{ stage = 18, diamonds = 160 },
	{ stage = 24, diamonds = 200 },
	{ stage = 30, diamonds = 240 },
	{ stage = 42, diamonds = 300 },
	{ stage = 60, diamonds = 400 },
}
M.FUND_TOTAL = 0
for _, f in ipairs(M.FUND) do M.FUND_TOTAL = M.FUND_TOTAL + f.diamonds end

return M
