-- What the on-screen controls hold, as one more device next to keyboard and gamepad
-- (main/controls.lua): the stick walks and moves in the pause menu, the door button is the door,
-- MENU is Start. touch/touch.gui_script feeds it.

local ce = require "mappy.core.control_events"

local M = {}

-- The stick counts from 0.30 of its travel, until it is back under 0.22 (as the gamepad's).
local kPress, kRelease = 0.30, 0.22
-- A very short tap stays down this long, so that a simulation step always sees it.
local kMinHoldSec = 0.05

local Touch = {}
Touch.__index = Touch

function M.new()
	local self = setmetatable({}, Touch)
	self:clear()
	return self
end

function Touch:clear()
	self.x, self.y = 0, 0 -- the stick, -1..1, up positive
	self.stick_age, self.let_go = kMinHoldSec, false
	self.latch = { left = false, right = false, up = false, down = false }
	self.held = { door = false, menu = false }
	self.age = { door = kMinHoldSec, menu = kMinHoldSec }
end

function Touch:set_stick(x, y)
	local rest = x == 0 and y == 0
	if rest and self.stick_age < kMinHoldSec then
		self.let_go = true
		return
	end
	if not rest and (self.let_go or (self.x == 0 and self.y == 0)) then
		self.stick_age = 0
	end
	self.x, self.y, self.let_go = x, y, false
end

function Touch:press(name)
	self.held[name] = true
	self.age[name] = 0
end

function Touch:release(name) self.held[name] = false end

-- { controls, quit, menu_up, menu_down }, like the devices of main/controls.lua. In the menu only
-- the stick's stronger way counts, so that a slanted push does not go up and down at once.
function Touch:evaluate(dt, menu_open)
	local function button(name)
		local on = self.held[name] or self.age[name] < kMinHoldSec
		self.age[name] = self.age[name] + dt
		return on
	end
	local function way(name, value)
		self.latch[name] = value >= (self.latch[name] and kRelease or kPress)
		return self.latch[name]
	end
	local left, right = way("left", -self.x), way("right", self.x)
	local up, down = way("up", self.y), way("down", -self.y)
	if menu_open then
		local across = math.abs(self.x) >= math.abs(self.y)
		left, right = left and across, right and across
		up, down = up and not across, down and not across
	end
	self.stick_age = self.stick_age + dt
	if self.let_go and self.stick_age >= kMinHoldSec then
		self:set_stick(0, 0)
	end
	local controls = ce.control_state()
	controls.p1_left, controls.p1_right = left, right
	controls.p1_button, controls.start1 = button("door"), button("menu")
	return { controls = controls, quit = false, menu_up = up, menu_down = down }
end

return M
