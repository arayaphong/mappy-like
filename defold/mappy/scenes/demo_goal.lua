-- Pick a reachable collectible at a decision point, not on every input.
-- Costs are in seconds. Keep the old goal when travel times are close.
local tactics = require "mappy.scenes.demo_tactics"
local dt = require("mappy.core.constants").kSimStepSec
local Goal = {}
Goal.__index = Goal

local function exit_cost(routes, world, path, x)
	local floor = path.destination
	local onward = path.legs[#path.legs].walk.dir
	local best = 1.5
	for dir = -1, 1, 2 do
		local shaft = routes:ledge(floor, dir)
		if shaft and world:trampolines()[shaft.id + 1]:bounce_count() < 3 then
			local distance = dir < 0 and x - floor.x_min or floor.x_max - x
			local turn = onward == -dir and 0.2 or 0
			best = math.min(best, turn + distance * dt * 0.25)
		end
	end
	return best
end

function Goal.new()
	return setmetatable({ visits = {} }, Goal)
end

local function choose(self, world, routes, segment, avoid_dir)
	routes:search(world, avoid_dir)
	local target, first, best
	-- Immediately after a pickup, prefer continuing along the corridor.
	-- This is a cost only: a sufficiently shorter return still wins.
	local reverse = self.target and self.target.collected and (world:mappy():facing_right() and -1 or 1)
	for _, item in ipairs(world:items():items()) do
		if not item.collected then
			local d = item.def
			local path = routes:to(d.wx, d.uy, item)
			if path then
				local cost = path.duration_sec
				if d.pair_id == world:items():active_blink_pair() and tactics.safe_pair(world, segment, path, item) then
					-- Preserve momentum immediately after a pickup.
					cost = cost - (path.legs[1].walk.dir == reverse and 0.25 or 0.75)
				end
				if path.legs[1].walk.dir == reverse then cost = cost + 1.0 end
				if self.remaining > 1 then cost = cost + exit_cost(routes, world, path, d.wx) end
				if self.target == item then cost = cost - 0.4 end
				if not best or cost < best then
					target, first, best = item, path.legs[1], cost
				end
			end
		end
	end
	return target, first
end

-- Remember the outgoing edge until a pickup. Penalize a failed crossing
-- by trying the other first move, even when only one target remains.
function Goal:plan(world, routes, segment, blocked)
	local remaining = world:items():remaining_count()
	if remaining ~= self.remaining then
		self.visits, self.remaining = {}, remaining
	end
	if remaining == 0 then
		self.target = nil
		return
	end
	local visits = self.visits[segment] or {}
	self.visits[segment] = visits
	local target, leg = choose(self, world, routes, segment, blocked)
	if leg and not blocked then
		local dir = leg.walk.dir
		if visits[dir] and visits[dir] >= 2 then
			local other, detour = choose(self, world, routes, segment, dir)
			if detour then target, leg = other, detour end
			visits[dir] = nil
		end
	end
	if leg then
		local dir = leg.walk.dir
		visits[dir] = (visits[dir] or 0) + 1
	end
	self.target = target
	return leg
end

return Goal
