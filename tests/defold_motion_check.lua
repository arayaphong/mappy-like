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
print("ok: shared movement paths, ledge offsets and floor exits")
