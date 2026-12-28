-- D091: run the real player, item, bell and trap updates from controlled poses.
package.path = "defold/?.lua;" .. package.path
local Controls = require "mappy.scenes.demo_controls"
local tactics = require "mappy.scenes.demo_tactics"
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local rules = require "mappy.world.cat_rules"
local difficulty = require "mappy.world.round_difficulty"
local dt = require("mappy.core.constants").kSimStepSec

local function setup(x, y, round)
	local w = World.new()
	w:load(layout.make_round_layout(round or 1))
	w:apply_difficulty(difficulty.make_round_difficulty(round or 1))
	w:door_timer():set_running(true)
	local p = w:mappy()
	p:spawn(x, y, false, 0)
	w:follow_mappy()
	local floor = w:layout().floors[p:find_floor_segment_at(w:layout(), x, y) + 1]
	return w, Controls.new(), floor
end

local function spawn(w, x, y, dir)
	local index = w:spawn_live_cat("meowky", "chaser", x + rules.kCatLayoutOffsetX, y, dir)
	return w:cats()[index + 1]
end

local function step(w, c)
	w:advance_timers(dt)
	local input = c:current(w)
	w:step(dt, input)
	return input.move_x
end

-- A more distant partner on the same floor competes with a nearby pickup.
local function pair()
	local w, c, f = setup(76, 208, 1)
	local items = w:items():items()
	for i, item in ipairs(items) do
		item.collected = i > 3
		item.def.wx, item.def.uy = ({76, 119, 48})[i] or 0, 208
	end
	step(w, c)
	assert(items[1].collected and w:items():active_blink_pair() == items[2].def.pair_id)
	return w, Controls.new(), f, items
end

do
	local w, c, f, items = pair()
	assert(step(w, c) == 1 and c.goal_.target == items[2])
	for _ = 1, 50 do
		if items[2].collected then break end
		step(w, c)
	end
	assert(w:items():completed_pairs() == 1)
	w, c, f, items = pair()
	spawn(w, 108, 208, -1)
	assert(step(w, c) == -1 and c.goal_.target == items[3])
	w, c, f, items = pair()
	items[3].def.wx = 101
	local routes = c:routes(w):search(w)
	assert(not tactics.safe_pair(w, f, routes:to(119, 208), items[2]))
end

local function ascending()
	local w, c = setup(35, 240, 8)
	for i, item in ipairs(w:items():items()) do
		item.collected = i ~= 1
		if i == 1 then item.def.wx, item.def.uy = 48, 208 end
	end
	for _ = 1, 160 do
		step(w, c)
		if w:mappy():state() == "trampoline_rise" then return w, c, w:mappy(), w:bells()[1] end
	end
	error("no rise")
end

local function falling(w, p)
	local cat = spawn(w, p:wx(), 80, 1)
	cat.shaft_idx_ = p:shaft_idx()
	cat:begin_shaft_fall(cat:wx(), 80)
	return cat
end

do
	local w, c, p, bell = ascending()
	assert(not tactics.drop_bell(w, p, bell))
	local cat = falling(w, p)
	assert(tactics.reachable_bell(w, p) == bell and tactics.drop_bell(w, p, bell) and bell:state() == "hanging")
	assert(step(w, c) == 0 and c.reason == "bell")
	for _ = 1, 240 do
		step(w, c)
		if cat:is_bell_stunned() then break end
	end
	assert(cat:is_bell_stunned())
	-- A passing Gosenzo takes precedence even with a target below.
	w, c, p, bell = ascending()
	falling(w, p)
	w:spawn_gosenzo()
	local coin = w:gosenzo()
	coin.wx_, coin.uy_, coin.shaft_idx_ = p:wx() + 1, p:uy() - 74, p:shaft_idx()
	assert(tactics.drop_bell(w, p, bell))
	assert(c:current(w).move_x == 1 and c.reason == "exit")
	w, c, p, bell = ascending()
	falling(w, p)
	bell:step(p:wx(), 40)
	assert(bell:state() == "falling" and not tactics.drop_bell(w, p, bell))
	w, c, p, bell = ascending()
	falling(w, p)
	local spring = w:trampolines()[p:shaft_idx() + 1]
	while spring:bounce_count() < 3 do spring:increment_bounce() end
	assert(not tactics.drop_bell(w, p, bell))
end

do
	local w, c, f = setup(328, 80, 12)
	local trap = w:trap_floors()[1]
	local routes = c:routes(w)
	assert(not tactics.lure(w, routes, f))
	local cat = spawn(w, 352, 80, -1)
	assert(tactics.lure(w, routes, f) == -1 and trap:marks() == 0 and trap:state() == "armed")
	assert(step(w, c) == -1 and c.reason == "trap")
	for _ = 1, 100 do
		step(w, c)
		if cat:state() == "trap_fall" then break end
	end
	assert(cat:state() == "trap_fall" and trap:state() == "open")
	assert(w:mappy():is_on_floor() and not w:is_mappy_caught())
	assert(not tactics.lure(w, routes, f))
end

-- The same pursuit with an existing hole or a spent panel cannot
-- earn a trap detour. The route planner must also avoid the open hole.
do
	local w, c, f = setup(328, 80, 12)
	spawn(w, 352, 80, -1)
	local routes, trap = c:routes(w), w:trap_floors()[1]
	assert(tactics.lure(w, routes, f) == -1)
	trap:open()
	assert(not tactics.lure(w, routes, f))
	assert(c:current(w).move_x ~= -1)
	for _ = 1, 200 do trap:step() end
	assert(trap:state() == "closed" and not tactics.lure(w, routes, f))
end

-- A wall after the panels, a broken spring, or an oncoming cat
-- cancels the lure even when the pursuing cat is close.
do
	local w, c, f = setup(364, 144, 13)
	spawn(w, 355, 144, 1)
	assert(not c:routes(w):ledge(f, 1) and not tactics.lure(w, c:routes(w), f))
	w, c, f = setup(328, 80, 12)
	spawn(w, 352, 80, -1)
	local routes = c:routes(w)
	local spring = w:trampolines()[routes:ledge(f, -1).id + 1]
	for _ = 1, 4 do spring:increment_bounce() end
	assert(not tactics.lure(w, routes, f))
	w, c, f = setup(328, 80, 12)
	spawn(w, 352, 80, -1)
	spawn(w, 292, 80, 1)
	assert(not tactics.lure(w, c:routes(w), f))
end

for _, round in ipairs({1, 4}) do
	local w, c, f = setup(390, 240, round)
	assert(#w:bells() == 0 and #w:trap_floors() == 0)
	assert(not tactics.lure(w, c:routes(w), f) and step(w, c) ~= 0)
end
print("ok: safe pair, blocked path, bell hit, spent bell, last bounce, trap pursuit, escape and plain layouts")
