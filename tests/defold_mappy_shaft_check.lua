-- D075: exercise the public player API on either side of the shaft split.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Player = require "mappy.world.mappy_actor"
local layout = require "mappy.world.mansion_layout"
local Trampoline = require("mappy.world.trampoline").Trampoline
local Door = require("mappy.world.door").Door
local rumble = require "mappy.core.rumble_events"
local dt = require("mappy.core.constants").kSimStepSec

local function near(a, b)
	assert(math.abs(a - b) < 1e-9, tostring(a) .. " differs from " .. tostring(b))
end

local function shaft(id, bottom, top)
	return layout.shaft_def(id, 114, bottom + 21, 28, 128, true, 112, true, 144, top - 4, bottom, top)
end

local function player(y)
	local m, house = Player.new(), layout.mansion_layout()
	m:spawn(128, y, false, 0)
	house.shafts = { shaft(0, 240, 80) }
	house.floors = {
		layout.floor_segment(0, 240, 0, 112), layout.floor_segment(0, 240, 144, 448),
		layout.floor_segment(1, 208, 0, 112), layout.floor_segment(1, 208, 144, 448),
	}
	return m, { layout = house, doors = {}, trampolines = { Trampoline.new(114, 261, 28) } }
end

local function step(m, ctx, ticks, dir)
	m:update((ticks or 1) * dt, { move_x = dir or 0 }, ctx.layout, ctx.doors, ctx.trampolines, {})
end

