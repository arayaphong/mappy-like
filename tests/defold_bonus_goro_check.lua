-- D078: verify the full reveal through the scene, including music and pop order.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local dt = require("mappy.core.constants").kSimStepSec

local function sounds(b)
	local out = {}
	b:drain_sfx(out)
	return table.concat(out, ",")
end

local function release(broken, music_steps)
	local b = Bonus.new()
	b:reset()
	b.phase_ = "bonus_playing"
	b.camera_:unlock()
	b.next_step_sfx_ = {}
	b.mappy_wx_, b.mappy_uy_ = 36, 214
	b.play_remaining_sec_ = (1 + music_steps) * dt
	if broken then
		for _ = 1, 4 do b:trampolines()[12]:increment_bounce() end
	end
	b:advance(dt)
	assert(b:phase_name() == "bonus_goro_reveal" and b.goro_step_ == 0)
	assert(b:goro_wx() == 28 and b:goro_uy() == 208)
	local stop = music_steps == 0 and "stop:bgm_bonus_play," or ""
	assert(sounds(b) == "sfx_item," .. stop .. "sfx_bonus_goro")
	return b
end

-- Round 3 has two red balloons in the last shaft. Music can expire anywhere in the arc.
local function check_reveal(broken, music_steps)
	local b = release(broken, music_steps)
	local turn, top, finish = 41, 126, 106
	if broken then turn, top, finish = 90, 29, 204 end
	local count = 0
	for i = 1, finish do
		local y = i <= turn and math.max(top, 208 - 2 * i) or math.min(256, top + 2 * (i - turn))
		local prev = b:goro_uy()
		b:advance(0.37 * dt)
		assert(b:goro_uy() == prev and b.goro_step_ == i - 1)
		b:advance(0.63 * dt)
		assert(b:goro_wx() == 28 and b:goro_uy() == y, "position at step " .. i)
		assert(b:phase_name() == (i == finish and "bonus_end_pause" or "bonus_goro_reveal"))
		local expected = {}
		if i == math.min(finish, music_steps) then expected[#expected + 1] = "stop:bgm_bonus_play" end
		if i == 38 or (broken and i == 76) then expected[#expected + 1] = "sfx_bonus_goro" end
		if broken and (i == 72 or i == 84) then
			expected[#expected + 1] = "sfx_item"
			count = count + 1
		end
		assert(sounds(b) == table.concat(expected, ","), "sound order at step " .. i)
		assert(b.red_popped_ == count and b:score_1up() == 0)
	end
	assert(b.play_remaining_sec_ == 0)
	b:advance(45 * dt)
	assert(b:phase_name() == "bonus_end_pause")
	b:advance(dt)
	assert(b:phase_name() == "bonus_tally" and sounds(b) == "")
	b:advance(485 * dt)
	assert(b:score_1up() == 0)
	b:advance(dt)
	assert(b:score_1up() == (broken and 2400 or 2000))
	assert(sounds(b) == "bgm_bonus_end")
	b:advance(94 * dt)
	assert(b:is_finished() and b:score_1up() == b.total_bonus_pts_ and sounds(b) == "")
end

for _, broken in ipairs({false, true}) do
	for _, steps in ipairs({0, 38, 72, 106, 120, 204, 300}) do
		check_reveal(broken, steps)
	end
end

-- At step 38 the music, Goro's call and two pops coincide. Horizontal reach is
-- exclusive, vertical reach inclusive. An intact trampoline prevents all pickups.
for _, broken in ipairs({false, true}) do
	local b = release(broken, 38)
	b.balloons_ = {
		{ wx = 13, uy = 124 }, { wx = 43, uy = 124 },
		{ wx = 12, uy = 124 }, { wx = 44, uy = 124 },
		{ wx = 28, uy = 124, popped = true }, { wx = 28, uy = 124, is_goro = true },
		{ wx = 28, uy = 21 }, { wx = 28, uy = 20 },
	}
	b:advance(37 * dt)
	assert(b.red_popped_ == 0 and sounds(b) == "")
	b:advance(dt)
	local pops = broken and ",sfx_item,sfx_item" or ""
	assert(sounds(b) == "stop:bgm_bonus_play,sfx_bonus_goro" .. pops)
	assert(b.red_popped_ == (broken and 2 or 0))
	assert(not b.balloons_[3].popped and not b.balloons_[4].popped and not b.balloons_[6].popped)
	if broken then
		b:advance(51 * dt)
		assert(b:goro_uy() == 30 and b.red_popped_ == 2 and sounds(b) == "sfx_bonus_goro")
		b:advance(dt)
		assert(b:goro_uy() == 29 and b.balloons_[7].popped and not b.balloons_[8].popped)
		assert(b.red_popped_ == 3 and sounds(b) == "sfx_item")
	end
	-- A fresh balloon directly in the return path must survive the fall.
	local below = { wx = 28, uy = 180 }
	b.balloons_[#b.balloons_ + 1] = below
	b:advance((broken and 114 or 68) * dt)
	assert(b:phase_name() == "bonus_end_pause" and not below.popped)
	assert(b.red_popped_ == (broken and 3 or 0) and sounds(b) == "")
end

-- Releasing Goro again on the same scene starts a fresh clock and ascent.
local replay = release(true, 300)
replay:advance(92.5 * dt)
assert(replay:goro_uy() == 33)
replay:reset()
replay.phase_ = "bonus_playing"
replay.mappy_wx_, replay.mappy_uy_ = 36, 214
replay:advance(dt)
replay:advance(0.5 * dt)
assert(replay.goro_step_ == 0 and replay:goro_uy() == 208)
replay:advance(0.5 * dt)
assert(replay.goro_step_ == 1 and replay:goro_uy() == 206 and replay.red_popped_ == 0)

print("ok: D078 Goro apex, fall, balloon bounds, music and call order, pause and award timing")
