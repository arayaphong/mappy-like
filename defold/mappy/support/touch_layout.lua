-- Where the picture and the on-screen controls (L-stick, door, MENU) sit in a window with touch
-- controls, agreed with the owner 2026-12-22. All numbers are window pixels from the top left.
-- Standing up: the picture on top, the controls below it. Lying down: the picture in the middle,
-- the stick on its left, door and MENU on its right. Nothing covers the picture.

local constants = require "mappy.core.constants"
local numeric = require "mappy.support.numeric"

local kRefW, kRefH = constants.kRefW, constants.kRefH
local floor, min, max = math.floor, math.min, math.max

local M = {}

-- Sizes in units; a unit is a point on a common phone (412 x 840).
local kStick, kDoor, kMenuW, kMenuH = 164, 124, 86, 38
local kTravel = 0.29 * kStick -- maximum knob displacement
M.kBelow = 236 -- room for the controls under the picture
M.kBeside = 180 -- room for the controls on each side of it

-- x, y are the top left for picture and stick_area and the centre for stick, door and menu.
-- insets (optional) = { left, top, right, bottom }: edges to avoid, such as a camera hole.
function M.compute(win_w, win_h, insets)
	if insets then
		local at = M.compute(max(1, win_w - insets.left - insets.right), max(1, win_h - insets.top - insets.bottom))
		for _, name in ipairs({ "picture", "stick_area", "stick", "door", "menu" }) do
			at[name].x, at[name].y = at[name].x + insets.left, at[name].y + insets.top
		end
		return at
	end
	local upright = win_h >= win_w
	local u, scale, x, y, w, h
	local function control(cx, cy, cw, ch)
		return { x = cx, y = cy, w = cw * u, h = (ch or cw) * u }
	end
	if upright then
		u = min(win_w / 412, win_h / 720)
		scale = min(win_w / kRefW, (win_h - M.kBelow * u) / kRefH)
	else
		u = min(win_h / 412, win_w / 700)
		scale = min((win_w - 2 * M.kBeside * u) / kRefW, win_h / kRefH)
	end
	w = max(1, numeric.lround(kRefW * scale))
	h = max(1, numeric.lround(kRefH * scale))
	x = floor((win_w - w) / 2)
	if upright then
		y = floor(max(0, min(24 * u, (win_h - h - M.kBelow * u) / 2)))
		local under = y + h
		return {
			unit = u, travel = kTravel * u,
			picture = { x = x, y = y, w = w, h = h },
			stick_area = { x = 0, y = under, w = win_w / 2, h = win_h - under },
			stick = control(104 * u, under + 150 * u, kStick),
			door = control(win_w - 94 * u, under + 150 * u, kDoor),
			menu = control(win_w / 2, under + 36 * u, kMenuW, kMenuH),
		}
	end
	y = floor((win_h - h) / 2)
	local side = x / 2
	return {
		unit = u, travel = kTravel * u,
		picture = { x = x, y = y, w = w, h = h },
		stick_area = { x = 0, y = 0, w = x, h = win_h },
		stick = control(side, win_h * 0.65, kStick),
		door = control(win_w - side, win_h * 0.65, kDoor),
		menu = control(win_w - side, win_h * 0.146, kMenuW, kMenuH),
	}
end

return M
