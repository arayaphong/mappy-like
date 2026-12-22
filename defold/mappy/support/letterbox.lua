-- Where the 224x288 picture sits in the window, like letterbox_viewport() of reimpl/src/main.cpp:
-- as large as fits, centred.

local constants = require "mappy.core.constants"
local numeric = require "mappy.support.numeric"

local kRefW, kRefH = constants.kRefW, constants.kRefH

local M = {}

-- x, y, width and height of the picture in window pixels.
function M.rect(win_w, win_h)
	local scale = math.min(win_w / kRefW, win_h / kRefH)
	local vw = math.max(1, numeric.lround(kRefW * scale))
	local vh = math.max(1, numeric.lround(kRefH * scale))
	return numeric.idiv(win_w - vw, 2), numeric.idiv(win_h - vh, 2), vw, vh
end

return M
