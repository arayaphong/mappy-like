-- D110: the skills of the game with the round map. The power burst saves a cornered Mappy, each
-- use rests ten seconds, and nothing of this reaches the demo or the game without the map.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local PlayScene = require "mappy.scenes.play_scene"
local Skills = require "mappy.world.skills"
local burst = require "mappy.world.burst"
local rules = require "mappy.world.cat_rules"
local rumble = require "mappy.core.rumble_events"
local layout = require "mappy.world.mansion_layout"
local new_list = require("mappy.core.draw_commands").reusable_draw_list
local dt = require("mappy.core.constants").kSimStepSec

local function near(a, b) return math.abs(a - b) < 1e-6 end

-- Rest and charges.
do
	assert(#Skills.new(0):slots() == 0 and not Skills.new(0):is_ready("burst"))
	for count = 1, 4 do
		local s = Skills.new(count)
		assert(#s:slots() == math.min(count, 3) and s:max_charges() == (count == 4 and 2 or 1))
		for i, slot in ipairs(s:slots()) do assert(slot.name == Skills.kRewards[i] and s:is_ready(slot.name)) end
	end
	local s = Skills.new(2)
	s:use("burst")
	assert(not s:is_ready("burst") and s:is_ready("adrenaline"), "each skill rests by itself")
	s:step(4) s:use("adrenaline") s:step(5.9)
	assert(not s:is_ready("burst"))
	s:step(0.1)
	assert(s:is_ready("burst") and not s:is_ready("adrenaline"))
	s:refill()
	assert(s:is_ready("adrenaline"))
	s = Skills.new(4)
	s:use("burst")
	assert(s:is_ready("burst") and s:slots()[1].charges == 1)
	s:step(9) s:use("burst")
	assert(not s:is_ready("burst"))
	s:step(9.9)
	assert(not s:is_ready("burst"), "the rest counts from the last use")
	s:step(0.1)
	assert(s:slots()[1].charges == 2)
	s:use("burst") s:step(10)
	assert(s:slots()[1].charges == 2, "one use left over also comes back")
end

local function step(ps, ticks, move, press)
	for _ = 1, ticks or 1 do
		ps.live_move_x_, ps.door_pulse_pending_ = move or 0, press or false
		ps:advance_timers(dt)
		ps:advance(dt)
		ps:drain_sfx(nil)
	end
end

local function active(round, skills)
	local ps = PlayScene.new()
	ps:start_single_round(round, { high_score = 0, reserve_lives = 2, skills = skills })
	for _ = 1, 4000 do
		if ps:phase_name() == "active_play" then break end
		step(ps)
	end
	assert(ps:phase_name() == "active_play")
	return ps
end

-- A floor with a shaft at both ends, and the doors out of the way.
local function stage(skills, kind)
	local ps = active(5, skills)
	step(ps, 10)
	local w = ps:world()
	local best
	for _, f in ipairs(w:layout().floors) do
		local left, right
		for _, s in ipairs(w:layout().shafts) do
			if layout.shaft_serves_floor(s, f.uy) then
				left = left or math.abs(s.right_ledge_wx - f.x_min) <= 4
				right = right or math.abs(s.left_ledge_wx - f.x_max) <= 4
			end
		end
		if left and right and (not best or f.x_max - f.x_min > best.x_max - best.x_min) then best = f end
	end
	w.cats_, w.doors_ = {}, {}
	local mid = math.floor((best.x_min + best.x_max) / 2)
	w:mappy():set_position(mid, best.uy)
	w:camera():follow(mid)
	w.items_.step = function() end
	local function cat(dx, dir, k)
		return w:cats()[w:spawn_live_cat(k or kind or "meowky", "chaser", mid + dx + rules.kCatLayoutOffsetX, best.uy, dir) + 1]
	end
	return ps, w, cat, mid, best
end

local function settle(ps, ticks)
	for i = 1, ticks or 30 do
		step(ps)
		if ps:phase_name() ~= "active_play" or ps:world().burst_ then return i end
	end
end

for _, kind in ipairs { "meowky", "goro" } do
	-- A cat on either side: saved, both knocked away for as long as by a door, no points.
	local ps, w, cat, mid = stage(1, kind)
	local left, right = cat(-7, 1), cat(12, -1)
	local lives, score = w:hud().reserve_lives, w:hud().score_1up
	settle(ps)
	assert(w.burst_ and ps:phase_name() == "active_play" and not w:is_mappy_caught(), kind)
	assert(not w:skills():is_ready("burst"))
	local events, buzzed = {}, false
	ps:drain_rumble(events)
	for _, e in ipairs(events) do buzzed = buzzed or e == rumble.PowerBurst end
	assert(buzzed)
	step(ps, 40)
	assert(left:state() == "stunned" and right:state() == "stunned", kind .. left:state() .. right:state())
	assert(left:wx() < mid - 30 and right:wx() > mid + 30)
	assert(w:hud().score_1up == score and w:hud().reserve_lives == lives)
	assert(near(left.stun_duration_sec_, w.difficulty_.stun_and_hide_sec))
	-- The player can walk past a cat on its back.
	step(ps, 50, 1)
	assert(ps:phase_name() == "active_play")
	-- Caught the same way while it rests: a lost life as before.
	w.cats_ = {}
	w:mappy():set_position(mid, w:mappy():uy())
	cat(-7, 1) cat(12, -1)
	settle(ps)
	assert(ps:phase_name() == "caught_and_death")

	-- Chased from behind with the way ahead clear is no dead end.
	ps, w, cat = stage(3, kind)
	cat(-7, 1)
	settle(ps)
	assert(ps:phase_name() == "caught_and_death" and w:skills():is_ready("burst"))

	-- No skill, no burst.
	ps, w, cat = stage(0, kind)
	cat(-7, 1) cat(12, -1)
	settle(ps)
	assert(ps:phase_name() == "caught_and_death")
end


-- A wall behind: one cat is enough.
do
	local ps, w, cat = stage(1)
	w.layout_.shafts, w.trampolines_ = {}, {}
	cat(-7, 1)
	settle(ps)
	assert(w.burst_ and ps:phase_name() == "active_play")
end

local function gosenzo(w, wx, uy, dir)
	local g = w:gosenzo()
	w:spawn_gosenzo()
	g.state_, g.wx_, g.uy_, g.move_dir_, g.chimney_drop_, g.wait_steps_ = "walk", wx, uy, dir, false, 0
	return g
end

-- What does and does not close the way, and who is hit.
do
	local ps, w, cat, mid, floor = stage(1)
	cat(-7, 1)
	local far = cat(floor.x_max - mid + 45, -1)
	settle(ps)
	assert(far:state() == "walk" and not w.burst_, "a cat past the next shaft")

	ps, w, cat, mid, floor = stage(1)
	cat(-7, 1)
	cat(20, -1).uy_ = floor.uy - 32
	settle(ps)
	assert(not w.burst_, "a cat on another floor")

	ps, w, cat, mid, floor = stage(1)
	cat(-7, 1)
	local lying = cat(20, -1)
	lying:hit_by_door(1, true)
	settle(ps)
	assert(not w.burst_, "a cat on its back does not close the way")

	-- Gosenzo closes the way too, but is not knocked. When it is the catcher, nothing helps.
	ps, w, cat, mid, floor = stage(1)
	cat(-7, 1)
	local coin = gosenzo(w, mid + 40, floor.uy, -1)
	settle(ps)
	assert(w.burst_ and ps:phase_name() == "active_play")
	local at = coin:wx()
	step(ps, 10)
	assert(coin:is_walking() and coin:wx() < at)
	ps, w, cat, mid, floor = stage(1)
	cat(-30, 1)
	gosenzo(w, mid + 7, floor.uy, -1)
	settle(ps)
	assert(not w.burst_ and ps:phase_name() == "caught_and_death" and w:skills():is_ready("burst"))

	-- One burst takes every cat of the floor in the picture, also past a shaft, when the light
	-- gets there. Those outside, on other floors or already down are left alone.
	ps, w, cat, mid, floor = stage(1)
	local a, b = cat(-7, 1), cat(7, -1)
	local seen, unseen, above = cat(-90, 1), cat(190, -1), cat(20, -1)
	above.uy_ = floor.uy - 32
	local down = cat(40, -1)
	down:hit_by_door(1, true)
	for _ = 1, 20 do down:update_live(dt, w:make_cat_ctx(dt, 0, 0, 0, {})) end
	local slept = down.state_sec_
	assert(down:state() == "stunned")
	local waited = settle(ps)
	assert(w.burst_ and seen:state() == "walk")
	assert(near(down.state_sec_ - slept, waited * dt))
	step(ps, math.ceil(burst.kWaveSec / dt) + 2)
	for _, c in ipairs { a, b, seen } do assert(not c:is_knockable()) end
	assert(above:is_knockable() or above:state() ~= "stunned")
	assert(unseen:state() ~= "door_knockback" and unseen:state() ~= "stunned")
end

-- Chased into the cat in front: at walking speed they pass through each other before the catch
-- settles, and the burst still sees one on each side.
for gap = 4, 40, 1 do
	for _, dir in ipairs { -1, 1 } do
		local ps, w, cat, mid, floor = stage(1)
		cat(-dir * 24, dir)
		cat(dir * gap, -dir)
		w:mappy():set_facing_right(dir > 0)
		for _ = 1, 30 do
			step(ps, 1, dir)
			if w.burst_ or ps:phase_name() ~= "active_play" then break end
		end
		assert(w.burst_, "gap " .. gap .. " dir " .. dir)
	end
end

-- A lost life makes the skills ready again. The HURRY banner and a pause stop the rest.
do
	local ps, w, cat, mid, floor = stage(2)
	w:skills():use("adrenaline")
	gosenzo(w, mid + 7, floor.uy, -1)
	settle(ps)
	assert(ps:phase_name() == "caught_and_death")
	for _ = 1, 3000 do
		if ps:phase_name() == "active_play" then break end
		step(ps)
	end
	assert(ps:phase_name() == "active_play" and w:skills():is_ready("adrenaline") and not w.burst_)
	w:skills():use("burst")
	step(ps, 10)
	local slot = w:skills():slots()[1]
	assert(near(slot.rest_sec, 10 * dt))
	w.cats_ = {}
	ps.hurry_timer_sec_ = dt
	step(ps, 2)
	assert(ps.hurry_stage_ == 1)
	local before = slot.rest_sec
	step(ps, 20)
	assert(ps.hurry_stage_ == 1 and slot.rest_sec == before)
end

-- The last item in the step of the catch passes the round, and costs no burst.
do
	local ps, w, cat = stage(1)
	cat(-7, 1) cat(12, -1)
	w.items_.all_collected = function() return w:is_catch_settled() end
	settle(ps)
	assert(ps:phase_name() ~= "caught_and_death" and not w.burst_ and w:skills():is_ready("burst"))
end

-- Drawing the burst reads only, and it ends by itself.
do
	local ps, w, cat = stage(4)
	cat(-7, 1) cat(12, -1)
	settle(ps)
	local shown, moved = 0, false
	for _ = 1, 80 do
		local one, two = new_list(), new_list()
		local sec, scroll = w.burst_ and w.burst_.sec, w:camera():scroll_px()
		ps:collect_draw_commands(one)
		ps:collect_draw_commands(two)
		assert((w.burst_ and w.burst_.sec) == sec and w:camera():scroll_px() == scroll and #one.sprites == #two.sprites)
		for i, cmd in ipairs(one.sprites) do
			assert(cmd.rel_x == two.sprites[i].rel_x)
			if cmd.image == "fx/burst" then shown = shown + 1 end
			moved = moved or cmd.daze_sec ~= nil
		end
		step(ps)
	end
	assert(shown > 30 and shown < 60 and moved and not w.burst_)
	assert(w:skills():slots()[1].charges == 1, "the second charge is still there")
end

-- The light does not outlive the round.
do
	local ps, w, cat = stage(1)
	cat(-7, 1) cat(12, -1)
	settle(ps)
	assert(w.burst_)
	ps:begin_round_clear()
	assert(not w.burst_)
end

-- Neither the game without the map nor its demo knows skills (tests/defold_demo_map_check.lua has the other).
do
	local demo, game = PlayScene.new_demo(3), PlayScene.new()
	game:start_new_game(20000, 2)
	demo:reset()
	step(game, 2000)
	step(demo, 2000)
	assert(not demo:world():skills() and not game:world():skills() and not game:current_hud().skills)
end
print("ok: D110 skills, rest, charges, and the power burst of a cornered Mappy")
