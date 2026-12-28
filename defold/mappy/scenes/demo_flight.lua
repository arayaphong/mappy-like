-- Explore one ascent. Stay neutral in the main probe and fork at each
-- opening. A fork presses once, then the actor owns the locked direction.
local dt = require("mappy.core.constants").kSimStepSec
local spacing = require("mappy.world.cat_rules").kFloorSpacing
local layout = require "mappy.world.mansion_layout"
local M = {}

function M.can_aim(player, y)
	local gap = player:uy() - y
	return gap >= 0 and gap <= spacing / 2
end

local function copy_springs(source)
	local copies = {}
	for i, tr in ipairs(source) do copies[i] = tr:copy() end
	return copies
end

local function advance(world, player, springs, input)
	for _, tr in ipairs(springs) do tr:apply_pending_claim() end
	player:update(dt, input, world:layout(), world:doors(), springs)
	for _, tr in ipairs(springs) do tr:task_step() end
end

-- Times are relative to takeoff (or to the current airborne pose). Never
-- return a speculative exit if the real arc hits a wall or a closed door.
local function land(world, player, springs, elapsed, dip, rise, dir, exits)
	local p, copies = player:copy(), copy_springs(springs)
	local input = { move_x = dir }
	for step = 1, 64 do
		advance(world, p, copies, input)
		input.move_x = 0
		if p:is_on_floor() then
			local index = p:find_floor_segment_at(world:layout(), p:wx(), p:uy())
			if index < 0 then return end
			exits[#exits + 1] = {
				segment = world:layout().floors[index + 1], wx = p:wx(), uy = p:uy(),
				shaft = p:shaft_idx(), side = p:facing_right() and 1 or -1,
				dip_sec = dip, rise_sec = rise, aim_sec = dir ~= 0 and elapsed or nil,
				duration_sec = elapsed + step * dt,
			}
			return
		end
		if p:state() ~= "trampoline_rise" and p:state() ~= "bounce_to_floor" then return end
	end
end

function M.exits(world, actor)
	local p = actor:copy()
	local house, springs = world:layout(), copy_springs(world:trampolines())
	local exits, neutral = {}, { move_x = 0 }
	local dip, rise, next_y, shaft
	-- Bound only the prediction, not the duration of play. Stop at the
	-- ceiling: the next bounce would be a separate decision.
	for step = 0, 384 do
		local elapsed = step * dt
		local state = p:state()
		if not dip and state == "trampoline_dip" then dip = elapsed end
		if state == "trampoline_rise" or state == "bounce_to_floor" then
			if not rise then
				rise = elapsed
				shaft = layout.rise_shaft_view(house, p:shaft_idx(), springs)
				next_y = shaft.bottom_floor_uy
			end
			if p:rise_aim_dir() ~= 0 or state == "bounce_to_floor" then
				land(world, p, springs, elapsed, dip, rise, 0, exits)
				break
			end
			while next_y > p:uy() do next_y = next_y - spacing end
			if next_y < shaft.top_floor_uy then break end
			if M.can_aim(p, next_y) then
				for dir = -1, 1, 2 do
					if layout.find_exit_floor_segment(house, shaft, dir, next_y) >= 0 then
						land(world, p, springs, elapsed, dip, rise, dir, exits)
					end
				end
				next_y = next_y - spacing
			end
		elseif state == "ceiling_bounce" or state == "wall_rebound" or p:fell_through() or p:is_on_floor() then
			break
		end
		advance(world, p, springs, neutral)
	end
	return exits
end

return M
