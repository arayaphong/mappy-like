-- D047: Meowky shares the cats' simulation clocks, with four clips of its own.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local dc = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local dt = constants.kSimStepSec
local out = dc.reusable_draw_list()
local scene, world, cam, cat, ctx

local function start(x, y, dir, round)
	scene = Play.new()
	scene:start_new_game(20000, round or 1)
	scene:enter_active_play()
	world = scene:world()
	cam = world:camera()
	cam:lock_unclamped(0)
	local i = world:spawn_live_cat("meowky", "chaser", x, y, dir or -1)
	cat = world:cats()[i + 1]
	ctx = world:make_cat_ctx(dt, 0, 0, 55)
	ctx.mappy_wx, ctx.mappy_uy, ctx.mappy_shaft_lead_uy = 55, 208, 208
end

local function picture(source)
	dc.clear(out)
	if source then source:collect_draw_commands(out) else cat:emit_draw(out, cam) end
	local first, count = nil, 0
	for _, cmd in ipairs(out.sprites) do
		if cmd.image == "sprites/meowky" then
			assert(cmd.frame_w == 16 and not cmd.mappy_act and not cmd.goro_act)
			assert(cmd.meowky_act >= 1 and cmd.meowky_act <= 4 and cmd.motion_sec >= 0)
			assert(type(cmd.meowky_right) == "boolean" and type(cmd.motion_held) == "boolean")
			assert(not cmd.motion_rate or (not cmd.motion_held and cmd.motion_rate > 0 and cmd.motion_rate ~= 1))
			first, count = first or cmd, count + 1
		else
			assert(not cmd.meowky_act and not cmd.meowky_right and not cmd.meowky_floor_offset)
		end
	end
	return first, count
end

local function expect(cmd, act, ticks, held)
	assert(cmd and cmd.meowky_act == act and cmd.motion_held == (held or false))
	assert(math.abs(cmd.motion_sec - ticks * dt) < 1e-8)
	return cmd
end

-- D054: changing speed cannot replay earlier travel at the new rate.
-- The recorded positions stay on the original grid, even when the model
-- sits between pixels. Exercise both directions and two speed tiers.
for _, round in ipairs({1, 8}) do
	for _, dir in ipairs({-1, 1}) do
		local origin = dir == 1 and 168.25 or 202.75
		start(origin, 176, dir, round)
		local speed = round == 1 and .875 or 1.1875
		local distance = 0
		for i = 1, 28 do
			if i == 15 then
				world:set_frozen(true)
				expect(picture(scene), 1, distance / .875, true)
				world:spawn_hurry_reinforcements()
				expect(picture(scene), 1, distance / .875, true)
				world:set_frozen(false)
				speed = speed + .1875
			end
			cat:update_live(dt, ctx)
			local cmd = expect(picture(), 1, (distance + speed) / .875)
			assert(math.abs(cmd.walk_prev_sec / dt - distance / .875) < 1e-8)
			distance = distance + speed
			local x = origin + dir * distance
			assert(cat:wx() == x and cmd.walk_x == x)
			assert(math.abs(cmd.rel_x * 224 - math.floor(x)) < 1e-8)
			dc.clear(out)
			assert(dc.image_cmd(out) == cmd and not cmd.walk_x and not cmd.walk_prev_sec)
		end
	end
end

-- Act Lab's course, continuing into a dip and rise without restarting MK02.
start(185.5, 208)
for i = 0, 23 do
	assert(not expect(picture(), 1, i).meowky_right)
	cat:update_live(dt, ctx)
end
for i = 0, 20 do
	assert(expect(picture(), 3, i).frame_index == 7)
	cat:update_live(dt, ctx)
end
for i = 0, 42 do
	expect(picture(), 2, i)
	cat:update_live(dt, ctx)
end
expect(picture(), 3, 0, true)
for _ = 1, 22 do cat:update_live(dt, ctx) end
expect(picture(), 1, 0, true)

