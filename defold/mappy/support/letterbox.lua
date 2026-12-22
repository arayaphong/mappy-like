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

-- A point of the window, given as fractions of it (0,0 top left), in picture units (0..224,
-- 0..288). Beside the picture the numbers go outside that range. x, y, w, h: where the picture
-- sits, M.rect when left out.
function M.to_picture(win_w, win_h, fx, fy, x, y, w, h)
	if not x then
		x, y, w, h = M.rect(win_w, win_h)
	end
	return (fx * win_w - x) / w * kRefW, (fy * win_h - y) / h * kRefH
end

return M
