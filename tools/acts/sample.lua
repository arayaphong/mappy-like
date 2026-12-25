-- Capture representative actions directly from round one. Only the starting
-- conditions, inputs and cut points belong to the viewer, not the animation.
package.path = "defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local Camera = require "mappy.world.camera"
local draw = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local dt = constants.kSimStepSec
local cam, list = Camera.new(), draw.reusable_draw_list()
local scene, world, player, tape, ticks
local acts = {}

local function start(x, y, right)
	scene = Play.new()
	scene:start_new_game(20000, 1)
	world = scene:world()
	player = world:mappy()
	tape, ticks = {}, 0
	if x then
		scene:enter_active_play()
		world:camera():set_scroll(0)
		player:spawn(x, y, right or false, player:find_floor_segment_at(world:layout(), x, y))
	end
end

local function step(direction, door)
	ticks = ticks + 1
	assert(ticks < 600, "Unreachable Mappy action in round one")
	scene:advance_timers(dt)
	scene:set_player_controls({ move_x = direction or 0 }, door)
	scene:advance(dt)
	if not player:is_visible() then return end
	-- Camera-independent coordinates, with the exact pose and flip from emit_draw.
	cam:lock_unclamped(math.floor(player:wx()) - 100)
	draw.clear(list)
	player:emit_draw(list, cam)
	local cmd = assert(list.sprites[1])
	local x = math.floor(cmd.rel_x * constants.kRefW + 0.5) + cam:snapped_scroll_px()
	local y = math.floor(cmd.rel_y * constants.kRefH + 0.5)
	tape[#tape + 1] = string.format("[%d,%d,%d,%d]", cmd.frame_index, x, y, cmd.flip_h and 1 or 0)
end

local function reach(state, direction)
	repeat step(direction) until player:state() == state
	return #tape
end

local function clip(id, first, last)
	first, last = first or 1, last or #tape
	assert(not acts[id] and first >= 1 and last <= #tape and first <= last, "Invalid act " .. id)
	acts[id] = "[" .. table.concat(tape, ",", first, last) .. "]"
end

-- Walk in both directions, then stop while keeping the same facing.
for id, dir in ipairs({ -1, 1 }) do
	start(55, 208, dir > 0)
	for _ = 1, 24 do step(dir) end
	clip(id)
	local stop = #tape + 1
	for _ = 1, 32 do step() end
	clip(id + 4, stop)
end

-- The normal catch sequence includes the initial shock and the final hold.
start(55, 208)
world:spawn_live_cat("meowky", "chaser", 56, 208, 1, 1)
repeat step() until scene:phase_name() == "caught_and_death"
local caught = #tape + 1
repeat step() until scene:phase_name() ~= "caught_and_death"
clip(4, caught, #tape - 1)

-- Approach the second shaft from the right. Include a little of the motion
-- on each side of short contacts so the dip, landing and rebound are visible.
local function jump(shaft, worn)
	start(shaft == 1 and 27 or 163, 208)
	if worn then
		for _ = 1, 3 do world:trampolines()[shaft]:increment_bounce() end
	end
	reach("hop_off_ledge", -1)
end

jump(2)
local fall = reach("shaft_fall")
local dip = reach("trampoline_dip")
local rise = reach("trampoline_rise")
local ceiling = reach("ceiling_bounce")
local down = reach("shaft_fall")
for _ = 1, 6 do step() end
clip(7, 1, fall - 1)
clip(3, fall, dip - 1)
clip(8, dip - 5, rise + 5)
clip(9, rise, rise + 15)
clip(13, ceiling - 6, down + 6)

local function aim(shaft, direction)
	jump(shaft)
	reach("trampoline_rise")
	repeat step() until player:uy() < 230
	step(direction)
	assert(player:rise_aim_dir() == direction)
	return #tape
end

local turn = aim(2, 1)
local exit = reach("bounce_to_floor")
local land = reach("on_floor")
for _ = 1, 10 do step() end
clip(10, turn, exit - 1)
clip(11, exit, land)
clip(12, land - 8)

-- The leftmost shaft has a wall on its left side.
aim(1, -1)
local wall = reach("wall_rebound")
reach("shaft_fall")
for _ = 1, 5 do step() end
clip(14, wall - 3)

start(84, 80)
step(0, true)
assert(player:state() == "door_knockback")
reach("on_floor")
clip(15)

jump(2, true)
local tear = reach("fall_through")
repeat step() until player:fell_through()
clip(16, tear - 7)

-- Leave the entry choreography to the scene, including its special poses.
start()
reach("hop_off_ledge")
reach("on_floor")
repeat step() until player:facing_right()
for _ = 1, 16 do step() end  -- Hold the final turn long enough to see it on repeat.
clip(17)

print(string.format('{"stepMs":%g,"acts":[%s]}', dt * 1000, table.concat(acts, ",", 1, 17)))
