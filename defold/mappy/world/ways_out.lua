-- Which ways are open to Mappy on his floor. The skills that save him decide with this
-- (docs/skills-plan.md).
local layout = require "mappy.world.mansion_layout"
local rules = require "mappy.world.cat_rules"
local abs = math.abs
local kCatLayoutOffsetX = rules.kCatLayoutOffsetX
local M = {}

local kCloseUpPx = 8.0

function M.on_floor(actor, uy) return abs(actor:uy() - uy) <= 2.0 end

-- From Mappy, or from wx on his floor, to the nearest shaft on one side. nil with a wall at the end.
function M.shaft_distance(world, dir, from_wx)
	local wx, uy = from_wx or world.mappy_:wx(), world.mappy_:uy()
	local nearest
	for _, s in ipairs(world.layout_.shafts) do
		if layout.shaft_serves_floor(s, uy) and layout.shaft_has_floor_on_side(s, -dir) then
			local edge = dir > 0 and s.left_ledge_wx or s.right_ledge_wx
			local distance = (edge - wx) * dir
			if distance >= -1.0 and (not nearest or distance < nearest) then nearest = distance end
		end
	end
	return nearest
end

-- A catch settles a step after the touch, and by then the two can have passed through each other.
-- So the side of a cat this close is the one it had when they touched. The same goes for Goro, who
-- can turn to an item in that step.
function M.note_sides(world)
	local sides, hunting = world.touch_sides_, world.touch_hunting_
	for i, cat in ipairs(world.cats_) do
		local dx = cat:wx() - kCatLayoutOffsetX - world.mappy_:wx()
		if abs(dx) < 1e-6 then dx = -cat:move_dir() end
		sides[i], hunting[i] = dx < 0 and -1 or 1, cat:is_hunting()
	end
end

-- Side and distance, as seen from Mappy. index: of a cat, while a catch settles.
local function side_of(world, wx, index)
	local dx = wx - world.mappy_:wx()
	if index and abs(dx) <= kCloseUpPx then return world.touch_sides_[index] or 1, 0.0 end
	return dx < 0 and -1 or 1, abs(dx)
end

function M.cat_side(world, cat, index)
	return side_of(world, cat:wx() - kCatLayoutOffsetX, index)
end

function M.is_shut(world, dir)
	local distance = M.shaft_distance(world, dir)
	if not distance then return true end
	local uy = world.mappy_:uy()
	for i, cat in ipairs(world.cats_) do
		if M.on_floor(cat, uy) then
			local side, dx = M.cat_side(world, cat, i)
			local hunts = cat:is_hunting() or dx <= 0.0 and world.touch_hunting_[i]
			if side == dir and dx <= distance and hunts then return true end
		end
	end
	local coin = world.gosenzo_
	if not coin:is_walking() or not M.on_floor(coin, uy) then return false end
	local side, dx = side_of(world, coin:wx())
	return side == dir and dx <= distance
end

return M
