-- the timed button script of `--input`.
-- Lines are "<step> <button> press|release"; '#' starts a comment.

local ce = require "mappy.core.control_events"

local InputScript = {}
InputScript.__index = InputScript

local BUTTONS = { start1 = "start1", p1_left = "p1_left", p1_right = "p1_right",
	p1_up = "p1_up", p1_down = "p1_down", p1_button = "p1_button" }

function InputScript.new()
	return setmetatable({ events_ = {}, cursor_ = 0, held_ = ce.control_state() }, InputScript)
end

local function tokens(line)
	local out = {}
	for tok in line:gmatch("%S+") do
		out[#out + 1] = tok
	end
	return out
end

-- Returns true, or false and the error text.
function InputScript:load(path)
	self.events_ = {}
	self:reset()
	if path == nil or path == "" then
		return true
	end
	local f = io.open(path, "r")
	if not f then
		return false, "cannot open input script: " .. path
	end
	local events = {}
	local line_no = 0
	local order = 0
	for raw in f:lines() do
		line_no = line_no + 1
		local line = raw
		local hash = line:find("#", 1, true)
		if hash then
			line = line:sub(1, hash - 1)
		end
		local t = tokens(line)
		if #t > 0 then
			local where = path .. ":" .. line_no .. ": "
			if #t ~= 3 then
				f:close()
				return false, where .. "expected '<step> <button> press|release'"
			end
			-- strtoll over the whole token, as the C++ checks *end == '\0'.
			local step = t[1]:match("^[+-]?%d+$") and tonumber(t[1]) or nil
			if step == nil or step < 0 then
				f:close()
				return false, where .. "invalid step index '" .. t[1] .. "'"
			end
			local button = BUTTONS[t[2]]
			if button == nil then
				f:close()
				return false, where .. "unknown button '" .. t[2] .. "'"
			end
			local pressed
			if t[3] == "press" then
				pressed = true
			elseif t[3] == "release" then
				pressed = false
			else
				f:close()
				return false, where .. "expected press or release"
			end
			events[#events + 1] = { step_index = step, order = order, button = button, pressed = pressed }
			order = order + 1
		end
	end
	f:close()
	-- stable_sort by step, then file order (order is unique, so this sort is deterministic).
	table.sort(events, function(a, b)
		if a.step_index ~= b.step_index then
			return a.step_index < b.step_index
		end
		return a.order < b.order
	end)
	self.events_ = events
	return true
end

function InputScript:reset()
	self.cursor_ = 0
	self.held_ = ce.control_state()
end

function InputScript:step_events(step_index)
	local acc = ce.step_events()
	local events = self.events_
	while self.cursor_ < #events and events[self.cursor_ + 1].step_index <= step_index do
		local ev = events[self.cursor_ + 1]
		self.cursor_ = self.cursor_ + 1
		local prev = ce.copy_control_state(self.held_)
		self.held_[ev.button] = ev.pressed
		local delta = ce.compute_step_events(prev, self.held_)
		acc.start1_pressed = acc.start1_pressed or delta.start1_pressed
		acc.p1_door_pressed = acc.p1_door_pressed or delta.p1_door_pressed
		acc.p1_input.action_door = acc.p1_input.action_door or delta.p1_input.action_door
	end
	-- Left takes priority when both directions are held.
	if self.held_.p1_left then
		acc.p1_input.move_x = -1
	elseif self.held_.p1_right then
		acc.p1_input.move_x = 1
	end
	acc.p1_input.move_y = self.held_.p1_up and -1 or self.held_.p1_down and 1 or 0
	return acc
end

-- The switches as the events so far leave them (a copy: the caller keeps it across steps).
function InputScript:held()
	return ce.copy_control_state(self.held_)
end

return InputScript
