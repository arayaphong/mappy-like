-- D072: check both routes into a shaft and the exact handoff to floor motion.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Cat = require "mappy.world.cat_actor"
local layout = require "mappy.world.mansion_layout"
local Door = require("mappy.world.door").Door
local Trampoline = require("mappy.world.trampoline").Trampoline
local dt = require("mappy.core.constants").kSimStepSec

local function near(a, b)
	assert(math.abs(a - b) < 1e-9, tostring(a) .. " differs from " .. tostring(b))
end

local function actor(kind)
	local cat, house = Cat.new(), layout.mansion_layout()
	cat:spawn_live(kind, kind == "goro" and "patrol" or "chaser", 15, 112, 1)
	house.shafts = { layout.shaft_def(0) }
	return cat, { layout = house, trampolines = { Trampoline.new(6, 261, 28) }, doors = {} }
end

local function step(cat, ctx, steps)
	cat:step_live_physics(dt * (steps or 1), ctx)
end

local function tear(tr)
	for _ = 1, 4 do tr:increment_bounce() end
end

local function hop_and_dip()
	local cat, ctx = actor("meowky")
	cat:begin_hop_off_ledge(ctx.layout.shafts[1], -1)
	step(cat, ctx, 20.5)
	assert(cat:state() == "hop_off_ledge")
	near(cat:wx(), 0)
	near(cat:uy(), 111.5)
	step(cat, ctx, 0.5)
	assert(cat:state() == "shaft_fall" and cat:move_dir() == 0)
	near(cat:uy(), 113.875)

	cat:begin_shaft_fall(15, 238.375)
	cat.anim_count_, cat.anim_pose_, cat.anim_flip_ = 3, 5, true
	step(cat, ctx)
	assert(cat:state() == "trampoline_dip" and cat.state_sec_ == 0)
	assert(cat.anim_count_ == 3 and cat.anim_pose_ == 5 and cat.anim_flip_)
	near(cat:uy(), 241.25)
	local tr = ctx.trampolines[1]
	step(cat, ctx)
	near(cat:uy(), 243.25)
	assert(not tr:apply_pending_claim())
	local torn, other = cat:copy(), tr:copy()
	tear(other)
	step(torn, { trampolines = { other } })
	assert(torn:state() == "shaft_fall" and torn.anim_count_ == 3 and torn.anim_flip_)
	near(torn:uy(), 243.875)
	step(cat, ctx)
	assert(tr:apply_pending_claim() and tr:bouncer() == Trampoline.kBouncerCat)
	step(cat, ctx)
	near(cat:uy(), 247.25)
	step(cat, ctx)
	assert(cat:state() == "trampoline_rise" and cat.state_sec_ == 0)
	step(cat, ctx)
	near(cat:uy(), 245.375)
end

local function torn_shaft()
	local cat, ctx = actor("goro")
	local upper = ctx.layout.shafts[1]
	upper.bottom_floor_uy = 144
	local lower = layout.shaft_def(1)
	lower.top_floor_uy, lower.ceiling_bounce_uy = 176, 172
	ctx.layout.shafts[2] = lower
	ctx.trampolines[2] = Trampoline.new(6, 261, 28)
	tear(ctx.trampolines[1])
	ctx.layout.floors = { layout.floor_segment(0, 240, 0, 40) }
	cat:begin_shaft_fall(15, 238)
	local missed = cat:copy()
	step(cat, ctx)
	assert(cat.shaft_idx_ == 1 and cat:state() == "trampoline_dip" and cat:uy() == 241)
	-- Rising through the broken upper section must not hit the lower ceiling.
	cat.state_, cat.uy_ = "trampoline_rise", 172
	step(cat, ctx)
	assert(cat:state() == "trampoline_rise" and cat:uy() == 170)
	assert(lower.top_floor_uy == 176 and lower.ceiling_bounce_uy == 172)
	ctx.trampolines[1]:reset_bounce()
	step(cat, ctx)
	assert(cat:state() == "ceiling_bounce" and cat:uy() == 168)

	tear(ctx.trampolines[1])
	missed.wx_ = 29.01
	step(missed, ctx)
	assert(missed:uy() == 240 and missed:is_sitting() and missed.chimney_rest_sec_ > 0)
	tear(ctx.trampolines[2])
	local through = actor("meowky")
	through:begin_shaft_fall(15, 254.125)
	through.anim_count_, through.anim_flip_ = 5, true
	step(through, ctx)
	assert(through.chimney_drop_ and through:wx() == 221 and through:uy() == 33.875)
	assert(through.anim_count_ == 5 and through.anim_flip_)
	ctx.layout.floors = { layout.floor_segment(0, 80, 200, 250) }
	step(through, ctx, 25)
	assert(through:state() == "idle" and through:uy() == 80 and through.anim_count_ == 5)
end

