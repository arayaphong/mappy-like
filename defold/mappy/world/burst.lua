-- The power burst: it goes off by itself when a cat has caught Mappy and both ways out
-- are closed. Every cat of this floor in the picture is knocked away from Mappy
-- (docs/skills-plan.md, D110 in defold/divergences.yaml).
local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local ways = require "mappy.world.ways_out"
local adrenaline = require "mappy.world.adrenaline"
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

function M.is_cornered(world)
	return ways.is_shut(world, -1) and ways.is_shut(world, 1)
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
		if cat:is_knockable() and ways.on_floor(cat, burst.uy) and sx + kCatW > 0.0 and sx < kRefW then
			local dx = cat:wx() - kCatLayoutOffsetX - burst.wx
			local dir = first and ways.cat_side(world, cat, i) or dx < 0 and -1 or 1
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
		or mappy:fell_through() or not mappy:is_still_on_floor()
		-- A cat that stops a run has just hopped in front of him, with the others right behind.
		or not (adrenaline.is_running(world) or M.is_cornered(world)) then
		return false
	end
	adrenaline.stop(world)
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
