-- What the on-screen controls hold, as one more device next to keyboard and gamepad
-- (main/controls.lua): the stick walks and moves in the pause menu, the door button is the door,
-- MENU only opens and closes the menu. touch/touch.gui_script feeds it.

local ce = require "mappy.core.control_events"

local M = {}

-- The stick counts from 0.30 of its travel, until it is back under 0.22 (as the gamepad's).
local kPress, kRelease = 0.30, 0.22
-- A very short button tap stays down this long, so that a simulation step always sees it.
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
	self.stick_id, self.cx, self.cy = nil, nil, nil
	self.latch = { left = false, right = false, up = false, down = false }
	self.held = { door = false, menu = false }
	self.age = { door = kMinHoldSec, menu = kMinHoldSec }
end

-- Window pixels from the top left. Only the first press is confined to the stick area.
-- On release the knob returns to neutral and the base stays where the drag began.
function Touch:stick_input(at, id, x, y, pressed, released)
	if pressed and not self.stick_id then
		local area, menu = at.stick_area, at.menu
		-- Reserve the full MENU button, including the part in the left half.
		if math.abs(x - menu.x) <= menu.w / 2 and math.abs(y - menu.y) <= menu.h / 2 then
			return false
		end
		if x < area.x or x >= area.x + area.w or y < area.y or y >= area.y + area.h then
			return false
		end
		self.stick_id, self.cx, self.cy = id, x, y
	end
	if id ~= self.stick_id then
		return false
	end
	if released then
		self.stick_id = nil
		self.x, self.y = 0, 0
	else
		local dx, dy = x - self.cx, self.cy - y
		local scale = math.max(at.travel, math.sqrt(dx * dx + dy * dy))
		self.x, self.y = dx / scale, dy / scale
	end
	return true
end

function Touch:press(name)
	self.held[name] = true
	self.age[name] = 0
end

function Touch:release(name) self.held[name] = false end

-- { controls, menu, menu_up, menu_down }, like the devices of main/controls.lua. In the menu and
-- on the name screen (one_way) only the stick's stronger way counts, so that a slanted push does not go up and down at once.
function Touch:evaluate(dt, one_way, out)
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
	if one_way then
		local across = math.abs(self.x) >= math.abs(self.y)
		left, right = left and across, right and across
		up, down = up and not across, down and not across
	end
	out = out or { controls = ce.control_state() }
	local controls = out.controls
	controls.p1_left, controls.p1_right = left, right
	controls.p1_button, controls.start1 = button("door"), false
	out.menu, out.menu_up, out.menu_down = button("menu"), up, down
	return out
end

return M
