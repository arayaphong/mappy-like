-- Optional opportunities. All forecasts use the visible world or copies.
local danger = require "mappy.scenes.demo_danger"
local rules = require "mappy.world.cat_rules"
local M = {}

-- The bonus is lost if a different pickup happens anywhere along the way.
function M.safe_pair(world, segment, path, target)
	local x, arrival = world:mappy():wx(), 0
	for _, leg in ipairs(path.legs) do
		local walk, exit = leg.walk, leg.flight
		local finish = target.def.wx
		if exit then finish = walk.dir < 0 and segment.x_min or segment.x_max end
		for _, item in ipairs(world:items():items()) do
			local d = item.def
			if item ~= target and not item.collected and d.uy == segment.uy
				and d.wx - d.pickup_left_ext <= math.max(x, finish)
				and d.wx + d.pickup_right_ext >= math.min(x, finish) then return false end
		end
		if danger.safe_time(world, segment, x, walk.dir, arrival) < walk.duration_sec + 0.25 then return false end
		if exit then
			arrival = arrival + walk.duration_sec + exit.duration_sec
			if danger.shared_exit(world, exit, arrival) then return false end
			x, segment = exit.wx, exit.segment
		end
	end
	return true
end

-- A neutral rise reaches the bell but costs another bounce. Never spend
-- the last usable bounce or chase a cat already committed to a landing.
function M.reachable_bell(world, player)
	local shaft = world:layout().shafts[player:shaft_idx() + 1]
	for _, bell in ipairs(world:bells()) do
		if bell:state() == "hanging" then
			local probe = bell:copy()
			probe:step(player:wx(), shaft.ceiling_bounce_uy)
			if probe:state() == "falling" then return bell end
		end
	end
end

function M.drop_bell(world, player, bell)
	local shaft = player:shaft_idx()
	if bell:state() ~= "hanging" or world:trampolines()[shaft + 1]:bounce_count() >= 3 then return false end
	for _, cat in ipairs(world:cats()) do
		local state = cat:state()
		if cat.shaft_idx_ == shaft and cat:uy() >= bell:uy()
			and (state == "shaft_fall" or state == "trampoline_dip" or state == "trampoline_rise") then
			return true
		end
	end
	return false
end

local function followed(world, segment, x, dir)
	for _, cat in ipairs(world:cats()) do
		local cx = cat:wx() - rules.kCatLayoutOffsetX
		if cat:is_walking() and cat:move_dir() == dir and cat:uy() == segment.uy
			and cx >= segment.x_min and cx <= segment.x_max and (x - cx) * dir > 6 then return true end
	end
	return false
end

-- Emergency steering can discard a planned route. Check the corridor
-- again before reversing into the hole just opened behind the player.
function M.open_ahead(world, segment, x, dir)
	for _, trap in ipairs(world:trap_floors()) do
		if trap:state() == "open" and trap:floor_uy() == segment.uy then
			local left = trap:column() * 8
			local right = left + 16
			if dir < 0 and left < x and right > segment.x_min then return true end
			if dir > 0 and right > x and left < segment.x_max then return true end
		end
	end
	return false
end

-- Lure only a walker approaching the panels from behind. Check the run
-- all the way to a usable shaft, including doors and existing holes.
function M.lure(world, routes, segment)
	local x = world:mappy():wx()
	for _, trap in ipairs(world:trap_floors()) do
		local panel = trap:column() * 8
		if trap:state() == "armed" and trap:floor_uy() == segment.uy
			and panel >= segment.x_min and panel <= segment.x_max then
			local dir = x < panel and 1 or -1
			local shaft = routes:ledge(segment, dir)
			if shaft and world:trampolines()[shaft.id + 1]:bounce_count() < 3
				and followed(world, segment, x, dir)
				and danger.safe_time(world, segment, x, dir, 0) == math.huge
				and routes:cross_trap(world, segment, dir, trap) then
				return dir, trap
			end
		end
	end
end

return M