local function ceilings()
	local cat, ctx = actor("meowky")
	cat.state_, cat.uy_, cat.anim_count_ = "trampoline_rise", 77, 6
	step(cat, ctx)
	assert(cat:state() == "trampoline_rise" and cat:uy() == 75.125)
	step(cat, ctx)
	assert(cat:state() == "ceiling_bounce" and cat:uy() == 73.125)
	assert(cat.waiting_for_ceil_dip_ and cat.state_sec_ == dt)
	step(cat, ctx, 10)
	assert(cat:state() == "ceiling_bounce")
	near(cat:uy(), 75.125)
	step(cat, ctx)
	assert(cat:state() == "shaft_fall" and cat.anim_count_ == 7)
	near(cat:uy(), 75.875)

	-- Aimed rises start the bounce clock at zero and reset the pose on fall.
	local aimed = actor("goro")
	aimed.uy_, aimed.anim_count_ = 76.25, 5
	aimed:begin_aimed_rise(1, ctx)
	step(aimed, ctx, 2)
	assert(aimed:state() == "ceiling_bounce" and aimed.state_sec_ == 0 and aimed:uy() == 74.25)
	step(aimed, ctx, 12)
	assert(aimed:state() == "shaft_fall" and aimed:uy() == 76 and aimed.anim_count_ == 0)

	-- GAME OVER raises the ceiling. An unlisted shaft has its own fallback.
	cat.state_, cat.uy_ = "trampoline_rise", 76
	cat:update_game_over(dt, ctx)
	assert(cat:state() == "trampoline_rise" and cat:uy() == 74.125)
	cat.uy_ = 40
	cat:update_game_over(dt, ctx)
	assert(cat:state() == "ceiling_bounce" and cat:uy() == 38)
	cat.state_, cat.uy_, cat.house_cleared_ = "trampoline_rise", 77, false
	ctx.layout.shafts = {}
	step(cat, ctx)
	assert(cat:state() == "ceiling_bounce" and cat:uy() == 75.125 and cat.state_sec_ == 0)
end

local function floor_exit(dir)
	local cat, ctx = actor("meowky")
	local sh = ctx.layout.shafts[1]
	sh.has_left_floors, sh.has_right_floors = true, true
	cat.uy_ = 111.625
	cat:begin_aimed_rise(dir, ctx)
	step(cat, ctx, 0.75)
	assert(not cat.aim_latch_done_)
	step(cat, ctx, 1)
	assert(cat.aim_latch_done_ and cat:state() == "aimed_rise" and cat:uy() == 111.625)
	step(cat, ctx, 0.5)
	assert(cat:state() == "bounce_to_floor" and cat:uy() == 109.625)
	near(cat.state_sec_, 0.25 * dt)

	local blocked = cat:copy()
	local hinge = dir == 1 and 24 or 8
	ctx.doors = { Door.new(hinge, 104, false, true) }
	step(blocked, ctx, 0.75)
	assert(blocked:state() == "wall_rebound" and blocked.escape_dir_ == -dir)
	near(blocked:wx(), 15 + dir)
	near(blocked:uy(), 108.625)
	ctx.doors = { Door.new(hinge, 104, true, true), Door.new(hinge, 110, false, true) }
	step(cat, ctx, 19)
	assert(cat:state() == "bounce_to_floor")
	step(cat, ctx, 0.75)
	assert(cat:state() == "idle" and cat:move_dir() == dir and cat:uy() == 112)
	near(cat:wx(), 15 + dir * 18)
	assert(cat.walk_sec_ == 0 and cat.anim_count_ == 1 and cat.anim_pose_ == 0)
end

local function wall(dir, offset)
	local cat, ctx = actor("goro")
	local x = 15.75 + offset * dir
	cat.wx_, cat.uy_ = x, 109.25
	cat:begin_aimed_rise(dir, ctx)
	step(cat, ctx, 2)
	local out = math.min(6, math.max(1, 5 - offset))
	assert(cat:state() == "wall_rebound" and cat.rebound_out_steps_ == out)
	local peak = ({ -1, -2, -2, -3, -3, -3 })[out]
	step(cat, ctx, out + 0.5)
	near(cat:wx(), x + dir * out)
	near(cat:uy(), 109.25 + peak)
	step(cat, ctx)
	near(cat:wx(), x + dir * (out - 0.5))
	near(cat:uy(), 109.75 + peak)
	step(cat, ctx, 4)
	assert(cat:state() == "wall_rebound")
	near(cat:wx(), x + dir * (out - 4))
	near(cat:uy(), 112.25 + peak)
	step(cat, ctx, 0.5)
	assert(cat:state() == "shaft_fall" and cat.anim_flip_ == (dir > 0))
	near(cat:wx(), x + dir * (out - 5))
	near(cat:uy(), 112)
end

hop_and_dip()
torn_shaft()
ceilings()
for _, dir in ipairs({ -1, 1 }) do
	floor_exit(dir)
	for offset = -2, 5 do wall(dir, offset) end
end
print("ok: D072 cat falls, dips, broken trampolines, chimney, ceilings, exits and wall rebounds")
