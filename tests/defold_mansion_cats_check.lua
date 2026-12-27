-- D070: contact order, escape window and shared inputs for the cat update.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local dt = require("mappy.core.constants").kSimStepSec
local idle = { move_x = 0, action_door = false }

local function world(...)
	local w, l = World.new(), layout.mansion_layout()
	l.floors = { layout.floor_segment(0, 112, 0, 448) }
	l.doors = { ... }
	w:load(l)
	w:mappy():spawn(100, 112, true, 0)
	w:camera():lock_unclamped(1)
	w:door_timer():set_running(true)
	w:set_catch_grace(true)
	return w
end

local function spawn(w, kind, x, dir)
	local index = w:spawn_live_cat(kind, kind == "goro" and "patrol" or "chaser", x, 112, dir or 1)
	return w:cats()[index + 1]
end

local function door_escape(kind, press)
	local w = world(layout.door_def(96, 104, false, false))
	w:mappy():spawn(98, 112, true, 0)
	local cat = spawn(w, kind, 100, -1)
	w:step(dt, idle)
	assert(w:is_mappy_caught() and not w:is_catch_settled())
	w:step(0, idle)
	assert(not w:is_catch_settled())
	w:step(dt, { move_x = 0, action_door = press })
	assert(w:is_catch_settled() == (not press) and w:is_mappy_caught() == (not press))
	assert(w.catch_trap_tail_pending_ == (not press))
	assert(w:doors()[1]:is_opening() == press)
	if press then
		assert(cat:state() == "door_knockback" and w:mappy():thrown_dir() == -1)
		assert(w:hud().score_1up == 0)
	else
		local x = cat:wx()
		w:step(dt, { move_x = 1, action_door = true })
		assert(cat:wx() == x and w:doors()[1]:is_closed())
	end
end

local function walking_contact(x, settled)
	local w = world()
	spawn(w, "meowky", x)
	-- Mappy steps from 100 to 101. The first contact test looks ahead to 102.
	w:step(dt, { move_x = 1 })
	assert(w:is_mappy_caught() and not w:is_catch_settled())
	-- Turning back to 100 checks the saved contact, not the cat's new position.
	w:step(dt, { move_x = -1 })
	assert(w:is_catch_settled() == settled and w:is_mappy_caught() == settled)
	assert(w.catch_trap_tail_pending_ == settled)
end

local function simultaneous_contact()
	local w = world()
	spawn(w, "goro", 106)
	spawn(w, "meowky", 98, -1)
	w:step(dt, idle)
	-- Goro moves last even when spawned first. His contact was at 104.
	assert(w.catch_cat_wx_ == 104 and w.catch_cat_uy_ == 112)
	w:step(dt, { move_x = -1 })
	-- Escaping Goro into Meowky's reach starts a fresh grace step.
	assert(w:is_mappy_caught() and not w:is_catch_settled() and w.catch_cat_wx_ == 95)
	w:step(dt, idle)
	assert(w:is_catch_settled())
end

local function leave_floor()
	local w = world()
	spawn(w, "meowky", 102)
	w:step(dt, idle)
	assert(w:is_mappy_caught() and not w:is_catch_settled())
	w:mappy():begin_trap_fall(144)
	w:step(dt, idle)
	assert(not w:is_mappy_caught() and not w.catch_trap_tail_pending_)
end

local function immediate_catch()
	local w = world()
	w:set_catch_grace(false)
	spawn(w, "meowky", 108)
	w:step(dt, { move_x = 1 })
	assert(not w:is_mappy_caught())
	w:step(dt, { move_x = 1 })
	assert(w:is_catch_settled())
	w = world()
	w:gosenzo().state_ = "walk"
	w:gosenzo().wx_, w:gosenzo().uy_ = 101, 112
	w:step(dt, idle)
	assert(w:is_catch_settled() and w.catch_trap_tail_pending_)
end

