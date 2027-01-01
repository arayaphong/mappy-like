-- D115: a whole trampoline over Mappy's head stops him in the bonus round. Only a torn one lets him up.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local dt = require("mappy.core.constants").kSimStepSec

local function rising(shaft, uy, torn)
	local b = Bonus.new()
	b:start_bonus(3, 0, 20000, 2, 0)
	b.phase_, b.balloons_, b.next_step_sfx_ = "bonus_playing", {}, {}
	b.camera_:unlock()
	b.camera_:set_scroll(1)
	b.mappy_wx_, b.mappy_uy_ = 28 + 48 * shaft, uy
	b:sync_shaft_idx()
	if torn then for _ = 1, 4 do b.trampolines_[torn]:increment_bounce() end end
	b:begin_rise()
	return b
end

-- Shaft, its upper trampoline and the lower one, if any. The one of shaft 0 hangs over Goro's balloon.
local bounces, leaps = 0, 0
for _, c in ipairs { { 8, 9, 1 }, { 5, 10, 4 }, { 2, 11, 7 }, { 0, 12 } } do
	local shaft, upper, lower = unpack(c)
	local line = Bonus.new()
	line:start_bonus(3, 0, 20000, 2, 0)
	line = line.trampolines_[upper]:uy()
	for uy = line + 7, 232 do
		local b = rising(shaft, uy)
		local top, state = uy, nil
		for _ = 1, 120 do
			b:advance(dt)
			top = math.min(top, b:mappy_uy())
			if b:mappy_state_name() == "ceiling_bounce" then state = true end
			if b:mappy_state_name() == "trampoline_dip" or b.phase_ ~= "bonus_playing" then break end
		end
		bounces = bounces + 1
		assert(state and top >= line + 1 and top <= line + 3, ("shaft %d from %g: %g"):format(shaft, uy, top))
		assert(b.trampolines_[upper]:bounce_count() == 0)
		assert(lower and b.active_tramp_idx_ == lower - 1 or b:mappy_uy() > 232)
		-- Torn, it is a hole: on to the roof.
		b = rising(shaft, uy, upper)
		for _ = 1, 120 do
			b:advance(dt)
			if b:mappy_state_name() == "ceiling_bounce" then break end
		end
		assert(b:mappy_uy() <= 40 and b:mappy_uy() > 36)
	end
	-- No leap out of this shaft or into it cuts through the line.
	for _, from in ipairs { shaft - 1, shaft, shaft + 1 } do
		for uy = line + 1, 234 do
			for _, dir in ipairs { -1, 1 } do
				if from >= 0 and from <= 8 and (from == shaft or from + dir == shaft) then
					local b = rising(from, uy)
					b:set_player_controls({ move_x = dir })
					b:advance(dt)
					local landed
					for _ = 1, 40 do
						if b:mappy_state_name() ~= "leap_arc" and b:mappy_state_name() ~= "wall_rebound" then break end
						b:advance(dt)
						if math.abs(b:mappy_wx() - 28 - 48 * shaft) < 22 then
							assert(b:mappy_uy() >= line + 1, ("leap %d to %d from %g: %g"):format(from, from + dir, uy, b:mappy_uy()))
							landed = true
						end
					end
					if landed then leaps = leaps + 1 end
				end
			end
		end
	end
end

-- He still jumps on it from above, and rises from it to the roof.
for _, c in ipairs { { 8, 9 }, { 5, 10 }, { 2, 11 }, { 0, 12 } } do
	local b = rising(c[1], 90)
	b.mappy_state_ = "shaft_fall"
	for _ = 1, 60 do
		b:advance(dt)
		if b:mappy_state_name() == "trampoline_rise" then break end
	end
	assert(b:mappy_state_name() == "trampoline_rise" and b.active_tramp_idx_ == c[2] - 1)
	for _ = 1, 80 do
		b:advance(dt)
		if b:mappy_state_name() == "ceiling_bounce" then break end
	end
	assert(b:mappy_uy() <= 40)
end
print(("ok: D115 %d rises stop under a whole upper trampoline, and no part of %d leaps goes through one"):format(bounces, leaps))
