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

-- Switch away between steps without receiving any key-up or finger-up events.
local listener
window.WINDOW_EVENT_FOCUS_LOST, window.WINDOW_EVENT_FOCUS_GAINED = 1, 2
window.WINDOW_EVENT_ICONIFIED, window.WINDOW_EVENT_DEICONIFIED = 3, 4
window.set_listener = function(fn) listener = fn end
sys.get_sys_info = function() return { system_name = "Android" } end
gui.pick_node = function(node, x) return node == state.door and x > 300 end
local loop = require "main.game_loop"
local s = {}
loop.setup(s)
loop.start(s, "assets")
local doors, starts, movement = 0, 0, 0
s.session = {
	in_attract_mode = no, should_start_open_pause = no, is_attract_cycle_finished = no,
	drain_sfx = noop, drain_rumble = noop, collect_draw_commands = noop,
	step = function(_, _, ev)
		if ev.p1_door_pressed then doors = doors + 1 end
		if ev.start1_pressed then starts = starts + 1 end
		movement = movement + math.abs(ev.p1_input.move_x)
	end,
}
s.renderer.frame = noop
local function finger(id, x, pressed)
	screen.on_input(state, "touch_multi", { touch = { { id = id, x = x, y = 150, pressed = pressed } } })
end
finger(1, 90, true)
finger(1, 155, false)
finger(2, 350, true)
assert(touch.x > 0 and touch.held.door)
for _, key in ipairs({ "key_left", "pad_lstick_right", "key_space", "pad_start" }) do
	game.on_input(s, key, { pressed = true, value = 1 })
end
game.update(s, 1 / 120)
assert(s.pending_door and s.pending_start)
listener(s, window.WINDOW_EVENT_FOCUS_LOST)
listener(s, window.WINDOW_EVENT_FOCUS_GAINED)
assert(s.redraw and s.renderer.batches.main.stale)
local keys = loop.update(s, step)
assert(not keys.p1_left and not keys.p1_right and not keys.p1_button and not keys.start1)
assert(doors == 0 and starts == 0 and movement == 0)
screen.update(state)
assert(not next(state.fingers) and not touch.stick_id and not touch.cx and not touch.cy)
assert(not touch.held.door and touch.x == 0 and touch.y == 0)
finger(2, 350, true)
game.update(s, step * 2)
assert(doors == 1)

-- Repeated minimize/restore preserves the menu. The first new input may
-- arrive before GUI update and must be accepted with the same finger id.
s.pause_menu:open()
s.pause_menu:handle_input({ down_pressed = true })
local selected = s.pause_menu:selected()
for _ = 1, 2 do
	game.on_input(s, "pad_start", { pressed = true })
	listener(s, window.WINDOW_EVENT_ICONIFIED)
	listener(s, window.WINDOW_EVENT_DEICONIFIED)
	game.update(s, step)
	assert(s.pause_menu:is_open() and s.pause_menu:selected() == selected)
end
finger(2, 350, true)
screen.update(state)
assert(touch.held.door and state.fingers[2])
print("ok: action presses at 120 Hz, pause, safe area and focus changes")

-- A quick quit-key press can span two input events or arrive as one.
local quit = require "main.quit"
local original_quit = quit.now
local exits = 0
quit.now = function() exits = exits + 1 end
local function check_quit(key, combined)
	local playing = true
	local w = {}
	loop.setup(w)
	loop.start(w, "assets")
	w.renderer.frame = noop
	w.audio.set_paused = noop
	w.session = {
		can_pause = function() return playing end, should_start_open_pause = no,
		collect_draw_commands = noop, in_attract_mode = no, step = noop,
		drain_sfx = noop, drain_rumble = noop, is_attract_cycle_finished = no,
	}
	local function tap()
		game.on_input(w, key, { pressed = true, released = combined })
		if not combined then game.on_input(w, key, { released = true }) end
	end
	local function tick()
		for _ = 1, 3 do game.update(w, 1 / 120) end
	end
	tap()
	tick()
	assert(w.pause_menu:is_open(), key .. " tap lost in play")
	tap()
	tick()
	assert(not w.pause_menu:is_open(), key .. " tap lost in pause")
	playing = false
	local before = exits
	tap()
	listener(w, window.WINDOW_EVENT_FOCUS_LOST)
	listener(w, window.WINDOW_EVENT_FOCUS_GAINED)
	tick()
	assert(exits == before, key .. " survived focus loss")
	tap()
	tick()
	assert(exits == before + 1, key .. " should quit exactly once")
end
touch:clear()
for _, key in ipairs({ "key_back", "key_esc" }) do
	check_quit(key, false)
	check_quit(key, true)
end
quit.now = original_quit
print("ok: Esc and Back taps in play, pause and title, including focus loss")
