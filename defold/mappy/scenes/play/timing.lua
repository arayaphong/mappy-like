-- Boundaries used by more than one phase or by both simulation and drawing.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local floor, band = math.floor, bit.band
local M = {}

M.kDemoHouseStep = 9
M.kDemoClearStep = 268
M.kClearCardStep = 3
M.kDeathShockStep = 103
M.kDeathGameOverSec = 293.0 * kSimStepSec
M.kGameOverClearStep = 422
local kBlink1UpIntervalSec = 16.0 * kSimStepSec

function M.steps_of(sec)
	return floor(sec / kSimStepSec + 1e-6)
end

function M.one_up_blink_on(t)
	return t >= 0.0 and band(floor(t / kBlink1UpIntervalSec + 1e-6), 1) ~= 0
end

function M.until_blink(elapsed, base)
	local next_blink = (floor((elapsed + base) / kBlink1UpIntervalSec + 1e-6) + 1.0)
		* kBlink1UpIntervalSec - base
	return math.max(kSimStepSec * 0.1, next_blink - elapsed)
end

return M
