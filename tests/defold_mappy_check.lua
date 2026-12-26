-- Character timing is simulation data. The renderer may sample the same
-- picture many times and must never change the source sprite or its clock.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Play = require "mappy.scenes.play_scene"
local Bonus = require "mappy.scenes.bonus_round_scene"
local dc = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local out = dc.reusable_draw_list()

local function picture(scene)
	dc.clear(out)
	scene:collect_draw_commands(out)
	local found
	for _, cmd in ipairs(out.sprites) do
		if cmd.image == "sprites/mappy" then
			assert(not found and cmd.frame_w == 16 and cmd.motion_sec >= 0)
			assert(cmd.mappy_act >= 1 and cmd.mappy_act <= 6 and type(cmd.motion_held) == "boolean")
			found = cmd
		else
			assert(not cmd.mappy_act)
		end
	end
	return found
end

local function expect(scene, act, ticks, held)
	local cmd = assert(picture(scene))
	assert(cmd.mappy_act == act and math.abs(cmd.motion_sec - ticks * dt) < 1e-8)
	assert(cmd.motion_held == (held or false))
	return cmd
end

local function start(x, y, round)
	local scene = Play.new()
	scene:start_new_game(20000, round or 1)
	scene:enter_active_play()
	local w = scene:world()
	w:camera():set_scroll(0)
	local m = w:mappy()
	m:spawn(x, y, false, m:find_floor_segment_at(w:layout(), x, y))
	return scene, w
end

local function advance(scene, dir, door)
	scene:advance_timers(dt)
	scene:set_player_controls({ move_x = dir or 0 }, door)
	scene:advance(dt)
end

-- M01 and M02 can show the same sprite. Walking must not restart on cell 1.
local s, w = start(55, 208)
assert(expect(s, 1, 0).frame_index == 1)
advance(s)
expect(s, 1, 1)
advance(s, -1)
expect(s, 2, 0)
advance(s, -1)
assert(expect(s, 2, 1).frame_index == 1)
expect(s, 2, 1)
w:set_frozen(true)
advance(s, -1)
expect(s, 2, 1, true)
w:set_frozen(false)
advance(s)
expect(s, 1, 0)
advance(s, 1)
assert(expect(s, 2, 2).flip_h)

-- D056: M02 covers one logical pixel per clip tick, regardless of round.
-- The actor travels in world space but its endpoints are in screen space.
local function stride(scene, ticks, previous, x0, x1)
	local cmd = expect(scene, 2, ticks)
	assert(math.abs(cmd.walk_prev_sec / dt - previous) < 1e-8)
	assert(cmd.walk_prev_x == x0 and cmd.walk_x == x1)
	assert(math.abs(cmd.rel_x * 224 - math.floor(x1)) < 1e-8)
end

for round, pace in pairs({[1]=1, [4]=1.0625, [8]=1.125, [12]=1.1875}) do
	for _, dir in ipairs({-1, 1}) do
		s, w = start(55, 208, round)
		w:camera():lock_unclamped(0)
		w:mappy():set_walk_anim(1, 0)
		for i = 1, 5 do
			advance(s, dir)
			local x = 55 + dir * i * pace
			assert(w:mappy():wx() == x)
			stride(s, i * pace, (i - 1) * pace, x - dir * pace, x)
		end
		advance(s)
		expect(s, 1, 0)
		advance(s, -dir)
		stride(s, 6 * pace, 5 * pace, 55 + dir * 5 * pace, 55 + dir * 4 * pace)
	end
end

-- A wall can shorten the final stride, then stop the walk altogether.
s, w = start(6.375, 144, 12)
w:camera():lock_unclamped(0)
w:mappy():set_walk_anim(1, 0)
advance(s, -1)
stride(s, .375, 0, 6.375, 6)
advance(s, -1)
stride(s, .375, .375, 6, 6)

-- A moving door can release a blocked step after the floor update.
for dir, x in pairs({[-1]=381.875, [1]=62}) do
	s, w = start(x, 240, 8)
	local m = w:mappy()
	m:set_facing_right(dir > 0)
	m:set_walk_anim(1, 0)
	w:camera():follow(x)
	local sx = w:camera():player_to_screen_x(x)
	for _ = 1, 4 do
		advance(s, dir)
		assert(m:wx() == x)
		stride(s, 0, 0, sx, sx)
	end
	advance(s, dir, true)
	assert(m:wx() == x + dir * 1.125)
	stride(s, 1.125, 0, sx, sx + dir * 1.125)
