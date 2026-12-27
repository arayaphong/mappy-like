-- Shared by the player simulation and its pose and position queries.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local floor = math.floor
local arshift = bit.arshift
local M = {}

M.kStandPose = 1

function M.step_at(sec)
	return floor(sec / kSimStepSec + 1e-6)
end

-- Walking and landing use the same 16-pixel span to test a door hinge.
function M.door_column(wx)
	return floor(wx / 8.0 + 1e-6)
end

function M.front_column(gx, dir)
	return arshift(dir < 0 and gx or gx + 15, 3)
end

function M.is_floating(state)
	return state == "shaft_fall" or state == "trampoline_dip" or state == "trampoline_rise"
		or state == "ceiling_bounce" or state == "fall_through" or state == "trap_fall"
end

-- Both ends of a stride use the same entrance offset. The camera can
-- move between sampling the start of the step and drawing the player.
function M.screen_x(cam, wx, entry_ledge)
	return cam:player_to_screen_x(entry_ledge and wx + 2.0 or wx)
end

return M
