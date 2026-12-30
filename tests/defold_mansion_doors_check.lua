-- D068: exercise the same public world API before and after the door refactor.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local rumble = require "mappy.core.rumble_events"
local dt = require("mappy.core.constants").kSimStepSec
local door = layout.door_def
local idle = { move_x = 0, action_door = false }

local function world(...)
	local w, l = World.new(), layout.mansion_layout()
	l.floors = { layout.floor_segment(0, 112, 0, 448) }
	l.doors = { ... }
	w:load(l)
	w:camera():lock_unclamped(9)
	w:mappy():spawn(100, 112, true, 0)
	w:door_timer():set_running(true)
	return w
end

local function selection()
	-- Hinges at 96 and 113 are on the two inclusive edges of the player's reach. Those between are
	-- too near: he stands in their doorway.
	local w = world(door(160, 104), door(97, 104, false, false), door(113, 104),
		door(96, 104), door(112, 104), door(97, 104), door(95, 110))
	assert(w:door_for_press(true) == 1 and w:door_for_press(false) == 3)
	w:mappy():spawn(101, 112, true, 0)
	assert(w:door_for_press(true) == 0)
	-- Only his whole pixel counts.
	w:mappy():spawn(100.75, 112, true, 0)
	assert(w:door_for_press(true) == 1 and w:door_for_press(false) == 3)
	w:mappy():spawn(99.75, 112, true, 0)
	assert(w:door_for_press(false) == #w:doors())
	w = world(door(8, 104), door(216, 104))
	assert(w:door_for_press(false) == 0 and w:door_for_press(true) == 1)
	w:camera():lock_unclamped(17)
	assert(w:door_for_press(false) == 2)
	w:camera():lock_unclamped(1)
	assert(w:door_for_press(true) == 2)
	w:press_door(2)
	assert(w:doors()[1]:is_closed() and w:doors()[2]:is_closed())
end

local function press_timing()
	local w = world(door(40, 104), door(176, 104))
	-- A turn and press together use the facing direction before the move.
	w:step(dt, { move_x = -1, action_door = true })
	assert(not w:mappy():facing_right() and w:doors()[2]:is_opening() and w:doors()[1]:is_closed())
	w:press_door(0)
	assert(w:doors()[1]:last_mappy_press() and not w:doors()[2]:last_mappy_press())

	w = world(door(96, 104), door(176, 104))
	w:advance_timers(4 * dt)
	w:open_door(0)
	w:press_door(1)
	assert(not w:doors()[1]:took_press_beat() and w:doors()[2]:took_press_beat())
	for _, press in ipairs({ false, true }) do
		w = world(door(96, 104))
		w:mappy():spawn(82, 112, true, 0)
		w:step(dt, { move_x = 1, action_door = press })
		assert(w:mappy():wx() == (press and 83 or 82) and w:mappy():is_on_floor())
	end
end

local function catch_grace(press)
	local w = world(door(96, 104, false, false))
	w:mappy():spawn(98, 112, true, 0)
	w:set_catch_grace(true)
	w.mappy_caught_, w.catch_recheck_, w.catch_grace_steps_ = true, true, 1
	w.catch_cat_wx_, w.catch_cat_uy_, w.catch_trap_tail_pending_ = 98, 112, true
	-- Before the cat update only the prediction should be visible.
	local observed = false
	function w:make_cat_ctx(delta, dir, x, catch_x)
		assert(dir == (press and -1 or 0) and x == 98)
		assert(self:doors()[1]:is_closed() and self:mappy():is_on_floor())
		assert(#self:mappy().pending_rumble_ == 0 and not self:doors()[1]:last_mappy_press())
		observed = true
		return World.make_cat_ctx(self, delta, dir, x, catch_x)
	end
	w:step(dt, { move_x = 0, action_door = press })
	assert(observed and w:is_mappy_caught() == (not press))
	assert(w.catch_trap_tail_pending_ == (not press) and w:doors()[1]:is_opening() == press)
	local events = {}
	w:drain_rumble(events)
	assert(#events == (press and 1 or 0))
	if press then assert(events[1] == rumble.DoorHitMappy and w:mappy():thrown_dir() == -1) end
end

-- The selected door is nearer, but a different moving leaf can still hit Mappy.
local function overlapping_swings()
	local w = world(door(96, 104, false, false), door(116, 104))
	w:mappy():spawn(100, 112, true, 0)
	w:open_door(0)
	w:unfreeze_before_mappy_step()
	assert(w:door_for_press(true) == 1)
	function w:make_cat_ctx(delta, dir, x, catch_x)
		assert(dir == -1 and self:doors()[2]:is_closed())
		return World.make_cat_ctx(self, delta, dir, x, catch_x)
	end
	w:step(dt, { move_x = 0, action_door = true })
	assert(w:doors()[2]:is_opening() and w:mappy():thrown_dir() == -1)
end

local function opening(dir)
	local w = world(door(96, 104, false, dir > 0))
	local left, right = dir > 0 and 92 or 94, dir > 0 and 120 or 124
	w:spawn_cat("meowky", left, 112, dir < 0)
	w:spawn_cat("goro", right, 112, dir > 0)
	w:spawn_cat("meowky", 100, 112, dir < 0)
	w:spawn_cat("meowky", left - 0.25, 112, dir > 0)
	w:spawn_cat("meowky", right + 0.25, 112, dir > 0)
	w:spawn_cat("meowky", 100, 118, dir > 0)
	-- Live cats walk on when the leaf opens behind them, and meet one that opens towards them later.
	w:spawn_live_cat("meowky", "chaser", left, 112, dir)
	w:spawn_live_cat("goro", "patrol", right, 112, dir)
	w:spawn_live_cat("meowky", "chaser", 100, 112, -dir)
	w:press_door(0)
	for i, cat in ipairs(w:cats()) do
		assert((cat:state() == "door_knockback") == (i <= 3))
	end
	assert(w:hud().score_1up == 150)
	w:press_door(0)
	assert(w:hud().score_1up == 150 and w:doors()[1]:is_opening())
end

local function closing()
	local w = world(door(96, 104))
	local d = w:doors()[1]
	w:open_door(0)
	w:advance_timers(9 * dt)
	local swing = d:update(dt)
	local next_step = d:update(dt)
	assert(d:is_open() and swing.slammed and not next_step.slammed)
	-- One cat was already in range, the second entered it on the last step.
	for _, x in ipairs({ 120, 121 }) do
		local index = w:spawn_live_cat("meowky", "chaser", x - 2, 112, -1)
		local cat = w:cats()[index + 1]
		cat.prev_step_start_walking_, cat.step_start_walking_ = true, true
		cat.prev_step_start_wx_, cat.step_start_wx_ = x, x - 1
	end
	w:press_door(0)
	assert(d:is_closing() and w:hud().score_1up == 50 and w.pending_cat_knock_bonus_ == 1)
	w:step(dt, idle)
	assert(w:hud().score_1up == 100 and w.pending_cat_knock_bonus_ == 0)
end

local function power(right)
	local w = world(door(96, 104, true, right), door(160, 104))
	w:mappy():spawn(40, 112, true, 0)
	w:spawn_cat("meowky", 104, 112, right)
	w:press_door(0)
	assert(w:cats()[1]:is_walking() and w:hud().score_1up == 0)
	local events, beam = {}, w:microwave()
	for i = 1, 12 do
		w:advance_timers(dt)
		w:step(dt, idle)
		w:drain_sfx(events)
		assert(beam:is_active() == (i >= 10))
		if i == 10 then
			assert(beam:dir() == (right and 1 or -1) and beam:wx() == (right and 97 or 96) and beam:uy() == 96)
		end
		assert(#events == (i >= 11 and 1 or 0))
	end
	assert(events[1] == "sfx_microwave")
	w:reset_for_respawn()
	assert(not w:doors()[1]:is_power())
end

selection()
press_timing()
catch_grace(false)
catch_grace(true)
overlapping_swings()
opening(1)
opening(-1)
closing()
power(true)
power(false)
print("ok: D068 hinge selection, press timing, catch grace, knock bonuses, rumble and power waves")
