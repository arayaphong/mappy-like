-- D073: exercise the cat's side of door contacts, separately from the
-- mansion's selection of a door and posting of the resulting points.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Cat = require "mappy.world.cat_actor"
local layout = require "mappy.world.mansion_layout"
local Door = require("mappy.world.door").Door
local dt = require("mappy.core.constants").kSimStepSec

local function near(a, b)
	assert(math.abs(a - b) < 1e-9, tostring(a) .. " differs from " .. tostring(b))
end

local function actor(x, dir, kind)
	local cat, house = Cat.new(), layout.mansion_layout()
	cat:spawn_live(kind or "meowky", kind == "goro" and "patrol" or "chaser", x, 112, dir)
	house.floors = { layout.floor_segment(0, 112, 0, 448) }
	return cat, {
		layout = house, doors = {}, items = {}, door_knock_bonus_out = 0,
		mappy_thrown_dir = 0, mappy_catch_wx = 0, mappy_uy = 240,
	}
end

-- Both orientations put the hinge at x=96.
local function door(right, power)
	return Door.new(right and 96 or 80, 104, power or false, right)
end

local function walking()
	local cat, ctx = actor(82.25, 1)
	local first, second = door(true), door(true)
	ctx.doors = { first, second }
	cat:update_live(dt, ctx)
	assert(first:is_opening() and second:is_closed() and cat.waiting_door_idx_ == 0)
	near(cat:wx(), 83.125)
	near(cat.walk_sec_, dt)
	first.progress_ = 3
	cat:update_live(dt, ctx)
	assert(second:is_opening() and cat.waiting_door_idx_ == 1)
	ctx.doors = { door(true, true) }
	cat:update_live(dt, ctx)
	assert(cat.waiting_door_idx_ == -1 and cat:move_dir() == -1 and cat.waiting_for_rise_)
	assert(ctx.doors[1]:is_closed() and cat:wx() == 84)
	near(cat.walk_sec_, 2 * dt)
	near(cat.anim_sec_, 3 * dt)

	-- An earlier player press on this same door does not earn a second bonus
	-- if the cat opens the door itself and gets hit on the opening step.
	for _, dir in ipairs({ -1, 1 }) do
		local x = dir < 0 and 97.75 or 82.25
		local c, scene = actor(x, dir, "goro")
		local d = door(dir < 0)
		scene.doors[1] = d
		d:set_last_mappy_press(true)
		c:update_live(dt, scene)
		assert(d:is_opening() and c:state() == "door_knockback" and c:move_dir() == -dir)
		assert(c:wx() == x and c.walk_sec_ == 0 and scene.door_knock_bonus_out == 0)
	end
end

-- Rounds 12-14 have a floor that runs on to both outer walls. Measured in the original (round 12,
-- whose x is one less than here): 430.75, 432.125, 433.5, 433.5 turned, 432.125; and 8.75, 7.5,
-- 7.5 turned, 8.75.
local function outer_walls()
	for round = 12, 14 do
		local house = layout.make_round_layout(round)
		for _, kind in ipairs({ "meowky", "goro" }) do
			for _, dir in ipairs({ -1, 1 }) do
				local cat, ctx = actor(dir > 0 and 420.5 or 21.75, dir, kind)
				ctx.layout, cat.uy_ = house, 144
				local at = 0
				repeat
					local x = cat:wx()
					cat:update_live(dt, ctx)
					at = at + 1
					if cat:move_dir() == -dir then assert(cat:wx() == x, "one step still at the wall") end
				until cat:move_dir() == -dir or at > 60
				local wx = cat:wx()
				assert(dir > 0 and wx >= 434 and wx < 435.5 or dir < 0 and wx < 9 and wx >= 7.5,
					("round %d %s turned at %g"):format(round, kind, wx))
				assert(cat:state() == "walk" and cat.waiting_for_rise_ and cat.obstacle_floor_uy_ == 144)
				if kind == "goro" then
					assert(cat.ai_goal_ == "patrol" and cat.patrol_hdir_ == -dir)
				else
					assert(cat.ai_goal_ == "avoid_obstacle_floor" and cat.escape_dir_ == dir)
				end
				cat:update_live(dt, ctx)
				assert((cat:wx() - wx) * dir < 0, "walks back at once")
			end
		end
	end
