-- Short, read-only forecasts. An airborne cat is only committed once it
-- takes a side. Never ask its AI which way it will turn next.
local rules = require "mappy.world.cat_rules"
local motion = require "mappy.world.enemy_motion"
local abs, min, max = math.abs, math.min, math.max
local M = {}
-- Four pixels of contact plus a small allowance for the next stride.
local clearance = 6

local function enemy_on_floor(actor, floor, coin, x)
	local state = actor:state()
	local offset = coin and 1 or rules.kCatLayoutOffsetX
	local wx = actor:wx() - offset
	local dir, delay = actor:move_dir(), 0
	if state == "bounce_to_floor" then
		local y = coin and actor.arc_origin_uy_ + 3 or actor.catch_floor_uy_
		if y ~= floor.uy then return end
		dir = actor.arc_dir_
		wx = actor.arc_origin_wx_ + dir * 18 - offset
		delay = motion.kBounceDurationSec - actor.state_sec_
	elseif actor:uy() ~= floor.uy then
		return
	elseif state == "walk" then
		if coin then
			dir = x < wx and -1 or 1
		else
			delay = actor.chimney_rest_sec_
		end
	elseif state == "stunned" or state == "blinking" then
		delay = rules.kBlinkDurationSec - actor.state_sec_
		if state == "stunned" then delay = delay + actor.stun_duration_sec_ end
		dir = actor.knock_dir_
	else
		return
	end
	if wx < floor.x_min - 2 or wx > floor.x_max + 2 then return end
	return wx, dir * actor.walk_speed_px_per_sec_, max(0, delay)
end

-- Solve the relative motion only while both actors share this floor.
-- The walking interval starts at 'arrival' for a planned landing.
local function contact(actor, coin, floor, x, vx, arrival, finish)
	local wx, speed, ready = enemy_on_floor(actor, floor, coin, x)
	if not wx then return finish end
	local start = max(arrival, ready)
	if start > finish then return finish end
	local gap = wx + speed * (start - ready) - x - vx * (start - arrival)
	local closing = vx - speed
	local t = start
	if abs(gap) > clearance then
		if gap * closing <= 0 then return finish end
		t = t + (abs(gap) - clearance) / abs(closing)
	end
	if t >= finish then return finish end
	local at = wx + speed * (t - ready)
	if at < floor.x_min or at > floor.x_max then return finish end
	return t
end

-- When cats are descending on both sides, the nearer escape can
-- close before a direct collision shows up on the walking line.
local function entry_time(world, shaft, y, side)
	if not shaft or shaft.bottom_floor_uy < y or shaft.top_floor_uy > y
		or world:trampolines()[shaft.id + 1]:is_broken() then return math.huge end
	local earliest = math.huge
	for _, cat in ipairs(world:cats()) do
		local state = cat:state()
		if cat.shaft_idx_ == shaft.id then
			local speed = cat.shaft_speed_px_per_sec_
			-- A falling cat must reach the spring and rise back to this floor.
			local up = (shaft.bottom_floor_uy - y) / speed
			if state == "shaft_fall" then
				local fall = max(0, shaft.bottom_floor_uy - cat:uy()) / speed
				earliest = min(earliest, fall + up + motion.kBounceDurationSec)
			elseif state == "trampoline_dip" then
				earliest = min(earliest, up + motion.kBounceDurationSec)
			elseif state == "trampoline_rise" then
				-- Beyond one floor an uncommitted cat can leave through an
				-- intermediate opening. Recheck it on the next decision.
				local gap = cat:uy() - y
				if gap >= 0 and gap <= rules.kFloorSpacing then
					earliest = min(earliest, gap / speed + motion.kBounceDurationSec)
				end
			elseif state == "bounce_to_floor" and cat.catch_floor_uy_ == y and cat.arc_dir_ == side then
				earliest = min(earliest, motion.kBounceDurationSec - cat.state_sec_)
			end
		end
	end
	return earliest
end

function M.closing_in(world, routes, floor, x, dir)
	if dir == 0 then return false end
	local speed = world:mappy().walk_speed_px_per_sec_
	local left, right = (x - floor.x_min) / speed, (floor.x_max - x) / speed
	local ahead, behind = left, right
	if dir > 0 then ahead, behind = right, left end
	if behind >= ahead then return false end
	local far = entry_time(world, routes:ledge(floor, dir), floor.uy, -dir)
	if far > ahead then return false end
	local near = entry_time(world, routes:ledge(floor, -dir), floor.uy, dir)
	return behind < near and near < behind + 0.65
end

local horizon = 1.35
function M.safe_time(world, floor, x, dir, arrival)
	local vx = dir * world:mappy().walk_speed_px_per_sec_
	local finish = arrival + horizon
	local edge = dir < 0 and floor.x_min or floor.x_max
	if dir ~= 0 then finish = min(finish, arrival + abs(edge - x) / abs(vx)) end
	local first = finish
	for _, cat in ipairs(world:cats()) do
		first = contact(cat, false, floor, x, vx, arrival, first)
	end
	local coin = world:gosenzo()
	if coin:is_active() then first = contact(coin, true, floor, x, vx, arrival, first) end
	if first < finish then return first - arrival end
	return math.huge
end

-- A cat rising alongside the player can still choose this very
-- opening. Compare arrival times without predicting its side choice.
function M.shared_exit(world, exit, arrival)
	for _, cat in ipairs(world:cats()) do
		local state = cat:state()
		if cat.shaft_idx_ == exit.shaft and (state == "trampoline_rise"
				or (state == "aimed_rise" and cat.arc_dir_ == exit.side)) then
			local gap = cat:uy() - exit.uy
			if gap >= -2 then
				local eta = gap / cat.shaft_speed_px_per_sec_ + motion.kBounceDurationSec
				if abs(eta - arrival) < 0.12 then return true end
			end
		end
	end
	return false
end

-- A coin can catch the player even in the air. Leave the shaft before
-- meeting a descending coin or being overtaken by a rising one.
function M.shaft_risk(world, player, time)
	local coin = world:gosenzo()
	if not coin:is_active() or abs(coin:wx() - 1 - player:wx()) > 5 then return false end
	local state = coin:state()
	if state ~= "shaft_fall" and state ~= "trampoline_rise" then return false end
	local closing = player.shaft_speed_px_per_sec_ + (state == "shaft_fall" and 1 or -1) * coin.shaft_speed_px_per_sec_
	local gap = player:uy() - coin:uy()
	return abs(gap) <= 5 or (closing * gap > 0 and abs(gap) <= abs(closing) * time + 5)
end

return M
