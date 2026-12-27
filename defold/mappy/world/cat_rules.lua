-- Shared by the cat simulation and the read-only pose calculations.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local M = {}

M.kGameOverWalkSpeedPxPerSec = 1.5 / kSimStepSec
M.kKnockbackDurationSec = 14.0 * kSimStepSec
M.kStunDurationSec = 180.0 * kSimStepSec
M.kBlinkSteps = 45
M.kBlinkDurationSec = M.kBlinkSteps * kSimStepSec
M.kTrapStunSec = 210.0 * kSimStepSec
M.kGoroSurpriseSec = 90.0 * kSimStepSec
M.kGoroChimneyRestSec = 256.0 * kSimStepSec
M.kChimneyDropWx = 221.0

function M.is_floating(st)
	return st == "shaft_fall" or st == "trap_fall" or st == "trampoline_dip"
		or st == "trampoline_rise" or st == "ceiling_bounce"
end

return M
