-- Tactical decisions only. All previews run on copies. The real world
-- receives a single ordinary button press, never a door index.
local dt = require("mappy.core.constants").kSimStepSec
local doors = require "mappy.world.mansion_doors"
local offset = require("mappy.world.cat_rules").kCatLayoutOffsetX
local ground = require "mappy.world.cat_ground"
local danger = require "mappy.scenes.demo_danger"
local Routes = require "mappy.scenes.demo_routes"
local abs = math.abs
local M = {}
-- Three swing beats, plus the delayed wave or final contact.
local swing_steps = 3 * require("mappy.world.door").DoorTimer.kBeatIntervalSteps + 2

-- Facing is sampled before walking, but the camera and hinge test use
-- the player after walking and before the next camera follow.
local function after_stride(world, move)
	local p = world:mappy():copy()
	p:update(dt, { move_x = move }, world:layout(), world:doors(), world:trampolines())
	if not p:is_on_floor() then return end
	local view = { mappy_ = p, camera_ = world:camera(), doors_ = world:doors() }
	local index = doors.door_for_press(view, world:mappy():facing_right())
	return view.doors_[index + 1], p
end

local function preview(world, door)
	local d = door:copy()
	d.timer_ = world:door_timer():copy()
	return d
end

-- Follow the actual beats until the leaf settles. Include the last
-- contact seen by a walking player one step after the beat.
local function safe_swing(world, door, player, move)
	local d = preview(world, door)
	local row, input, events = { d }, { move_x = move }, {}
	if d:is_closed() or d:is_open() then
		if d:is_closed() then d:open() else d:close() end
		d:set_mappy_request()
		d:take_last_beat()
		player:knock_after_door_press(row)
	end
	for _ = 1, swing_steps do
		if not player:is_on_floor() then break end
		d:update(dt, events)
		d.timer_:advance(dt)
		player:update(dt, input, world:layout(), row, world:trampolines())
		if not d:is_opening() and not d:is_closing() then break end
	end
	return player:state() ~= "door_knockback" and player.opening_knock_dir_ == 0
end

-- Model a walker continuing in its current direction through the swing.
-- No cat AI or random choices are used in the preview.
local function would_knock(world, door, actor)
	local cat, d = actor:copy(), preview(world, door)
	local row = { d }
	local ctx = { doors = row, layout = world:layout(), door_knock_bonus_out = 0 }
	cat.prev_step_start_walking_, cat.prev_step_start_wx_ = cat.step_start_walking_, cat.step_start_wx_
	cat.step_start_walking_, cat.step_start_wx_ = true, cat:wx()
	ground.step_walk(cat, dt, ctx)
	if not cat:is_walking() or d:is_opening() then return false end
	doors.press_door({
		doors_ = row, cats_ = { cat }, pending_cat_knock_bonus_ = 0,
		knock_cats_at_door = doors.knock_cats_at_door, add_door_knock_bonus = function() end,
	}, 0)
	local events = {}
	for _ = 1, swing_steps do
		if not cat:is_walking() then break end
		d:update(dt, events)
		if not d:is_opening() and not d:is_closing() then break end
		d.timer_:advance(dt)
		ground.step_walk(cat, dt, ctx)
	end
	return cat:state() == "door_knockback"
end

local function platform(world, x, y)
	local index = world:mappy():find_floor_segment_at(world:layout(), x, y)
	return world:layout().floors[index + 1]
end

local function strike(world, door, crossing)
	local floor = platform(world, world:mappy():wx(), door:floor_uy())
	if not floor then return end
	local incoming = false
	for _, cat in ipairs(world:cats()) do
		if cat:is_walking() and cat:uy() == door:floor_uy()
			and (cat:wx() - offset - world:mappy():wx()) * cat:move_dir() < 0
			and platform(world, cat:wx() - offset, cat:uy()) == floor then
			local distance = (door:hinge_wx() - cat:wx()) * cat:move_dir()
			if abs(distance) < 52 and would_knock(world, door, cat) then
				return door:is_open() and "close" or "strike"
			end
			if distance > 24 and distance < 24 + cat.walk_speed_px_per_sec_ * 0.35 then incoming = true end
		end
	end
	-- Give an approaching cat time to enter the swing, but never wait
	-- in front of a pursuer or with a panel already within arm's reach.
	if crossing and incoming and abs(world:mappy():wx() - door:hinge_wx()) >= 34
		and danger.safe_time(world, floor, world:mappy():wx(), 0, 0) > 0.45 then return "wait" end
