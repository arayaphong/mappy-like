-- D048: compare the three coin actions with the original round-one poses.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local dc = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local out = dc.reusable_draw_list()
local world, coin, cam

local function draw(whole_scene)
	dc.clear(out)
	if whole_scene then world:emit_draw(out) else coin:emit_draw(out, cam) end
	for _, cmd in ipairs(out.sprites) do
		if cmd.image == "sprites/gosenzo" then
			assert(cmd.frame_w == 16 and not cmd.mappy_act and not cmd.goro_act and not cmd.meowky_act)
			return cmd
		end
		assert(not cmd.gosenzo_act and cmd.gosenzo_right == nil)
	end
end

local function start()
	local scene = Play.new()
	scene:start_new_game(20000, 1)
	scene:enter_active_play()
	world = scene:world()
	coin, cam = world:gosenzo(), world:camera()
	assert(not draw())
	world:spawn_gosenzo()
	cam:lock_unclamped(120)
	assert(not draw()) -- The first chimney position is hidden.
end

local function advance(n, x, y)
	for _ = 1, n do
		coin:update(dt, world:layout(), world:doors(), world:trampolines(), x or 55, y or 208, false, false)
	end
	cam:lock_unclamped(math.floor(coin:wx()) - 100)
end

local function expect(act, steps, right, held, whole_scene)
	local cmd = assert(draw(whole_scene))
	assert(cmd.gosenzo_act == act and cmd.gosenzo_right == right)
	assert(cmd.motion_held == held and math.abs(cmd.motion_sec - steps * dt) < 1e-8)
	return cmd.frame_index
end

start()
advance(30)
expect(2, 30, false, false)
advance(1)
assert(coin:state() == "stand")
expect(2, 30, false, true)
advance(227)
assert(coin:is_walking())
expect(2, 30, false, true)
for step = 32, 79 do
	advance(1)
	assert(expect(1, step, false, false) == math.floor(step / 2) % 4)
end
for _ = 1, 21 do
	advance(1)
	assert(expect(3, 0, false, true) == 7)
end
for step = 0, 74 do
	advance(1)
	assert(expect(2, step, false, step == 0) == 4 + math.floor(step / 4) % 2)
end
-- The dip consumes five steps including the handover to the rise.
for _ = 1, 5 do
	advance(1)
	expect(2, 74, false, true)
end
advance(19)
expect(2, 93, false, false)
for _ = 1, 21 do
	advance(1)
	expect(3, 0, false, true)
end
advance(1)
expect(1, 0, false, true)
advance(1)
expect(1, 1, false, false, true)
world:set_frozen(true)
expect(1, 1, false, true, true)
world:set_frozen(false)
world:mappy():spawn(coin:wx(), coin:uy(), false, 0)
world:step(dt, { move_x = 0 })
assert(world:is_catch_settled())
expect(1, 2, true, true, true)

-- Going right keeps the mirrored face throughout flight and the ceiling bounce.
start()
advance(259, 400, 0)
expect(1, 32, true, false)
advance(49, 400, 0)
expect(3, 0, true, true)
advance(21, 400, 0)
expect(2, 0, true, true)
advance(16, 400, 0)
expect(2, 16, true, false)
advance(145, 400, 0)
assert(coin:state() == "ceiling_bounce")
expect(2, 155, true, true)

-- Falling through a trap carries the last ground pose until movement resumes.
start()
advance(261)
coin:begin_trap_fall(112)
advance(1)
expect(1, 34, false, true)
advance(20)
assert(coin:state() == "stand")
expect(1, 34, false, true)
dc.clear(out)
local next_image = dc.image_cmd(out)
assert(not next_image.gosenzo_act and next_image.gosenzo_right == nil and not next_image.motion_sec)
print("ok: GS01-GS03 clocks, jumps, flight, holds, capture, trap and command reuse")
