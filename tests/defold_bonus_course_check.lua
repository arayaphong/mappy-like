-- D076: exercise the layout through the same scene calls used in play and replays.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Bonus = require "mappy.scenes.bonus_round_scene"
local dt = require("mappy.core.constants").kSimStepSec

local function start(round)
	local b = Bonus.new()
	b:start_bonus(round, 0, 20000, 2, 0)
	return b
end

local common = { {20,208}, {412,40}, {408,152}, {340,152}, {268,168}, {196,176}, {24,32}, {76,48} }
local first = { {364,64}, {312,48}, {264,64}, {220,48}, {168,40}, {156,96}, {128,64}, {32,56} }
local later = { {364,40}, {320,72}, {272,40}, {232,88}, {176,64}, {120,40}, {124,184}, {76,120} }
local function check_balloons(round, last_eight, moved)
	local b = start(round)
	assert(#b.balloons_ == 16)
	for i, balloon in ipairs(b.balloons_) do
		local pos = common[i] or last_eight[i - 8]
		if moved and i == 4 then pos = {220,56} end
		assert(balloon.wx == pos[1] and balloon.uy == pos[2], "round " .. round .. " balloon " .. i)
		assert(not balloon.popped and balloon.is_goro == (i == 1))
		assert(balloon.first_frame == (i <= 8 and 0 or 1))
	end
end
check_balloons(3, first, false)
check_balloons(7, later, false)
check_balloons(11, later, true)
check_balloons(15, later, true)
check_balloons(19, first, false)
check_balloons(99, first, false)

local b = start(3)
local other = start(3)
b.balloons_[1].popped = true
b.trampolines_[12]:increment_bounce()
b.course_round_ = 11
b:setup_course()
for _, scene in ipairs({ b, other }) do
	assert(not scene.balloons_[1].popped and scene.trampolines_[12]:bounce_count() == 0)
	assert(scene:mappy_wx() == 412 and scene:mappy_uy() == 96 and scene:shaft_idx() == 8)
	assert(scene:goro_wx() == 28 and scene:goro_uy() == 208 and scene:camera_scroll_px() == 232)
end
assert(b.balloons_[4].wx == 220 and other.balloons_[4].wx == 340)

local function shaft(x, expected)
	b.mappy_wx_ = x
	b:sync_shaft_idx()
	assert(b:shaft_idx() == expected)
end
shaft(-40, 0)
for i = 0, 7 do
	local midpoint = 52 + 48 * i
	shaft(midpoint - 0.01, i)
	shaft(midpoint, i + 1)
end
shaft(480, 8)

-- Each spring catches four columns and one row, using Mappy's center after falling.
local function land(i, x, y, bounces, hit)
	local scene = start(3)
	for _ = 1, bounces do scene.trampolines_[i]:increment_bounce() end
	scene.mappy_wx_, scene.mappy_uy_ = x, y - 2
	scene:step_mappy_motion(dt)
	assert(scene:score_1up() == (hit and 10 or 0))
	if hit then
		assert(scene:mappy_state_name() == "trampoline_dip" and scene.active_tramp_idx_ == i - 1)
		assert(scene.tear_steps_left_ == (bounces == 3 and 1 or -1))
	else
		assert(scene:mappy_state_name() == "shaft_fall")
	end
end
local springs = {
	{406,245}, {358,245}, {310,245}, {262,245}, {214,245}, {166,245}, {118,245}, {70,245},
	{406,141}, {262,157}, {118,173}, {22,125},
}
assert(#b:trampolines() == #springs)
for i, pos in ipairs(springs) do
	local tr = b:trampolines()[i]
	assert(tr:wx() == pos[1] and tr:uy() == pos[2] and tr:width() == 28)
	local x, y = pos[1] - 14, pos[2] - 21
	land(i, x - 0.01, y, 0, false)
	land(i, x - 0.5e-6, y - 0.5e-6, 0, true)
	land(i, x, y, 0, true)
	land(i, x + 31.99, y + 7.99, 1, true)
	land(i, x + 32, y, 0, false)
	land(i, x, y - 0.01, 0, false)
	land(i, x, y + 8, 0, false)
	for n = 2, 4 do land(i, x + 16, y, n, n < 4) end
end

-- Test the full character's clearance in both directions. At column 31 the
-- upper probe can already pass through the anchor one row before the gap.
local function leap(x, y, dir)
	b.mappy_state_ = "leap_arc"
	b.mappy_wx_, b.mappy_uy_ = x, y
	b.arc_origin_wx_, b.arc_origin_uy_ = x, y
	b.arc_dir_, b.arc_step_ = dir, 0
	b:step_mappy_motion(dt)
	return b:mappy_wx() == x -- A wall stops the leap before motion. The outer edge acts after it.
end

local passages = {
	[1] = {}, [7] = {{6,9}, {18,25}}, [13] = {{22,25}}, [19] = {{6,13}},
	[25] = {{14,21}}, [31] = {{6,13}, {17,21}}, [37] = {{10,13}},
	[43] = {{14,21}}, [49] = {{6,9}, {22,25}}, [55] = {},
}
local bases = { [0] = 27, [2] = 27, [6] = 27 }
for _, col in ipairs({8,12,14,18,20,24,26,30,32,36,38,42,44,48,50,54}) do bases[col] = 28 end
for col = 0, 55 do
	for row = 0, 31 do
		local blocked = (row == 0 and col > 0) or (row <= 30 and row >= (bases[col] or 31))
		if passages[col] and row <= 30 then
			blocked = true
			for _, gap in ipairs(passages[col]) do
				if row >= gap[1] and row <= gap[2] then blocked = false end
			end
		end
		for _, dir in ipairs({ -1, 1 }) do
			local x = col * 8 - (dir > 0 and 15 or 0)
			local y = row * 8 + 16
			local label = "wall " .. col .. " row " .. row .. " dir " .. dir
			-- Include both ends of each cell and roundoff just below its origin.
			assert(leap(x, y, dir) == blocked, label)
			assert(leap(x + 7.99, y + 7.99, dir) == blocked, label)
			assert(leap(x - 0.5e-6, y - 0.5e-6, dir) == blocked, label)
		end
	end
end
for _, edge in ipairs({ {5, -1}, {435, 1} }) do
	local x, dir = edge[1], edge[2]
	leap(x - 2 * dir, 96, dir)
	assert(b:mappy_wx() == x and b:mappy_state_name() == "wall_rebound")
	-- Approach the adjacent inner pixel from the other direction to clear the end wall.
	leap(x + dir, 96, -dir)
	assert(b:mappy_wx() == x - dir and b:mappy_state_name() == "leap_arc")
end
print("ok: D076 bonus layouts, independent resets, shafts, landing bounds, wall passages and edges")
