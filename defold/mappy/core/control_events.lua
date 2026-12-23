-- Port of reimpl/src/core/input.hpp and core/control_events.hpp.

local M = {}

-- PlayerInput: move_x -1 left, 0 idle, +1 right; action_door on the press of the door button.
function M.player_input()
	return { move_x = 0, action_door = false }
end

-- ControlState: the held switches.
function M.control_state()
	return { start1 = false, p1_left = false, p1_right = false, p1_button = false }
end

function M.copy_control_state(s, out)
	out = out or M.control_state()
	out.start1, out.p1_left, out.p1_right, out.p1_button = s.start1, s.p1_left, s.p1_right, s.p1_button
	return out
end

-- ControlStepEvents: one step's edges and held movement.
function M.step_events()
	return { start1_pressed = false, p1_door_pressed = false, p1_input = M.player_input() }
end

function M.combine_control_states(a, b, out)
	out = out or M.control_state()
	out.start1 = a.start1 or b.start1
	out.p1_left = a.p1_left or b.p1_left
	out.p1_right = a.p1_right or b.p1_right
	out.p1_button = a.p1_button or b.p1_button
	return out
end

function M.compute_step_events(prev, curr, ev)
	ev = ev or M.step_events()
	ev.start1_pressed = (not prev.start1) and curr.start1
	-- Left takes priority when both directions are held.
	if curr.p1_left then
		ev.p1_input.move_x = -1
	elseif curr.p1_right then
		ev.p1_input.move_x = 1
	else
		ev.p1_input.move_x = 0
	end
	ev.p1_door_pressed = (not prev.p1_button) and curr.p1_button
	ev.p1_input.action_door = ev.p1_door_pressed
	return ev
end

return M
