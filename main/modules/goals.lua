-- Long goals: weekly quests and achievements. Pure Lua, works on the progress data table.
-- key: locale line with {n} = target. Weekly quests use the same event stats as the daily ones (quests.on_event).
local rng = require "main.modules.rng"

local M = {}

M.WEEKLY = {
	{ id = "w_wins", key = "Q_win",     stat = "wins",     target = 25,   icon = "icon_pvp" },
	{ id = "w_pvp", key = "Q_win_pvp",      stat = "pvp_wins", target = 10,   icon = "icon_trophy" },
	{ id = "w_chests", key = "Q_chests",   stat = "chests",   target = 20,   icon = "chest_wood" },
	{ id = "w_upgrade", key = "Q_upgrade",  stat = "upgrades", target = 6,    icon = "icon_cards" },
	{ id = "w_skills", key = "Q_skills",   stat = "skills",   target = 60,   icon = "icon_star" },
	{ id = "w_specials", key = "Q_specials", stat = "specials", target = 60,   icon = "spec_bomb" },
	{ id = "w_combos", key = "Q_combos",   stat = "combos",   target = 120,  icon = "icon_fire" },
	{ id = "w_trial", key = "W_trial",    stat = "trials",   target = 4,    icon = "face_dragon" },
	{ id = "w_gauntlet", key = "W_gauntlet", stat = "gauntlet", target = 12,   icon = "icon_fire" },
}
M.WEEKLY_BY_ID = {}
for _, q in ipairs(M.WEEKLY) do M.WEEKLY_BY_ID[q.id] = q end
M.WEEKLY_COUNT = 3
M.WEEKLY_DIAMONDS = 12

function M.valid_weekly(w)
	if type(w) ~= "table" or type(w.week) ~= "number" or type(w.quests) ~= "table" then return false end
	for i = 1, M.WEEKLY_COUNT do
		local q = w.quests[i]
		if type(q) ~= "table" or not M.WEEKLY_BY_ID[q.id] or type(q.prog) ~= "number" then return false end
	end
	return true
end

function M.refresh_week(data, week)
	if data.weekly and data.weekly.week == week then return false end
	-- a clock moved back must not hand out the same week again (a week far ahead is a damaged save)
	if data.weekly and week < data.weekly.week and data.weekly.week <= week + 5 then return false end
	local r = rng.new(week * 613 + 29)
	local pool = {}
	for _, q in ipairs(M.WEEKLY) do
		if q.id ~= "w_gauntlet" or data.onboarding_done then pool[#pool + 1] = q end
	end
	r:shuffle(pool)
	local list = {}
	for i = 1, M.WEEKLY_COUNT do list[i] = { id = pool[i].id, prog = 0, claimed = false } end
	data.weekly = { week = week, quests = list }
	return true
end

function M.on_event(data, stat, amount)
	for _, q in ipairs(data.weekly and data.weekly.quests or {}) do
		local def = M.WEEKLY_BY_ID[q.id]
		if def and def.stat == stat then q.prog = math.min(def.target, q.prog + amount) end
	end
end

function M.weekly_ready(q)
	local def = M.WEEKLY_BY_ID[q.id]
	return def ~= nil and not q.claimed and q.prog >= def.target
end

-- Achievements: value(data) against growing targets; every tier pays diamonds.
local function count_unlocked(d)
	local n = 0
	for _, c in pairs(d.cards) do if c.unlocked then n = n + 1 end end
	return n
end
local function sum(t)
	local n = 0
	for _, v in pairs(t or {}) do n = n + v end
	return n
end
M.REWARD = { 10, 20, 30, 50, 80 }
M.ACHIEVEMENTS = {
	{ id = "wins", key = "Q_win",     icon = "icon_pvp",     targets = { 10, 50, 150, 400, 1000 }, value = function(d) return d.stats.wins or 0 end },
	{ id = "bosses", key = "A_bosses",   icon = "face_orc",     targets = { 1, 3, 5, 8, 10 },         value = function(d) return d.stats.bosses or 0 end },
	{ id = "stars", key = "Q_stars",    icon = "icon_star",    targets = { 15, 45, 90, 140, 180 },   value = function(d) return sum(d.stars) end },
	{ id = "heroic", key = "A_heroic",   icon = "icon_fire",    targets = { 5, 15, 30, 45, 60 },      value = function(d) return #(d.heroic or {}) end },
	{ id = "arena", key = "Q_win_pvp",    icon = "icon_trophy",  targets = { 5, 25, 75, 200, 500 },    value = function(d) return d.stats.pvp_wins or 0 end },
	{ id = "squads", key = "A_squads",   icon = "icon_cards",   targets = { 6, 10, 14, 18, 21 },      value = count_unlocked },
	{ id = "upgrades", key = "Q_upgrade", icon = "icon_sword",   targets = { 5, 25, 60, 110, 170 },    value = function(d) return d.stats.upgrades or 0 end },
	{ id = "chests", key = "Q_chests",   icon = "chest_silver", targets = { 10, 50, 150, 400, 900 },  value = function(d) return d.stats.chests or 0 end },
	{ id = "gauntlet", key = "A_gauntlet", icon = "icon_shield",  targets = { 1, 5, 15, 40, 80 },       value = function(d) return d.stats.gauntlets or 0 end },
	{ id = "abyss", key = "A_abyss",    icon = "icon_map",     targets = { 5, 15, 30, 50, 80 },      value = function(d) return d.abyss or 0 end },
	{ id = "league", key = "A_league",   icon = "league_badge", targets = { 300, 700, 1200, 2000, 3000 }, value = function(d) return d.max_prestige or 0 end },
	{ id = "trial", key = "A_trial",    icon = "face_dragon",  targets = { 3, 7, 14, 30, 60 },       value = function(d) return d.trial.best or 0 end },
}
M.ACH_BY_ID = {}
for _, a in ipairs(M.ACHIEVEMENTS) do M.ACH_BY_ID[a.id] = a end

-- next tier of an achievement: index, target, value, ready
function M.ach_state(data, id)
	local a = M.ACH_BY_ID[id]
	local claimed = (data.ach and data.ach[id]) or 0
	local value = a.value(data)
	local tier = claimed + 1
	local target = a.targets[tier]
	return { tier = tier, target = target, value = value, ready = target ~= nil and value >= target, done = target == nil }
end

function M.claim_ach(data, id)
	local s = M.ach_state(data, id)
	if not s.ready then return nil end
	data.ach = data.ach or {}
	data.ach[id] = s.tier
	return { diamonds = M.REWARD[s.tier] }
end

function M.claimable(data)
	local n = 0
	for _, q in ipairs(data.weekly and data.weekly.quests or {}) do if M.weekly_ready(q) then n = n + 1 end end
	for _, a in ipairs(M.ACHIEVEMENTS) do if M.ach_state(data, a.id).ready then n = n + 1 end end
	return n
end

return M
