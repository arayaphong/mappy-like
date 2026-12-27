-- D069: Power Door contacts, return queue and score timing through the public world API.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local PlayScene = require "mappy.scenes.play_scene"
local layout = require "mappy.world.mansion_layout"
local dt = require("mappy.core.constants").kSimStepSec
local idle = { move_x = 0, action_door = false }

local function camera_preview()
	local w = World.new()
	w:load(layout.make_round_layout(1))
	local cam = w:camera()
	local last = w:layout().max_scroll_px + 104
	for _, x in ipairs({ 199.25, 102, 104, 105, last, last + 10, last - 0.25, 105.5, 104, 103, 150 }) do
		w:mappy():spawn(x, 112, true, 0)
		local before = cam:copy()
		local scroll = w:scroll_after_mappy_px()
		for k, v in pairs(before) do assert(cam[k] == v) end
		cam:follow(x)
		assert(scroll == cam:scroll_px())
	end
	cam:lock_unclamped(0)
	assert(w:scroll_after_mappy_px() == 0)
	cam:unlock()
	w:mappy():reset()
	assert(w:scroll_after_mappy_px() == 0)
end

local function moving_camera()
	local w, l = World.new(), layout.mansion_layout()
	l.floors = { layout.floor_segment(0, 112, 0, 448) }
	w:load(l)
	w:mappy():spawn(154, 112, true, 0)
	w:spawn_cat("meowky", 225, 112, true)
	w:microwave():fire(225, 96, 1)
	-- The wave can keep travelling into the next view. It cannot hit there yet.
	w:step(dt, idle)
	assert(w:camera():scroll_px() == 50 and w:cats()[1]:is_walking())
	w:step(dt, idle)
	assert(w:microwave():is_active() and w:cats()[1]:is_wave_carried())
end

local function fire_from_door(dir)
	local w, l = World.new(), layout.mansion_layout()
	l.floors = { layout.floor_segment(0, 112, 0, 448) }
	l.doors = { layout.door_def(96, 104, true, dir > 0) }
	w:load(l)
	w:camera():lock_unclamped(0)
	w:mappy():spawn(40, 112, true, 0)
	w:door_timer():set_running(true)
	w:spawn_cat("meowky", 96 - 10 * dir, 112, dir > 0)
	w:press_door(0)
	local sounds = {}
	for i = 1, 150 do
		w:advance_timers(dt)
		w:step(dt, idle)
		w:drain_sfx(sounds)
		if i == 9 then assert(not w:microwave_busy()) end
		-- The door fires after the movement phase. Contact must happen immediately.
		if i == 10 then assert(w:microwave():is_active() and w:cats()[1]:is_wave_carried()) end
	end
	-- A scripted cat can be carried but never returns through the chimney or scores.
	assert(table.concat(sounds, ",") == "sfx_microwave,stop:sfx_microwave")
	assert(not w:microwave_busy() and w:hud().score_1up == 0 and not w:cats()[1]:is_chimney_waiting())
end

