-- Local decisions for the attract player. Only the world acts on these inputs.
local player_input = require("mappy.core.control_events").player_input
local layout = require "mappy.world.mansion_layout"
local cat_rules = require "mappy.world.cat_rules"
local Goal = require "mappy.scenes.demo_goal"
local Routes = require "mappy.scenes.demo_routes"
local flight = require "mappy.scenes.demo_flight"
local abs = math.abs

local Controls = {}
Controls.__index = Controls

function Controls.new()
	return setmetatable({ input_ = player_input(), reason = "wait", goal_ = Goal.new() }, Controls)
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

function Controls:routes(world)
	if not self.routes_ or self.routes_.house ~= world:layout() then
		self.routes_ = Routes.new(world:layout())
	end
	return self.routes_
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
	-- Follow one walk and the ensuing flight. Re-evaluate at the next
	-- landing or pickup, or sooner if movement has actually stopped.
	local routes = self:routes(world)
	local blocked
	if self.last_x_ == x and self.last_dir_ and self.last_dir_ ~= 0 then
		self.still_ = self.still_ + 1
		if self.still_ >= 6 then
			blocked = self.last_dir_
			self.leg_, self.retreat_, self.still_ = nil, nil, 0
		end
	else
		self.still_ = 0
	end
	self.last_x_ = x
	if self.retreat_ then return self.retreat_, "retreat" end
	self.avoid_ = nil
	if self.retry_ and self.retry_ > 0 then
		self.retry_ = self.retry_ - 1
		return 0, "wait"
	end
	local goal = self.goal_
	if not self.leg_ or (goal.target and goal.target.collected) then
		self.leg_ = goal:plan(world, routes, segment, blocked)
	end
	local dir, reason
	if self.leg_ then
		dir = self.leg_.walk.dir
		reason = self.leg_.flight and "route" or "item"
	elseif goal.remaining == 0 then
		dir = player:facing_right() and 1 or -1
		if not routes:ledge(segment, dir) then dir = -dir end
		return dir, "ledge"
	else
		self.retry_ = 10
		return 0, "wait"
	end
	if dir ~= 0 and cat_ahead(world, x, y, dir) and routes:ledge(segment, -dir) then
		self.leg_ = nil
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
	local exit = self.leg_ and self.leg_.flight
	if exit and exit.shaft == player:shaft_idx() and player:uy() >= exit.uy then
		if not flight.can_aim(player, exit.uy) then return 0, "rise" end
		if not cat_ahead(world, player:wx(), exit.uy, exit.side) then return exit.side, "exit" end
		self.leg_ = nil
	end
	for y = shaft.bottom_floor_uy, shaft.top_floor_uy, -cat_rules.kFloorSpacing do
		if flight.can_aim(player, y) then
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
		if self.airborne_ then
			self.leg_, self.airborne_, self.last_x_, self.retry_ = nil, false, nil, nil
		end
		input.move_x, self.reason = walk(self, world, p)
		self.last_dir_ = input.move_x
		if Routes.should_open(world, p, input.move_x) then
			input.action_door, self.reason = true, "open"
		end
	else
		self.retreat_, self.airborne_ = nil, true
		if p:state() == "trampoline_rise" then
			input.move_x, self.reason = rise(self, world, p)
		end
	end
	return input
end

return Controls
