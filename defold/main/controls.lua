-- Held keys and gamepad state -> ControlState, window shortcuts and pause-menu up/down, as
-- KeyboardInput::evaluate and JoyProfileEvaluator::evaluate of reimpl/src/platform do with the
-- default bindings (no joystick.ini): keys of reimpl/README.md, gamepad D-pad or left stick to
-- walk, A/B for the door, Start to start (or open the pause menu during play).
-- Pure Lua: game.script feeds it the action names of input/game.input_binding.

local ce = require "mappy.core.control_events"

local M = {}

-- Keyboard action name -> what it does. Each key has its own action, so holding two keys of the
-- same function and releasing one keeps the function held (as the pressed-key set of reimpl does).
local KEY_FUNCTIONS = {
	key_left = "p1_left", key_a = "p1_left",
	key_right = "p1_right", key_d = "p1_right",
	key_space = "p1_button", key_z = "p1_button", key_lctrl = "p1_button",
	key_1 = "start1", key_enter = "start1", key_kp_enter = "start1",
	key_r = "reset",
	key_n = "next_scene", key_tab = "next_scene",
	key_l = "toggle_loop",
	key_esc = "quit",
	key_up = "menu_up", key_kp_8 = "menu_up", key_w = "menu_up",
	key_down = "menu_down", key_kp_2 = "menu_down", key_s = "menu_down",
}
M.KEY_FUNCTIONS = KEY_FUNCTIONS

local PAD_BUTTONS = {
	pad_left = true, pad_right = true, pad_up = true, pad_down = true,
	pad_a = true, pad_b = true, pad_start = true,
}
local PAD_STICK = { pad_lstick_left = true, pad_lstick_right = true, pad_lstick_up = true, pad_lstick_down = true }

-- Stick thresholds of the default deadzone 0.30: pressed from 0.30, held until under 0.22.
M.kDeadzone = 0.30
local kActThresh = M.kDeadzone
local kRelThresh = math.max(0.08, M.kDeadzone - 0.08)

function M.action_names()
	local names = {}
	for name in pairs(KEY_FUNCTIONS) do names[#names + 1] = name end
	for name in pairs(PAD_BUTTONS) do names[#names + 1] = name end
	for name in pairs(PAD_STICK) do names[#names + 1] = name end
	table.sort(names)
	return names
end

local Controls = {}
Controls.__index = Controls

function M.new()
	local self = setmetatable({}, Controls)
	self:clear()
	return self
end

function Controls:clear()
	self.held = {}       -- key and pad button actions held down
	self.stick = {}      -- stick action -> value 0..1
	self.latch = {}      -- stick action -> pressed last time (hysteresis)
end

-- One input event: name of the action; pressed / released edges and the analog value.
function Controls:on_input(name, pressed, released, value)
	if PAD_STICK[name] then
		self.stick[name] = released and 0 or math.abs(value or 0)
	elseif KEY_FUNCTIONS[name] or PAD_BUTTONS[name] then
		if pressed then
			self.held[name] = true
		elseif released then
			self.held[name] = nil
		end
	end
end

local function stick_pressed(self, name)
	local thresh = self.latch[name] and kRelThresh or kActThresh
	local pressed = (self.stick[name] or 0) >= thresh
	self.latch[name] = pressed
	return pressed
end

-- Returns keyboard and gamepad evaluations, each { controls, shortcuts, menu_up, menu_down }.
function Controls:evaluate()
	local kb = { controls = ce.control_state(), shortcuts = M.shortcut_state(), menu_up = false, menu_down = false }
	for name in pairs(self.held) do
		local fn = KEY_FUNCTIONS[name]
		if fn == "menu_up" or fn == "menu_down" then
			kb[fn] = true
		elseif fn == "p1_left" or fn == "p1_right" or fn == "p1_button" or fn == "start1" then
			kb.controls[fn] = true
		elseif fn then
			kb.shortcuts[fn] = true
		end
	end
	local held = self.held
	local joy = { controls = ce.control_state(), shortcuts = M.shortcut_state(), menu_up = false, menu_down = false }
	local stick_left = stick_pressed(self, "pad_lstick_left")
	local stick_right = stick_pressed(self, "pad_lstick_right")
	local stick_up = stick_pressed(self, "pad_lstick_up")
	local stick_down = stick_pressed(self, "pad_lstick_down")
	joy.controls.p1_left = held.pad_left == true or stick_left
	joy.controls.p1_right = held.pad_right == true or stick_right
	joy.controls.p1_button = held.pad_a == true or held.pad_b == true
	joy.controls.start1 = held.pad_start == true
	joy.menu_up = held.pad_up == true or stick_up
	joy.menu_down = held.pad_down == true or stick_down
	return kb, joy
end

-- WindowShortcutState
function M.shortcut_state()
	return { reset = false, next_scene = false, toggle_loop = false, quit = false }
end

return M
