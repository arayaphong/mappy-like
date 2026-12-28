-- Routes belong to one mansion. Keep the ledges across decisions but use
-- current door, trap and trampoline states when expanding the graph.
local dt = require("mappy.core.constants").kSimStepSec
local layout = require "mappy.world.mansion_layout"
local World = require "mappy.world.mansion_world"
local doors = require "mappy.world.mansion_doors"
local flight = require "mappy.scenes.demo_flight"
local abs = math.abs
local Routes = {}
Routes.__index = Routes

function Routes.new(house)
	local edges = {}
	for _, segment in ipairs(house.floors) do
		local sides = {}
		edges[segment] = sides
		for dir = -1, 1, 2 do
			local x = dir < 0 and segment.x_min or segment.x_max
			local shaft = layout.find_ledge_shaft(house, x, segment.uy, dir, 0)
			if shaft then sides[dir] = shaft end
		end
	end
	return setmetatable({
		house = house, edges = edges, connections = {}, flights = {},
		springs = {}, doors = {}, blocking = {}, traps = {},
	}, Routes)
end

function Routes:ledge(segment, dir)
	return self.edges[segment][dir]
end

-- Press before reaching a closed hinge. The previous facing determines
-- which door receives the press, even when the player turns this step.
function Routes.should_open(world, player, dir)
	if dir == 0 or player:facing_right() ~= (dir > 0) then return false end
	local door = world:doors()[world:door_for_press(player:facing_right()) + 1]
	return door ~= nil and door:is_closed() and abs(door:hinge_wx() - player:wx()) <= 36
end

