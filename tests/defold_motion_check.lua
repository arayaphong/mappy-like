-- Boundary cases for the movement and floor queries shared by several actors.
package.path = "defold/?.lua;" .. package.path
local motion = require "mappy.world.enemy_motion"
local layout = require "mappy.world.mansion_layout"
local step = require("mappy.core.constants").kSimStepSec

local function near(a, b)
	assert(math.abs(a - b) < 1e-9, tostring(a) .. " differs from " .. tostring(b))
end

local p = motion.hop(1.5 * step)
near(p.x, 1)
near(p.y, -0.5)
near(motion.hop(motion.kHopDurationSec).x, 15)
near(motion.ceiling_bounce_dy(0.5 * step), -1)
near(motion.ceiling_bounce_dy(motion.kCeilingBounceDurationSec + step), 0)
-- The last sample precedes the actor's own transition to the landing position.
p = motion.bounce(motion.kBounceDurationSec)
near(p.x, 17)
near(p.y, 2)

local shaft = {
	top_floor_uy = 80, bottom_floor_uy = 144,
	left_ledge_wx = 40, right_ledge_wx = 72, has_left_floors = true, has_right_floors = true,
}
local level = {
	shafts = { shaft },
	floors = { layout.floor_segment(0, 80, 0, 40), layout.floor_segment(0, 80, 72, 120) },
}
-- At this distance the cat's two-pixel offset reaches the ledge, Gosenzo's one does not.
assert(layout.find_ledge_shaft(level, 45, 80, 1, 2) == shaft)
assert(layout.find_ledge_shaft(level, 45, 80, 1, 1) == nil)
assert(layout.find_ledge_shaft(level, 73, 80, -1, 1) == shaft)
assert(layout.find_ledge_shaft(level, 73, 64, -1, 1) == nil)
assert(layout.find_exit_floor_segment(level, shaft, -1, 80) == 0)
assert(layout.find_exit_floor_segment(level, shaft, 1, 82) == 1)
assert(layout.find_exit_floor_segment(level, shaft, 1, 83) == -1)
shaft.has_right_floors = false
assert(layout.find_exit_floor_segment(level, shaft, 1, 80) == -1)

-- Reading an intact shaft needs no copy. Joining broken sections must not
-- mutate the level, and a caller requesting a private copy always gets one.
local tr = require("mappy.world.trampoline").Trampoline
local lower, middle, upper = layout.shaft_def(0), layout.shaft_def(1), layout.shaft_def(2)
lower.top_floor_uy, lower.ceiling_bounce_uy = 208, 204
middle.top_floor_uy, middle.bottom_floor_uy, middle.ceiling_bounce_uy = 144, 176, 140
middle.has_left_floors, middle.left_ledge_wx = true, 3
upper.bottom_floor_uy, upper.has_right_floors, upper.right_ledge_wx = 112, true, 29
local house = { shafts = { lower, middle, upper } }
local beds = { tr.new(6, 261, 28), tr.new(6, 197, 28), tr.new(6, 133, 28) }
assert(layout.rise_shaft_view(house, 0, beds) == lower)
local copy = layout.effective_rise_shaft(house, 0, beds)
copy.top_floor_uy = 99
assert(lower.top_floor_uy == 208)
for _ = 1, 4 do
	beds[2]:increment_bounce()
	beds[3]:increment_bounce()
end
local merged = layout.rise_shaft_view(house, 0, beds)
assert(merged.top_floor_uy == 80 and merged.bottom_floor_uy == 240 and merged.ceiling_bounce_uy == 76)
assert(merged.left_ledge_wx == 3 and merged.right_ledge_wx == 29)
assert(not lower.has_left_floors and not middle.has_right_floors and lower.top_floor_uy == 208)
beds[2]:reset_bounce()
assert(layout.rise_shaft_view(house, 0, beds) == lower and merged.top_floor_uy == 80)
print("ok: shared movement paths, ledge offsets and floor exits")
