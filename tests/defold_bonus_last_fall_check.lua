-- D113: when the tune ends while Mappy falls with no trampoline left to catch him, the fall still
-- goes on to the bottom or to Goro's balloon. Every other motion stops with the tune.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local dt = require("mappy.core.constants").kSimStepSec

-- A red trampoline right under him. index: of the trampoline. torn: others already gone.
local function setup(round, shaft, index, torn, ticks)
	local b = Bonus.new()
	b:start_bonus(round, 0, 20000, 2, 0)
	b.phase_, b.next_step_sfx_ = "bonus_playing", {}
	b.camera_:unlock()
	b.camera_:set_scroll(1)
	local tr = b.trampolines_[index]
	for _ = 1, 3 do tr:increment_bounce() end
	for _, i in ipairs(torn) do
		for _ = 1, 4 do b.trampolines_[i]:increment_bounce() end
	end
	b.mappy_wx_, b.mappy_uy_, b.shaft_idx_ = 28 + 48 * shaft, math.floor(tr:uy() / 2) * 2 - 30, shaft
	b.play_remaining_sec_ = ticks * dt
	return b
end

-- Where he is at every step until the scene leaves play, and how often the tune was stopped.
local function run(b)
	local path, stops, sfx = {}, 0, {}
	for _ = 1, 200 do
		if b.phase_ ~= "bonus_playing" then break end
		b:advance(dt)
		path[#path + 1] = b:mappy_uy()
	end
	local ended = b.phase_
	b:advance(dt) -- A queued stop is heard one step later.
	b:drain_sfx(sfx)
	for _, s in ipairs(sfx) do stops = stops + (s == "stop:bgm_bonus_play" and 1 or 0) end
	return path, ended, stops
end

local finished, frozen = 0, 0
local function check(round, shaft, index, torn, saved)
	local whole, how = run(setup(round, shaft, index, torn, 10000))
	local tears
	for ticks = 1, #whole do
		local b = setup(round, shaft, index, torn, ticks)
		local path, ended, stops = run(b)
		-- The step of the landing decides: from then on the trampoline is lost.
		local probe = setup(round, shaft, index, torn, 10000)
		for _ = 1, ticks do probe:advance(dt) end
		local lost = probe.tear_steps_left_ >= 0 or probe.trampolines_[index]:is_broken()
		tears = tears or lost and ticks
		local where = ("round %d shaft %d trampoline %d tune %d"):format(round, shaft, index, ticks)
		if lost and not saved then
			finished = finished + 1
			assert(#path == #whole and ended == how, where)
			for i, uy in ipairs(path) do assert(uy == whole[i], where) end
			assert(b.trampolines_[index]:is_broken())
			if how == "bonus_goro_reveal" then
				assert(b.goro_popped_)
				for _ = 1, 400 do b:advance(dt) end
				assert(b.phase_ == "bonus_tally" and b.total_bonus_pts_ >= 2000)
			else
				assert(ended == "bonus_end_pause" and b:mappy_uy() >= 256)
				b:advance(46 * dt)
				assert(b.phase_ == "bonus_tally")
			end
			assert(stops == 1, where .. ": stops " .. stops)
		else
			frozen = frozen + 1
			assert(#path == ticks and ended == "bonus_end_pause" and stops == 1, where)
		end
	end
	assert(tears and #whole > tears + 2)
end

for _, round in ipairs { 3, 7, 11, 15 } do
	-- The bottom trampolines stand from shaft 8 down to 1, and 12 is the one over Goro.
	for shaft = 1, 8 do check(round, shaft, 9 - shaft, {}, false) end
	check(round, 0, 12, {}, false)
	for shaft, upper in pairs { [8] = 9, [5] = 10, [2] = 11 } do
		check(round, shaft, upper, {}, true)
		check(round, shaft, upper, { 9 - shaft }, false)
	end
end
print(("ok: D113 %d last falls go on to their end after the tune, %d others stop with it"):format(finished, frozen))
