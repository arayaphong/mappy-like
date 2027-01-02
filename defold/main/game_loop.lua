-- Windowed game: the loop of the Defold game.
-- Fixed 0.0165 s simulation steps from the frame time, keyboard and gamepad (main/controls.lua),
-- sounds (main/audio.lua), the pause menu (Esc or MENU on every screen, Start during play) and the draw list on the
-- mesh renderer. On a touch screen there are an L-stick, a door and a MENU button
-- (touch/touch.gui_script); touching the picture itself does nothing. development
-- shortcuts (R reset, N/Tab next scene, L attract loop on/off) are left out on purpose; the attract sequence always loops.

local M = {}
local Renderer = require "main.drawlist_renderer"
local controls_lib = require "main.controls"
local touch = require "main.touch"
local quit = require "main.quit"
local vibration = require "main.vibration"
local gamepad_rumble = require "main.gamepad_rumble"
local Audio = require "main.audio"
local pause_lib = require "mappy.app.pause_menu"
local ce = require "mappy.core.control_events"
local dc = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"

local kSimStepSec = constants.kSimStepSec

local SOUND_NAMES = {
	"bgm_bonus_end", "bgm_bonus_intro", "bgm_bonus_play", "bgm_game_over", "bgm_main",
	"bgm_main_hurry", "bgm_name_entry", "bgm_name_entry_end", "bgm_round_clear", "bgm_round_start",
	"bgm_story_intro", "sfx_bonus_goro", "sfx_coin", "sfx_death", "sfx_door", "sfx_extra_life",
	"sfx_gosenzo", "sfx_hurry", "sfx_item", "sfx_microwave", "sfx_trampoline",
}

local function fail(message)
	io.stderr:write("mappy-defold: " .. message .. "\n")
	sys.exit(2)
end

local function show_touch_controls()
	touch.on = true
	msg.post("touch#gui", "show")
end

function M.reset_input_state(self)
	self.controls:clear()
	self.prev_keys = ce.control_state()
	self.prev_menu = false
	self.prev_raw_start1 = false
	self.prev_raw_door = false
	self.pending_start, self.pending_door = false, false
	self.prev_pause = { up = false, down = false, confirm = false, cancel = false }
	self.suppress_start1 = false
	self.suppress_door = false
end

local function reset_to_start(self)
	if self.start_scene ~= "" then
		return self.session:seek_scene(self.start_scene)
	end
	self.session:reset()
	return true
end

local function restart_attract(self)
	self.audio:stop_all()
	if self.start_scene ~= "" then
		reset_to_start(self)
	else
		self.session:seek_scene("title")
	end
end

function M.setup(self)
	msg.post(".", "acquire_input_focus")
	self.renderer = Renderer.new({ main = "#drawlist", actors = "#actors", after_player = "#after_player",
		player = "#player", goro = "#goro", after_goro = "#after_goro", after_meowky = "#after_meowky",
		gosenzo = "#gosenzo", after_gosenzo = "#after_gosenzo",
		neon = "#neon", overlay = "#drawlist_overlay", rects = "#overlay_rects" })
	self.draw_list = dc.reusable_draw_list()
	self.pause_menu = pause_lib.PauseMenu.new()
	self.controls = controls_lib.new()
	self.action_names = {}
	for _, name in ipairs(controls_lib.action_names()) do
		self.action_names[hash(name)] = name
	end
	self.audio = Audio.new(function(name) return msg.url("audio#" .. name) end, SOUND_NAMES)
	self.redraw = true
end

-- session: the game to run. The test window leaves it out for the order of the original.
function M.start(self, assets, round, scene, side_choices, session)
	-- The cats that pick a side at random play differently every time the game is opened.
	local seed = os.time()
	math.randomseed(seed)
	self.session = session or require("mappy.app.game_session").new(side_choices)
	local ok, err = self.session:init(assets, false, seed)
	if not ok then
		return fail(err)
	end
	self.session:set_start_round(round or 1)
	self.start_scene = scene or ""
	if not reset_to_start(self) then
		return fail("unknown scene: " .. self.start_scene)
	end
	self.sim_accum = 0.0
	M.reset_input_state(self)
	window.set_listener(function(_, event)
		if event == window.WINDOW_EVENT_FOCUS_LOST or event == window.WINDOW_EVENT_ICONIFIED then
			-- Releases can go to another window. Discard even edges waiting for a step.
			self.rumble_muted = true
			if self.gamepad then self.gamepad:stop() end
			M.reset_input_state(self)
			touch.controls:clear()
			touch.reset_gui = true
		elseif event == window.WINDOW_EVENT_FOCUS_GAINED or event == window.WINDOW_EVENT_DEICONIFIED then
			self.rumble_muted = false
			self.renderer:send_again()
			self.redraw = true
		end
	end)
	if touch.wanted_at_start() then
		show_touch_controls()
	end
