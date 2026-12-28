-- D077: check motion through the scene, including contacts and queued effects.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local rumble = require "mappy.core.rumble_events"
local dt = require("mappy.core.constants").kSimStepSec

local function playing(x, y)
	local b = Bonus.new()
	b:start_bonus(3, 19990, 20000, 2, 0)
	b.phase_ = "bonus_playing"
	b.camera_:unlock()
	b.camera_:set_scroll(x - 104)
	b.mappy_wx_, b.mappy_uy_ = x, y
	b:sync_shaft_idx()
	b.balloons_, b.next_step_sfx_ = {}, {}
	return b
end

local function check_step(b, state, x, y)
	b:advance(dt)
	assert(b:mappy_state_name() == state, b:mappy_state_name())
	assert(b:mappy_wx() == x and b:mappy_uy() == y,
		("expected (%g, %g), got (%g, %g)"):format(x, y, b:mappy_wx(), b:mappy_uy()))
end

-- The pre-start nudge happens just once before ordinary falling begins.
local ready = Bonus.new()
ready:reset()
ready:advance((256 + 94) * dt)
assert(ready:phase_name() == "bonus_pre_start" and ready:mappy_uy() == 96)
check_step(ready, "shaft_fall", 412, 98)
ready:advance((157 - 95) * dt)
assert(ready:phase_name() == "bonus_playing" and ready:mappy_uy() == 98)
check_step(ready, "shaft_fall", 412, 100)

-- A landing scores once. The spring updates once per step, including the first dip.
local events = { rumble.TrampolineBounce1, rumble.TrampolineBounce2, rumble.TrampolineBounce3, rumble.TrampolineBreak }
for landing, event in ipairs(events) do
	local b = playing(28, 102)
	local tr = b:trampolines()[12]
	for _ = 1, landing - 1 do tr:increment_bounce() end
	if landing < 4 then
		for _, y in ipairs({105, 107, 109, 111}) do
			check_step(b, "trampoline_dip", 28, y)
			assert(#b.pending_sfx_ == 1)
		end
		check_step(b, "trampoline_rise", 28, 111)
		assert(b.pending_sfx_[2] == "sfx_trampoline")
		for y = 109, 99, -2 do check_step(b, "trampoline_rise", 28, y) end
		assert(tr:bounce_count() == landing - 1)
		check_step(b, "trampoline_rise", 28, 97)
		assert(tr:bounce_count() == landing and #b.pending_sfx_ == 2)
	else
		check_step(b, "trampoline_dip", 28, 107)
		assert(not tr:is_broken())
		check_step(b, "trampoline_dip", 28, 109)
		assert(tr:is_broken())
		check_step(b, "shaft_fall", 28, 110)
		assert(#b.pending_sfx_ == 1)
	end
	assert(b:score_1up() == 20000 and b:reserve_lives() == 3)
	assert(b.pending_sfx_[1] == "sfx_extra_life")
	assert(#b.pending_rumble_ == 1 and b.pending_rumble_[1] == event)
end

-- A red balloon reached after rising reverses motion on the next whole step.
local pop = playing(172, 99)
pop:begin_rise()
pop.balloons_ = { { wx = 172, uy = 89 }, { wx = 172, uy = 97 } }
pop:advance(0.37 * dt)
assert(pop:mappy_uy() == 99 and pop.red_popped_ == 0)
pop:advance(0.63 * dt)
assert(pop:mappy_state_name() == "shaft_fall" and pop:mappy_uy() == 97)
assert(pop.balloons_[1].popped and not pop.balloons_[2].popped and pop.red_popped_ == 1)
check_step(pop, "shaft_fall", 172, 98)
assert(pop.red_popped_ == 2 and table.concat(pop.pending_sfx_, ",") == "sfx_item,sfx_item")

-- Ceiling contact takes priority over steering. The fall begins without a pause.
local ceiling = playing(28, 40)
ceiling:begin_rise()
ceiling:set_player_controls({ move_x = 1 })
for _, y in ipairs({38, 37, 36, 35, 35, 35, 35, 36, 37, 38, 40}) do
	check_step(ceiling, "ceiling_bounce", 28, y)
end
check_step(ceiling, "shaft_fall", 28, 42)

local function launch(x, y, dir)
	local b = playing(x, y)
	b:begin_rise()
	b:set_player_controls({ move_x = dir })
	check_step(b, "leap_arc", x, y)
	assert(b:mappy_facing_right() == (dir > 0))
	b:set_player_controls({ move_x = -dir })
	return b
end

-- The same wall is solid high up and open lower down. Turning midair cannot redirect a leap.
for _, dir in ipairs({-1, 1}) do
	local x = dir > 0 and 172 or 220
	local wall = launch(x, 80, dir)
	for i, y in ipairs({77, 74, 72, 70, 68, 66, 65}) do
		check_step(wall, "leap_arc", x + dir * 2 * i, y)
	end
	local heights = {65, 65, 65, 65, 66, 67}
	for i, dx in ipairs({14, 12, 9, 7, 5, 2}) do
		check_step(wall, "wall_rebound", x + dir * dx, heights[i])
		assert(wall:camera_scroll_px() == wall:mappy_wx() - 104)
	end
	check_step(wall, "shaft_fall", x, 70)
	assert(wall:camera_scroll_px() == x - 104)

	local gap = launch(x, 164, dir)
	local shaft = gap:shaft_idx()
	gap.balloons_ = { { wx = x + 2 * dir, uy = 161 } }
	check_step(gap, "leap_arc", x + 2 * dir, 161)
	assert(gap.red_popped_ == 1)
	for _ = 2, 23 do gap:advance(dt) end
	assert(gap:mappy_state_name() == "leap_arc" and gap:mappy_wx() == x + 46 * dir)
	check_step(gap, "shaft_fall", x + 48 * dir, 156)
	assert(gap:shaft_idx() == shaft + dir and gap:camera_scroll_px() == x + 48 * dir - 104)
end

-- The big balloon starts a separate jump. The last 24 steps are tied to Goro's clock.
local ledge = playing(36, 214)
ledge.balloons_ = { { wx = 20, uy = 208, is_goro = true } }
ledge:set_player_controls({ move_x = 1 })
check_step(ledge, "leap_arc", 36, 216)
assert(ledge:phase_name() == "bonus_goro_reveal")
for _ = 1, 11 do ledge:advance(dt) end
check_step(ledge, "leap_arc", 19.5, 210)
for _ = 13, 23 do ledge:advance(dt) end
assert(ledge:mappy_state_name() == "leap_arc" and not ledge:mappy_facing_right())
check_step(ledge, "on_floor", 3, 224)
assert(ledge:mappy_facing_right() and ledge.mappy_pose_ == 1)
check_step(ledge, "on_floor", 3, 224)

-- Falling out ends contact checks before any balloon can be collected.
local bottom = playing(28, 254)
bottom.balloons_ = { { wx = 28, uy = 256 } }
check_step(bottom, "shaft_fall", 28, 256)
assert(bottom:phase_name() == "bonus_end_pause" and bottom.red_popped_ == 0)
assert(#bottom.pending_sfx_ == 0 and bottom.next_step_sfx_[1] == "stop:bgm_bonus_play")
bottom:advance(dt)
assert(#bottom.pending_sfx_ == 1 and bottom.pending_sfx_[1] == "stop:bgm_bonus_play")
print("ok: D077 bonus start, landings, tears, balloon timing, ceiling, rebounds, shaft crossings, ledge and falls")