end

-- No body jitter in the follow column, or replay of the last step after HURRY.
s, w = start(180, 240, 12)
w:camera():follow(180)
w:mappy():set_walk_anim(1, 0)
advance(s, -1)
stride(s, 1.1875, 0, 104, 104)
w:set_frozen(true)
advance(s, -1)
expect(s, 2, 1.1875, true)
w:unfreeze_before_mappy_step()
advance(s, -1)
stride(s, 1.1875, 1.1875, 104, 104)
advance(s, -1)
stride(s, 2.375, 1.1875, 104, 104)

-- M04 leaves the floor then transitions to a continuous M03 through the dip.
s = start(163, 208)
for i = 0, 20 do
	advance(s, -1)
	assert(expect(s, 4, i).frame_index == 7)
end
for i = 0, 24 do
	advance(s)
	expect(s, 3, i)
end
assert(s:world():mappy():state() == "trampoline_rise")

s = start(84, 80)
for i = 0, 14 do
	advance(s, 0, i == 0)
	assert(expect(s, 5, i).frame_index == 6)
end
advance(s)
assert(picture(s).mappy_act == 1)

-- M06 uses the capture clock throughout the original hold and spin sequence.
s, w = start(55, 208)
w:spawn_live_cat("meowky", "chaser", 56, 208, 1, 1)
advance(s)
advance(s)
assert(s:phase_name() == "caught_and_death")
expect(s, 6, 0, true)
for i = 1, 295 do
	advance(s)
	local cmd = expect(s, 6, i)
	if i == 1 then assert(cmd.frame_index == 9) end
	if i == 104 then assert(cmd.frame_index == 12) end
	if i == 295 then assert(cmd.frame_index == 11) end
end
advance(s)
assert(s:phase_name() == "respawn_ready" and not picture(s))
for _ = 1, 300 do
	advance(s)
	if picture(s) then break end
end
expect(s, 2, 0, true)
advance(s)
expect(s, 1, 1)

-- The entrance shares sprite 9 with capture throughout the rise and leap.
s = Play.new()
s:start_new_game(20000, 1)
local rise, leap
for _ = 1, 120 do
	advance(s)
	local cmd = picture(s)
	if cmd and cmd.frame_index == 9 then
		if s:world():mappy():state() == "trampoline_rise" then
			assert(cmd.mappy_act == 3)
			rise = true
		else
			assert(cmd.mappy_act == 4)
			leap = true
		end
	end
end
assert(rise and leap)

-- The demo first holds a walking pose left over from the title, then spawns.
s = Play.new()
s:start_demo(require("mappy.scenes.demo_script").DemoScript.new(), require("mappy.world.demo_cat_script").new())
expect(s, 2, 6, true)
for _ = 1, 104 do advance(s) end
expect(s, 2, 0, true)
advance(s)
expect(s, 1, 0, true)

-- The last bonus balloon changes the movement clock. Watch Goro after landing.
local bonus = Bonus.new()
bonus:start_bonus(3, 0, 20000, 2, 0)
bonus.phase_ = "bonus_playing"
bonus.camera_:unlock()
bonus.camera_:set_scroll(1)
bonus.mappy_wx_, bonus.mappy_uy_ = 36, 214
expect(bonus, 3, 0)
for i = 0, 25 do
	bonus:advance(dt)
	if i < 24 then
		expect(bonus, 4, i)
	else
		assert(expect(bonus, 1, i - 24).flip_h)
	end
end

local intro = require("mappy.scenes.story_intro_scene").new()
intro:advance(8 * dt)
expect(intro, 2, 5)
local cast = require("mappy.scenes.starring_scene").new()
for _ = 1, 500 do
	cast:advance(dt)
	if picture(cast) then break end
end
expect(cast, 4, 10, true)

dc.clear(out)
local cmd = dc.image_cmd(out)
cmd.mappy_act, cmd.motion_sec, cmd.motion_held = 3, 2.0, true
cmd.walk_x, cmd.walk_prev_x, cmd.walk_prev_sec = 2, 1, 0
dc.clear(out)
assert(dc.image_cmd(out) == cmd and not cmd.mappy_act and not cmd.motion_sec and not cmd.motion_held)
assert(not cmd.walk_x and not cmd.walk_prev_x and not cmd.walk_prev_sec)
print("ok: Mappy M01-M06 clocks, holds, respawn, entry, demo, bonus, cast and command reuse")
