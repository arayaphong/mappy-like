-- Run from the project root with luajit. Exercise the window loop at 120 Hz
-- and a change of safe area that does not resize the window.
package.path = "defold/?.lua;" .. package.path
local ce = require "mappy.core.control_events"
local dc = require "mappy.core.draw_commands"
local controls = require "main.controls"
local step = require("mappy.core.constants").kSimStepSec
local function load_script(path)
	local env = setmetatable({}, { __index = _G })
	setfenv(assert(loadfile(path)), env)()
	return env
end
local game = load_script("defold/main/game.script")
local function noop() end
local function no() return false end

local function check_action(key, start, frames, pause)
	local events, paused = 0, false
	local function count(_, _, ev)
		assert(ev.p1_door_pressed == ev.p1_input.action_door)
		if start then assert(not ev.p1_door_pressed) else assert(not ev.start1_pressed) end
		if ev.start1_pressed or ev.p1_door_pressed then events = events + 1 end
	end
	local state = {
		sim_accum = 0, prev_keys = ce.control_state(), controls = controls.new(),
		action_names = { [key] = key }, draw_list = dc.frame_draw_list(), prev_pause = {},
		pause_menu = { is_open = function() return paused end, selected = no, handle_input = noop,
			append_draw_commands = noop },
		session = { in_attract_mode = no, should_start_open_pause = no, step = count,
			drain_sfx = noop, drain_rumble = noop, is_attract_cycle_finished = no,
			collect_draw_commands = noop },
		renderer = { frame = noop },
	}
	game.on_input(state, key, { pressed = true })
	for _ = 1, frames do game.update(state, 1 / 120) end
	game.on_input(state, key, { released = true })
	if pause then
		paused = true
		game.update(state, 1 / 120)
		paused = false
	end
	game.update(state, 3 * step)
	assert(events == (pause and 0 or 1), key .. " held for " .. frames .. " frames")
end

for _, key in ipairs({ "key_space", "pad_a", "key_enter", "pad_start" }) do
	local start = key == "key_enter" or key == "pad_start"
	for _, frames in ipairs({ 0, 1, 2, 6 }) do check_action(key, start, frames, false) end
	check_action(key, start, 1, true)
end

-- D014: drive three simulation steps together, then one at rest. Both event
-- buffers must arrive empty at each drain and both buttons must clear.
local function check_reuse()
	local queue = require "mappy.core.event_queue"
	local ticks, sounds, vibrations = 0, {}, 0
	local pending, pulses = { "a", "b" }, { 0 }
	vibrate = { start = function() vibrations = vibrations + 1 end }
	local state = {
		sim_accum = 0, prev_keys = ce.control_state(), controls = controls.new(),
		draw_list = dc.reusable_draw_list(), pause_menu = { is_open = no, append_draw_commands = noop },
		audio = { dispatch = function(_, cmd) table.insert(sounds, cmd) end },
		renderer = { frame = noop },
		session = { in_attract_mode = no, should_start_open_pause = no, is_attract_cycle_finished = no,
			collect_draw_commands = noop,
			step = function(_, _, ev)
				ticks = ticks + 1
				assert(ev.p1_input.move_x == (ticks <= 3 and -1 or 0))
				assert(ev.p1_input.action_door == (ticks == 1))
			end,
			drain_sfx = function(_, out) assert(#out == 0) queue.drain(pending, out) end,
			drain_rumble = function(_, out) assert(#out == 0) queue.drain(pulses, out) end },
	}
	state.controls:on_input("key_left", true, false)
	state.controls:on_input("pad_a", true, false)
	game.update(state, 3 * step)
	assert(ticks == 3)
	state.controls:on_input("key_left", false, true)
	state.controls:on_input("pad_a", false, true)
	game.update(state, step)
	assert(ticks == 4 and table.concat(sounds) == "ab" and vibrations == 1)
	vibrate = nil
end
check_reuse()

-- Use window pixels for GUI units. The bottom strip stops accepting taps
-- even though the picture origin and scale remain unchanged.
local bottom = 0
function hash(s) return s end
sys = { get_config_int = function(key) return key == "display.width" and 412 or 915 end }
window = {
	get_size = function() return 412, 915 end,
	get_safe_area = function()
		return { inset_left = 0, inset_top = 0, inset_right = 0, inset_bottom = bottom }
	end,
}
msg = { post = noop }
vmath = { vector3 = function() return {} end }
gui = {
	new_box_node = function() return {} end, get_id = function(node) return node end,
	get_position = noop, set_size_mode = noop, set_texture = noop, play_flipbook = noop,
	set_parent = noop, set_enabled = noop, set_size = noop, set_scale = noop,
	set_position = noop, pick_node = no,
}
local screen = load_script("defold/touch/touch.gui_script")
local touch = require("main.touch").controls
local state = {}
screen.init(state)
screen.on_message(state, "show", {})
local function press()
	screen.on_input(state, "touch", { x = 90, y = 20, pressed = true })
end
press()
assert(touch.stick_id and state.at.stick_area.h == 361)
bottom = 48
screen.update(state)
assert(not touch.stick_id and state.at.stick_area.h == 313)
press()
assert(not touch.stick_id, "stick accepts a press inside the bottom inset")
print("ok: action presses at 120 Hz, pause and safe area changes")
