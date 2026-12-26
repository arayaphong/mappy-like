
local dc = require "mappy.core.draw_commands"

local M = {}

-- Upright portrait picture and its 28x36 character grid.
M.kRefPortraitW = 224
M.kRefPortraitH = 288
M.kRefW = 224.0
M.kRefH = 288.0
M.kGridCols = 28.0
M.kGridRows = 36.0

-- Fixed simulation step (~60.606 Hz) and time comparison epsilon.
M.kSimStepSec = 0.0165
M.kTimeEpsilon = 1e-9
-- Distance covered per second at the authored rates of M02, MK01 and G02.
M.kMappyWalkSpeedPxPerSec = 1.0 / M.kSimStepSec
M.kMeowkyWalkSpeedPxPerSec = 0.875 / M.kSimStepSec
M.kGoroWalkSpeedPxPerSec = 1.0 / M.kSimStepSec

-- Horizontal alignment offset (-1 px = -1/8 cell) of stage text against the grid.
M.kStageTextOffsetCells = -0.125

-- Colors are shared tables: callers that change a color must copy it first (none do).
M.colors = {
	kGreen = dc.rgb(0x00, 0xFF, 0x00),
	kBlue = dc.rgb(0x21, 0x68, 0xFF),
	kYellow = dc.rgb(0xDE, 0xDE, 0x00),
	kRed = dc.rgb(0xDE, 0x00, 0x00),
	kIceWhite = dc.rgb(0xDE, 0xDE, 0xFF),
	kCream = dc.rgb(0xFF, 0xDE, 0xAE),
	kOrange = dc.rgb(0xDE, 0x97, 0x00),
	kPink = dc.rgb(0xFF, 0x97, 0xFF),
	kCyan = dc.rgb(0x00, 0xDE, 0xFF),
}

return M
