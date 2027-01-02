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
		session = { in_attract_mode = no, can_end_game = no, mode_name = noop, step = count,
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
		session = { in_attract_mode = no, can_end_game = no, mode_name = noop, is_attract_cycle_finished = no,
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

	-- A lost-focus step must drain its pulse without falling back to the browser.
	html5 = { run = function() vibrations = vibrations + 1 end }
	state.rumble_muted = true
	pulses[1] = 0
	game.update(state, step)
	state.rumble_muted = false
	game.update(state, step)
	assert(vibrations == 1)
	pulses[1] = 0
	game.update(state, step)
	assert(vibrations == 2)
	html5 = nil
end
check_reuse()

-- Use window pixels for GUI units. The bottom strip stops accepting taps
-- even though the picture origin and scale remain unchanged.
local safe = { inset_left = 0, inset_top = 0, inset_right = 0, inset_bottom = 0 }
function hash(s) return s end
sys = { get_config_int = function(key) return key == "display.width" and 412 or 915 end }
window = {
	get_size = function() return 412, 915 end,
	get_safe_area = function() return safe end,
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
-- Count only outer computations: compute recurses once for the inset-free rectangle.
local shared = require "main.touch"
local layout = require "mappy.support.touch_layout"
local compute, calls = layout.compute, 0
layout.compute = function(w, h, insets)
	if insets then calls = calls + 1 end
	return compute(w, h, insets)
end
shared.on = true
local function check_layout(w, h, safe, render_first)
	local insets = { left = safe.inset_left, top = safe.inset_top,
		right = safe.inset_right, bottom = safe.inset_bottom }
	local expected = compute(w, h, insets)
	local before = calls
	local at
	if not render_first then at = shared.layout(w, h) end
	local x, y, width, height = shared.picture_rect(w, h)
	at = at or shared.layout(w, h)
	assert(calls == before + 1, "expected one layout per change")
	local p = expected.picture
	assert(x == p.x and y == p.y and width == p.w and height == p.h)
	for _, name in ipairs({ "picture", "stick", "stick_area", "door", "menu" }) do
		for k, v in pairs(expected[name]) do assert(at[name][k] == v, name .. "." .. k) end
	end
	assert(at.travel == expected.travel and at.unit == expected.unit)
end

local state = {}
screen.init(state)
screen.on_message(state, "show", {})
local function press()
	screen.on_input(state, "touch", { x = 90, y = 20, pressed = true })
end
press()
assert(touch.stick_id and state.at.stick_area.h == 361)
local first = state.at
for _ = 1, 1440 do
	screen.update(state)
	shared.picture_rect(412, 915)
end
assert(calls == 1, "steady layout computed " .. calls .. " times")
assert(touch.stick_id and state.at == first)
safe.inset_bottom = 48
check_layout(412, 915, safe, true)
assert(first.stick_area.h == 361 and first.insets.bottom == 0)
screen.update(state)
assert(not touch.stick_id and state.at.stick_area.h == 313)
press()
assert(not touch.stick_id, "stick accepts a press inside the bottom inset")

safe.inset_bottom = 0
screen.update(state)
assert(calls == 3 and state.at.stick_area.h == 361)
shared.picture_rect(412, 915)
assert(calls == 3)
for i, side in ipairs({ "left", "top", "right", "bottom" }) do
	safe["inset_" .. side] = i * 4
	check_layout(412, 915, safe, i % 2 == 0)
end
check_layout(413, 915, safe, true)
check_layout(413, 914, safe, false)
check_layout(915, 412, safe, true)
layout.compute = compute
safe = { inset_left = 0, inset_top = 0, inset_right = 0, inset_bottom = 0 }
screen.update(state)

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
	in_attract_mode = no, can_end_game = no, mode_name = noop, is_attract_cycle_finished = no,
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

-- A quick menu-key press can span two input events or arrive as one. The key toggles the menu
-- on every screen and never quits by itself.
local quit = require "main.quit"
local original_quit = quit.now
local exits = 0
quit.now = function() exits = exits + 1 end
local function check_menu_key(key, combined)
	local playing, steps = true, 0
	local w = {}
	loop.setup(w)
	loop.start(w, "assets")
	w.renderer.frame = noop
	w.audio.set_paused = noop
	w.session = {
		can_end_game = function() return playing end, menu_kind = function() return playing end, mode_name = noop,
		collect_draw_commands = noop, in_attract_mode = no, step = function() steps = steps + 1 end,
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
	tap()
	listener(w, window.WINDOW_EVENT_FOCUS_LOST)
	listener(w, window.WINDOW_EVENT_FOCUS_GAINED)
	tick()
	assert(not w.pause_menu:is_open(), key .. " survived focus loss")
	tap()
	tick()
	assert(w.pause_menu:is_open(), key .. " tap lost outside play")
	local frozen = steps
	tick()
	assert(steps == frozen, "the screen moved on behind the menu")
	tap()
	tick()
	assert(not w.pause_menu:is_open() and exits == 0, key .. " must not quit")
	-- Two rows here: one move down is QUIT.
	tap()
	tick()
	game.on_input(w, "key_down", { pressed = true, released = false })
	tick()
	game.on_input(w, "key_down", { released = true })
	game.on_input(w, "key_enter", { pressed = true, released = true })
	tick()
	assert(exits == 1, "QUIT must quit exactly once")
	exits = 0
end
touch:clear()
for _, key in ipairs({ "key_back", "key_esc" }) do
	check_menu_key(key, false)
	check_menu_key(key, true)
end
quit.now = original_quit
print("ok: Esc and Back open and close the menu on every screen, QUIT quits, focus loss cancels")

-- MENU on the screen opens the menu on the title without starting a game. Closing it, or
-- choosing RESUME with the door, sends nothing to the title.
do
	local w, started, stepped, paused = {}, 0, 0, nil
	loop.setup(w)
	loop.start(w, "assets")
	w.renderer.frame = noop
	w.audio.set_paused = function(_, on) paused = on end
	w.session = {
		can_end_game = no, mode_name = noop, menu_kind = no, collect_draw_commands = noop, in_attract_mode = function() return true end,
		drain_sfx = noop, drain_rumble = noop, is_attract_cycle_finished = no,
		step = function(_, _, ev)
			stepped = stepped + 1
			if ev.start1_pressed or ev.p1_door_pressed then started = started + 1 end
		end,
	}
	local function button(name)
		touch:press(name)
		game.update(w, step)
		touch:release(name)
		for _ = 1, 6 do game.update(w, step) end
	end
	button("menu")
	assert(w.pause_menu:is_open() and paused == true and stepped == 0)
	button("menu")
	assert(not w.pause_menu:is_open() and paused == false and stepped > 0)
	button("menu")
	button("door")
	assert(not w.pause_menu:is_open() and started == 0)
	button("door")
	assert(started == 1, "the door still starts from the title")
	touch:clear()
end
print("ok: the MENU button only opens and closes the menu")

-- D118: every device brings up and down to the name screen, where a slanted stick goes one way.
local function check_up_down()
	local w, seen = {}, nil
	loop.setup(w)
	loop.start(w, "assets")
	w.renderer.frame = noop
	local mode = "player_name"
	w.session = {
		can_end_game = no, menu_kind = no, in_attract_mode = no, is_attract_cycle_finished = no,
		collect_draw_commands = noop, drain_sfx = noop, drain_rumble = noop, mode_name = function() return mode end,
		step = function(_, _, ev) seen = ev.p1_input.move_x .. "," .. ev.p1_input.move_y end,
	}
	local function expect(want, what)
		for _ = 1, 3 do game.update(w, 1 / 60) end
		assert(seen == want, what .. ": " .. tostring(seen))
	end
	for key, want in pairs({ key_up = "0,-1", key_w = "0,-1", key_down = "0,1", pad_up = "0,-1", pad_down = "0,1",
		key_left = "-1,0", key_right = "1,0" }) do
		game.on_input(w, key, { pressed = true, value = 1 })
		expect(want, key)
		game.on_input(w, key, { released = true, value = 0 })
		expect("0,0", key .. " released")
	end
	touch.x, touch.y = -0.6, 0.8
	expect("0,-1", "stick up")
	touch.x, touch.y = 0.8, -0.6
	expect("1,0", "stick right")
	mode = "play"
	touch.x, touch.y = -0.6, 0.8
	expect("-1,-1", "a steep push still walks")
	touch:clear()
	expect("0,0", "stick let go")
end
check_up_down()

-- Simulate SDL, not the gamepad driver: Defold slot 0 is SDL device 1.
local function check_rumble()
	local calls, closed, updates = {}, 0, 0
	local function zero() return 0 end
	local function one() return 1 end
	local sdl = {
		SDL_SetHint = one, SDL_InitSubSystem = zero, SDL_QuitSubSystem = noop, SDL_JoystickEventState = noop,
		SDL_JoystickUpdate = function() updates = updates + 1 end,
		SDL_NumJoysticks = function() return 2 end,
		SDL_JoystickGetDeviceVendor = function(i) return i end,
		SDL_JoystickGetDeviceProduct = one, SDL_JoystickHasRumble = one,
		SDL_JoystickOpen = function(i) assert(i == 1) return i end,
		SDL_JoystickClose = function() closed = closed + 1 end,
		SDL_JoystickRumble = function(pad, low, high, ms)
			assert(pad == 1)
			assert((low == 36700 and high == 45875 and ms == 115) or (low == 0 and high == 0 and ms == 0))
			calls[#calls + 1] = ms
			return 0
		end,
	}
	local preload, info = package.preload.ffi, sys.get_sys_info
	package.preload.ffi = function() return { cdef = noop, load = function() return sdl end } end
	sys.get_sys_info = function() return { system_name = "Linux" } end
	local w = {}
	loop.setup(w)
	loop.start(w, "assets", 1, "play")
	w.renderer.frame, w.audio.dispatch, w.audio.set_paused = noop, noop, noop
	local connected = { gamepad = 0, gamepad_guid_info = { vendor = 1, product = 1 } }
	game.on_input(w, "pad_connected", connected)
	local function hit()
		w.session:play_scene():world().mappy_:begin_door_knock()
		game.update(w, step)
	end
	hit()
	assert(#calls == 1 and calls[1] == 115 and updates >= 2)
	listener(w, window.WINDOW_EVENT_FOCUS_LOST)
	hit()
	assert(#calls == 2 and calls[2] == 0)
	listener(w, window.WINDOW_EVENT_FOCUS_GAINED)
	hit()
	game.on_input(w, "pad_start", { gamepad = 0, pressed = true })
	game.update(w, step)
	assert(w.pause_menu:is_open() and calls[3] == 115 and calls[4] == 0)
	game.on_input(w, "pad_disconnected", { gamepad = 0 })
	assert(closed == 1)
	game.on_input(w, "pad_connected", connected)
	game.final(w)
	assert(closed == 2)

	local test_window = load_script("defold/test/window.script")
	local other = {}
	sdl.SDL_JoystickHasRumble = zero
	loop.setup(other)
	test_window.on_input(other, "pad_connected", connected)
	test_window.on_input(other, "pad_a", { gamepad = 0, pressed = true })
	local _, joy = other.controls:evaluate()
	assert(joy.controls.p1_button and closed == 3)
	test_window.final(other)
	assert(closed == 3)
	package.preload.ffi, sys.get_sys_info = preload, info
end
check_rumble()
print("ok: gamepad motors, pause, focus loss, disconnect and shutdown")
