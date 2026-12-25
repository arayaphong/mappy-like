-- Capture centered poses using round-one gameplay and its simulation step.
package.path = "defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local Camera = require "mappy.world.camera"
local draw = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local dt = constants.kSimStepSec
local cam, list = Camera.new(), draw.reusable_draw_list()
local scene, world, player, tape, ticks
local mappy, goro, meowky, gosenzo = {}, {}, {}, {}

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

local function clip(poses, id, first, last)
	first, last = first or 1, last or #tape
	assert(not poses[id] and first >= 1 and last <= #tape and first <= last, "Invalid pose " .. id)
	poses[id] = "[" .. table.concat(tape, ",", first, last) .. "]"
end

-- M02 walk, then M01 stand. The viewer mirrors the samples to face right.
start(55, 208)
for _ = 1, 24 do step(-1) end
clip(mappy, 2)
local stop = #tape + 1
for _ = 1, 32 do step() end
clip(mappy, 1, stop)

-- M04 jump off the ledge, then M03 float during the trampoline rise.
start(163, 208)
reach("hop_off_ledge", -1)
local fall = reach("shaft_fall")
clip(mappy, 4, 1, fall - 1)
local rise = reach("trampoline_rise")
for _ = 1, 15 do step() end
clip(mappy, 3, rise)

-- M05 ends just before the first standing pose after knockback.
start(84, 80)
step(0, true)
assert(player:state() == "door_knockback")
local landed = reach("on_floor")
clip(mappy, 5, 1, landed - 1)

-- M06 includes the initial shock, spin and final hold.
start(55, 208)
world:spawn_live_cat("meowky", "chaser", 56, 208, 1, 1)
repeat step() until scene:phase_name() == "caught_and_death"
local caught = #tape + 1
repeat step() until scene:phase_name() ~= "caught_and_death"
clip(mappy, 6, caught, #tape - 1)

-- Use each cat's live motion against the round-one layout. The body
-- comes last in emit_draw when Goro is holding his score placard.
local cat, ctx
local function start_cat(kind, x, y)
	start(55, 208)
	local role = kind == "goro" and "patrol" or "chaser"
	local slot = world:spawn_live_cat(kind, role, x, y, -1, 1)
	cat = world:cats()[slot + 1]
	ctx = world:make_cat_ctx(dt, 0, 0, player:wx())
end

local function capture_actor(actor)
	cam:lock_unclamped(math.floor(actor:wx()) - 100)
	draw.clear(list)
	actor:emit_draw(list, cam)
	local body = assert(list.sprites[#list.sprites])
	tape[#tape + 1] = body.frame_index
end

local function step_cat()
	ticks = ticks + 1
	assert(ticks < 600, "Unreachable cat action in round one")
	cat:update_live(dt, ctx)
	capture_actor(cat)
end

-- Both cats walk, hop, fall and recover from a door hit. Their speeds
-- differ, so start each one three full walk cycles away from the ledge.
local function sample_cat(kind, start_x, poses, first)
	start_cat(kind, start_x, 208)
	capture_actor(cat)
	repeat step_cat() until cat:state() == "hop_off_ledge"
	local hop = #tape
	assert(hop - 1 == 24, "Incomplete walk cycle for " .. kind)
	clip(poses, first, 1, hop - 1)
	repeat step_cat() until cat:state() == "shaft_fall"
	local drop = #tape
	clip(poses, first + 2, hop, drop - 1)
	for _ = 1, 15 do step_cat() end
	clip(poses, first + 1, drop)

	-- Keep the first visible recovery sample after blinking.
	start_cat(kind, 55, 208)
	cat:hit_by_door(1, true)
	capture_actor(cat)
	repeat step_cat() until cat:state() == "walk"
	clip(poses, first + 3)
end

sample_cat("goro", 188, goro, 2)
sample_cat("meowky", 185.5, meowky, 1)

-- G01 sitting behind an item and G06 raising the sign when Mappy finds him.
start_cat("goro", 75, 80)
repeat step_cat() until cat:is_hiding()
assert(cat:is_sitting() and not cat:is_surprised())
clip(goro, 1, #tape)
ctx.mappy_wx, ctx.mappy_uy = cat:wx(), cat:uy()
step_cat()
assert(cat:is_surprised() and #list.sprites == 2)
clip(goro, 6, #tape)
local sign, body = list.sprites[1], list.sprites[2]
-- Snapshot the sign before the next sample reuses the draw commands.
local sign_frame = sign.frame_index
local dx = math.floor((sign.rel_x - body.rel_x) * constants.kRefW + 0.5)
local dy = math.floor((sign.rel_y - body.rel_y) * constants.kRefH + 0.5)

-- Follow the coin from its chimney drop into the first open shaft.
-- Standing and the start of walking can still show the last falling pose.
start(55, 208)
world:spawn_gosenzo()
local coin = world:gosenzo()
local function step_coin()
	ticks = ticks + 1
	assert(ticks < 600, "Unreachable Gosenzo action in round one")
	coin:update(dt, world:layout(), world:doors(), world:trampolines(),
		player:wx(), player:uy(), not player:is_on_floor(), false)
	capture_actor(coin)
end

repeat step_coin() until coin:state() == "hop_off_ledge"
local hop = #tape
clip(gosenzo, 1, hop - 24, hop - 1)
repeat step_coin() until coin:state() == "shaft_fall"
local drop = #tape
clip(gosenzo, 3, hop, drop - 1)
for _ = 1, 15 do step_coin() end
clip(gosenzo, 2, drop)

print(string.format('{"stepMs":%g,"mappy":[%s],"goro":[%s],"meowky":[%s],"gosenzo":[%s],"goroSign":{"frame":%d,"dx":%d,"dy":%d}}',
	dt * 1000, table.concat(mappy, ",", 1, 6), table.concat(goro, ",", 1, 6),
	table.concat(meowky, ",", 1, 4), table.concat(gosenzo, ",", 1, 3), sign_frame, dx, dy))
