-- Commander talents: three branches, points come from commander levels (card upgrades), ranks cost gold.
-- Pure Lua. The state is a plain map { [talent_id] = rank } kept in the save.
local M = {}

-- per: bonus per rank; max: ranks; req: points already spent in the branch
M.BRANCHES = { "attack", "defence", "tactics" }
M.LIST = {
	{ id = "might",   branch = "attack",  icon = "icon_sword",   per = 0.02, max = 10, req = 0,  fmt = "pct" },
	{ id = "focus",   branch = "attack",  icon = "icon_star",    per = 0.03, max = 10, req = 0,  fmt = "pct" },
	{ id = "keen",    branch = "attack",  icon = "icon_burn",    per = 0.02, max = 5,  req = 8,  fmt = "pct" },
	{ id = "breaker", branch = "attack",  icon = "icon_pvp",     per = 0.06, max = 5,  req = 14, fmt = "pct" },
	{ id = "vigor",   branch = "defence", icon = "icon_heart",   per = 0.02, max = 10, req = 0,  fmt = "pct" },
	{ id = "wall",    branch = "defence", icon = "icon_shield",  per = 0.04, max = 10, req = 0,  fmt = "pct" },
	{ id = "mend",    branch = "defence", icon = "gem_green",    per = 0.04, max = 5,  req = 8,  fmt = "pct" },
	{ id = "guard",   branch = "defence", icon = "gem_blue",     per = 0.05, max = 5,  req = 14, fmt = "pct" },
	{ id = "trade",   branch = "tactics", icon = "icon_gold",    per = 0.02, max = 10, req = 0,  fmt = "pct" },
	{ id = "rage",    branch = "tactics", icon = "icon_fire",    per = 5,    max = 10, req = 0,  fmt = "num" },
	{ id = "spark",   branch = "tactics", icon = "icon_move_orb", per = 1,   max = 3,  req = 8,  fmt = "num" },
	{ id = "fate",    branch = "tactics", icon = "icon_cards",   per = 0.04, max = 5,  req = 14, fmt = "pct" },
}
M.BY_ID = {}
for _, t in ipairs(M.LIST) do M.BY_ID[t.id] = t end

M.FIRST_LEVEL = 4      -- first point at this commander level
M.LEVELS_PER_POINT = 2 -- then one point every 2 levels
M.RESET_DIAMONDS = 40

function M.points(cmd_lvl)
	if (cmd_lvl or 1) < M.FIRST_LEVEL then return 0 end
	return 1 + math.floor((cmd_lvl - M.FIRST_LEVEL) / M.LEVELS_PER_POINT)
end

function M.rank(state, id) return (state and state[id]) or 0 end

function M.spent(state, branch)
	local n = 0
	for _, t in ipairs(M.LIST) do
		if not branch or t.branch == branch then n = n + M.rank(state, t.id) end
	end
	return n
end

function M.free(state, cmd_lvl) return math.max(0, M.points(cmd_lvl) - M.spent(state)) end

-- Price of the next rank grows with everything already learned.
function M.cost_at(spent) return 50 + 15 * spent end
function M.cost(state) return M.cost_at(M.spent(state)) end
function M.refund(state)
	local sum = 0
	for i = 0, M.spent(state) - 1 do sum = sum + M.cost_at(i) end
	return sum
end

-- nil when the rank can be learned, otherwise the reason: "max" | "branch" | "points" | "gold"
function M.blocker(state, id, cmd_lvl, gold)
	local t = M.BY_ID[id]
	if not t or M.rank(state, id) >= t.max then return "max" end
	if M.spent(state, t.branch) < t.req then return "branch" end
	if M.free(state, cmd_lvl) <= 0 then return "points" end
	if gold < M.cost(state) then return "gold" end
	return nil
end

function M.value(state, id) return M.BY_ID[id].per * M.rank(state, id) end

-- Battle modifiers for battle.new({ mods = ... })
function M.battle_mods(state)
	return {
		atk = M.value(state, "might"),
		skill = M.value(state, "focus"),
		crit = M.value(state, "keen"),
		pierce = M.value(state, "breaker"),
		guard = M.value(state, "guard"),
		ult = M.value(state, "rage"),
		charge = M.value(state, "spark"),
	}
end

return M
