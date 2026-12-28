-- Local decisions for the attract player. Only the world acts on these inputs.
local player_input = require("mappy.core.control_events").player_input
local layout = require "mappy.world.mansion_layout"
local cat_rules = require "mappy.world.cat_rules"
local abs = math.abs

local Controls = {}
Controls.__index = Controls

function Controls.new()
	return setmetatable({ input_ = player_input(), reason = "wait" }, Controls)
end

local function nearest_item(world, segment, x)
	local nearest
	for _, item in ipairs(world:items():items()) do
		local d = item.def
		if not item.collected and d.uy == segment.uy and d.wx >= segment.x_min and d.wx <= segment.x_max then
			local dx = d.wx - x
			if not nearest or abs(dx) < abs(nearest) then nearest = dx end
		end
	end
	return nearest
end

local function has_exit(house, segment, dir)
	local edge = dir < 0 and segment.x_min or segment.x_max
	return layout.find_ledge_shaft(house, edge, segment.uy, dir, 0) ~= nil
end

local function cat_ahead(world, x, y, dir)
	for _, cat in ipairs(world:cats()) do
		if cat:is_walking() and cat:uy() == y then
			local gap = (cat:wx() - cat_rules.kCatLayoutOffsetX - x) * dir
			if gap >= 0 and gap <= 32 then return true end
		end
	end
	return false
end

local function walk(self, world, player)
	local house, x, y = world:layout(), player:wx(), player:uy()
	local segment = house.floors[player:find_floor_segment_at(house, x, y) + 1]
	if not segment then return 0, "wait" end
	-- Keep a retreat until the ledge, avoiding repeated turns at the same pickup.
	if self.retreat_ then return self.retreat_, "retreat" end
	self.avoid_ = nil
	local dx = nearest_item(world, segment, x)
	local dir = player:facing_right() and 1 or -1
	local reason = "ledge"
	if dx then
		dir = dx < 0 and -1 or 1
		reason = "item"
	elseif not has_exit(house, segment, dir) then
		dir = -dir
	end

	if cat_ahead(world, x, y, dir) and has_exit(house, segment, -dir) then
		self.retreat_, self.avoid_ = -dir, segment
		return -dir, "retreat"
	end
	return dir, reason
end

-- The first sideways input during a rise locks the direction. Release the
-- stick past empty openings and take the last opening if none has an item.
local function rise(self, world, player)
	if player:rise_aim_dir() ~= 0 then return 0, "committed" end
	local house = world:layout()
	local shaft = layout.rise_shaft_view(house, player:shaft_idx(), world:trampolines())
	for y = shaft.bottom_floor_uy, shaft.top_floor_uy, -cat_rules.kFloorSpacing do
		local gap = player:uy() - y
		if gap >= 0 and gap <= 16 then
			local dir, distance
			for side = -1, 1, 2 do
				local i = layout.find_exit_floor_segment(house, shaft, side, y)
				local segment = house.floors[i + 1]
				local last = y == shaft.top_floor_uy
				if segment and (last or segment ~= self.avoid_) and not cat_ahead(world, player:wx(), y, side) then
					local dx = nearest_item(world, segment, player:wx())
					if dx and (not distance or abs(dx) < distance) then
						dir, distance = side, abs(dx)
					elseif not dir and last then
						dir = side
					end
				end
			end
			if dir then return dir, "exit" end
		end
	end
	return 0, "rise"
end

function Controls:current(world)
	local p, input = world:mappy(), self.input_
	input.move_x, input.action_door, self.reason = 0, false, "wait"
	if p:is_on_floor() then
		input.move_x, self.reason = walk(self, world, p)
		-- Press before reaching a closed hinge. A press uses the previous facing.
		if input.move_x ~= 0 and p:facing_right() == (input.move_x > 0) then
			local door = world:doors()[world:door_for_press(p:facing_right()) + 1]
			if door and door:is_closed() and abs(door:hinge_wx() - p:wx()) <= 36 then
				input.action_door, self.reason = true, "open"
			end
		end
	else
		self.retreat_ = nil
		if p:state() == "trampoline_rise" then
			input.move_x, self.reason = rise(self, world, p)
		end
	end
	return input
end

return Controls
