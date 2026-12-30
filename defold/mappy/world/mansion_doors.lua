-- Door selection, player requests and their effects on the mansion.
local Door = require("mappy.world.door").Door
local cat_rules = require "mappy.world.cat_rules"
local layout = require "mappy.world.mansion_layout"
local kRefW = require("mappy.core.constants").kRefW
local floor, abs = math.floor, math.abs
local kDoorKnockPoints = 50
local kPressAheadPx, kPressBehindPx = 12.0, 5.0
local M = {}

function M.load(world, previous)
	local doors = {}
	for i, def in ipairs(world.layout_.doors) do
		if def.is_power and previous and previous[i] and previous[i]:power_spent() then
			layout.spend_power_door(world.layout_, def)
		end
		doors[i] = Door.new(def.wx, def.uy, def.is_power, def.opens_right, world.door_timer_)
	end
	world.doors_ = doors
end

-- Choose the nearest eligible hinge. Equal distances keep layout order.
-- Return a zero-based index, or the door count if nothing is in reach.
function M.door_for_press(world, facing_right)
	local player = world.mappy_
	local edge = world.camera_:scroll_px() - 1.0
	local left = floor(edge / 8.0 + 1e-6) * 8.0
	local right = floor((edge + (kRefW - 1.0)) / 8.0 + 1e-6) * 8.0 - 8.0
	local y = player:uy()
	-- Whole pixels, counted from the edge of his picture. In the doorway itself he is too near.
	local x = floor(player:wx() + 1.0 + 1e-6)
	local best, nearest = #world.doors_, nil
	for i, door in ipairs(world.doors_) do
		if abs(door:floor_uy() - y) < 6.0 then
			local hinge = door:hinge_wx()
			if facing_right then
				if hinge >= x + kPressAheadPx and hinge <= right + 1e-6 and (not nearest or hinge < nearest) then
					best, nearest = i - 1, hinge
				end
			elseif hinge <= x - kPressBehindPx and hinge >= left - 1e-6 and (not nearest or hinge > nearest) then
				best, nearest = i - 1, hinge
			end
		end
	end
	return best
end

function M.add_door_knock_bonus(world, cats)
	if cats > 0 then world:award_points(kDoorKnockPoints * cats) end
end

local function in_opening_swing(cat, door, dir)
	if not cat:is_active() or cat:is_swept() then return false end
	if abs(cat:uy() - door:floor_uy()) >= 6.0 then return false end
	local x, origin = cat:wx(), door:wx()
	if dir > 0 then return x >= origin - 4.0 and x <= origin + 24.0 end
	return x >= origin - 2.0 and x <= origin + 28.0
end

-- For scripted cats. A live cat that faces the opening leaf meets it in its own update, and one
-- that faces away is left alone.
function M.knock_cats_at_door(world, door, dir)
	local knocked = 0
	for _, cat in ipairs(world.cats_) do
		if not cat:is_live_ai() and in_opening_swing(cat, door, dir) then
			if cat:is_knockable() then knocked = knocked + 1 end
			cat:hit_by_door(dir)
		end
	end
	world:add_door_knock_bonus(knocked)
end

local function knock_on_close(world, door)
	local knocked = 0
	for _, cat in ipairs(world.cats_) do
		local result = cat:knock_by_shut_press(door)
		if result == cat_rules.kKnockScoreNow then
			knocked = knocked + 1
		elseif result == cat_rules.kKnockScoreNextStep then
			-- A cat just entering the swing scores on the next active step.
			world.pending_cat_knock_bonus_ = world.pending_cat_knock_bonus_ + 1
		end
	end
	world:add_door_knock_bonus(knocked)
end

local function knock_standing(world, door)
	local knocked = 0
	for _, cat in ipairs(world.cats_) do
		if cat:knock_by_open_press(door) then knocked = knocked + 1 end
	end
	world:add_door_knock_bonus(knocked)
end

local function open(door, world)
	if not door:open() then return false end
	door:set_mappy_request()
	if world and not door:is_power() then
		world:knock_cats_at_door(door, door:opens_right() and 1 or -1)
	end
	return true
end

-- The tutorial opens a door directly without taking the previous beat.
function M.open_door(world, index)
	local door = world.doors_[index + 1]
	if door then open(door, world) end
end

-- The prediction runs the same request on a single copy, without a world
-- to receive hits or points. A moving door keeps its current swing.
local function toggle(door, world)
	if door:is_closed() then
		if open(door, world) and door:mappy_request_pending() then
			door:take_last_beat()
			if world then knock_standing(world, door) end
		end
	elseif door:is_open() and door:close() then
		door:set_mappy_request()
		door:take_last_beat()
		if world then knock_on_close(world, door) end
	end
end

function M.press_door(world, index)
	local door = world.doors_[index + 1]
	if not door then return end
	for _, other in ipairs(world.doors_) do
		other:set_last_mappy_press(other == door)
	end
	local knocked = door:claim_from_cat()
	if knocked then
		world:add_door_knock_bonus(knocked)
	else
		toggle(door, world)
	end
end

function M.predict_knock(world, facing_right)
	local player = world.mappy_
	local i = world:door_for_press(facing_right) + 1
	local door = world.doors_[i]
	if not door then return 0 end
	local preview = door:copy()
	toggle(preview)
	if not player:can_be_knocked_by_press() then return player:walker_press_push(preview) end
	return player:door_knock_dir(world.doors_, 0, i, preview)
end

function M.apply_press(world, facing_right)
	local player = world.mappy_
	if not player:is_visible() or not player:is_on_floor() then return end
	local index = world:door_for_press(facing_right)
	if index < #world.doors_ then
		world:press_door(index)
		player:knock_after_door_press(world.doors_)
	end
end

function M.step_flash(world, dt_sec)
	if world.mappy_caught_ or world.mappy_:fell_through() then return end
	for _, door in ipairs(world.doors_) do door:update_flash(dt_sec) end
end

function M.step(world, dt_sec)
	for _, door in ipairs(world.doors_) do
		local events = door:update(dt_sec, world.door_events_)
		if events.fire_microwave then
			local right = door:opens_right()
			world.microwave_:fire(door:wx() + (right and 1.0 or 0.0), door:uy() - 8.0, right and 1 or -1)
		end
		if events.microwave_sfx then world:queue_sfx("sfx_microwave") end
	end
end

return M
