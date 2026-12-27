-- D063: follow all three routes through READY in the same PlayScene.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local PlayScene = require "mappy.scenes.play_scene"
local dt = require("mappy.core.constants").kSimStepSec
local draw = require("mappy.core.draw_commands").reusable_draw_list()
math.randomseed(2)
local scene = PlayScene.new()

local function step(ticks)
	local seconds = (ticks or 1) * dt
	scene:advance_timers(seconds)
	assert(scene:advance(seconds) == 0)
	scene:drain_sfx(nil)
	scene:drain_rumble(nil)
end

local function until_phase(phase)
	for _ = 1, 3000 do
		if scene:phase_name() == phase then return end
		step()
	end
	error("failed to reach " .. phase .. " from " .. scene:phase_name())
end

local function shows(text)
	for _, cmd in ipairs(draw.fg_texts) do
		if cmd.text == text then return true end
	end
	return false
end

local function check_ready(round, duration, round_at, after_miss)
	until_phase("respawn_ready")
	for tick = 0, duration - 1 do
		assert(scene:phase_name() == "respawn_ready")
		scene:collect_draw_commands(draw)
		assert(shows("PLAYER 1  READY!") == (after_miss and tick >= 2))
		assert(shows("ROUND " .. round) == (tick >= round_at))
		if tick < duration - 1 then step() end
	end
	-- Carry half a step through each boundary. Losing that fraction shifts
	-- the first controllable movement even though the READY picture matches.
	step(1.5)
	assert(scene:phase_name() == "respawn_pre_play")
	assert(math.abs(scene.phase_sec_ - 0.5 * dt) < 1e-9)
	for _ = 1, 125 do step() end
	assert(scene:phase_name() == "respawn_pre_play")
	step()
	assert(scene:phase_name() == "active_play")
	assert(math.abs(scene.play_elapsed_sec_ - 0.5 * dt) < 1e-9)
	assert(scene:current_hud().round_number == round)
end

scene:start_new_game(20000, 1)
until_phase("caught_and_death")
check_ready(1, 124, 63, true)
assert(scene:current_hud().reserve_lives == 1)
scene:begin_round_clear()
check_ready(2, 64, 3, false)
scene:begin_round_clear()
until_phase("bonus_intro")
check_ready(4, 61, 0, false)
print("ok: D063 READY cards after a miss, round clear and bonus preserve the remaining time")
