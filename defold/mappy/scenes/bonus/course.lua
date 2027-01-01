-- Bonus stage geometry is shared. Each play gets its own balloons and trampolines.
local numeric = require "mappy.support.numeric"
local Trampoline = require("mappy.world.trampoline").Trampoline
local idiv = numeric.idiv
local floor, max = math.floor, math.max

local M = {}
local kFirstShaftWx, kShaftSpacing = 28.0, 48.0
local kCeilingUnderside = 29
-- The little bounce under a spring then brings his cap right to it.
local kUnderSpringPx = 7

local function shaft_wx(shaft)
	return kFirstShaftWx + shaft * kShaftSpacing
end

M.kStartShaft = 8
M.kStartWx, M.kStartUy = shaft_wx(M.kStartShaft), 96.0
M.kGoroStartWx, M.kGoroStartUy = shaft_wx(0), 208.0
M.kCeilingMeetUy, M.kShaftBottom = 40.0, 256
M.kLedgeWx, M.kLedgeUy = 3, 224

function M.shaft_index(wx)
	return numeric.clamp(numeric.lround((wx - kFirstShaftWx) / kShaftSpacing), 0, M.kStartShaft)
end

function M.at_outer_edge(wx)
	return wx <= 5.0 or wx >= 435.0
end

-- Landing cells are disjoint. Index them once in the same order as the live trampolines.
local platforms, landing_rows = {}, {}
local function add_trampoline(shaft, uy)
	local left = shaft_wx(shaft) - 12.0
	local i = #platforms + 1
	-- The spring is drawn six pixels to the right of the contact area's left edge.
	platforms[i] = { wx = left + 6.0, uy = uy }
	local row, first = idiv(uy - 21, 8), idiv(left, 8)
	local cells = landing_rows[row] or {}
	landing_rows[row] = cells
	for col = first, first + 3 do
		cells[col] = i
	end
	return i
end

for shaft = M.kStartShaft, 1, -1 do
	add_trampoline(shaft, 245.0)
end
add_trampoline(8, 141.0)
add_trampoline(5, 157.0)
add_trampoline(2, 173.0)
local kGoroCap = add_trampoline(0, 125.0)

function M.new_trampolines()
	local springs = {}
	for i, p in ipairs(platforms) do
		springs[i] = Trampoline.new(p.wx, p.uy, 28.0)
	end
	return springs
end

function M.landing(trampolines, wx, uy)
	local cells = landing_rows[idiv(floor(uy + 1e-6), 8)]
	if not cells then return end
	local i = cells[idiv(floor(wx + 8.0 + 1e-6), 8)]
	local tr = i and trampolines[i]
	if tr and not tr:is_broken() then
		return tr, i - 1 -- The scene tracks the active spring from zero.
	end
end

-- Whether another spring of the shaft still waits under this height. tearing: index from zero, or nil.
function M.has_spring_below(trampolines, wx, uy, tearing)
	local shaft = M.shaft_index(wx)
	for i, tr in ipairs(trampolines) do
		if i - 1 ~= tearing and not tr:is_broken() and tr:uy() > uy and M.shaft_index(platforms[i].wx + 6.0) == shaft then
			return true
		end
	end
	return false
end

-- The lowest whole spring of a shaft above this height, or the top of the picture.
local function spring_above(trampolines, shaft, uy)
	local lowest = 0.0
	for i, tr in ipairs(trampolines) do
		if tr:uy() < uy and not tr:is_broken() and M.shaft_index(platforms[i].wx + 6.0) == shaft then
			lowest = max(lowest, tr:uy())
		end
	end
	return lowest
end

-- How high Mappy can rise: to the roof, or just under the lowest whole spring over his head.
-- A torn one lets him through, as in the houses.
function M.rise_limit(trampolines, wx, uy)
	return max(M.kCeilingMeetUy, spring_above(trampolines, M.shaft_index(wx), uy) + kUnderSpringPx)
end

