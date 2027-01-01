-- The power burst: it goes off by itself when a cat has caught Mappy and both ways out
-- are closed. Every cat of this floor in the picture is knocked away from Mappy
-- (docs/skills-plan.md, D110 in defold/divergences.yaml).
local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local layout = require "mappy.world.mansion_layout"
local rules = require "mappy.world.cat_rules"
local rumble = require "mappy.core.rumble_events"
local kRefW = constants.kRefW
local abs, max, min, floor, sin = math.abs, math.max, math.min, math.floor, math.sin
local kCatLayoutOffsetX = rules.kCatLayoutOffsetX
local M = {}

M.kWaveSec = 0.45 -- From Mappy to the edges of the picture.
M.kShowSec = 0.75
M.kNearPx = 8.0
local kShakeSec = 0.3
local kShakePerSec = 150.0
local kCatW = 16.0
local kCloseUpPx = 8.0

local function on_floor(actor, uy) return abs(actor:uy() - uy) <= 2.0 end

-- From Mappy to the nearest shaft on one side, or nil with a wall at the end of the floor.
local function shaft_distance(world, dir)
	local wx, uy = world.mappy_:wx(), world.mappy_:uy()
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
-- So the side of a cat this close is the one it had when they touched.
function M.note_sides(world)
	local sides = world.touch_sides_
	for i, cat in ipairs(world.cats_) do
		local dx = cat:wx() - kCatLayoutOffsetX - world.mappy_:wx()
		if abs(dx) < 1e-6 then dx = -cat:move_dir() end
		sides[i] = dx < 0 and -1 or 1
	end
end

-- Side and distance, as seen from Mappy. index: of a cat, while a catch settles.
local function side_of(world, actor, offset, index)
	local dx = actor:wx() - offset - world.mappy_:wx()
	if index and abs(dx) <= kCloseUpPx then return world.touch_sides_[index] or 1, 0.0 end
	return dx < 0 and -1 or 1, abs(dx)
end

local function in_the_way(world, actor, offset, dir, distance, index)
	local side, dx = side_of(world, actor, offset, index)
	return side == dir and dx <= distance
end

local function way_is_shut(world, dir)
	local distance = shaft_distance(world, dir)
	if not distance then return true end
	local uy = world.mappy_:uy()
	for i, cat in ipairs(world.cats_) do
		if cat:is_knockable() and not cat:draws_behind_items() and not cat:is_surprised()
			and on_floor(cat, uy) and in_the_way(world, cat, kCatLayoutOffsetX, dir, distance, i) then
			return true
		end
	end
	local coin = world.gosenzo_
	return coin:is_walking() and on_floor(coin, uy) and in_the_way(world, coin, 0.0, dir, distance)
end

function M.is_cornered(world)
	return way_is_shut(world, -1) and way_is_shut(world, 1)
end

-- The light starts at Mappy and slows down on its way, like the one in the picture.
function M.reach(sec, width)
	local left = 1.0 - min(1.0, max(0.0, sec) / M.kWaveSec)
	return M.kNearPx + width * (1.0 - left * left * left)
end

-- How far the light has to go on each side to leave the picture.
function M.width(center_sx, dir)
	return max(0.0, dir > 0 and kRefW - center_sx or center_sx) + M.kNearPx
end

-- first: in the step of the catch, when the sides noted at the touch still hold.
local function knock_cats(world, first)
	local burst, cam = world.burst_, world.camera_
	for i, cat in ipairs(world.cats_) do
		local sx = cam:sprite_to_screen_x(cat:wx())
		if cat:is_knockable() and on_floor(cat, burst.uy) and sx + kCatW > 0.0 and sx < kRefW then
			local dx = cat:wx() - kCatLayoutOffsetX - burst.wx
			local dir = first and side_of(world, cat, kCatLayoutOffsetX, i) or dx < 0 and -1 or 1
			if abs(dx) <= M.reach(burst.sec, M.width(burst.center_sx, dir)) then
				cat:hit_by_door(dir, true)
			end
		end
	end
end

-- Called with a settled catch. Returns whether the burst saved Mappy.
function M.try(world)
	local skills, mappy = world.skills_, world.mappy_
	if not skills or not skills:is_ready("burst") or not world.caught_by_cat_
		or mappy:fell_through() or not mappy:is_on_floor() or not M.is_cornered(world) then
		return false
	end
	skills:use("burst")
	world:clear_catch()
	world.burst_ = { sec = 0.0, wx = mappy:wx(), uy = mappy:uy(),
		center_sx = world.camera_:player_to_screen_x(mappy:wx()) + 8.0 }
	mappy:queue_rumble(rumble.PowerBurst)
	knock_cats(world, true)
	return true
end

function M.step(world, dt_sec)
	local burst = world.burst_
	if not burst then return end
	burst.sec = burst.sec + dt_sec
	burst.center_sx = world.camera_:player_to_screen_x(burst.wx) + 8.0
	if burst.sec <= M.kWaveSec + dt_sec then knock_cats(world) end
	if burst.sec >= M.kShowSec then world.burst_ = nil end
end

-- The picture trembles for a moment. Returns cam itself when it does not.
function M.shaken(world, cam)
	local burst = world.burst_
	if not burst or burst.sec >= kShakeSec then return cam end
	local shift = floor((1.0 - burst.sec / kShakeSec) * sin(burst.sec * kShakePerSec) + 0.5)
	if shift == 0 then return cam end
	local view = cam:copy()
	view:shift(shift)
	return view
end

-- One command; defold/main/renderer/effects.lua draws the light behind the cast.
function M.emit_draw(world, out, cam, held)
	local burst = world.burst_
	if not burst then return end
	local cmd = draw_commands.image_cmd(out)
	cmd.image = "fx/burst"
	cmd.rel_x = (cam:player_to_screen_x(burst.wx) + 8.0) / kRefW
	cmd.rel_y = cam.to_rel_y(burst.uy)
	cmd.motion_sec, cmd.motion_held = burst.sec, held
	out.sprites[#out.sprites + 1] = cmd
end

return M