end

-- Goro leaves a shaft with an item already in reach. He walks on and hides behind it.
local function landing_near_item()
	for _, dir in ipairs({ -1, 1 }) do
		local cat, ctx = actor(200, dir, "goro")
		ctx.items = { { def = { wx = 200 + dir * 10, uy = 112 }, collected = false } }
		cat.state_, cat.patrol_hdir_ = "idle", dir
		for _ = 1, 12 do cat:update_live(dt, ctx) end
		assert(cat.ai_goal_ == "hiding_behind_item" and cat:is_sitting(), "Goro stands near the item")
	end
end

-- A bell hits a cat at the top of its hop, above the top floor. It drops down that shaft
-- after the stun and never walks on through the air.
local function bell_over_top_floor()
	local cat, ctx = actor(19.875, -1, "goro")
	ctx.layout, ctx.trampolines = layout.make_round_layout(8), {}
	cat.uy_, cat.state_, cat.shaft_idx_ = 41, "hop_off_ledge", 0
	assert(cat:hit_by_bell())
	for _ = 1, 211 do cat:update_live(dt, ctx) end
	assert(cat:state() == "shaft_fall", "after the bell: " .. cat:state())
	near(cat:wx(), ctx.layout.shafts[1].actor_center_wx + 2)
end

local function opening(dir, frame, left, right)
	for _, x in ipairs({ left - 0.01, left, right + 0.99, right + 1 }) do
		local cat, ctx = actor(x, dir)
		local d = door(dir < 0)
		assert(d:open())
		d.progress_ = frame
		if frame == 1 then d:set_last_mappy_press(true) else d:set_mappy_request() end
		ctx.doors[1] = d
		cat:step_walk(dt, ctx)
		local hit = x >= left and x < right + 1
		assert((cat:state() == "door_knockback") == hit)
		assert(ctx.door_knock_bonus_out == (hit and 1 or 0))
		if hit then assert(cat:move_dir() == -dir and cat:wx() == x and cat.state_sec_ == 0) end
	end
end

local function close_press(dir, first, last)
	local d = door(dir < 0)
	d.progress_ = 3
	assert(d:close())
	local function contact(prev, now, facing)
		local c = actor(now + 0.5, facing or dir)
		c.prev_step_start_walking_, c.step_start_walking_ = true, true
		c.prev_step_start_wx_, c.step_start_wx_ = prev, now
		return c:knock_by_shut_press(d), c
	end
	local result, old = contact(first + 0.75, last)
	assert(result == 1 and old:wx() == first + 0.75 + dir and old.state_sec_ == dt)
	local delayed, new = contact(first - 0.01, last + 0.99)
	assert(delayed == 2 and new:wx() == last + 0.99 and new.state_sec_ == 0)
	assert(contact(last + 1, first - 0.01) == 0)
	local x = dir < 0 and 100 or 88
	assert(contact(x, x, -dir) == 0)
	d.swing_seen_beats_ = d.timer_:beats() - 1
	assert(contact(x, x, -dir) == 0)
	d.press_beat_taken_ = true
	assert(contact(x, x, -dir) == 2)
	d.press_beat_taken_, d.progress_ = false, 2
	assert(contact(x, x, -dir) == 2)

	-- In the swing direction the leaf hits through phase four only.
	for _, phase in ipairs({ 4, 5 }) do
		local cat, ctx = actor(last + 0.25, dir)
		d.progress_ = 6 - phase
		d:set_mappy_request()
		ctx.doors[1] = d
		cat:step_walk(dt, ctx)
		assert((cat:state() == "door_knockback") == (phase == 4))
		assert(ctx.door_knock_bonus_out == (phase == 4 and 1 or 0))
	end
end