local function events(m, expected)
	local out = {}
	m:drain_rumble(out)
	assert(#out == (expected and 1 or 0) and out[1] == expected)
end

local function same(a, b)
	if a == b then return end
	assert(type(a) == "table" and type(b) == "table")
	for k, v in pairs(a) do same(v, b[k]) end
	for k in pairs(b) do assert(a[k] ~= nil) end
end

-- Repeated queries from the cats must leave the live dip, rumble queue,
-- exit timing and even the private entrance trampolines untouched.
local function lead(m, ctx, expected, ticks)
	local before = m:copy()
	local springs = {}
	for i, tr in ipairs(ctx.trampolines) do springs[i] = tr:copy() end
	for _ = 1, 2 do
		near(m:shaft_lead_uy((ticks or 1) * dt, ctx.layout, ctx.trampolines), expected)
	end
	same(m, before)
	same(ctx.trampolines, springs)
end

local function hop(dir, y, count)
	local m, ctx = player(y)
	for _ = 1, count do ctx.trampolines[1]:increment_bounce() end
	m.arc_origin_wx_, m.arc_origin_uy_, m.arc_dir_ = 128 - dir * 15.75, y, dir
	m:start_hop_off_ledge(ctx.layout.shafts[1])
	step(m, ctx, 10.5)
	near(m:wx(), 128 + dir * (7.5 + 0.75 * 10.5 / 20 - 15.75))
	near(m:uy(), y - 7)
	lead(m, ctx, y - 1, 9.5)
	step(m, ctx, 9.5)
	near(m:wx(), 128)
	lead(m, ctx, y == 240 and 239 or y + 2)
	step(m, ctx)
	return m, ctx
end

local function contacts(dir)
	-- A hop from the bottom floor scores on the next step.
	local m, ctx = hop(dir, 240, 0)
	assert(m:state() == "trampoline_dip" and not m:landed_on_trampoline() and m:uy() == 242)
	events(m)
	lead(m, ctx, 245)
	step(m, ctx)
	assert(m:landed_on_trampoline() and m:uy() == 245)
	events(m, rumble.TrampolineBounce1)
	step(m, ctx)
	-- The next dip step claims the trampoline. A preview must not claim it.
	lead(m, ctx, 249)
	assert(ctx.trampolines[1]:bouncer() == 0)
	step(m, ctx)
	assert(ctx.trampolines[1]:bouncer() == Trampoline.kBouncerMappy)
	for _ = 1, 2 do step(m, ctx) end
	assert(m:state() == "trampoline_rise" and m:uy() == 251 and not m:landed_on_trampoline())
	events(m)

	-- From higher up the dip, rumble and score all begin on contact.
	m, ctx = hop(dir, 208, 2)
	assert(m:state() == "shaft_fall" and m:uy() == 210)
	step(m, ctx, 14)
	lead(m, ctx, 240)
	step(m, ctx)
	assert(m:state() == "trampoline_dip" and m:landed_on_trampoline() and m:uy() == 241)
	assert(m.fall_pose_count_ == 14)
	events(m, rumble.TrampolineBounce3)

	m, ctx = hop(dir, 240, 3)
	local tr = ctx.trampolines[1]
	assert(m:state() == "fall_through" and m:uy() == 242 and not m:landed_on_trampoline())
	events(m, rumble.TrampolineBreak)
	step(m, ctx)
	assert(m:landed_on_trampoline() and m:uy() == 247 and tr:frame() ~= 11)
	step(m, ctx)
	assert(not m:landed_on_trampoline() and m:uy() == 249 and tr:frame() == 11)
	tr:task_step()
	assert(tr:is_broken())
	step(m, ctx, 4)
	assert(m:fell_through() and m:uy() == 256 and tr:bounce_count() == 0)
	events(m)
end

local function two_levels()
	local m, ctx = player(174)
	local top, bottom = Trampoline.new(114, 197, 28), ctx.trampolines[1]
	ctx.layout.shafts = { shaft(0, 176, 80), shaft(1, 240, 208) }
	ctx.trampolines = { top, bottom }
	for _ = 1, 3 do top:increment_bounce() end
	m.state_, m.fall_start_uy_ = "shaft_fall", 174
	step(m, ctx)
	assert(m:state() == "fall_through" and m:landed_on_trampoline() and m:uy() == 179)
	events(m, rumble.TrampolineBreak)
	step(m, ctx)
	assert(top:frame() == 11 and m:uy() == 181)
	top:task_step()
	for _ = 1, 30 do step(m, ctx) end
	assert(m:state() == "trampoline_dip" and m:shaft_idx() == 1 and m:uy() == 241)
	assert(m:landed_on_trampoline() and not m:fell_through())
	events(m, rumble.TrampolineBounce1)
	-- The torn upper section lets the next rise pass the lower ceiling.
	m.uy_ = 203
	m:begin_rise(ctx.layout)
	m.rise_aim_dir_ = 1
	lead(m, ctx, 202, 0.5)
	step(m, ctx)
	assert(m:state() == "trampoline_rise" and m:uy() == 201)
	assert(ctx.layout.shafts[2].ceiling_bounce_uy == 204)
end

local function exits(dir, entry)
	local m, ctx = player(237)
	local tr = ctx.trampolines[1]
	tr:increment_bounce()
	if entry then
		m.entry_jump_, m.entry_trampolines_ = true, { tr:copy() }
	end
	m:begin_rise(ctx.layout)
	step(m, ctx, 1, dir)
	assert(m:took_rise_aim_now() and m:rise_aim_dir() == dir and m.rise_exit_ready_)
	lead(m, ctx, 237)
	step(m, ctx, 1, -dir)
	assert(not m:took_rise_aim_now() and m:rise_aim_dir() == dir and m:uy() == 237)
	lead(m, ctx, 236)
	step(m, ctx)
	assert(m:state() == "bounce_to_floor" and m:wx() == 128 + dir and m:uy() == 236)
	step(m, ctx, 18)
	assert(m:wx() == 128 + dir * 17 and tr:bounce_count() == 1)
	step(m, ctx)
	assert(m:is_on_floor() and not m.entry_jump_ and m:uy() == 240)
	assert(m:wx() == 128 + dir * (entry and 17 or 18) and m:facing_right() == (dir > 0))
	assert(tr:bounce_count() == (entry and 1 or 0))
	if entry then assert(m.entry_trampolines_[1]:bounce_count() == 0) end
end

local function upper_exits(dir)
	-- Higher openings can catch the rise on either edge of their window.
	for _, y in ipairs({ 207, 204.75 }) do
		local m, ctx = player(y)
		m:begin_rise(ctx.layout)
		step(m, ctx, 1, dir)
		assert(m.rise_exit_ready_ and m.bounce_base_uy_ == 208)
		if y == 207 then
			lead(m, ctx, 205)
			step(m, ctx)
		end
		lead(m, ctx, 204)
		step(m, ctx)
		assert(m:state() == "bounce_to_floor" and m:uy() == 204)
	end
end

local function rebounds(dir)
	local m, ctx = player(239)
	ctx.layout.floors = {}
	m:begin_rise(ctx.layout)
	step(m, ctx, 1, dir)
	lead(m, ctx, 237)
	step(m, ctx)
	lead(m, ctx, 236)
	step(m, ctx)
	assert(m:state() == "wall_rebound" and m:wx() == 128 + dir)
	step(m, ctx, 10)
	assert(m:state() == "shaft_fall" and m:wx() == 128 and m:uy() == 240)

	local hinge = dir < 0 and 120 or 144
	for _, elapsed in ipairs({ 4.5, 5 }) do
		m, ctx = player(237)
		m.rise_aim_dir_ = dir
		m:start_bounce_to_floor(128, 237)
		step(m, ctx, elapsed)
		ctx.doors[1] = Door.new(hinge, 232, false, true)
		step(m, ctx)
		assert(m:state() == "wall_rebound")
		near(m.state_sec_, (elapsed == 5 and 5 or 5.5) * dt)
		step(m, ctx, 5)
		assert(m:state() == "shaft_fall" and m:wx() == 128)
	end

	-- A Power Door at the same hinge leaves the exit clear.
	m, ctx = player(237)
	m.rise_aim_dir_ = dir
	m:start_bounce_to_floor(128, 237)
	step(m, ctx, 5)
	ctx.doors[1] = Door.new(hinge, 232, true, true)
	step(m, ctx)
	assert(m:state() == "bounce_to_floor")
end

local function ceiling_and_trap()
	local m, ctx = player(78)
	m.fall_pose_count_ = 12
	m:begin_rise(ctx.layout)
	step(m, ctx)
	assert(m:uy() == 76 and m:state() == "trampoline_rise")
	step(m, ctx)
	assert(m:state() == "ceiling_bounce" and m.ceiling_pose_count_ == 14 and m:uy() == 74)
	step(m, ctx, 4.5)
	near(m:uy(), 71)
	step(m, ctx, 5.5)
	assert(m:state() == "ceiling_bounce" and m:uy() == 76)
	step(m, ctx)
	assert(m:state() == "shaft_fall" and m.fall_pose_base_ == 13 and m:uy() == 78)

	m, ctx = player(192)
	m:begin_trap_fall(208)
	step(m, ctx, 0.5)
	assert(m:uy() == 195 and not m:fell_through())
	step(m, ctx, 7)
	assert(m:uy() == 208 and m:fell_through())
end

for _, dir in ipairs({ -1, 1 }) do
	contacts(dir)
	exits(dir, false)
	exits(dir, true)
	upper_exits(dir)
	rebounds(dir)
end
two_levels()
ceiling_and_trap()
print("ok: D075 player hops, dip timing, tears, stacked shafts, aim, rebounds, landing and read-only lead")
