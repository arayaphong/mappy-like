-- Capture the six centered poses using round-one gameplay and its simulation step.
package.path = "defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local Camera = require "mappy.world.camera"
local draw = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local cam, list = Camera.new(), draw.reusable_draw_list()
local scene, world, player, tape, ticks
local poses = {}

local function start(x, y)
	scene = Play.new()
	scene:start_new_game(20000, 1)
	world = scene:world()
	player = world:mappy()
	tape, ticks = {}, 0
	scene:enter_active_play()
	world:camera():set_scroll(0)
	player:spawn(x, y, false, player:find_floor_segment_at(world:layout(), x, y))
end

local function step(direction, door)
	ticks = ticks + 1
	assert(ticks < 600, "Unreachable Mappy action in round one")
	scene:advance_timers(dt)
	scene:set_player_controls({ move_x = direction or 0 }, door)
	scene:advance(dt)
	if not player:is_visible() then return end
	cam:lock_unclamped(math.floor(player:wx()) - 100)
	draw.clear(list)
	player:emit_draw(list, cam)
	tape[#tape + 1] = assert(list.sprites[1]).frame_index
end

local function reach(state, direction)
	repeat step(direction) until player:state() == state
	return #tape
end

local function clip(id, first, last)
	first, last = first or 1, last or #tape
	assert(not poses[id] and first >= 1 and last <= #tape and first <= last, "Invalid pose " .. id)
	poses[id] = "[" .. table.concat(tape, ",", first, last) .. "]"
end

-- M02 walk, then M01 stand. The viewer mirrors the samples to face right.
start(55, 208)
for _ = 1, 24 do step(-1) end
clip(2)
local stop = #tape + 1
for _ = 1, 32 do step() end
clip(1, stop)

-- M04 jump off the ledge, then M03 float during the trampoline rise.
start(163, 208)
reach("hop_off_ledge", -1)
local fall = reach("shaft_fall")
clip(4, 1, fall - 1)
local rise = reach("trampoline_rise")
for _ = 1, 15 do step() end
clip(3, rise)

-- M05 ends just before the first standing pose after knockback.
start(84, 80)
step(0, true)
assert(player:state() == "door_knockback")
local landed = reach("on_floor")
clip(5, 1, landed - 1)

-- M06 includes the initial shock, spin and final hold.
start(55, 208)
world:spawn_live_cat("meowky", "chaser", 56, 208, 1, 1)
repeat step() until scene:phase_name() == "caught_and_death"
local caught = #tape + 1
repeat step() until scene:phase_name() ~= "caught_and_death"
clip(6, caught, #tape - 1)

print(string.format('{"stepMs":%g,"poses":[%s]}', dt * 1000, table.concat(poses, ",", 1, 6)))