-- A leap to the next shaft stays under the whole springs of both, so this is as high as its arc goes.
function M.leap_limit(trampolines, wx, uy, dir)
	local shaft = M.shaft_index(wx)
	return max(spring_above(trampolines, shaft, uy), spring_above(trampolines, shaft + dir, uy)) + 1.0
end

function M.goro_limit(trampolines)
	local cap = trampolines[kGoroCap]
	local broken = cap:is_broken()
	return broken and kCeilingUnderside or cap:uy() + 1, broken
end

local kCommonBalloons = {
	{ 20.0, 208.0 }, { 412.0, 40.0 }, { 408.0, 152.0 }, { 340.0, 152.0 },
	{ 268.0, 168.0 }, { 196.0, 176.0 }, { 24.0, 32.0 }, { 76.0, 48.0 },
}
local kMovedBalloon = { 220.0, 56.0 }
local kFirstSetBalloons = {
	{ 364.0, 64.0 }, { 312.0, 48.0 }, { 264.0, 64.0 }, { 220.0, 48.0 },
	{ 168.0, 40.0 }, { 156.0, 96.0 }, { 128.0, 64.0 }, { 32.0, 56.0 },
}
local kSecondSetBalloons = {
	{ 364.0, 40.0 }, { 320.0, 72.0 }, { 272.0, 40.0 }, { 232.0, 88.0 },
	{ 176.0, 64.0 }, { 120.0, 40.0 }, { 124.0, 184.0 }, { 76.0, 120.0 },
}

local function bonus_course_variant(round_number)
	local cycle = max(0, idiv(round_number - 3, 4))
	return cycle % 4
end

function M.new_balloons(round_number)
	local variant = bonus_course_variant(round_number)
	local balloons = {}
	for i, p in ipairs(kCommonBalloons) do
		local pos = (i == 4 and variant >= 2) and kMovedBalloon or p
		balloons[i] = { wx = pos[1], uy = pos[2], is_goro = (i == 1), popped = false, first_frame = 0 }
	end
	for _, p in ipairs(variant == 0 and kFirstSetBalloons or kSecondSetBalloons) do
		balloons[#balloons + 1] = { wx = p[1], uy = p[2], is_goro = false, popped = false, first_frame = 1 }
	end
	return balloons
end

-- Each wall column lists inclusive gap rows. Only the upper probe can pass
-- through a two-row trampoline anchor.
local kWalls = {
	[1]  = { anchor = 12 },
	[7]  = { anchor = 12, { 6, 10 }, { 18, 26 } },
	[13] = { anchor = 18, { 22, 26 } },
	[19] = { anchor = 18, { 6, 14 } },
	[25] = { { 14, 22 } },
	[31] = { anchor = 16, { 6, 14 }, { 18, 22 } },
	[37] = { anchor = 16, { 10, 14 } },
	[43] = { { 14, 22 } },
	[49] = { anchor = 14, { 6, 10 }, { 22, 26 } },
	[55] = { anchor = 14 },
}

local function gap_open(wall, row)
	for _, gap in ipairs(wall) do
		if row >= gap[1] and row <= gap[2] then return true end
	end
	return false
end

local function blocks_upper(wall, row)
	if not wall or row < 2 or row > 26 then return false end
	local anchor = wall.anchor
	if anchor and (row == anchor or row == anchor + 1) then return false end
	return not gap_open(wall, row)
end

local function blocks_lower(wall, col, row)
	if col < 0 or col > 55 or row < 1 or row > 31 then return false end
	if row == 1 and col >= 1 then return true end
	if wall then return not gap_open(wall, row) end
	if col == 0 or col == 2 or col == 6 then
		return row >= 28
	end
	return row >= 29 and col >= 8 and col <= 54 and (col % 6 == 0 or col % 6 == 2)
end

function M.leap_blocked(wx, uy, dir)
	local x_check = floor(wx + 1e-6) + (dir > 0 and 15 or 0)
	local col = idiv(x_check, 8)
	local row = idiv(floor(uy + 1e-6) - 16, 8)
	local wall = kWalls[col]
	return blocks_upper(wall, row) or blocks_lower(wall, col, row + 1)
end

return M