end

-- Reused by this window only. Keep the previous simulation step distinct from
-- live controls, including refreshes with no step or several catch-up steps.
local function frame_buffers()
	return {
		kb = { controls = ce.control_state() }, joy = { controls = ce.control_state() },
		screen = { controls = ce.control_state() }, current = ce.control_state(),
		sim = ce.control_state(), events = ce.step_events(), menu = pause_lib.input(),
		sfx = {}, rumble = {},
	}
end

local function note_pause_keys(p, up, down, confirm, cancel)
	p.up, p.down, p.confirm, p.cancel = up, down, confirm, cancel
end

-- One frame of the loop in run_windowed().
local function game_frame(self, dt)
	if not self.buffers then self.buffers = frame_buffers() end
	local buf = self.buffers
	local kb, joy = self.controls:evaluate(buf.kb, buf.joy)
	local screen = touch.controls:evaluate(dt,
		self.pause_menu:is_open() or self.session:mode_name() == "player_name", buf.screen)
	local curr_menu = kb.menu or joy.menu or screen.menu
	local menu_pressed = curr_menu and not self.prev_menu
	self.prev_menu = curr_menu

	local curr_keys = ce.combine_control_states(kb.controls, joy.controls, buf.current)
	ce.combine_control_states(curr_keys, screen.controls, curr_keys)
	curr_keys.p1_up = kb.menu_up or joy.menu_up or screen.menu_up
	curr_keys.p1_down = kb.menu_down or joy.menu_down or screen.menu_down
	if not curr_keys.start1 then
		self.suppress_start1 = false
	end
	if not curr_keys.p1_button then
		self.suppress_door = false
	end

	local curr_menu_up = curr_keys.p1_left or curr_keys.p1_up
	local curr_menu_down = curr_keys.p1_right or curr_keys.p1_down
	local curr_confirm = curr_keys.p1_button or curr_keys.start1
	local curr_cancel = curr_menu

	local session = self.session
	if self.pause_menu:is_open() then
		local p = self.prev_pause
		local p_in = buf.menu
		p_in.up_pressed = not p.up and curr_menu_up
		p_in.down_pressed = not p.down and curr_menu_down
		p_in.confirm_pressed = not p.confirm and curr_confirm
		p_in.cancel_pressed = not p.cancel and curr_cancel
		note_pause_keys(self.prev_pause, curr_menu_up, curr_menu_down, curr_confirm, curr_cancel)
		local action = self.pause_menu:handle_input(p_in)
		if action == pause_lib.Action.Resume then
			self.audio:set_paused(false)
			self.suppress_start1 = curr_keys.start1
			self.suppress_door = curr_keys.p1_button
		elseif action == pause_lib.Action.EndGame then
			self.audio:stop_all()
			session:end_current_game()
			self.suppress_start1 = curr_keys.start1
			self.suppress_door = curr_keys.p1_button
			self.sim_accum = 0.0
		elseif action == pause_lib.Action.Reset then
			self.audio:stop_all()
			session:reset_player()
			self.suppress_start1 = curr_keys.start1
			self.suppress_door = curr_keys.p1_button
			self.sim_accum = 0.0
		elseif action == pause_lib.Action.Quit then
			self.audio:set_paused(false)
			quit.now(self.direct_quit)
			return
		end
	else
		local start_open = not self.prev_raw_start1 and curr_keys.start1 and not self.suppress_start1
			and session:can_end_game()
		if start_open or menu_pressed then
			self.pause_menu:open(session:menu_kind())
			if self.gamepad then self.gamepad:stop() end
			self.audio:set_paused(true)
			note_pause_keys(self.prev_pause, curr_menu_up, curr_menu_down, curr_confirm, curr_cancel)
			self.suppress_start1 = curr_keys.start1
			self.suppress_door = curr_keys.p1_button
		end
	end
	-- Keep action edges across refreshes with no simulation step. Menu input
	-- must not reach gameplay on resume.
	if self.pause_menu:is_open() then
		self.pending_start, self.pending_door = false, false
	else
		if curr_keys.start1 and not self.prev_raw_start1 and not self.suppress_start1 then
			self.pending_start = true
		end
		if curr_keys.p1_button and not self.prev_raw_door and not self.suppress_door then
			self.pending_door = true
		end
	end
	self.prev_raw_door = curr_keys.p1_button
	self.prev_raw_start1 = curr_keys.start1

	-- Fixed simulation steps, so play is the same at any display rate.
	if not self.pause_menu:is_open() then
		local sim_keys = ce.copy_control_state(curr_keys, buf.sim)
		if self.suppress_start1 then
			sim_keys.start1 = false
		end
		if self.suppress_door then
			sim_keys.p1_button = false
		end
		self.sim_accum = self.sim_accum + math.max(0.0, math.min(dt, 0.25))
		while self.sim_accum >= kSimStepSec do
			self.sim_accum = self.sim_accum - kSimStepSec
			local prev_attract = session:in_attract_mode()
			local step_ev = ce.compute_step_events(self.prev_keys, sim_keys, buf.events)
			if self.pending_start then step_ev.start1_pressed = true end
			if self.pending_door then
				step_ev.p1_door_pressed = true
				step_ev.p1_input.action_door = true
			end
			self.pending_start, self.pending_door = false, false
			ce.copy_control_state(sim_keys, self.prev_keys)
			session:step(kSimStepSec, step_ev)
			self.redraw = true
			if prev_attract and not session:in_attract_mode() then
				self.audio:stop_all()
			end
			local sfx = buf.sfx
			session:drain_sfx(sfx)
			for i, cmd in ipairs(sfx) do
				self.audio:dispatch(cmd)
				sfx[i] = nil
			end
			local rumble_events = buf.rumble
			session:drain_rumble(rumble_events)
			if not self.rumble_muted then vibration.play(rumble_events, self.gamepad) end
			for i = #rumble_events, 1, -1 do rumble_events[i] = nil end
			if session:is_attract_cycle_finished() then
				restart_attract(self)
				self.sim_accum = 0.0
				break
			end
		end
	end
	return curr_keys