-- Walk in an isolated, enemy-free probe. Only the doors on this level can
-- block the stride. Use the same swing clock, foot checks and button rules
-- as the player. Treat an existing hole as blocked until it actually closes.
local function walk(self, from, dir, target)
	if dir == 0 then return { dir = 0, duration_sec = 0 } end
	local w, probe = self.world, self.probe
	local p, y = w:mappy():copy(), from.segment.uy
	p:spawn(from.wx, y, from.right, 0)
	probe.mappy_, probe.layout_ = p, self.house
	probe.camera_, probe.door_timer_ = w:camera():copy(), w:door_timer():copy()
	probe.camera_:unlock()
	probe.camera_:follow(from.wx)
	local row, traps = {}, {}
	probe.doors_, probe.trap_floors_ = row, traps
	for i, trap in ipairs(w:trap_floors()) do traps[i] = trap:copy() end
	for _, d in ipairs(w:doors()) do
		if abs(d:floor_uy() - y) < 6 then
			local copy = d:copy()
			copy.timer_ = probe.door_timer_
			row[#row + 1] = copy
		end
	end
	local input, leg = { move_x = dir }, { dir = dir }
	local limit = math.ceil(from.segment.x_max - from.segment.x_min) + 16
	for step = 1, limit do
		probe.door_timer_:advance(dt)
		local right = p:facing_right()
		local press = Routes.should_open(probe, p, dir)
		local before = p:wx()
		p:update(dt, input, self.house, row, probe:trampolines())
		probe:check_mappy_on_trap_floors()
		if press then
			doors.apply_press(probe, right)
			leg.presses = leg.presses or {}
			leg.presses[#leg.presses + 1] = step
		end
		if not p:is_on_floor() then
			if target or p:state() ~= "hop_off_ledge" then return end
			leg.duration_sec = step * dt
			return leg, p
		end
		if target and (p:wx() - target) * dir >= -1e-6 then
			leg.duration_sec = step * dt
			return leg
		end
		if before == p:wx() and not press then return end
		for _, door in ipairs(row) do door:update(dt, probe.door_events_) end
		probe.camera_:follow(p:wx())
	end
end

function Routes:cross_trap(world, segment, dir, trap)
	self.world, self.probe = world, self.probe or World.new()
	local p = world:mappy()
	local leg, actor = walk(self, { segment = segment, wx = p:wx(), right = p:facing_right() }, dir)
	if not leg then return false end
	for i, original in ipairs(world:trap_floors()) do
		if original == trap and self.probe:trap_floors()[i]:state() == "open" then
			return #flight.exits(world, actor) > 0
		end
	end
	return false
end

-- Each side of a segment has a distinct landing position. Keeping only
-- the fastest arrival per floor would discard short onward connections.
local function offer(self, parent, walk_leg, exits)
	for _, exit in ipairs(exits) do
		local side = exit.side
		local arrivals = self.arrivals[exit.segment]
		local cost = parent.duration_sec + walk_leg.duration_sec + exit.duration_sec
		local prev = arrivals[side]
		if not prev or cost < prev.duration_sec then
			local node = {
				segment = exit.segment, wx = exit.wx, right = side > 0, duration_sec = cost,
				parent = parent, walk = walk_leg, flight = exit,
			}
			if prev then prev.replaced = true end
			arrivals[side] = node
			self.nodes[#self.nodes + 1] = node
		end
	end
end

local function cheapest(nodes)
	local best
	for _, node in ipairs(nodes) do
		if not node.done and not node.replaced and (not best or node.duration_sec < best.duration_sec) then best = node end
	end
	return best
end

-- A broken upper spring can change the exits from every takeoff in
-- that column. A moving panel affects its own floor and nearby landings.
local function invalidate(self, y, x, radius)
	if x then
		for shaft in pairs(self.flights) do
			if abs(shaft.actor_center_wx - x) <= radius then self.flights[shaft] = nil end
		end
	end
	for segment in pairs(self.connections) do
		local sides = self.edges[segment]
		if segment.uy == y
			or (x and sides[-1] and abs(sides[-1].actor_center_wx - x) <= radius)
			or (x and sides[1] and abs(sides[1].actor_center_wx - x) <= radius) then
			self.connections[segment] = nil
		end
	end
end

local function refresh(self, w)
	for i, tr in ipairs(w:trampolines()) do
		-- The hop takes longer than an active dip. An ordinary bounce
		-- cannot change the exits until the next contact could tear it.
		local count = tr:bounce_count()
		if count < 3 then count = count == 2 and tr:bouncer() ~= 0 and 2 or 0 end
		if self.springs[i] ~= count then
			invalidate(self, nil, self.house.shafts[i].actor_center_wx, 3)
			self.springs[i] = count
		end
	end
	for i, door in ipairs(w:doors()) do
		local state = door:is_closed() and "closed" or door:is_open() and "open" or "moving"
		if door:is_power() then state = state .. "_power" end
		if self.doors[i] ~= state or door:is_opening() or door:is_closing() then
			invalidate(self, door:floor_uy())
			self.doors[i] = state
		end
		-- Only a shut ordinary door can interrupt a landing (mappy_shaft).
		local blocks = not door:is_power() and door:mappy_swing_frame() == 0
		if self.blocking[i] ~= blocks then
			invalidate(self, nil, door:hinge_wx(), 40)
			self.blocking[i] = blocks
		end
	end
	for i, trap in ipairs(w:trap_floors()) do
		if self.traps[i] ~= trap:state() then
			invalidate(self, trap:floor_uy())
			self.traps[i] = trap:state()
		end
	end
end

-- Only cache edges starting at a fixed landing. Never reuse a run-up
-- from the player's previous position. A failed crossing is cached too.
local function connections(self, node)
	local flights = self.flights
	local segment = node.segment
	local stored = self.connections[segment]
	if not stored then
		stored = {}
		self.connections[segment] = stored
	end
	if node.flight and stored[node.right] then return stored[node.right] end
	local links = {}
	for dir = -1, 1, 2 do
		local shaft = self:ledge(segment, dir)
		if shaft then
			local leg, actor = walk(self, node, dir)
			if leg and actor:shaft_idx() == shaft.id then
				local levels = flights[shaft] or {}
				flights[shaft] = levels
				local y = segment.uy
				levels[y] = levels[y] or flight.exits(self.world, actor)
				links[#links + 1] = { walk = leg, exits = levels[y] }
			end
		end
	end
	if node.flight then stored[node.right] = links end
	return links
end

-- Dijkstra from the actual pose. Search once per decision and query any
-- number of destinations before advancing the world. Flight after a hop
-- depends on the shaft and takeoff level, not on the length of the run-up.
local function begin(self, world, avoid_dir)
	assert(world:layout() == self.house)
	refresh(self, world)
	self.world, self.avoid_dir = world, avoid_dir
	self.probe = self.probe or World.new()
	self.nodes, self.arrivals = {}, {}
	for _, f in ipairs(self.house.floors) do self.arrivals[f] = {} end
	local player = world:mappy()
	local start = { duration_sec = 0 }
	if player:is_on_floor() then
		local i = player:find_floor_segment_at(self.house, player:wx(), player:uy())
		if i < 0 then return self end
		start.segment, start.wx, start.right = self.house.floors[i + 1], player:wx(), player:facing_right()
		self.nodes[1] = start
	elseif player:is_visible() then
		offer(self, start, { dir = 0, duration_sec = 0 }, flight.exits(world, player))
	end
end

local function expand(self)
	local node = cheapest(self.nodes)
	if not node then return false end
	node.done = true
	for _, link in ipairs(connections(self, node)) do
		if node.parent or link.walk.dir ~= self.avoid_dir then
			offer(self, node, link.walk, link.exits)
		end
	end
	return true
end

-- Spread the first search over the entrance. Keep only reusable landing
-- connections. The first real decision always starts from the live pose.
function Routes:prepare(world)
	if self.prepared then return end
	if not self.warming then
		begin(self, world)
		self.warming = true
	end
	for _ = 1, 2 do
		if not expand(self) then
			self.warming, self.prepared = nil, true
			break
		end
	end
end

function Routes:search(world, avoid_dir)
	self.warming = nil
	begin(self, world, avoid_dir)
	while expand(self) do end
	return self
end

-- Item positions are fixed within a layout. Cache the final walk from
-- each landing together with its other connections, never from a live pose.
local function approach(self, node, wx, item)
	local dir = wx == node.wx and 0 or (wx < node.wx and -1 or 1)
	if not node.parent and dir == self.avoid_dir then return end
	if not item or not node.flight then return walk(self, node, dir, wx) end
	local links = self.connections[node.segment][node.right]
	if links[item] == nil then links[item] = walk(self, node, dir, wx) or false end
	return links[item]
end

function Routes:to(wx, uy, item)
	local best, tail, cost
	for _, node in ipairs(self.nodes) do
		local f = node.segment
		if not node.replaced and f.uy == uy and wx >= f.x_min and wx <= f.x_max and (not cost or node.duration_sec < cost) then
			local leg = approach(self, node, wx, item)
			if leg and (not cost or node.duration_sec + leg.duration_sec < cost) then
				best, tail, cost = node, leg, node.duration_sec + leg.duration_sec
			end
		end
	end
	if not best then return end
	local destination = best.segment
	local legs = { { walk = tail } }
	while best.parent do
		table.insert(legs, 1, { walk = best.walk, flight = best.flight })
		best = best.parent
	end
	return { duration_sec = cost, legs = legs, destination = destination }
end

return Routes
