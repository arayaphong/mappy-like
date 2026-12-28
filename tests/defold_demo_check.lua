-- D086: one live round per visit, through the same session used by the game.
package.path = "defold/?.lua;" .. package.path
local Session = require "mappy.app.game_session"
local Bag = require "mappy.scenes.demo_rounds"
local difficulty = require "mappy.world.round_difficulty"
local events = require "mappy.core.control_events"
local draws = require "mappy.core.draw_commands"
local dt = require("mappy.core.constants").kSimStepSec
local idle, start, door = events.step_events(), events.step_events(), events.step_events()
start.start1_pressed, door.p1_door_pressed = true, true
door.p1_input.action_door = true

local function new_session(seed)
	local s = Session.new()
	assert(s:init("missing-assets", false, seed))
	s.last_game_score_, s.high_score_ = 13510, 34200
	s:push_attract_score()
	s:push_top5()
	return s
end

local function step(s, event, log, duration)
	s:step(duration or dt, event or idle)
	s:drain_sfx(log)
	local rumble = {}
	s:drain_rumble(rumble)
	assert(#rumble == 0)
end

local function shown_scores(s)
	local out = draws.frame_draw_list()
	s:collect_draw_commands(out)
	assert(out.shown_scores.score_1up == 13510 and out.shown_scores.high_score == 34200)
	assert(s:top5()[1].name == "BEH" and s:top5()[1].score == 20000)
	return out
end

local function next_demo(s)
	for _ = 1, 5000 do
		if s:demo_scene() then return s:demo_scene() end
		step(s)
	end
	error("demo never started")
end

-- Simulate real attract cycles including the host's return from Top 5 to title.
-- Budgets here diagnose a stuck test, never decide a round's outcome.
local random, reseed = math.random, math.randomseed
math.random = function() error("demo consumed gameplay RNG") end
math.randomseed = function() error("demo reseeded gameplay RNG") end
local s, expected = new_session(2), Bag.new(2)
local cleared, died = 0, 0
for visit = 1, 24 do
	local scene = next_demo(s)
	local w, n = scene:world(), expected:next_round()
	assert(w:hud().round_number == n and not difficulty.is_bonus_round(n))
	assert(not w:hud().show_lives and not w:hud().score_enabled and w.catch_grace_enabled_)
	local sounds = {}
	for _ = 1, 134 do step(s, nil, sounds) end
	assert(scene:phase_name() == "active_play")
	assert(w:mappy():wx() == 411 and w:mappy():uy() == 240 and w:camera():scroll_px() == 232)
	assert(w:mappy():find_floor_segment_at(w:layout(), 411, 240) >= 0)
	assert(#w:cats() == 1 + difficulty.make_round_difficulty(n).initial_meowky_count)
	shown_scores(s)
	local result
	for _ = 1, 20000 do
		step(s, nil, sounds)
		if not s:demo_scene() then break end
		local phase = scene:phase_name()
		if result then
			assert(result == phase, "demo restarted after its result")
		elseif phase == "round_clear" or phase == "caught_and_death" then
			result = phase
			scene.demo_controls_.current = function() error("input after result") end
			shown_scores(s)
		else
			assert(phase == "active_play")
		end
	end
	assert(result and scene:is_finished() and s.attract_:current_scene_name() == "top5")
	if result == "round_clear" then
		cleared = cleared + 1
		assert(w:items():all_collected() and not w:is_mappy_caught())
	else
		died = died + 1
		assert(w:is_mappy_caught())
	end
	assert(w:hud().round_number == n and w:hud().score_1up == 0)
	assert(sounds[#sounds] == "stop_all")
	for _, cue in ipairs(sounds) do assert(cue ~= "sfx_death") end
	shown_scores(s)
	for _ = 1, 1000 do
		if s:is_attract_cycle_finished() then break end
		step(s)
	end
	assert(s:is_attract_cycle_finished() and s:seek_scene("title"))
end
math.random, math.randomseed = random, reseed
assert(died + cleared == 24)

-- Final pickup and collision on the same step, including every pre-bonus round.
-- Position the actors directly; the actual world resolves collection and capture.
local function force_finish(scene, win)
	local w = scene:world()
	for _, item in ipairs(w:items():items()) do item.collected = win end
	local last = w:items():items()[1]
	last.collected = false
	local d = last.def
	w:mappy():spawn(d.wx, d.uy, true, 0)
	w:spawn_live_cat("goro", "patrol", d.wx + 2, d.uy, 1)
	scene.demo_controls_.current = events.player_input
end

local function enter(s)
	assert(s:seek_scene("demo-play"))
	local scene = s:demo_scene()
	for _ = 1, 134 do step(s) end
	assert(scene:phase_name() == "active_play")
	return scene
end

local function result(s, scene, win)
	force_finish(scene, win)
	step(s)
	if not win then
		assert(scene:world():is_mappy_caught() and not scene:world():is_catch_settled())
		step(s)
	end
	assert(scene:phase_name() == (win and "round_clear" or "caught_and_death"))
	if win then
		assert(not scene:world():is_mappy_caught() and not scene:bonus_round_next())
		for _, sprite in ipairs(shown_scores(s).sprites) do assert(sprite.image ~= "ui/game_over") end
	end
end

for _, win in ipairs({false, true}) do
	local session = new_session(15)
	for _ = 1, 12 do
		local demo = enter(session)
		local n = demo:world():hud().round_number
		result(session, demo, win)
		local top = session.attract_:find_scene("top5")
		top:reset()
		local hold = top.hold_rem_sec_
		local duration = win and 253 or 269
		for _ = 1, duration - 1 do step(session) end
		assert(session:demo_scene() == demo)
		step(session, nil, nil, 1.5 * dt)
		assert(demo:is_finished() and session.attract_:current_scene() == top)
		assert(math.abs(hold - top.hold_rem_sec_ - dt / 2) < 1e-8)
		assert(demo:world():hud().round_number == n)
	end
end

local function hurry(session, demo, banner)
	demo.hurry_timer_sec_ = dt
	step(session)
	assert(demo:hurry_stage() == 1)
	if banner then return end
	for _ = 1, 200 do
		if demo:hurry_stage() == 2 then break end
		step(session)
	end
	assert(demo:hurry_stage() == 2)
	demo.hurry_timer_sec_ = 3 * dt
	for _ = 1, 3 do step(session) end
	assert(demo:hurry_stage() == 3 and demo:world():gosenzo():is_active())
end

for _, event in ipairs({start, door}) do
	for _, moment in ipairs({"title", "entry", "playing", "banner", "gosenzo", "caught", "clear"}) do
		local session = new_session(2)
		local demo
		if moment == "entry" then
			assert(session:seek_scene("demo-play"))
			demo = session:demo_scene()
		elseif moment ~= "title" then
			demo = enter(session)
			if moment == "banner" or moment == "gosenzo" then hurry(session, demo, moment == "banner") end
			if moment == "clear" or moment == "caught" then result(session, demo, moment == "clear") end
		end
		if demo then
			demo:queue_sfx_after(1, "loop:bgm_main_hurry")
			demo:world():queue_sfx("sfx_door")
		end
		local sounds = {}
		step(session, event, sounds)
		assert(session:in_credit_mode() and not session:demo_scene())
		if demo then
			assert(#demo.delayed_sfx_ == 0 and demo.demo_controls_ == nil)
			assert(sounds[1] == "stop_all")
		end
		for _ = 1, 90 do step(session, nil, sounds) end
		for _, cue in ipairs(sounds) do assert(cue ~= "loop:bgm_main_hurry" and cue ~= "sfx_door") end
		step(session, event)
		for _ = 1, 1800 do
			if session:in_play_mode() then break end
			step(session)
		end
		assert(session:in_play_mode())
		local game = session:play_scene()
		local hud = game:world():hud()
		assert(hud.round_number == 1 and hud.reserve_lives == 2 and hud.score_1up == 0 and hud.high_score == 34200)
		assert(not game:is_demo() and not game.door_pulse_pending_ and game.live_move_x_ == 0)
		local bag = Bag.new(2)
		if demo then bag:next_round() end
		assert(enter(session):world():hud().round_number == bag:next_round())
	end
end
print(("ok: 24 live demos (%d clears, %d deaths), both endings on all 12 rounds, 14 interrupts"):format(cleared, died))
