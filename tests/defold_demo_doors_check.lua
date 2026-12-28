-- D090: exercise tactical decisions through ordinary player inputs.
package.path = "defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local difficulty = require "mappy.world.round_difficulty"
local dt = require("mappy.core.constants").kSimStepSec
local tactics = require "mappy.scenes.demo_doors"
local Controls = require "mappy.scenes.demo_controls"

local function setup(round, x, y, dir)
	local w = World.new()
	w:load(layout.make_round_layout(round))
	w:apply_difficulty(difficulty.make_round_difficulty(round))
	w:door_timer():set_running(true)
	w:mappy():spawn(x, y, dir > 0, 0)
	w:follow_mappy()
	return w, Controls.new()
end

local function step(w, c)
	w:advance_timers(dt)
	local input = c:current(w)
	w:step(dt, input)
	return input
end

local function target(w, x, y)
	for i, item in ipairs(w:items():items()) do
		item.collected = i ~= 1
		if i == 1 then item.def.wx, item.def.uy = x, y end
	end
end

local function idle(w, n)
	for _ = 1, n do
		w:advance_timers(dt)
		w:step(dt, { move_x = 0 })
	end
end

-- Opening and shutting from either side must actually knock a live walker.
-- A later opening for passage is a separate decision after the slam.
for _, a in ipairs({
	{44, 176, 1, 7, 104, 124}, {404, 144, -1, 5, 342, 326},
	{34, 176, 1, 7, 102, 124, true}, {408, 144, -1, 5, 343, 326, true},
}) do
	local x, y, dir, i, enemy, goal, open = unpack(a)
	local w, c = setup(1, x, y, dir)
	target(w, goal, y)
	if open then
		w:open_door(i - 1)
		idle(w, 12)
	end
	w:spawn_live_cat("meowky", "chaser", enemy, y, -dir)
	local cat, door = w:cats()[1], w:doors()[i]
	local hit, attacks = false, 0
	for t = 1, 110 do
		local moving = door:is_opening() or door:is_closing()
		local input = step(w, c)
		if t == 1 then assert(input.action_door and c.reason == (open and "close" or "strike")) end
		if moving then assert(not input.action_door) end
		if c.reason == "close" or c.reason == "strike" then attacks = attacks + 1 end
		hit = hit or cat:state() == "door_knockback"
		assert(not w:is_mappy_caught() and w:mappy():state() ~= "door_knockback")
		if w:items():all_collected() then break end
	end
	assert(hit and attacks == 1 and w:items():all_collected())
end

-- Do not press through a nearer hinge. The off-camera one is ineligible
-- even when its position and the facing would otherwise permit a press.
do
	local Door = require("mappy.world.door").Door
	local w = setup(1, 44, 176, 1)
	local near, far = w:doors()[7], Door.new(100, 168, true, true, w:door_timer())
	w.doors_ = { far, near }
	w:spawn_live_cat("meowky", "chaser", 118, 176, -1)
	w:spawn_live_cat("meowky", "chaser", 126, 176, -1)
	assert(tactics.wave_targets(w, far) == 2 and w:door_for_press(true) == 1)
	assert(tactics.decide(w, 0) == nil)
	assert(near:is_closed() and far:is_closed() and not w:microwave_busy())
	target(w, 124, 176)
	local c = Controls.new()
	for _ = 1, 30 do
		if step(w, c).action_door then break end
	end
	assert(near:is_opening() and far:is_closed())
	w.doors_ = { Door.new(280, 168, false, true, w:door_timer()) }
	assert(w:door_for_press(true) == 1 and not tactics.decide(w, 1))
end

-- An incoming cat is still outside the swing. Wait and then hit it.
do
	local w, c = setup(1, 44, 176, 1)
	target(w, 124, 176)
	w:spawn_live_cat("meowky", "chaser", 121, 176, -1)
	assert(step(w, c).move_x == 0 and c.reason == "wait")
	local hits = 0
	for _ = 1, 36 do
		if step(w, c).action_door then hits = hits + 1 end
	end
	assert(hits == 1 and not w:is_mappy_caught() and w:cats()[1]:state() ~= "walk")
end