local function wave_at_edge()
	local w = world()
	local cat = spawn(w, "meowky", 102)
	w:spawn_cat("goro", 180, 112, true)
	w:microwave():fire(225, 96, 1)
	w:step(dt, idle)
	assert(w:is_mappy_caught() and not w:is_catch_settled() and w:microwave_busy())
	local x, y = cat:wx(), w:cats()[2]:wx()
	w.pending_cat_knock_bonus_ = 2
	-- Park both cats for the grace step, even as the beam goes off screen.
	w:step(dt, idle)
	assert(w:is_catch_settled() and not w:microwave_busy())
	assert(cat:wx() == x and w:cats()[2]:wx() == y)
	assert(w:hud().score_1up == 100 and w.pending_cat_knock_bonus_ == 0)
end

local function update_order()
	local w = world()
	local order = {}
	local function note(s) order[#order + 1] = s end
	function w:step_bells() note("bell") end
	function w:check_walkers_on_trap_floors() note("traps") end
	w:spawn_cat("goro", 180, 112, true)
	w:spawn_cat("meowky", 150, 112, false)
	local goro = spawn(w, "goro", 190)
	local cat = spawn(w, "meowky", 170)
	w:cats()[1].update_scripted = function() note("G1") end
	w:cats()[2].update_scripted = function() note("M1") end
	function cat:update_live(_, ctx)
		note("M2")
		ctx.door_knock_bonus_out = 2
	end
	function goro:update_live(_, ctx)
		note("G2")
		assert(ctx.door_knock_bonus_out == 2)
		ctx.goro_surprise_bonus_out = 1
	end
	w:gosenzo().update = function()
		note("coin")
		assert(w:hud().score_1up == 1000 and w.pending_cat_knock_bonus_ == 2)
		return false
	end
	w:step(dt, idle)
	assert(table.concat(order, " ") == "bell M1 M2 G1 G2 coin traps")
end

local function context_reset()
	local w = world()
	local a, b = w:make_cat_ctx(dt, 0, 1, 2), w:make_cat_ctx(dt, 1, 2, 3)
	assert(a ~= b and a.mappy_catch_wx == 2 and b.mappy_catch_wx == 3)
	local cat = spawn(w, "meowky", 190)
	local script, calls = {}, 0
	w:set_demo_cat_script(script)
	local function check(ctx, demo, catch_x)
		calls = calls + 1
		assert(ctx.chimney_timer == w:chimney_timer() and ctx.demo_cat_script == demo)
		assert(ctx.mappy_catch_wx == catch_x and ctx.mappy_wx == 100)
		assert(not ctx.caught_by_cat and not ctx.mappy_caught_out and not ctx.mappy_took_rise_aim)
		assert(ctx.caught_cat_wx == 0 and ctx.caught_cat_uy == 0)
		assert(ctx.goro_surprise_bonus_out == 0 and ctx.door_knock_bonus_out == 0)
	end
	function cat:update_live(_, ctx)
		check(ctx, script, 100)
		ctx.door_knock_bonus_out, ctx.goro_surprise_bonus_out = 1, 1
		ctx.caught_by_cat, ctx.mappy_caught_out, ctx.mappy_took_rise_aim = true, true, true
		ctx.caught_cat_wx, ctx.caught_cat_uy = 101, 112
	end
	w:step(dt, idle)
	assert(w:hud().score_1up == 1000 and w:is_mappy_caught())
	w:clear_catch()
	cat:sweep_by_microwave(1)
	function cat:update_live(_, ctx) check(ctx, nil, 0) end
	w:step_microwave_only(dt)
	function cat:update_game_over(_, ctx) check(ctx, nil, 100) end
	w:step_game_over(dt)
	w:set_demo_cat_script(nil)
	function cat:update_live(_, ctx) check(ctx, nil, 100) end
	w:step(dt, idle)
	w:step(dt, idle)
	assert(calls == 5 and w:hud().score_1up == 1050 and not w:is_mappy_caught())
end

for _, kind in ipairs({ "meowky", "goro" }) do
	door_escape(kind, true)
	door_escape(kind, false)
end
walking_contact(106, true)
walking_contact(107, false)
walking_contact(108, false)
simultaneous_contact()
leave_floor()
immediate_catch()
wave_at_edge()
update_order()
context_reset()
print("ok: D070 cat order, catch grace, door escapes, wave holds and clean per-step results")