local function ledge(dir, bottom, knocked)
	local x = dir > 0 and 99.375 or 108.625
	local cat, ctx = actor(x, dir)
	local fl = ctx.layout.floors[1]
	if dir > 0 then fl.x_max = 102 else fl.x_min = 102 end
	local sh = layout.shaft_def(0, 0, 0, 28, 0, dir > 0, 102, dir < 0, 102)
	sh.bottom_floor_uy = bottom
	ctx.layout.shafts[1] = sh
	if not knocked then
		cat.wx_ = dir > 0 and 103.125 or 105.125
		cat:update_live(dt, ctx)
		assert(cat:state() == "hop_off_ledge" and not cat.hop_from_knock_)
		assert(cat.walk_sec_ == 0 and cat:move_dir() == dir)
		return
	end
	cat:hit_by_door(dir, true)
	cat.bumped_ = true
	cat:step_live_physics(1.5 * dt, ctx)
	near(cat:wx(), x + dir * 4.5)
	-- At x=104.125 the leftward probe already reaches the edge at 104.
	-- The rightward probe at x=103.875 still needs the next half step.
	if dir > 0 then
		assert(cat:state() == "door_knockback")
		cat:step_live_physics(0.5 * dt, ctx)
		near(cat:wx(), x + dir * 8)
	end
	if dir > 0 and bottom == 112 then
		assert(cat:state() == "stunned" and not cat.hop_from_knock_)
	else
		assert(cat:state() == "hop_off_ledge" and cat.hop_from_knock_)
		assert(not cat.anim_flip_ and not cat.bumped_ and cat.arc_dir_ == dir)
	end
end

local function knock_and_recover()
	local cat, ctx = actor(99.375, 1)
	-- The knock opens normal doors in its path before clamping at the edge.
	ctx.layout.floors[1].x_max = 102
	ctx.doors = { Door.new(121, 104, false, true), Door.new(121, 104, true, true) }
	cat:hit_by_door(1, true)
	cat.bumped_ = true
	cat:step_live_physics(2 * dt, ctx)
	assert(cat:state() == "stunned" and cat:wx() == 104)
	assert(ctx.doors[1]:is_opening() and ctx.doors[2]:is_closed())
	cat:step_live_physics(179 * dt, ctx)
	assert(cat:state() == "stunned")
	cat:step_live_physics(dt, ctx)
	assert(cat:state() == "blinking")
	cat:step_live_physics(44 * dt, ctx)
	assert(cat:state() == "blinking")
	local ending = cat:copy()
	cat:step_live_physics(dt, ctx)
	assert(cat:is_walking() and cat:facing_right() and not cat.bumped_ and cat.anim_pose_ == 8)
	ending:update_game_over(dt, ctx)
	assert(ending:is_walking() and ending.anim_pose_ == 6)
	ending:update_game_over(dt, ctx)
	near(ending:wx(), 105.5)
end

local function tutorial()
	local cat, ctx = actor(100, -1)
	local demo = Cat.new()
	demo:spawn("meowky", 101, 112, false)
	demo:update_scripted(dt)
	assert(demo:wx() == 100)
	demo:hit_by_door(-1)
	cat:hit_by_door(-1, true)
	for i = 1, 14 do
		demo:update_scripted(dt)
		cat:step_live_physics(dt, ctx)
		near(demo:wx(), cat:wx() - 1)
		assert((cat:state() == "stunned") == (i == 14))
	end
	assert(demo:state() == "stunned" and demo:wx() == 61 and cat:wx() == 62)
end

walking()
opening(-1, 0, 85, 109)
opening(-1, 1, 85, 109)
opening(-1, 2, 85, 120)
opening(1, 0, 82, 102)
opening(1, 1, 73, 102)
opening(1, 2, 66, 102)
close_press(-1, 97, 120)
close_press(1, 66, 89)
for _, dir in ipairs({ -1, 1 }) do
	ledge(dir, 240, false)
	ledge(dir, 240, true)
	ledge(dir, 112, true)
end
knock_and_recover()
outer_walls()
landing_near_item()
bell_over_top_floor()
tutorial()
print("ok: D073 cat walks, door swings and scores, knockback, ledges, recovery and tutorial")
