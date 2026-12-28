-- D088: exercise the live controller using only ordinary player input.
package.path = "defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local difficulty = require "mappy.world.round_difficulty"
local Controls = require "mappy.scenes.demo_controls"
local dt = require("mappy.core.constants").kSimStepSec

local function setup(round, x, y, targets)
	local w = World.new()
	w:load(layout.make_round_layout(round))
	w:apply_difficulty(difficulty.make_round_difficulty(round))
	w:door_timer():set_running(true)
	w:mappy():spawn(x, y, false, 0)
	w:follow_mappy()
	local items = w:items():items()
	if targets then
		for i, item in ipairs(items) do
			local target = targets[i]
			item.collected = not target
			if target then item.def.wx, item.def.uy = target[1], target[2] end
		end
	end
	return w, Controls.new(), items
end

local function step(w, c)
	w:advance_timers(dt)
	local input = c:current(w)
	w:step(dt, input)
	assert(not w:is_mappy_caught(), "controller fell through")
	return input
end

-- The nearest goal is upstairs. Release the stick through the bottom
-- opening, land on the correct side, then change goals after the pickup.
do
	local w, c, items = setup(1, 35, 240, {{48, 208}, {117, 208}})
	assert(step(w, c).move_x == -1 and c.goal_.target == items[1])
	local landing, entered
	for _ = 1, 300 do
		local p = w:mappy()
		local y, rising = p:uy(), p:state() == "trampoline_rise"
		local input = step(w, c)
		if rising and y >= 240 then assert(input.move_x == 0) end
		if c.reason == "exit" then entered = true end
		if entered and p:is_on_floor() then landing = p:uy() end
		if items[1].collected then break end
	end
	assert(landing == 208 and items[1].collected)
	assert(step(w, c).move_x == 1 and c.goal_.target == items[2])
end

-- A door is a button opportunity, not a wall or an excuse to teleport.
do
	local w, c, items = setup(1, 44, 176, {{110, 176}})
	local presses = 0
	for _ = 1, 90 do
		if step(w, c).action_door then presses = presses + 1 end
		if items[1].collected then break end
	end
	assert(items[1].collected and presses == 1)
end

-- The left pickup is closer, but there is no exit past it when the
-- left spring is gone. The controller should prefer the route onward.
do
	local w, c, items = setup(1, 78, 208, {{48, 208}, {110, 208}})
	for _ = 1, 4 do w:trampolines()[1]:increment_bounce() end
	assert(step(w, c).move_x == 1 and c.goal_.target == items[2])
end

-- Keep going after a pickup when turning back would save very little.
do
	local w, c, items = setup(1, 76, 208, {{76, 208}, {49, 208}, {116, 208}})
	w:mappy():set_facing_right(true)
	step(w, c)
	assert(items[1].collected)
	assert(step(w, c).move_x == 1 and c.goal_.target == items[3])
end

-- Near ties prefer the previous goal. A repeated visit without progress
-- must eventually select the opposite branch. A pickup resets this memory.
do
	local w, c, items = setup(1, 78, 208, {{48, 208}, {110, 208}})
	local routes = c:routes(w)
	local f = w:layout().floors[4]
	assert(c.goal_:plan(w, routes, f).walk.dir == -1)
	w:mappy():spawn(81, 208, true, 0)
	assert(Controls.new():current(w).move_x == 1)
	assert(c.goal_:plan(w, routes, f).walk.dir == -1)
	assert(c.goal_:plan(w, routes, f).walk.dir == 1)
	items[2].collected = true
	assert(c.goal_:plan(w, routes, f).walk.dir == -1)
end

-- Hold the player in place like a blocked hinge. A single obstruction
-- must not make the player oscillate. Repeated failed steps force a detour.
do
	local w, c = setup(1, 50, 208, {{35, 208}})
	w:set_frozen(true)
	for _ = 1, 6 do assert(step(w, c).move_x == -1) end
	w:set_frozen(false)
	assert(step(w, c).move_x == 1)
	assert(step(w, c).move_x == 1)
end

-- A broken dead end must be bypassed even when it looks much closer.
do
	local w, c, items = setup(1, 30, 240, {{29, 80}})
	for _ = 1, 4 do w:trampolines()[1]:increment_bounce() end
	assert(step(w, c).move_x == 1)
	for _ = 1, 600 do
		step(w, c)
		if items[1].collected then break end
	end
	assert(items[1].collected)
end

-- With no enemies, every complete mansion must be solvable. Include
-- the trap floors and reuse exactly the entrance warm-up used in the demo.
local rounds = 0
for round = 1, 16 do
	if not difficulty.is_bonus_round(round) then
		local w, c = setup(round, 411, 240)
		local routes = c:routes(w)
		for _ = 1, 30 do routes:prepare(w) end
		assert(routes.prepared and w:items():remaining_count() == 10)
		for _ = 1, 5000 do
			step(w, c)
			if w:items():all_collected() then break end
		end
		assert(w:items():all_collected(), "stalled in round " .. round)
		rounds = rounds + 1
	end
end
assert(rounds == 12)
print("ok: cross-floor pickup, retarget, door, commitment, loop, obstruction, torn spring and 12 complete mansions")