-- Walk up to the back of a closed leaf. The world must use the old
-- facing on the step away and the player must stay clear as it swings.
do
	local w, c = setup(1, 116, 176, -1)
	target(w, 48, 176)
	local d = w:doors()[7]
	-- Keep the planned direction while arranging a very close approach.
	assert(c:current(w).action_door and d:is_closed())
	w:mappy():spawn(96, 176, false, 0)
	local first = step(w, c)
	assert(first.action_door and first.move_x == 1 and c.reason == "backstep")
	assert(d:is_opening())
	for _ = 1, 12 do
		assert(not step(w, c).action_door and w:mappy():is_on_floor())
	end
	assert(d:is_open() and w:mappy():wx() < 96)
end

-- Do not fire early for an isolated cat, a different floor or the wrong
-- side. With two in the beam, both directions must produce real sweeps.
for _, a in ipairs({{31, 240, 1, 10, 108, 126}, {410, 208, -1, 8, 328, 310}}) do
	local x, y, dir, i, enemy, goal = unpack(a)
	local w, c = setup(1, x, y, dir)
	local d = w:doors()[i]
	target(w, goal, y)
	w:spawn_live_cat("meowky", "chaser", enemy, y, -dir)
	assert(tactics.wave_targets(w, d) == 1 and not tactics.decide(w, dir))
	w:spawn_live_cat("meowky", "chaser", enemy + dir * 12, y, -dir)
	assert(tactics.wave_targets(w, d) == 2)
	local pressed, carried = 0, false
	for t = 1, 80 do
		local input = step(w, c)
		if input.action_door then pressed = pressed + 1 end
		if t == 1 then assert(input.action_door and c.reason == "power") end
		if w:cats()[1]:is_wave_carried() and w:cats()[2]:is_wave_carried() then carried = true end
	end
	assert(pressed == 1 and carried and d:power_spent() and w:microwave():dir() == dir)
	assert(tactics.wave_targets(w, d) == 0)
	-- Shut and reopen the spent door after the score has left the screen.
	for _ = 1, 400 do
		if not w:microwave_busy() then break end
		w:step_microwave_only(dt)
	end
	w.cats_ = {}
	w:press_door(i - 1)
	idle(w, 12)
	assert(d:is_closed() and d:power_spent() and not w:microwave_busy())
	w:mappy():spawn(d:hinge_wx() - dir * 36, y, dir > 0, 0)
	w:follow_mappy()
	assert(tactics.decide(w, dir) == "open")
	w:step(dt, { move_x = dir, action_door = true })
	idle(w, 16)
	assert(d:is_open() and not w:microwave_busy())
end

do
	local w = setup(1, 31, 240, 1)
	local d = w:doors()[10]
	w:spawn_live_cat("meowky", "chaser", 111, 208, -1)
	w:spawn_live_cat("meowky", "chaser", 55, 240, 1)
	assert(tactics.wave_targets(w, d) == 0 and not tactics.decide(w, 1))
	w:mappy():spawn(45, 240, true, 0)
	w:microwave():fire(100, 160, 1)
	assert(not tactics.decide(w, 1) and d:is_closed())
end

-- The demo takes its last pickup while the wave is still moving. Let the
-- real round-clear sequence finish the sweep and the score before Top 5.
do
	local session = require("mappy.app.game_session").new()
	local events = require("mappy.core.control_events").step_events()
	assert(session:init(nil, false, 15))
	assert(session:seek_scene("demo-play"))
	local scene = session:demo_scene()
	for _ = 1, 134 do session:step(dt, events) end
	local w = scene:world()
	assert(scene:phase_name() == "active_play" and w:hud().round_number == 1)
	w.cats_ = {}
	w:mappy():spawn(31, 240, true, 0)
	w:follow_mappy()
	target(w, 126, 240)
	for _, x in ipairs({108, 120}) do w:spawn_live_cat("meowky", "chaser", x, 240, -1) end
	local clear, sign, pulses = false, false, 0
	for _ = 1, 1200 do
		session:step(dt, events)
		if not session:demo_scene() then break end
		if not clear and scene.demo_controls_.input_.action_door then pulses = pulses + 1 end
		if scene:phase_name() == "round_clear" then
			if not clear then
				assert(w:items():all_collected() and w:microwave():is_active())
				scene.demo_controls_.current = function() error("input after final pickup") end
				clear = true
			end
			sign = sign or w:microwave():is_score_active()
		else
			assert(not clear and scene:phase_name() == "active_play")
		end
	end
	assert(clear and sign and pulses == 1 and not w:microwave_busy())
	assert(not session:demo_scene() and session.attract_:current_scene_name() == "top5")
end
print("ok: both swings, camera selection, timing, safe passage, two-way waves and final pickup to Top 5")
