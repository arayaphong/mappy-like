-- Simulation-only checks for Goro. Sprite cells stay available to replays.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local dc = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local dt = constants.kSimStepSec
local out = dc.reusable_draw_list()
local cat, ctx, world, cam

local function start(x, y, dir)
	local scene = Play.new()
	scene:start_new_game(20000, 1)
	scene:enter_active_play()
	world = scene:world()
	cam = world:camera()
	cam:lock_unclamped(0)
	local i = world:spawn_live_cat("goro", "patrol", x, y, dir or -1, 1)
	cat = world:cats()[i + 1]
	ctx = world:make_cat_ctx(dt, 0, 0, 55)
	ctx.mappy_wx, ctx.mappy_uy = 55, 208
	return scene
end

local function picture(scene)
	dc.clear(out)
	if scene then scene:collect_draw_commands(out) else cat:emit_draw(out, cam) end
	local body
	for _, cmd in ipairs(out.sprites) do
		if cmd.image == "sprites/goro" and cmd.frame_index <= 10 then
			assert(not body and cmd.frame_w == 16 and not cmd.goro_sign)
			assert(cmd.goro_act >= 1 and cmd.goro_act <= 6 and cmd.motion_sec >= 0)
			assert(type(cmd.goro_right) == "boolean" and type(cmd.motion_held) == "boolean")
			body = cmd
		else
			assert(not cmd.goro_act and not cmd.goro_right)
		end
	end
	return body
end

local function expect(cmd, act, ticks, held)
	assert(cmd and cmd.goro_act == act and cmd.motion_held == (held or false))
	assert(not cmd.motion_rate or (not held and cmd.motion_rate > 0 and cmd.motion_rate ~= 1))
	assert(math.abs(cmd.motion_sec - ticks * dt) < 1e-8)
	return cmd
end

-- D055: the model walks at the fractional world position. The recorded sprite
-- stays on its original grid, including across a HURRY freeze and resume.
for _, round in ipairs({1, 8}) do
	local d = require("mappy.world.round_difficulty").make_round_difficulty(round)
	local speed = round == 1 and 1 or 1.3125
	for _, dir in ipairs({-1, 1}) do
		local origin = dir == 1 and 168.25 or 202.75
		local scene = start(origin, 176, dir)
		ctx.items = {} -- Keep the patrol clear of hiding spots.
		cat:configure_tuning(d.goro_walk_speed_px_per_sec, d.goro_shaft_speed_px_per_sec, d.stun_and_hide_sec)
		for i = 1, 16 do
			if i == 8 then
				world:set_frozen(true)
				world:spawn_hurry_reinforcements()
				local held = expect(picture(scene), 2, (i - 1) * speed, true)
				assert(held.walk_x == origin + dir * (i - 1) * speed)
				world:set_frozen(false)
			end
			cat:update_live(dt, ctx)
			local cmd = expect(picture(), 2, i * speed)
			local x = origin + dir * i * speed
			assert(cat:wx() == x and cmd.walk_x == x and cmd.goro_right == (dir == 1))
			assert(math.abs(cmd.rel_x * 224 - math.floor(x)) < 1e-8)
			assert(math.abs(cmd.walk_prev_sec / dt - (i - 1) * speed) < 1e-8)
			dc.clear(out)
			assert(dc.image_cmd(out) == cmd and not cmd.walk_x and not cmd.walk_prev_sec)
		end
	end
end

-- The round-one patrol meets a closed power door. The turn changes the
-- direction but covers no distance, so the feet stay on the same beat.
start(385, 80)
cam:lock_unclamped(232)
for _ = 1, 9 do cat:update_live(dt, ctx) end
assert(not expect(picture(), 2, 9).goro_right and cat:wx() == 376)
cat:update_live(dt, ctx)
local turn = expect(picture(), 2, 9)
assert(turn.goro_right and turn.walk_x == 144 and turn.walk_prev_sec == turn.motion_sec)
cat:update_live(dt, ctx)
assert(expect(picture(), 2, 10).walk_x == 145)

-- Walk, jump and float on the same course as Act Lab.
local scene = start(188, 208)
for i = 0, 23 do
	assert(not expect(picture(), 2, i).goro_right)
	cat:update_live(dt, ctx)
end
for i = 0, 20 do
	assert(expect(picture(), 4, i).frame_index == 7)
	cat:update_live(dt, ctx)
end
for i = 0, 15 do
	expect(picture(), 3, i)
	cat:update_live(dt, ctx)
end

-- The first right step has no sprite flip. Also park the exact walking
-- pose when the world freezes, a bell falls, or a power door carries him.
scene = start(55, 208, 1)
ctx.mappy_uy = 240
cat:update_live(dt, ctx)
local first = expect(picture(), 2, 1)
assert(first.goro_right and not first.flip_h)
world:set_frozen(true)
expect(picture(scene), 2, 1, true)
local saved = cat:copy()
assert(cat:hit_by_bell())
for _ = 1, 5 do cat:update_live(dt, ctx) end
assert(expect(picture(), 2, 1, true).goro_right)
cat = saved
cat:sweep_by_microwave(-1, 1.25 / require("mappy.core.constants").kSimStepSec)
for _ = 1, 5 do cat:update_live(dt, ctx) end
assert(expect(picture(), 2, 1, true).goro_right)

