-- Shared by cat movement, AI and the read-only pose calculations.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local M = {}

M.kTopFloorUy = 80.0
M.kBottomFloorUy = 240.0
M.kFloorSpacing = 32.0
M.kCatLayoutOffsetX = 2.0
M.kGameOverWalkSpeedPxPerSec = 1.5 / kSimStepSec
M.kKnockbackDurationSec = 14.0 * kSimStepSec
M.kKnockScoreNow = 1
M.kKnockScoreNextStep = 2
M.kStunDurationSec = 180.0 * kSimStepSec
M.kBlinkSteps = 45
M.kBlinkDurationSec = M.kBlinkSteps * kSimStepSec
M.kTrapStunSec = 210.0 * kSimStepSec
M.kGoroSurpriseSec = 90.0 * kSimStepSec
M.kGoroChimneyRestSec = 256.0 * kSimStepSec
M.kCharmFadeSec = 0.5 -- The sparks of the clover, after the cat has left the floor.
M.kChimneyDropWx = 221.0
M.kChimneySpawnUy = 16.0

function M.door_column(wx)
	return math.floor(wx / 8.0 + 1e-6)
end

function M.is_floating(st)
	return st == "shaft_fall" or st == "trap_fall" or st == "trampoline_dip"
		or st == "trampoline_rise" or st == "ceiling_bounce"
end

return M
