-- Local decisions for the attract player. Only the world acts on these inputs.
local player_input = require("mappy.core.control_events").player_input
local doors = require "mappy.scenes.demo_doors"
local danger = require "mappy.scenes.demo_danger"
local tactics = require "mappy.scenes.demo_tactics"
local dt = require("mappy.core.constants").kSimStepSec
local Goal = require "mappy.scenes.demo_goal"
local Routes = require "mappy.scenes.demo_routes"
local flight = require "mappy.scenes.demo_flight"
local abs = math.abs
-- About 115 ms between steering decisions. Door and exit inputs still
-- use the current pose every step.
local reaction_steps = 6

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

-- Check again during a retreat. Running into a second pursuer can be
-- worse than briefly letting it pass the edge.
local function steer(self, world, routes, segment, x, dir, reason)
	if self.check_ and self.check_ > 0 then
		self.check_ = self.check_ - 1
		return self.steer_, self.reason_
	end
	local front = danger.safe_time(world, segment, x, dir, 0)
	local trapped = not self.retreat_ and danger.closing_in(world, routes, segment, x, dir)
	if front < 0.32 or trapped then
		local escape = routes:ledge(segment, -dir) and not tactics.open_ahead(world, segment, x, -dir)
		local back = escape and danger.safe_time(world, segment, x, -dir, 0) or 0
		local wait = danger.safe_time(world, segment, x, 0, 0)
		if back == math.huge or back > math.max(wait, front) then
			self.leg_ = nil
			self.retreat_, self.avoid_ = -dir, segment
			dir, reason = -dir, "retreat"
		elseif wait > front then
			dir, reason = 0, "wait"
		end
	end
	self.check_, self.steer_, self.reason_ = reaction_steps, dir, reason
	return dir, reason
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
	if self.retreat_ then return steer(self, world, routes, segment, x, self.retreat_, "retreat") end
	self.avoid_ = nil
	if self.trap_ and (blocked or self.trap_:state() ~= "armed") then
		self.trap_, self.check_ = nil, nil
	end
	if #world:trap_floors() > 0 and not self.trap_ and not blocked and (not self.check_ or self.check_ == 0) then
		self.lure_, self.trap_ = tactics.lure(world, routes, segment)
	end
	if self.trap_ then
		self.leg_ = nil
		return steer(self, world, routes, segment, x, self.lure_, "trap")
	end
	if self.retry_ and self.retry_ > 0 then
		self.retry_ = self.retry_ - 1
		return 0, "wait"
	end
	local goal = self.goal_
	if not self.leg_ or (goal.target and goal.target.collected) then
		self.check_ = nil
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
	return steer(self, world, routes, segment, x, dir, reason)
end

-- Forecast the landing time for each actual opening once per ascent.
-- Recheck threats just before the one input that locks the direction.
local function rise(self, world, player)
	if player:rise_aim_dir() ~= 0 then return 0, "committed" end
	if not self.exits_ then
		self.exits_, self.elapsed_ = flight.exits(world, player), 0
		self.bell_ = tactics.reachable_bell(world, player)
		self.dropping_ = false
	end
	local elapsed = self.elapsed_
	self.elapsed_ = elapsed + dt
	local plan = self.leg_ and self.leg_.flight
	local urgent = danger.shaft_risk(world, player, 0.35)
	if not urgent and self.bell_ and #self.exits_ > 0 then
		-- Commit for this rise. Gosenzo still overrides the detour.
		self.dropping_ = self.dropping_ or tactics.drop_bell(world, player, self.bell_)
		if self.dropping_ and self.bell_:state() == "hanging" then return 0, "bell" end
	end
	local best, distance, fallback, longest
	for _, exit in ipairs(self.exits_) do
		if exit.aim_sec and abs(exit.aim_sec - elapsed) < dt / 2 then
			local arrival = exit.duration_sec - elapsed
			local safe = danger.safe_time(world, exit.segment, exit.wx, exit.side, arrival)
			if danger.shared_exit(world, exit, arrival) then safe = 0 end
			local last = exit.uy == self.exits_[#self.exits_].uy
			local must_leave = urgent or (last and world:trampolines()[exit.shaft + 1]:bounce_count() >= 3)
			if safe >= 0.5 then
				if plan and plan.uy == exit.uy and plan.side == exit.side then return exit.side, "exit" end
				local dx = nearest_item(world, exit.segment, player:wx())
				if urgent or last or (dx and exit.segment ~= self.avoid_) then
					local cost = dx and abs(dx) or math.huge
					if not best or cost < distance then best, distance = exit, cost end
				end
			elseif must_leave and (not fallback or safe > longest) then
				fallback, longest = exit, safe
			end
		end
	end
	if best and (urgent or not plan or best.uy <= plan.uy or fallback) then return best.side, "exit" end
	if fallback then return fallback.side, "exit" end
	return 0, "rise"
end

function Controls:current(world)
	local p, input = world:mappy(), self.input_
	input.move_x, input.action_door, self.reason = 0, false, "wait"
	if p:is_on_floor() then
		if self.airborne_ then
			self.leg_, self.airborne_, self.last_x_, self.retry_ = nil, false, nil, nil
		end
		local held = self.wait_door_
		if held and (held:is_opening() or held:is_closing()) then
			self.last_dir_ = 0
			return input
		end
		self.wait_door_ = nil
		input.move_x, self.reason = walk(self, world, p)
		local action, door = doors.decide(world, input.move_x)
		if action == "wait" then
			input.move_x, self.reason = 0, "wait"
		elseif action == "dodge" then
			input.move_x, self.reason = p:facing_right() and -1 or 1, action
		elseif action then
			if action == "backstep" then
				input.move_x, self.wait_door_ = -input.move_x, door
			end
			input.action_door, self.reason = true, action
			-- Allow the swing to displace a cat before turning away.
			self.check_ = reaction_steps
		end
		self.last_dir_ = input.move_x
	else
		self.retreat_, self.trap_, self.airborne_ = nil, nil, true
		if p:state() ~= "trampoline_rise" then
			self.exits_ = nil
		else
			input.move_x, self.reason = rise(self, world, p)
		end
	end
	return input
end

return Controls
