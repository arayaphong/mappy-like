-- Held keys and gamepad state -> ControlState, the quit key and pause-menu up/down.
-- The bindings are fixed for now (agreed with the owner 2026-12-22), in BINDINGS below: the one
-- place an options menu of the game will change later. The Defold game reads no joystick.ini and
-- has none of reimpl's debug shortcuts (reset, next scene, attract loop on/off).
-- Pure Lua: game.script feeds it the action names of input/game.input_binding.

local ce = require "mappy.core.control_events"

local M = {}

-- Function -> actions of input/game.input_binding that hold it. Holding two actions of one
-- function and releasing one keeps the function held (as the pressed-key set of reimpl does).
--   p1_left / p1_right  walk          p1_button  door          start1  start, pause menu
--   quit                Esc, or Back on an Android phone: pause menu during play, cancel in the menu, quit in attract
--   menu_up / menu_down move in the pause menu (walking left/right moves it too)
-- pad_lstick_* are the left stick's directions, with the deadzone below.
M.BINDINGS = {
	keyboard = {
		p1_left = { "key_left", "key_a" },
		p1_right = { "key_right", "key_d" },
		p1_button = { "key_space", "key_z", "key_lctrl" },
		start1 = { "key_1", "key_enter", "key_kp_enter" },
		quit = { "key_esc", "key_back" },
		menu_up = { "key_up", "key_kp_8", "key_w" },
		menu_down = { "key_down", "key_kp_2", "key_s" },
	},
	gamepad = {
		p1_left = { "pad_left", "pad_lstick_left" },
		p1_right = { "pad_right", "pad_lstick_right" },
		p1_button = { "pad_a" },
		start1 = { "pad_start" },
		quit = {},
		menu_up = { "pad_up", "pad_lstick_up" },
		menu_down = { "pad_down", "pad_lstick_down" },
	},
}

-- A press and release may arrive together, before the first evaluation.
local TAP = { key_back = true }
for _, bindings in pairs(M.BINDINGS) do
	for _, fn in ipairs({ "start1", "p1_button" }) do
		for _, name in ipairs(bindings[fn]) do TAP[name] = true end
	end
end

local FUNCTIONS = { "p1_left", "p1_right", "p1_button", "start1", "quit", "menu_up", "menu_down" }
local CONTROL = { p1_left = true, p1_right = true, p1_button = true, start1 = true }
local STICK = { pad_lstick_left = true, pad_lstick_right = true, pad_lstick_up = true, pad_lstick_down = true }

-- Stick thresholds of the deadzone 0.30: pressed from 0.30, held until under 0.22 (reimpl's).
M.kDeadzone = 0.30
local kActThresh = M.kDeadzone
local kRelThresh = math.max(0.08, M.kDeadzone - 0.08)

-- Every action name the bindings use (game.script hashes these once).
function M.action_names()
	local seen, names = {}, {}
	for _, device in pairs(M.BINDINGS) do
		for _, actions in pairs(device) do
			for _, name in ipairs(actions) do
				if not seen[name] then
					seen[name] = true
					names[#names + 1] = name
				end
			end
		end
	end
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
	self.held = {}  -- button and key actions held down
	self.tapped = {} -- action presses not yet seen by evaluate()
	self.stick = {} -- stick action -> value 0..1
	self.latch = {} -- stick action -> pressed last time (hysteresis)
end

-- One input event: name of the action; pressed / released edges and the analog value.
function Controls:on_input(name, pressed, released, value)
	if STICK[name] then
		self.stick[name] = released and 0 or math.abs(value or 0)
	elseif pressed then
		self.held[name] = true
		self.tapped[name] = TAP[name]
	end
	if released and not STICK[name] then
		self.held[name] = nil
	end
end

local function action_held(self, name)
	if STICK[name] then
		local thresh = self.latch[name] and kRelThresh or kActThresh
		local pressed = (self.stick[name] or 0) >= thresh
		self.latch[name] = pressed
		return pressed
	end
	local tapped = self.tapped[name]
	self.tapped[name] = nil
	return self.held[name] == true or tapped == true
end

local function evaluate_device(self, bindings)
	local out = { controls = ce.control_state(), quit = false, menu_up = false, menu_down = false }
	for _, fn in ipairs(FUNCTIONS) do
		local on = false
		for _, name in ipairs(bindings[fn] or {}) do
			-- Every stick action is evaluated each time, so its hysteresis stays current.
			on = action_held(self, name) or on
		end
		if CONTROL[fn] then
			out.controls[fn] = on
		else
			out[fn] = on
		end
	end
	return out
end

-- Returns keyboard and gamepad evaluations, each { controls, quit, menu_up, menu_down }.
function Controls:evaluate()
	return evaluate_device(self, M.BINDINGS.keyboard), evaluate_device(self, M.BINDINGS.gamepad)
end

return M
