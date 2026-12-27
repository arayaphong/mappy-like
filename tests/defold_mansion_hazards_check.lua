-- D067: contacts have different clocks and scoring must keep the original hit order.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local fixtures = require "test.fixtures"
local dt = require("mappy.core.constants").kSimStepSec

local function sounds(world)
	local events = {}
	world:drain_sfx(events)
	return table.concat(events, " ")
end

local function bell_hits()
	local w, l = World.new(), layout.mansion_layout()
	l.bells = { layout.bell_def(128, 48) }
	w:load(l)
	local bell, hud = w:bells()[1], w:hud()
	hud.score_1up = 19000
	w:mappy():spawn(126, 44, true, 0)
	w:spawn_live_cat("meowky", "chaser", 130, 56, 1)
	w:spawn_live_cat("goro", "patrol", 129.75, 56, -1)
	w:spawn_live_cat("meowky", "chaser", 143, 75, 1)
	w:spawn_live_cat("meowky", "chaser", 144, 56, 1)

	-- Swing-only steps advance an existing fall without striking cats.
	w:step_bells(61 * dt, true)
	assert(bell:state() == "hanging" and bell:picture() == 1)
	w:step_bells(dt, false)
	assert(bell:state() == "falling" and bell:uy() == 48 and #w.stun_signs_ == 0)
	w:step_bells(dt, true)
	assert(bell:uy() == 52 and #w.stun_signs_ == 0)
	w:step_bells(dt * 0.37, false)
	w:step_bells(dt * 0.41, false)
	assert(bell:uy() == 52)
	w:step_bells(dt * 0.22, false)
	assert(bell:uy() == 56 and #w.stun_signs_ == 2)
	local first, second = w.stun_signs_[1], w.stun_signs_[2]
	assert(first.goro and first.wx == 145 and not second.goro and second.wx == 114)
	assert(first.age_steps == 0 and hud.score_1up == 19000 and sounds(w) == "")

	-- Goro crosses 20,000 before the first Meowky. A third sign arrives one step later.
	w:step_bells(dt, false)
	assert(hud.score_1up == 20300 and hud.reserve_lives == 1)
	assert(sounds(w) == "sfx_extra_life sfx_door sfx_door")
	assert(#w.stun_signs_ == 3 and w.stun_signs_[3].age_steps == 0)
	hud.score_enabled = false
	w:step_bells(dt, false)
	hud.score_enabled = true
	w:step_bells(28 * dt, false)
	assert(#w.stun_signs_ == 3 and first.age_steps == 30)
	w:step_bells(dt, false)
	assert(#w.stun_signs_ == 1 and w.stun_signs_[1].wx == 127 and w.stun_signs_[1].age_steps == 30)
	w:step_bells(dt, false)
	assert(#w.stun_signs_ == 0 and hud.score_1up == 20300 and sounds(w) == "")
	assert(not w:cats()[4]:is_bell_stunned())
	w:reset_for_respawn()
	assert(w:bells()[1]:state() == "falling")
	w:load(l)
	assert(w:bells()[1]:state() == "hanging")
end

local function trap_world()
	local w, l = World.new(), layout.mansion_layout()
	l.bottom_floor_uy = 200
	l.trap_floors = { layout.trap_floor_def(10, 176), layout.trap_floor_def(16, 176) }
	w:load(l)
	return w
end

local function panels()
	local w = trap_world()
	local first, second = w:trap_floors()[1], w:trap_floors()[2]
	local function walk(x, dir)
		w:mappy():spawn(x, 176, dir > 0, 0)
		w:mappy().walk_dir_ = dir
		w:check_mappy_on_trap_floors()
	end
	walk(76, 0)
	assert(first:marks() == 0)
	walk(76, 1)
	walk(92, 1)
	assert(first:marks() == 2)
	walk(124, 1)
	assert(second:marks() == 2)
	walk(140, 1)
	assert(second:marks() == 0)
	walk(82, -1)
	assert(first:marks() == 3 and first:state() == "armed")
	walk(66, -1)
	assert(first:state() == "open" and first:open_steps() == 180)
	assert(w:trap_hole_at(11, 176.5) == first and not w:trap_hole_at(11, 176.51))
	walk(124, 1)
	walk(132, 1)
	walk(140, 1)
	assert(second:state() == "open")

	-- A fresh opening skips its first countdown. Catch settlement adds exactly one step.
	w:step_trap_floor_timers(1.5 * dt)
	assert(first:open_steps() == 180)
	w.catch_trap_tail_pending_ = true
	w:settle_after_catch()
	w:settle_after_catch()
	assert(first:open_steps() == 179)
	w:reset_for_respawn()
	w:step_trap_floor_timers(178 * dt)
	assert(w:trap_floors()[1]:open_steps() == 1)
	w:step_trap_floor_timers(0.5 * dt)
	assert(first:state() == "closed" and not w:trap_hole_at(10, 176))
end

local function walkers(dir)
	local w = trap_world()
	w:trap_floors()[1]:open()
	local player, coin = w:mappy(), w:gosenzo()
	-- Start one pixel short of the hole on either side, then step onto the edge.
	player:spawn((dir > 0 and 76 or 82) - dir, 176, dir > 0, 0)
	player.walk_dir_ = dir
	local x = (dir > 0 and 78 or 84) - dir
	w:spawn_live_cat("meowky", "chaser", x, 176, dir)
	w:spawn_live_cat("goro", "patrol", x, 176, dir)
	fixtures.gosenzo_place_walking(coin, (dir > 0 and 77 or 83) - dir, 176, dir)
	local actors = { player, w:cats()[1], w:cats()[2], coin }
	w:check_mappy_on_trap_floors()
	w:check_walkers_on_trap_floors()
	for _, actor in ipairs(actors) do
		assert(actor:state() ~= "trap_fall")
		actor.wx_ = actor:wx() + dir
	end
	w:check_mappy_on_trap_floors()
	w:check_walkers_on_trap_floors()
	for _, actor in ipairs(actors) do
		assert(actor:state() == "trap_fall" and actor.trap_land_uy_ == 200)
	end

	-- Only a Meowky landing produces a sign. Pay it once even without bells in this round.
	w:step_bells(0.5 * dt, false)
	local ctx = w:make_cat_ctx(dt, 0, 0, 0)
	for _, cat in ipairs(w:cats()) do
		for _ = 1, 60 do
			if cat:state() ~= "trap_fall" then break end
			cat:update_live(dt, ctx)
		end
	end
	assert(w:cats()[1]:state() == "trap_stunned" and w:cats()[2]:state() == "idle")
	w:check_walkers_on_trap_floors()
	w:check_walkers_on_trap_floors()
	assert(#w.stun_signs_ == 1 and w:hud().score_1up == 0)
	if dir < 0 then w:reset_for_respawn() end
	w:step_bells(0.5 * dt, false)
	assert(w:hud().score_1up == (dir < 0 and 0 or 300))
	w:step_bells(dt, false)
	assert(sounds(w) == (dir < 0 and "" or "sfx_door"))
end

bell_hits()
panels()
walkers(1)
walkers(-1)
print("ok: D067 bell hit order, delayed scores, expiry, trap crossings, landings and respawn")
