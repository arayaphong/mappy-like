-- D086: exercise the local decisions through the real motion and pickup rules.
package.path = "defold/?.lua;" .. package.path
local Controls = require "mappy.scenes.demo_controls"
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local difficulty = require "mappy.world.round_difficulty"
local dt = require("mappy.core.constants").kSimStepSec

local function setup(round, x, y, facing_right)
	local w = World.new()
	w:load(layout.make_round_layout(round))
	w:apply_difficulty(difficulty.make_round_difficulty(round))
	w:door_timer():set_running(true)
	w:mappy():spawn(x, y, facing_right, 0)
	w:follow_mappy()
	return w, Controls.new()
end

local function step(w, controller)
	w:advance_timers(dt)
	local input = controller:current(w)
	assert(input.move_x == 0 or input.move_x == 1 or input.move_x == -1)
	assert(type(input.action_door) == "boolean" and #controller.reason > 0)
	w:step(dt, input)
	return input
end

-- D088: the short hop is faster than walking all the way to the far end.
do
	local w, c = setup(1, 308, 240, false)
	local pickups = w:items():items()
	for _, item in ipairs(pickups) do
		if item.def.wx == 257 then item.def.wx = 275 end
		if item.def.wx == 339 then item.def.wx = 390 end
	end
	local p = w:mappy()
	assert(c:current(w).move_x == -1 and c.reason == "route")
	assert(c.goal_.target.def.wx == 275)
	assert(p:wx() == 308 and not p:facing_right())
end

-- A closed hinge should prompt one press. The player reaches the pickup on
-- the other side through ordinary walking, even when initially facing away.
do
	for _, start in ipairs({ { 116, false }, { 44, true } }) do
		local x, right = start[1], start[2]
		local w, c = setup(1, x, 176, not right)
		local pickup = w:items():items()[1]
		pickup.def.wx, pickup.def.uy = right and 110 or 49, 176
		local presses = 0
		for tick = 1, 100 do
			local input = step(w, c)
			if tick == 1 then assert(not input.action_door) end
			if input.action_door then presses = presses + 1 end
			if pickup.collected then break end
		end
		assert(presses == 1 and pickup.collected)
	end
end

-- The edge of the long platform in this mansion is a wall, not a shaft.
do
	local w, c = setup(12, 6, 144, false)
	for _, item in ipairs(w:items():items()) do item.collected = true end
	assert(step(w, c).move_x == 1 and c.reason == "ledge")
	assert(w:mappy():wx() > 6)
end

-- Move away from a cat in front, then keep the stick released until a
-- different exit. The item behind the cat must not cause a rapid reversal.
do
	local w, c = setup(1, 390, 240, false)
	w:spawn_live_cat("meowky", "chaser", 367, 240, 1)
	assert(step(w, c).move_x == 1 and c.reason == "retreat")
	local exited = false
	for _ = 1, 240 do
		local p = w:mappy()
		local rising, height = p:state() == "trampoline_rise", p:uy()
		local input = step(w, c)
		if rising and height >= 240 then assert(input.move_x == 0) end
		if c.reason == "exit" then
			assert(input.move_x == -1 and height < 240)
			exited = true
		elseif exited and p:is_on_floor() then
			break
		end
	end
	assert(exited and w:mappy():is_on_floor() and w:mappy():uy() < 240)
end

-- No enemies in this fixture. Each opening must enable progress through the
-- normal physics, without an input recording or a round-specific route.
local rounds = 0
for round = 1, 16 do
	if not difficulty.is_bonus_round(round) then
		local w, c = setup(round, 411, 240, false)
		local exited = false
		for _ = 1, 380 do
			step(w, c)
			if c.reason == "exit" then exited = true end
			if exited and w:mappy():is_on_floor() then break end
		end
		local collected = false
		for _, item in ipairs(w:items():items()) do collected = collected or item.collected end
		assert(collected and exited and w:mappy():is_on_floor(), "no progress in round " .. round)
		rounds = rounds + 1
	end
end
assert(rounds == 12)
print("ok: demo pickup, door pulses, wall, retreat and first shaft landing in all 12 rounds")
