-- D071: verify decisions through the same CatActor methods used by the game.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local dt = require("mappy.core.constants").kSimStepSec

local function actor(kind, x, y, dir, role)
	local world, l = World.new(), layout.mansion_layout()
	l.floors = { layout.floor_segment(0, 112, 0, 448) }
	l.shafts = { layout.shaft_def(0), layout.shaft_def(1) }
	l.doors = { layout.door_def(96, 104, true) }
	world:load(l)
	world:mappy():spawn(40, 240, true, 0)
	world:spawn_live_cat(kind, role or (kind == "goro" and "patrol" or "chaser"), x, y, dir)
	return world:cats()[1], world:make_cat_ctx(dt, 0, 0, 40)
end

local function side_choices()
	local cat, ctx = actor("meowky", 100.75, 112, 0)
	cat:set_ai_slot(2)
	local calls, recorded, held, queued = {}, -1, 1, -1
	local function take(slot, action, value)
		assert(slot == 2)
		calls[#calls + 1] = action
		return value
	end
	ctx.demo_cat_script = { meowky_next_side = function(_, slot, action) return take(slot, action, recorded) end }
	ctx.side_choices = {
		at_step = function(slot) return take(slot, "held", held) end,
		pop = function(slot) return take(slot, "queue", queued) end,
	}
	assert(cat:choose_side(ctx) == -1)
	recorded = nil
	assert(cat:choose_side(ctx) == 1)
	held = nil
	assert(cat:choose_side(ctx) == -1)
	ctx.mappy_wx = 98
	assert(cat:mappy_side(ctx) == 1)
	cat.ai_role_ = "roamer"
	assert(cat:choose_side(ctx) == -1)
	queued = nil
	local random = math.random
	math.random = function(n) assert(n == 2) return take(2, "random", 2) end
	local side = cat:choose_side(ctx)
	math.random = random
	assert(side == 1)
	assert(table.concat(calls, " ") == "floor floor held floor held floor queue floor queue random")

	-- A roamer keeps its current direction after landing. A chaser chooses again.
	cat.move_dir_ = -1
	cat:update_meowky_ai(ctx)
	assert(cat:move_dir() == -1 and #calls == 10)
	cat.state_, cat.ai_role_ = "idle", "chaser"
	cat:update_meowky_ai(ctx)
	assert(cat:move_dir() == 1 and #calls == 12)
	cat.state_, cat.uy_, ctx.mappy_shaft_lead_uy = "trampoline_rise", 145, 144
	cat:update_meowky_ai(ctx)
	assert(cat:state() == "trampoline_rise" and #calls == 12)
	cat.uy_, recorded = 144.9, -1
	cat:update_meowky_ai(ctx)
	assert(cat:state() == "aimed_rise" and cat.arc_dir_ == -1 and calls[13] == "rise")
end

local function power_door(kind, dir)
	local x = dir == 1 and 82 or 97
	local cat, ctx = actor(kind, x, 112, dir)
	cat:update_live(dt, ctx)
	assert(cat:wx() == x and cat:move_dir() == -dir and cat.waiting_for_rise_)
	assert(ctx.doors[1]:is_closed())
	cat.state_, cat.uy_ = "trampoline_rise", 146
	cat:update_live(dt, ctx)
	assert(cat:state() == "trampoline_rise")
	cat.uy_ = 144
	cat:update_live(dt, ctx)
	assert(cat:state() == "aimed_rise" and not cat.waiting_for_rise_)
	assert(cat.arc_dir_ == (kind == "goro" and -dir or dir))
end

local function avoid_floor()
	local cat, ctx = actor("meowky", 102, 176, 1)
	cat:hit_by_door(-1, true)
	cat.state_, cat.uy_ = "trampoline_rise", 192
	cat:update_meowky_ai(ctx)
	assert(cat.target_floor_uy_ == 144 and cat:state() == "trampoline_rise")
	cat.uy_ = 144
	cat:update_meowky_ai(ctx)
	assert(cat.arc_dir_ == 1 and cat:state() == "aimed_rise")
	cat.arc_dir_, cat.catch_floor_uy_ = 1, 160
	cat:begin_wall_rebound()
	assert(cat.escape_dir_ == -1 and cat.waiting_for_rise_)
	cat.state_, ctx.mappy_in_air = "trampoline_rise", true
	cat:update_meowky_ai(ctx)
	assert(not cat.waiting_for_rise_ and cat.ai_goal_ == "chase_mappy")
	assert(cat:state() == "trampoline_rise")
end

local function ceiling()
	local cat, ctx = actor("meowky", 100, 160, 1)
	local lower, upper = ctx.layout.shafts[1], ctx.layout.shafts[2]
	lower.ceiling_bounce_uy, lower.top_floor_uy, upper.bottom_floor_uy = 156, 160, 128
	cat:enter_ceiling_bounce_ai(160)
	cat.state_ = "trampoline_rise"
	cat:update_meowky_ai(ctx)
	assert(cat:state() == "trampoline_rise" and cat.waiting_for_ceil_dip_)
	cat.state_ = "trampoline_dip"
	cat:update_meowky_ai(ctx)
	local intact = cat:copy()
	intact.state_ = "trampoline_rise"
	intact:update_meowky_ai(ctx)
	assert(intact:state() == "aimed_rise")
	for _ = 1, 4 do ctx.trampolines[2]:increment_bounce() end
	assert(ctx.trampolines[2]:is_broken())
	cat.state_ = "trampoline_rise"
	cat:update_meowky_ai(ctx)
	assert(cat:state() == "trampoline_rise")
	cat.uy_ = 80
	cat:update_meowky_ai(ctx)
	assert(cat:state() == "aimed_rise" and cat.arc_dir_ == -1)

	local goro = actor("goro", 100, 80, 1)
	goro:enter_ceiling_bounce_ai(80)
	goro.state_ = "trampoline_rise"
	goro:update_goro_ai(dt, ctx)
	assert(goro:state() == "trampoline_rise")
	goro.state_ = "trampoline_dip"
	goro:update_goro_ai(dt, ctx)
	ctx.demo_cat_script = { goro_next_side = function(_, action) assert(action == "rise") return -1 end }
	goro.state_ = "trampoline_rise"
	goro:update_goro_ai(dt, ctx)
	assert(goro:state() == "aimed_rise" and goro.arc_dir_ == -1)
end

local function hide_and_resume()
	local cat, ctx = actor("goro", 100.75, 112, 1)
	-- Ignore collected and off-floor items. The first nearby one wins even
	-- when a later one is already close enough to sit behind.
	ctx.items = {
		{ def = { wx = 100, uy = 112 }, collected = true },
		{ def = { wx = 100, uy = 114.01 } },
		{ def = { wx = 116.5, uy = 114 } },
		{ def = { wx = 102.5, uy = 112 } },
	}
	ctx.mappy_catch_wx, ctx.mappy_uy = 98, 112
	cat:update_goro_ai(dt, ctx)
	assert(cat:draws_behind_items() and cat.ai_goal_ == "approach_item" and not ctx.caught_by_cat)
	ctx.items[3].collected = true
	cat:update_goro_ai(dt, ctx)
	assert(cat:is_hiding() and cat:is_sitting() and cat:wx() == 103.25)
	local hidden = cat:copy()
	hidden:update_goro_ai(119 * dt, ctx)
	assert(hidden:is_hiding())
	hidden:update_goro_ai(dt, ctx)
	assert(hidden:is_walking() and hidden:move_dir() == 1 and ctx.goro_surprise_bonus_out == 0)

	local calls = 0
	ctx.demo_cat_script = { goro_next_side = function(_, action)
		assert(action == "resume")
		calls = calls + 1
		return -1
	end }
	ctx.mappy_wx = 96.75
	cat:update_goro_ai(dt, ctx)
	assert(cat:is_surprised() and ctx.goro_surprise_bonus_out == 1)
	assert(cat.sign_wx_ == 95.25 and cat.sign_uy_ == 104)
	for _ = 1, 88 do cat:update_goro_ai(dt, ctx) end
	assert(cat:is_surprised() and calls == 0)
	cat:update_goro_ai(dt, ctx)
	assert(calls == 1 and cat:move_dir() == -1 and ctx.goro_surprise_bonus_out == 1)
	assert(cat.ai_goal_ == "leave_item" and cat:draws_behind_items())
	ctx.items[4].collected = true
	cat:update_goro_ai(dt, ctx)
	assert(not cat:draws_behind_items() and cat.ai_goal_ == "patrol" and calls == 1)
end

local function trap_and_chimney()
	local cat, ctx = actor("goro", 105, 112, -1)
	cat:begin_trap_fall(116)
	cat:update_live(dt, ctx)
	assert(cat.ai_goal_ == "trap_landed")
	cat:update_live(dt, ctx)
	assert(not cat:is_surprised() and ctx.goro_surprise_bonus_out == 0)
	cat:update_live(dt, ctx)
	assert(cat:is_sitting() and cat:is_surprised() and ctx.goro_surprise_bonus_out == 1)
	cat:begin_shaft_fall(221, 80)
	cat:land_on_floor_from_fall()
	cat:step_shaft_fall(255 * dt, ctx)
	assert(cat:is_sitting())
	cat:step_shaft_fall(1.01 * dt, ctx)
	assert(cat:is_walking() and cat:move_dir() == -1 and cat.ai_goal_ == "patrol")
end

side_choices()
for _, kind in ipairs({ "meowky", "goro" }) do
	power_door(kind, -1)
	power_door(kind, 1)
end
avoid_floor()
ceiling()
hide_and_resume()
trap_and_chimney()
print("ok: D071 cat choices, patrol, obstacles, ceiling recovery, hiding, surprise and chimney rest")