end

local function wave_delay(world, door)
	local d, events = preview(world, door), {}
	d:open()
	d:take_last_beat()
	for step = 1, swing_steps do
		if d:update(dt, events).fire_microwave then return step * dt end
		d.timer_:advance(dt)
	end
end

-- Estimate when the front of the beam will first overlap the walker.
-- Confirm with the beam's live hit test at the current camera position.
local function in_reach(world, cat, beam, door, origin, dir, delay)
	local speed = cat:move_dir() * cat.walk_speed_px_per_sec_
	local gap = (cat:wx() + speed * delay - origin) * dir
	local travel = 0
	if gap > 15 then
		local closing = beam.speed_px_per_sec_ - speed * dir
		if closing <= 0 then return false end
		travel = (gap - 14) / closing
		if travel > 1.5 then return false end
	end
	local x = cat:wx() + speed * (delay + travel)
	local floor = platform(world, cat:wx() - offset, cat:uy())
	if not floor or x - offset < floor.x_min or x - offset > floor.x_max then return false end
	local scroll = world:camera():scroll_px()
	beam:fire(origin, door:uy() - 8, dir)
	beam:update(travel, scroll)
	return beam:hits_cat(x, cat:uy(), scroll, true)
end

function M.wave_targets(world, door)
	if not door:is_power() or door:power_spent() or not door:is_closed() then return 0 end
	local dir = door:opens_right() and 1 or -1
	local origin = door:wx() + (dir > 0 and 1 or 0)
	local count, beam, delay = 0
	for _, cat in ipairs(world:cats()) do
		if cat:is_walking() and cat:uy() == door:floor_uy() and (cat:wx() - origin) * dir >= 0 then
			if not beam then
				delay = wave_delay(world, door)
				if not delay then return 0 end
				beam = world:microwave():copy()
			end
			if in_reach(world, cat, beam, door, origin, dir, delay) then count = count + 1 end
		end
	end
	return count
end

function M.decide(world, move)
	local p = world:mappy()
	local door = world:doors()[world:door_for_press(p:facing_right()) + 1]
	if not door then return end
	local distance = abs(door:hinge_wx() - p:wx())
	local crossing = Routes.should_open(world, p, move)
	local reason
	if door:is_opening() or door:is_closing() then
		if distance <= 38 then
			local _, player = after_stride(world, move)
			if player and not safe_swing(world, door, player, move) then
				local _, still = after_stride(world, 0)
				if still and safe_swing(world, door, still, 0) then return "wait" end
				return "dodge"
			end
		end
		return
	elseif door:is_power() then
		if not door:is_closed() or door:power_spent() or world:microwave_busy() then return end
		local count = M.wave_targets(world, door)
		if count >= 2 or (count == 1 and distance <= 36) then reason = "power" end
	elseif (door:is_closed() and distance <= 36) or (door:is_open() and distance >= 36) then
		reason = strike(world, door, crossing)
		if reason == "wait" then return reason end
	end
	if not reason and not crossing then return end
	local selected, player = after_stride(world, move)
	if selected ~= door then return end
	if not safe_swing(world, door, player, move) then
		-- When already under the leaf, press while stepping away.
		-- Standing still at a closed hinge would never change the risk.
		if crossing then
			local other, back = after_stride(world, -move)
			if other == door and safe_swing(world, door, back, 0) then return "backstep", door end
		end
		return
	end
	return reason or "open"
end

return M
