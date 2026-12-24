-- D021: test the actual balloon collision and the full reveal through scoring.
package.path = "defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local dc = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local function setup(round, ticks)
	local b = Bonus.new()
	b:start_bonus(round, 0, 20000, 2, 0)
	b.phase_ = "bonus_playing"
	b.camera_:unlock()
	b.camera_:set_scroll(1)
	b.mappy_wx_, b.mappy_uy_ = 36, 214
	b.play_remaining_sec_ = ticks * dt
	return b
end

local function check(round, broken, collected, ticks)
	local b = setup(round, ticks)
	local tr = b.trampolines_[12]
	if broken then
		for _ = 1, 4 do tr:increment_bounce() end
	end
	local in_shaft = round == 3 and 2 or 1
	if collected then
		b.balloons_[7].popped = true
		b.red_popped_ = 1
	end
	b:advance(dt)
	assert(b.phase_ == "bonus_goro_reveal")
	local apex, stops = 208, 0
	for i = 1, 220 do
		b:advance(dt)
		apex = math.min(apex, b:goro_uy())
		if i == 24 then
			local out = dc.frame_draw_list()
			b:collect_draw_commands(out)
			local m = out.sprites[1]
			assert(m.image == "sprites/mappy" and m.frame_index == 1 and m.flip_h)
			assert(m.rel_x * 224 == 3 and m.rel_y * 288 == 224)
			assert(out.bg_images[2].src_y == 224)
		end
		if b.phase_ ~= "bonus_goro_reveal" then break end
	end
	for _, s in ipairs(b.pending_sfx_) do
		if s == "stop:bgm_bonus_play" then stops = stops + 1 end
	end
	assert(stops == 1)
	assert(apex == (broken and 29 or 126))
	assert(b.phase_ == "bonus_end_pause" and b:goro_uy() == 256)
	local red = broken and in_shaft or (collected and 1 or 0)
	assert(b.red_popped_ == red and not b.balloons_[8].popped)
	b:advance(1)
	assert(b.phase_ == "bonus_tally" and b.total_bonus_pts_ == 2000 + red * 200)
end
for _, round in ipairs({3, 7, 11, 15}) do
	check(round, false, false, 300)
	check(round, true, false, 10)
	check(round, true, true, 1)
end
local timeout = setup(3, 1)
timeout.mappy_wx_ = 90
timeout:advance(dt)
assert(timeout.phase_ == "bonus_end_pause" and not timeout.goro_popped_)

-- A real fourth landing breaks the cap. The two remaining balloons grant PERFECT.
local perfect = setup(3, 120)
perfect.mappy_wx_, perfect.mappy_uy_, perfect.shaft_idx_ = 28, 102, 0
for _ = 1, 3 do perfect.trampolines_[12]:increment_bounce() end
for i, balloon in ipairs(perfect.balloons_) do
	if i ~= 1 and i ~= 7 and i ~= 16 then
		balloon.popped = true
		perfect.red_popped_ = perfect.red_popped_ + 1
	end
end
for _ = 1, 60 do perfect:advance(dt) end
assert(perfect.trampolines_[12]:is_broken() and perfect.phase_ == "bonus_goro_reveal")
local before = perfect:score_1up()
for _ = 1, 760 do perfect:advance(dt) end
assert(perfect.is_perfect_ and perfect.total_bonus_pts_ == 10000)
assert(perfect:score_1up() == before + 10000)
print("ok: bonus ending, landing, music timeout, fourth bounce and PERFECT score")
