-- Adrenaline: a cat has caught Mappy, but the way he faces is open to the next shaft. He runs
-- there by himself, through every door, and hops in (docs/skills-plan.md, D112 in
-- defold/divergences.yaml). It waits for the catch, so a chase he can win on foot never costs it.
local draw_commands = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local rumble = require "mappy.core.rumble_events"
local ways = require "mappy.world.ways_out"
local kRefW = constants.kRefW
local abs = math.abs
local M = {}

M.kFadeSec = 0.35 -- The light after he has left the floor.
-- Far enough for a door to be open when he gets there.
local kDoorAheadPx = 56.0
-- A door at the very edge still stands in front of him.
local kBodyPx = 16.0
-- A coin this close takes him before he is away.
local kCoinPx = 8.0

-- Twice his walk, and always well ahead of the cats.
local function run_speed(world)
	local speed = 2.0 * world.mappy_.walk_speed_px_per_sec_
	for _, cat in ipairs(world.cats_) do
		speed = math.max(speed, 1.4 * cat.walk_speed_px_per_sec_)
	end
	return speed
end

local function coin_is_on_him(world)
	local coin, mappy = world.gosenzo_, world.mappy_
	return coin:is_walking() and ways.on_floor(coin, mappy:uy()) and abs(coin:wx() - mappy:wx()) <= kCoinPx
end

function M.is_running(world)
	return world.run_ ~= nil and not world.run_.left_sec
end

-- Called with a settled catch. Returns whether he got away.
function M.try(world)
	local skills, mappy = world.skills_, world.mappy_
	local dir = mappy:facing_right() and 1 or -1
	-- Caught on the very edge: he is in the hop already, and only has to get away with it.
	local hops = mappy:state() == "hop_off_ledge"
	if not skills or not skills:is_ready("adrenaline") or not world.caught_by_cat_ or M.is_running(world)
		or mappy:fell_through() or not (hops or mappy:is_still_on_floor()) or coin_is_on_him(world)
		or not hops and ways.is_shut(world, dir) then
		return false
	end
	local run = { sec = 0.0, dir = dir, from_wx = mappy:wx(), wx = mappy:wx(), uy = mappy:uy(), passed = {},
		to_wx = mappy:wx() + dir * (hops and 0.0 or ways.shaft_distance(world, dir)),
		input = { move_x = dir, action_door = false } }
	for _, cat in ipairs(world.cats_) do
		run.passed[cat] = ways.on_floor(cat, mappy:uy())
	end
	skills:use("adrenaline")
	world:clear_catch()
	world.run_ = run
	if not hops then
		mappy:land_from_throw()
		mappy:set_run_speed(run_speed(world))
	end
	mappy:queue_rumble(rumble.Adrenaline)
	return true
end

-- No cat that was on the floor at the start stood in his way. Only one that drops in front of him
-- later can still catch him.
function M.outruns(run, cat_wx, cat, mappy_wx)
	return run.passed[cat] or (cat_wx - mappy_wx) * run.dir <= 0.0
end

function M.stop(world)
	world.run_ = nil
	world.mappy_:set_run_speed(nil)
end

-- Before he moves: the run steers instead of the player, and opens the doors on the way.
function M.steer(world, input)
	local run, mappy = world.run_, world.mappy_
	if not M.is_running(world) or not mappy:is_on_floor() then return input end
	if not world.frozen_ then
		for i, door in ipairs(world.doors_) do
			local ahead = (door:hinge_wx() - mappy:wx()) * run.dir
			if door:is_closed() and abs(door:floor_uy() - mappy:uy()) <= 2.0
				and ahead >= -8.0 and ahead <= kDoorAheadPx and (door:hinge_wx() - run.to_wx) * run.dir <= kBodyPx then
				world:press_door(i - 1)
			end
		end
	end
	return run.input
end

function M.step(world, dt_sec)
	local run, mappy = world.run_, world.mappy_
	if not run then return end
	run.sec = run.sec + dt_sec
	if run.left_sec then
		run.left_sec = run.left_sec + dt_sec
		if run.left_sec >= M.kFadeSec then world.run_ = nil end
	elseif mappy:is_on_floor() then
		run.wx = mappy:wx()
	else
		-- In the shaft the player steers again.
		run.left_sec = 0.0
		mappy:set_run_speed(nil)
	end
end

-- One command behind the cats, the items and Mappy. defold/main/renderer/effects.lua draws his shadows and the rush.
function M.emit_draw(world, out, cam, held)
	local run = world.run_
	if not run then return end
	local cmd = draw_commands.image_cmd(out)
	cmd.image = "fx/run"
	cmd.rel_x = cam:player_to_screen_x(run.wx) / kRefW
	cmd.rel_y = cam.to_rel_y(run.uy)
	cmd.flip_h = run.dir > 0
	cmd.motion_sec, cmd.motion_held = run.sec, held
	cmd.run_px, cmd.run_left_sec = abs(run.wx - run.from_wx), run.left_sec
	cmd.walk_x = cam:player_to_screen_x(run.wx)
	cmd.run_pose_sec = world.mappy_:walk_sec()
	if M.is_running(world) then
		cmd.walk_prev_x, cmd.walk_prev_sec = world.mappy_:previous_walk()
	end
	out.sprites[#out.sprites + 1] = cmd
end

return M
