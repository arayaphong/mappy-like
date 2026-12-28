-- Values shared by the bonus simulation and its presentation.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local M = {}

M.kBonusCamLeftStopWx = 105.0
M.kShaftSpeedPxPerSec = 2.0 / kSimStepSec
M.kBalloonHitDy = 8.0
M.kIntroTotalSec = 256.0 * kSimStepSec
M.kPreStartSec = 157.0 * kSimStepSec
M.kLandingSteps = 24

-- The title and the award also cue the music and the secret message.
M.kTallyTitleStep = 2
M.kTallyAwardStep = 486
M.kRedBalloonPoints = 200
M.kGoroBalloonPoints = 2000
M.kPerfectPoints = 5000

return M