end

function M.collect_picture(self, out)
	dc.clear(out)
	self.session:collect_draw_commands(out)
	self.pause_menu:append_draw_commands(out)
end

function M.update(self, dt)
	if not self.session then
		return
	end
	if self.gamepad then self.gamepad:update() end
	local keys = game_frame(self, dt)
	-- Reuse the draw list between simulation steps. Doors, trampolines and animated art
	-- can still change on each display refresh. Pause keeps the same fraction of a step.
	local menu = self.pause_menu:is_open() and self.pause_menu:selected() or nil
	local changed = self.redraw or menu ~= self.drawn_menu
	if changed then
		self.redraw = false
		self.drawn_menu = menu
		M.collect_picture(self, self.draw_list)
	end
	if changed or (self.renderer.interpolating and not menu and dt > 0) then
		self.renderer:frame(self.draw_list, self.sim_accum / kSimStepSec)
	end
	return keys
end

function M.on_input(self, action_id, action)
	if action.touch then
		if not touch.on then
			show_touch_controls()
		end
		return
	end
	if action.gamepad ~= nil then
		if action_id == hash("pad_connected") and not action.gamepad_unknown then
			self.gamepad = self.gamepad or gamepad_rumble.new()
			if self.gamepad then self.gamepad:connect(action.gamepad, action.gamepad_guid_info) end
		elseif action_id == hash("pad_disconnected") then
			if self.gamepad then self.gamepad:disconnect(action.gamepad) end
		elseif self.gamepad and (action.pressed or (action.value or 0) >= controls_lib.kDeadzone) then
			self.gamepad:select(action.gamepad)
		end
	end
	local name = action_id and self.action_names[action_id]
	if name then
		self.controls:on_input(name, action.pressed, action.released, action.value)
	end
end

function M.final(self)
	if self.gamepad then self.gamepad:close() end
end

return M