-- Difficulty changes the middle of G05. The blink still starts at clip
-- tick 194, with the same dark samples and one final visible recovery.
for _, round in ipairs({1, 30}) do
	local d = require("mappy.world.round_difficulty").make_round_difficulty(round)
	scene = start(188, 208)
	cat:configure_tuning(d.goro_walk_speed_px_per_sec, d.goro_shaft_speed_px_per_sec, d.stun_and_hide_sec)
	cat:update_live(dt, ctx)
	local speed = d.goro_walk_speed_px_per_sec * dt
	local moving = expect(picture(), 2, speed)
	assert(math.abs((moving.motion_rate or 1) - speed) < 1e-8)
	world:set_frozen(true)
	expect(picture(scene), 2, speed, true)
	start(55, 208)
	cat:configure_tuning(d.goro_walk_speed_px_per_sec, d.goro_shaft_speed_px_per_sec, d.stun_and_hide_sec)
	cat:hit_by_door(1, true)
	local stun = math.floor(d.stun_and_hide_sec / dt + .5)
	for i = 0, 13 + stun do
		local ticks = i < 14 and i or 14 + (i - 14) * 180 / stun
		local hit = expect(picture(), 5, ticks)
		assert(hit.frame_index == 6)
		assert(math.abs((hit.motion_rate or 1) - (i < 14 and 1 or 180 / stun)) < 1e-8)
		cat:update_live(dt, ctx)
	end
	local dark = 0
	for i = 0, 44 do
		local cmd = expect(picture(), 5, 194 + i)
		if cmd.frame_index == 9 then dark = dark + 1 end
		cat:update_live(dt, ctx)
	end
	assert(dark == 23 and cat:state() == "walk")
	assert(expect(picture(), 5, 239, true).frame_index == 6)
end

-- Hide, raise the sign and keep the raw score when the body is culled.
start(75, 80)
for _ = 1, 30 do
	cat:update_live(dt, ctx)
	if cat:is_hiding() then break end
end
assert(expect(picture(), 1, 0).frame_index == 8)
cat:update_live(dt, ctx)
expect(picture(), 1, 1)
ctx.mappy_wx, ctx.mappy_uy = cat:wx(), cat:uy()
cat:update_live(dt, ctx)
assert(not expect(picture(), 6, 0).goro_right)
assert(out.sprites[1].goro_sign and out.sprites[1].frame_index == 11)
cam:lock_unclamped(math.floor(cat:wx()) - constants.kRefW)
assert(not picture() and #out.sprites == 1 and not out.sprites[1].goro_sign)
cam:lock_unclamped(0)
cat:update_live(dt, ctx)
expect(picture(), 6, 1)
cat:sweep_by_microwave(1, 1.25 / require("mappy.core.constants").kSimStepSec)
expect(picture(), 1, 0, true)
assert(out.sprites[1].frame_index == 12 and not out.sprites[1].goro_sign)

-- A fall through a trap awards another sign. No mirroring of "1000".
start(55, 176, 1)
cat:begin_trap_fall(208)
for _ = 1, 15 do cat:update_live(dt, ctx) end
expect(picture(), 3, 15, true)
cat:update_live(dt, ctx)
expect(picture(), 3, 15, true)
cat:update_live(dt, ctx)
assert(not expect(picture(), 6, 0).goro_right and out.sprites[1].goro_sign)

local bonus = require("mappy.scenes.bonus_round_scene").new()
bonus:start_bonus(3, 0, 20000, 2, 0)
bonus.phase_ = "bonus_playing"
bonus.camera_:unlock()
bonus.camera_:set_scroll(1)
bonus.mappy_wx_, bonus.mappy_uy_ = 36, 214
assert(expect(picture(bonus), 1, 0).frame_index == 8)
for i = 0, 1 do
	bonus:advance(dt)
	expect(picture(bonus), 1, i + 1)
end
bonus:advance(dt)
expect(picture(bonus), 3, 0)
for _ = 1, 180 do
	bonus:advance(dt)
	if bonus:phase_name() == "bonus_end_pause" then break end
end
assert(picture(bonus).motion_held)

local intro = require("mappy.scenes.story_intro_scene").new()
intro:advance(8 * dt)
expect(picture(intro), 2, 5)
local cast = require("mappy.scenes.starring_scene").new()
for _ = 1, 800 do
	cast:advance(dt)
	if picture(cast) then break end
end
expect(picture(cast), 4, 10, true)

local names = require("mappy.scenes.name_entry_scene").new()
names:advance(228 * dt)
expect(picture(names), 1, 228)
names:advance(69 * dt)
local turn = expect(picture(names), 2, 69)
assert(turn.goro_right and not turn.flip_h)
for _ = 1, 3 do
	names:set_controls({ move_x = 0 }, true)
	names:advance(dt)
end
for _ = 1, 600 do
	names:advance(dt)
	if names.goro_mode_ == "hop" then break end
end
expect(picture(names), 4, 0)
names:advance(21 * dt)
expect(picture(names), 3, 0)

dc.clear(out)
local cmd = dc.image_cmd(out)
cmd.goro_act, cmd.goro_sign, cmd.goro_right, cmd.motion_rate = 6, true, true, 3
dc.clear(out)
assert(dc.image_cmd(out) == cmd and not cmd.goro_act and not cmd.goro_right and not cmd.goro_sign and not cmd.motion_rate)
print("ok: Goro G01-G06 clocks, freezes, signs, blink, bonus, cast, name entry and reuse")
