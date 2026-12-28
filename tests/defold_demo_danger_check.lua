-- D089: arrange visible poses, then let the ordinary world resolve each input.
package.path = "defold/?.lua;" .. package.path
local Controls = require "mappy.scenes.demo_controls"
local danger = require "mappy.scenes.demo_danger"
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

-- The same distance can be a head-on collision or a cat moving away.
do
	local w, c, f = setup(390, 240)
	local cat = spawn(w, 365, 240, 1)
	local time = danger.safe_time(w, f, 390, -1, 0)
	assert(time > 0 and time < 0.32)
	assert(step(w, c) == 1 and c.reason == "retreat")
	for _ = 1, 30 do step(w, c) end
	assert(not w:is_mappy_caught() and not w:mappy():is_on_floor())
	w, c, f = setup(390, 240)
	cat = spawn(w, 365, 240, -1)
	assert(danger.safe_time(w, f, 390, -1, 0) == math.huge)
	assert(step(w, c) == -1)
end

-- A faster pursuer behind becomes dangerous after HURRY. A knocked
-- enemy cannot catch until recovery, including the final blinking period.
do
	local w, c, f = setup(80, 208)
	local cat = spawn(w, 72, 208, 1)
	local before = danger.safe_time(w, f, 80, 1, 0)
	w:spawn_hurry_reinforcements()
	assert(danger.safe_time(w, f, 80, 1, 0) < before)
	cat:hit_by_door(1, true)
	assert(danger.safe_time(w, f, 80, -1, 0) == math.huge)
	cat.state_, cat.state_sec_ = "stunned", 0
	assert(danger.safe_time(w, f, 80, -1, 0) == math.huge)
	cat.state_, cat.state_sec_ = "blinking", rules.kBlinkDurationSec - dt
	assert(danger.safe_time(w, f, 80, -1, 0) < 0.1)
end

-- Two descending cats threaten both exits. Take the closer ledge while
-- there is time. A cat already committed to the other side cannot block it.
do
	local w, c, f = setup(350, 240, 5)
	local routes = c:routes(w)
	for dir = -1, 1, 2 do
		local sh = routes:ledge(f, dir)
		local cat = spawn(w, sh.actor_center_wx, dir < 0 and 232 or 110, dir)
		cat.state_, cat.shaft_idx_ = "shaft_fall", sh.id
	end
	assert(danger.closing_in(w, routes, f, 350, -1))
	assert(c:current(w).move_x == 1 and c.reason == "retreat")
	local cat = w:cats()[1]
	cat.state_, cat.catch_floor_uy_, cat.arc_dir_ = "bounce_to_floor", 240, -1
	assert(not danger.closing_in(w, routes, f, 350, -1))
end

-- D092: a short upper corridor can close from both sides. A cat
-- still a floor away could take an earlier exit. Once it rises closer
-- the player must retreat before the other side of the corridor closes.
do
	local w, c, f = setup(145, 176, 8)
	local routes = c:routes(w)
	local near, far = routes:ledge(f, -1), routes:ledge(f, 1)
	local rising = spawn(w, near.actor_center_wx, 212, 1)
	rising.state_, rising.shaft_idx_ = "trampoline_rise", near.id
	local falling = spawn(w, far.actor_center_wx, 164, -1)
	falling.state_, falling.shaft_idx_ = "shaft_fall", far.id
	assert(not danger.closing_in(w, routes, f, 145, 1))
	rising.uy_ = 200
	assert(danger.closing_in(w, routes, f, 145, 1))
	falling.state_, falling.catch_floor_uy_, falling.arc_dir_ = "bounce_to_floor", 176, 1
	assert(not danger.closing_in(w, routes, f, 145, 1))
end

-- With no gap in either direction, wait rather than walking straight
-- into a cat. There is no immunity or forced escape when the gap closes.
do
	local w, c = setup(390, 240)
	spawn(w, 375, 240, 1)
	spawn(w, 405, 240, -1)
	assert(step(w, c) == 0)
	for _ = 1, 24 do
		if w:is_mappy_caught() then break end
		step(w, c)
	end
	assert(w:is_mappy_caught())
end

-- Aim for the leftmost shaft's first upper floor. Introduce a cat only
-- when the player must choose, so the route itself has already been set.
local function ascending()
	local w, c = setup(35, 240)
	for i, item in ipairs(w:items():items()) do
		item.collected = i ~= 1
		if i == 1 then item.def.wx, item.def.uy = 48, 208 end
	end
	for _ = 1, 160 do
		step(w, c)
		if w:mappy():state() == "trampoline_rise" then
			assert(c.leg_.flight.uy == 208)
			return w, c
		end
	end
	error("no rise")
end

do
	local w, c = ascending()
	local p = w:mappy()
	while p:uy() > 224 do assert(step(w, c) == 0) end
	local cat = spawn(w, 76, 208, -1)
	assert(cat:wx() - p:wx() > 32)
	assert(step(w, c) == 0)
	for _ = 1, 120 do
		step(w, c)
		if p:is_on_floor() then break end
	end
	assert(p:is_on_floor() and p:uy() < 208 and not w:is_mappy_caught())
end

-- A cat rising at our side is a risk even before it commits to an exit.
-- A falling Gosenzo in this shaft makes leaving at the first opening urgent.
do
	local w, c = ascending()
	local p = w:mappy()
	local cat = spawn(w, p:wx(), p:uy(), 1)
	cat.state_, cat.shaft_idx_ = "trampoline_rise", p:shaft_idx()
	local landing = c.leg_.flight
	local eta = (cat:uy() - landing.uy) / cat.shaft_speed_px_per_sec_ + require("mappy.world.enemy_motion").kBounceDurationSec
	assert(danger.shared_exit(w, landing, eta))
	cat:begin_aimed_rise(-landing.side)
	assert(not danger.shared_exit(w, landing, eta))
	w, c = ascending()
	p = w:mappy()
	w:spawn_gosenzo()
	local coin = w:gosenzo()
	coin.wx_, coin.uy_, coin.shaft_idx_ = p:wx() + 1, p:uy() - 74, p:shaft_idx()
	assert(danger.shaft_risk(w, p, 0.35))
	assert(c:current(w).move_x == 1 and c.reason == "exit")
end

do
	local w, c = setup(390, 240)
	w:spawn_gosenzo()
	local coin = w:gosenzo()
	coin.state_, coin.wx_, coin.uy_ = "walk", 366, 240
	assert(c:current(w).move_x == 1 and c.reason == "retreat")
end
print("ok: interception, HURRY, stun, two-sided escape, unavoidable catch, blocked landing, shared rise and Gosenzo")