-- A bell, a wave and a stopped scene must retain the exact pose and direction.
start(55, 208, 1)
cat:update_live(dt, ctx)
assert(expect(picture(), 1, 1).meowky_right)
world:set_frozen(true)
expect(picture(scene), 1, 1, true)
local saved = cat:copy()
assert(cat:hit_by_bell())
for _ = 1, 5 do cat:update_live(dt, ctx) end
assert(expect(picture(), 1, 1, true).meowky_right)
cat = saved
cat:sweep_by_microwave(-1, 1.25 / require("mappy.core.constants").kSimStepSec)
for _ = 1, 5 do cat:update_live(dt, ctx) end
assert(expect(picture(), 1, 1, true).meowky_right)

-- Door hit and collision with a thrown player use different sprite pairs.
-- Shorter stuns still reach the same blink boundaries in the MK04 clip.
for _, round in ipairs({1, 30}) do
	local d = require("mappy.world.round_difficulty").make_round_difficulty(round)
	for _, bump in ipairs({false, true}) do
		-- Keep the same ledge far enough away for a full knockback.
		start(55, 208)
		cat:configure_tuning(d.meowky_walk_speed_px_per_sec, d.meowky_shaft_speed_px_per_sec, d.stun_and_hide_sec)
		if bump then
			ctx.mappy_thrown_dir, ctx.mappy_thrown_lead_wx = 1, 53
			cat:update_live(dt, ctx)
			ctx.mappy_thrown_dir = 0
		else
			cat:hit_by_door(1, true)
		end
		local stun = math.floor(d.stun_and_hide_sec / dt + 0.5)
		for i = 0, 13 + stun do
			local ticks = i < 14 and i or 14 + (i - 14) * 180 / stun
			assert(expect(picture(), 4, ticks).frame_index == (bump and 8 or 6))
			cat:update_live(dt, ctx)
		end
		local dark = 0
		for i = 0, 44 do
			local cmd = expect(picture(), 4, 194 + i)
			if cmd.frame_index == (bump and 10 or 9) then dark = dark + 1 end
			cat:update_live(dt, ctx)
		end
		assert(dark == 23 and cat:state() == "walk")
		expect(picture(), 4, 239, true)
	end
end

-- Trap physics overshoots the floor. Only the model is aligned to the floor.
start(55, 176, 1, 12)
cat:begin_trap_fall(208)
for _ = 1, 14 do cat:update_live(dt, ctx) end
local down = expect(picture(), 4, 14)
assert(down.frame_index == 8 and cat:uy() == 209.75)
assert(down.rel_y * constants.kRefH == 209 and down.meowky_floor_offset == -1)
dc.clear(out)
assert(dc.image_cmd(out) == down and not down.meowky_act and not down.meowky_right and not down.meowky_floor_offset)

-- All nine actors can be visible at once. HURRY advances the walkers
-- faster while the two incoming reinforcements wait at the chimney.
start(55, 208, 1, 30)
for i = 1, 6 do world:spawn_live_cat("meowky", "roamer", 55 + i * 20, 208, -1) end
world:spawn_hurry_reinforcements()
local first, count = picture(scene)
assert(count == 9 and first.motion_rate > 2 and first.meowky_right)
assert(out.sprites[#out.sprites].motion_held)
world:step_game_over(dt)
dc.clear(out)
world:emit_cats(out, cam)
assert(math.abs(expect(out.sprites[1], 1, 1.5 / .875).motion_rate - 1.5 / .875) < 1e-8)

local intro = require("mappy.scenes.story_intro_scene").new()
intro:advance(8 * dt)
local walker, total = picture(intro)
assert(total == 3 and not expect(walker, 1, 5).meowky_right)
local cast = require("mappy.scenes.starring_scene").new()
for _ = 1, 800 do
	cast:advance(dt)
	if picture(cast) then break end
end
expect(picture(cast), 3, 10, true)
local howto = require("mappy.scenes.howto_scene").new()
howto:reset()
howto:advance(360 * dt)
expect(picture(howto), 1, 2 / .875)
howto:advance(56 * dt)
expect(picture(howto), 4, 0)
howto:advance(250 * dt)
expect(picture(howto), 4, 14, true)
print("ok: MK01-MK04 clocks, holds, two blinks, trap, HURRY, game over, intro, cast and tutorial")