local function wait_for_wave(dir, caught)
	local scene = PlayScene.new()
	scene:start_new_game(20000, 1)
	local w = scene:world()
	w:load(layout.make_round_layout(1))
	w:camera():set_scroll(1)
	w:mappy():spawn(235, 112, true, 0)
	-- Spawn Goro first to distinguish spawn order from queue priority.
	w:spawn_live_cat("goro", "patrol", 101, 112, -1)
	w:spawn_live_cat("meowky", "chaser", 103, 112, -1)
	w:spawn_live_cat("meowky", "chaser", 106, 112, -1)
	w:spawn_live_cat("meowky", "chaser", 106, 162, 1)
	w:spawn_live_cat("meowky", "chaser", 102, 112, -1)
	w:spawn_cat("meowky", 101, 112, true)
	local cats, hud, beam = w:cats(), w:hud(), w:microwave()
	assert(cats[5]:hit_by_bell())
	hud.score_1up = 19000
	beam:fire(101, 96, dir)
	w:resolve_microwave({ beam_finished = false })
	assert(cats[1]:is_wave_carried() and cats[2]:is_wave_carried() and cats[3]:is_wave_carried())
	assert(cats[6]:is_wave_carried())
	if caught then scene:begin_caught() else scene:begin_round_clear() end
	scene:drain_sfx(nil)

	local finish, resume = dir > 0 and 101 or 95, dir > 0 and 192 or 188
	for i = 1, resume do
		scene:advance_timers(dt)
		assert(scene:advance(dt) == 0)
		local sounds = {}
		scene:drain_sfx(sounds)
		assert(w:camera():scroll_px() == 1 and w:mappy():wx() == 235)
		assert(cats[4]:wx() == 106 and cats[4]:is_walking() and cats[5]:is_bell_stunned())
		if i == 2 then assert(cats[1]:wx() == 101 + dir * 1.25) end
		assert(beam:is_active() == (i < finish))
		assert(beam:is_score_active() == (i >= finish and i < resume))
		assert(scene.phase_sec_ == (i == resume and dt or 0))
		if i == finish then
			assert(table.concat(sounds) == "stop:sfx_microwave")
			assert(not cats[6]:is_chimney_waiting())
			for j, beats in ipairs({ 6, 4, 5 }) do
				assert(cats[j]:is_chimney_waiting() and cats[j].chimney_beats_ == beats)
			end
			w:step_microwave_only(0)
			w:step(0, idle)
		elseif i == finish + 1 then
			assert(table.concat(sounds) == "sfx_extra_life")
			assert(beam.score_age_sec_ == (dir > 0 and dt or 0))
		else
			-- The scene can also stop background music at the start of the wait.
			for _, name in ipairs(sounds) do assert(name:match("^stop:bgm_")) end
		end
		assert(hud.score_1up == (i <= finish and 19000 or 20600))
		assert(hud.reserve_lives == (i <= finish and 0 or 1))
	end
	-- While the sign travels, the first live cat in spawn order takes three beats.
	assert(cats[1].chimney_beats_ == 3 and cats[2].chimney_beats_ == 4 and cats[3].chimney_beats_ == 5)
end

local function end_at_edge(count, reset)
	local w = World.new()
	local l = layout.make_round_layout(1)
	w:load(l)
	w:camera():lock_unclamped(0)
	for i = 1, count do w:spawn_live_cat("meowky", "chaser", 224, 112, -1) end
	w:microwave():fire(224, 96, 1)
	w:resolve_microwave({ beam_finished = false })
	w:step(dt, idle)
	assert(w:microwave():is_active())
	w:step(dt, idle)
	local sounds = {}
	w:drain_sfx(sounds)
	assert(table.concat(sounds) == "stop:sfx_microwave" and w:hud().score_1up == 0)
	assert(not w:microwave():is_active() and w:microwave_busy() == (count > 0))
	if reset == "load" then w:load(l) end
	if reset == "respawn" then w:reset_for_respawn() end
	w:set_frozen(true)
	w:step(dt, idle)
	local score = w:hud().score_1up
	w:step_microwave_only(dt)
	w:drain_sfx(sounds)
	assert(#sounds == 1 and w:hud().score_1up == score)
	return score
end

local function independent_events()
	local beam = World.new():microwave()
	beam:fire(224, 96, 1)
	local first = beam:update(dt, 0)
	local last = beam:update(dt, 0)
	assert(not first.beam_finished and last.beam_finished)
	assert(not beam:update(0, 0).beam_finished and last.beam_finished)
end

camera_preview()
moving_camera()
independent_events()
for _, dir in ipairs({ -1, 1 }) do
	fire_from_door(dir)
	wait_for_wave(dir, true)
	wait_for_wave(dir, false)
end
assert(end_at_edge(0) == 0)
assert(end_at_edge(1) == 200)
assert(end_at_edge(2, "respawn") == 400)
assert(end_at_edge(2, "load") == 0)
assert(end_at_edge(10) == 5000)
print("ok: D069 Power Door wave hits, chimney order, delayed score and death/clear waits")
