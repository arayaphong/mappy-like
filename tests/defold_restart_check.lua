-- D059: END GAME reuses the same play scene even when interrupted between simulation steps.
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.game_session"
local controls = require "mappy.core.control_events"
local draw = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec

local idle, start = controls.step_events(), controls.step_events()
start.start1_pressed = true

local function step(s, event, sounds)
	s:step(dt, event or idle)
	s:drain_sfx(sounds)
	s:drain_rumble(nil)
end

local function until_phase(s, phase, sounds)
	for _ = 1, 2000 do
		if s:in_play_mode() and s:play_scene():phase_name() == phase then return end
		step(s, idle, sounds)
	end
	error("did not reach " .. phase)
end

local function begin_play(s, sounds)
	assert(s:in_credit_mode())
	for _ = 1, 90 do step(s) end -- Let the PUSH START screen scroll in.
	step(s, start, sounds)
	until_phase(s, "active_play", sounds)
	return s:play_scene():world()
end

local function new_game()
	math.randomseed(2)
	local s = Session.new()
	assert(s:init("assets"))
	step(s, start)
	return s, begin_play(s)
end

local function restart(s, sounds)
	assert(s:can_end_game())
	s:end_current_game()
	return begin_play(s, sounds)
end

local function visible_items(s)
	local list = draw.frame_draw_list()
	s:collect_draw_commands(list)
	local count = 0
	for _, cmd in ipairs(list.sprites) do
		if cmd.image == "sprites/items" then count = count + 1 end
	end
	return count
end

local function check_items(delay)
	local s = new_game()
	local expected = visible_items(s)
	assert(expected > 0)
	until_phase(s, "respawn_pre_play")
	for _ = 1, delay do step(s) end
	assert(visible_items(s) == (delay < 3 and 0 or expected), "respawn visibility changed")
	local w = restart(s)
	assert(w:items():remaining_count() == 10)
	assert(visible_items(s) == expected, "restart inherited hidden items at respawn step " .. delay)
end

local function check_music(delay)
	local s = new_game()
	for _ = 1, delay do step(s) end
	local sounds = {}
	restart(s, sounds)
	local starts = 0
	for _, name in ipairs(sounds) do
		assert(name ~= "loop:bgm_main", "main theme carried over at play step " .. delay)
		if name == "bgm_round_start" then starts = starts + 1 end
	end
	assert(starts == 1)
	local playing = {}
	for _ = 1, 3 do step(s, idle, playing) end
	assert(#playing == 1 and playing[1] == "loop:bgm_main", "missing or duplicate main theme")
end

local function check_score(interrupt)
	local s, w = new_game()
	w:award_points(25000)
	-- Stop between knocking two cats down and crediting them on the next step.
	w.pending_cat_knock_bonus_ = 2
	w:cats()[2]:sweep_by_microwave(1, 1.25 / require("mappy.core.constants").kSimStepSec)
	w:resolve_microwave({ beam_finished = true })
	assert(w:hud().score_1up == 25000)
	if interrupt then w = restart(s) end
	step(s)
	if interrupt then
		assert(w:hud().score_1up == 0, "restart inherited door or wave points")
		assert(w:hud().high_score == 25000 and w:hud().reserve_lives == 2)
	else
		assert(w:hud().score_1up == 25300, "lost points during normal play")
	end
end

-- Interrupt on each vulnerable step, plus the first step after the window.
for delay = 0, 3 do
	check_items(delay)
	check_music(delay)
end
check_score(false)
check_score(true)
print("D059: END GAME restart preserves high score and resets items, music and pending points")
