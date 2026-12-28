-- D092: vary display cadence, record every fixed step (including steps
-- sharing a display frame), and compare the live decisions and outcomes.
package.path = "defold/?.lua;" .. package.path
local game = require "main.game_loop"
local Session = require "mappy.app.game_session"
local ce = require "mappy.core.control_events"
local dc = require "mappy.core.draw_commands"
local controls = require "main.controls"
local pause = require "mappy.app.pause_menu"

local function noop() end

local function run(seed, rate, reference)
	local session = Session.new()
	assert(session:init(nil, false, seed) and session:seek_scene("demo-play"))
	local scene = session:demo_scene()
	local w = scene:world()
	local trace, steps, done = {}, 0, false
	local step = session.step
	function session:step(dt, event)
		step(self, dt, event)
		if done then return end
		steps = steps + 1
		local c = scene.demo_controls_
		local p = w:mappy()
		local record = string.format("%s/%s/%d/%s/%s/%.8f/%.8f/%d", scene:phase_name(),
			c and c.reason or "-", c and c.input_.move_x or 0, tostring(c and c.input_.action_door),
			p:state(), p:wx(), p:uy(), w:items():remaining_count())
		if reference then
			assert(reference[steps] == record, ("seed %d, %d Hz, step %d"):format(seed, rate, steps))
		else
			trace[steps] = record
		end
		done = not self:demo_scene()
	end
	local window = {
		session = session, sim_accum = 0, prev_keys = ce.control_state(), controls = controls.new(),
		draw_list = dc.reusable_draw_list(), pause_menu = pause.PauseMenu.new(),
		renderer = { frame = noop }, audio = { dispatch = noop },
	}
	for _ = 1, rate * 330 do
		game.update(window, 1 / rate)
		if done then break end
	end
	assert(done and session.attract_:current_scene_name() == "top5")
	assert(not reference or steps == #reference)
	return trace, w:hud().round_number
end

local total = 0
for _, seed in ipairs({0, 2, 9, 12}) do
	local trace = run(seed, 60)
	for _, rate in ipairs({30, 120}) do run(seed, rate, trace) end
	total = total + #trace
end
print(("ok: %d fixed demo steps match at 30, 60 and 120 Hz"):format(total))
