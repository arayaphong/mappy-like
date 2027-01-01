-- D112: adrenaline. Caught from behind with the way ahead clear, Mappy runs to the shaft by
-- himself and always gets there; a chase he wins on foot costs nothing (docs/skills-plan.md).
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local PlayScene = require "mappy.scenes.play_scene"
local adrenaline = require "mappy.world.adrenaline"
local ways = require "mappy.world.ways_out"
local doors = require "mappy.world.mansion_doors"
local rules = require "mappy.world.cat_rules"
local rumble = require "mappy.core.rumble_events"
local new_list = require("mappy.core.draw_commands").reusable_draw_list
local dt = require("mappy.core.constants").kSimStepSec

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
	step(ps, 10)
	ps.hurry_timer_sec_ = 1e6 -- No Gosenzo but those of the cases below.
	ps:world().chimney_timer_.try_take_release_beat = function() return false end
	return ps, ps:world()
end

-- Mappy on a floor, and a function that puts a cat so far from him.
local function place(w, wx, uy, dir)
	w:end_skills()
	w:clear_catch()
	w:skills():refill()
	w.cats_ = {}
	doors.load(w)
	-- As if he had just come back to the floor.
	for _, tr in ipairs(w:trampolines()) do tr:reset_bounce() end
	w:mappy():spawn(wx, uy, dir > 0, 0)
	w:camera():follow(wx)
	return function(dx, cat_dir, kind)
		local index = w:spawn_live_cat(kind or "meowky", "chaser", wx + dx + rules.kCatLayoutOffsetX, uy, cat_dir)
		return w:cats()[index + 1]
	end
end

local function dead(ps) return ps:phase_name() ~= "active_play" end

-- Until he runs, hops, dies or the time is over.
local function settle(ps, move, ticks)
	local w = ps:world()
	for _ = 1, ticks or 60 do
		step(ps, 1, move)
		if dead(ps) then return "dead" end
		if w.run_ then return "run" end
		if w.burst_ then return "burst" end
		if w:mappy():state() == "hop_off_ledge" then return "hop" end
	end
	return "none"
end

-- Every round, floor and side, past doors of both directions, standing still or already running.
-- The player pulls the other way all along. Trap floors are the one thing he can still fall into.
local runs, hops, toward, away, powered = 0, 0, 0, 0, 0
for round = 1, 16 do
	if round < 3 or (round - 3) % 4 ~= 0 then
		local ps, w = active(round, 2)
		w.trap_floors_ = {}
		w.items_.step = function() end
		local m = w:mappy()
		for _, f in ipairs(w:layout().floors) do
			for _, dir in ipairs { -1, 1 } do
				for n, part in ipairs { 0.12, 0.5, 0.88 } do
					local wx = math.floor(dir > 0 and f.x_min + (f.x_max - f.x_min) * part or f.x_max - (f.x_max - f.x_min) * part)
					local cat_wx = wx - dir * 9
					for _, move in ipairs { 0, dir } do
						local cat = place(w, wx, f.uy, dir)
						local distance = ways.shaft_distance(w, dir)
						if distance and cat_wx > f.x_min and cat_wx < f.x_max then
							cat(-dir * 7, dir, n % 2 == 0 and "goro" or "meowky")
							local where = ("round %d floor %g at %g dir %d move %d"):format(round, f.uy, wx, dir, move)
							local how = settle(ps, move, 200)
							assert(how ~= "dead" and how ~= "burst", where)
							if how == "hop" and not w.run_ then
								-- He made it on foot, for free.
								hops = hops + 1
								assert(w:skills():is_ready("adrenaline"), where)
							elseif how == "run" then
								runs = runs + 1
								assert(not w:skills():is_ready("adrenaline") and w:skills():is_ready("burst"))
								local from, last = m:wx(), m:wx()
								for _ = 1, 200 do
									step(ps, 1, -dir, true)
									assert(not dead(ps), where)
									if not m:is_on_floor() then break end
									assert((m:wx() - last) * dir > 0, where .. ": stopped or turned")
									last = m:wx()
								end
								assert(not m:is_on_floor() and not adrenaline.is_running(w), where)
								assert(m.run_speed_px_per_sec_ == nil)
								for _, d in ipairs(w:doors()) do
									if math.abs(d:floor_uy() - f.uy) < 2 and (d:hinge_wx() - from) * dir > 16
										and (last - d:hinge_wx()) * dir > 0 then
										assert(not d:is_closed(), where)
										if d:opens_right() == (dir > 0) then away = away + 1 else toward = toward + 1 end
										if d:power_spent() then powered = powered + 1 end
									end
								end
								step(ps, 30)
								assert(not dead(ps) and not w.run_, where .. ": after the hop")
							end
						end
					end
				end
			end
		end
	end
end
assert(runs > 400 and hops > 100 and toward > 50 and away > 50 and powered > 10,
	table.concat({ runs, hops, toward, away, powered }, " "))

local function gosenzo(w, wx, uy, dir)
	local g = w:gosenzo()
	w:spawn_gosenzo()
	g.state_, g.wx_, g.uy_, g.move_dir_, g.chimney_drop_, g.wait_steps_ = "walk", wx, uy, dir, false, 0
	return g
end

-- The table of situations in the plan, both ways, on the middle floor of the bottom of round 5.
local function stage(skills, dir)
	local ps, w = active(5, skills)
	w.items_.step = function() end
	local floor
	for _, f in ipairs(w:layout().floors) do
		w:mappy():spawn((f.x_min + f.x_max) / 2, f.uy, dir > 0, 0)
		if ways.shaft_distance(w, 1) and ways.shaft_distance(w, -1)
			and (not floor or f.x_max - f.x_min > floor.x_max - floor.x_min) then floor = f end
	end
	local mid = math.floor((floor.x_min + floor.x_max) / 2)
	local cat = place(w, mid, floor.uy, dir)
	w.doors_ = {}
	return ps, w, cat, mid, floor
end
for _, kind in ipairs { "meowky", "goro" } do
	for _, dir in ipairs { -1, 1 } do
		local function at(skills, cats, move)
			local ps, w, cat = stage(skills, dir)
			for _, c in ipairs(cats) do cat(c * dir, c < 0 and dir or -dir, kind) end
			return settle(ps, move, 200), ps, w, cat
		end
		local how, ps, w, cat = at(2, { -7 })
		assert(how == "run", "stands still, caught from behind")
		local events, buzzed = {}, false
		ps:drain_rumble(events)
		for _, e in ipairs(events) do buzzed = buzzed or e == rumble.Adrenaline end
		assert(buzzed)
		-- One drops in front of him now: the burst, and with none left the end.
		cat(40 * dir, -dir, kind).wx_ = w:mappy():wx() + 30 * dir
		step(ps, 20)
		assert(w.burst_ and not w.run_ and not dead(ps) and w:mappy().run_speed_px_per_sec_ == nil)
		how, ps, w, cat = at(2, { -7 })
		w:skills():use("burst")
		cat(40 * dir, -dir, kind).wx_ = w:mappy():wx() + 30 * dir
		step(ps, 20)
		assert(dead(ps) and not w.run_)

		assert(at(2, { -60 }, dir) == "hop", "gets there on foot")
		how, ps = at(2, { 7 })
		assert(how == "dead", "never turned him round")
		assert(at(2, { -7, 40 }) == "burst", "the way ahead is blocked")
		how, ps, w = at(1, { -7 })
		assert(how == "dead" and w:skills():is_ready("burst"), "no adrenaline yet")
		assert(at(0, { -7 }) == "dead")
		-- The blocked way costs no adrenaline, also when no burst is left.
		ps, w, cat = stage(2, dir)
		w:skills():use("burst")
		cat(-7 * dir, dir, kind) cat(40 * dir, -dir, kind)
		assert(settle(ps) == "dead" and w:skills():is_ready("adrenaline"))
		-- A cat on its back does not block, and does not stop him when it gets up.
		ps, w, cat = stage(2, dir)
		cat(-7 * dir, dir, kind)
		local lying = cat(40 * dir, -dir, kind)
		lying:hit_by_door(dir, true)
		lying.stun_duration_sec_ = 0
		assert(settle(ps) == "run")
		step(ps, 80, -dir)
		assert(not dead(ps) and not w.run_)

		-- Resting, and a second charge.
		ps, w, cat = stage(2, dir)
		w:skills():use("adrenaline")
		cat(-7 * dir, dir, kind)
		assert(settle(ps) == "dead")
		ps, w, cat = stage(4, dir)
		w:skills():use("adrenaline")
		cat(-7 * dir, dir, kind)
		assert(settle(ps) == "run" and not w:skills():is_ready("adrenaline"))
	end
end

for _, dir in ipairs { -1, 1 } do
	-- Gosenzo in the way, on him, and arriving after the start.
	local ps, w, cat, mid, floor = stage(2, dir)
	w:skills():use("burst")
	cat(-7 * dir, dir)
	gosenzo(w, mid + 40 * dir, floor.uy, -dir)
	assert(settle(ps) == "dead" and w:skills():is_ready("adrenaline"))
	ps, w, cat, mid, floor = stage(2, dir)
	gosenzo(w, mid - 7 * dir, floor.uy, dir)
	assert(settle(ps) == "dead" and w:skills():is_ready("adrenaline"))
	ps, w, cat, mid, floor = stage(2, dir)
	cat(-7 * dir, dir)
	assert(settle(ps) == "run")
	gosenzo(w, w:mappy():wx() + 30 * dir, floor.uy, -dir)
	step(ps, 20)
	assert(dead(ps))

	-- Goro caught him right beside an item: he still counts as the one who did.
	ps, w, cat = stage(2, dir)
	local goro = cat(-7 * dir, dir, "goro")
	cat(40 * dir, -dir)
	for _ = 1, 30 do
		step(ps)
		if w:is_mappy_caught() then goro.ai_goal_, goro.behind_items_ = "approach_item", true end
		if w.burst_ or dead(ps) then break end
	end
	assert(w.burst_)

	-- Thrown along the floor by a door, and caught at that moment.
	ps, w, cat, mid = stage(2, dir)
	w:mappy().knock_dir_ = dir
	w:mappy():begin_door_knock()
	w:mappy():set_facing_right(dir > 0)
	cat(-5 * dir, dir)
	assert(settle(ps) == "run")
	step(ps, 100, -dir)
	assert(not dead(ps) and not w.run_)

	-- The HURRY banner holds the run, and it goes on after it.
	ps, w, cat = stage(2, dir)
	cat(-7 * dir, dir)
	assert(settle(ps) == "run")
	step(ps, 3)
	ps.hurry_timer_sec_ = dt
	step(ps, 2)
	assert(ps.hurry_stage_ == 1 and w.run_)
	local at, sec = w:mappy():wx(), w.run_.sec
	step(ps, 20, -dir)
	assert(ps.hurry_stage_ == 1 and w:mappy():wx() == at and w.run_.sec == sec)
	for _ = 1, 1000 do
		step(ps, 1, -dir)
		if dead(ps) or not w.run_ then break end
	end
	assert(not dead(ps) and ps.hurry_stage_ > 1 and (w:mappy():wx() - at) * dir > 0)

	-- Drawing reads only, and the light ends by itself.
	ps, w, cat = stage(2, dir)
	cat(-7 * dir, dir)
	assert(settle(ps) == "run")
	local shown = 0
	for _ = 1, 120 do
		local one, two = new_list(), new_list()
		local before = w.run_ and w.run_.sec
		ps:collect_draw_commands(one)
		ps:collect_draw_commands(two)
		assert((w.run_ and w.run_.sec) == before and #one.sprites == #two.sprites)
		for i, cmd in ipairs(one.sprites) do
			if cmd.image == "fx/run" then
				shown = shown + 1
				assert(two.sprites[i].walk_x == cmd.walk_x and two.sprites[i].run_px == cmd.run_px and cmd.flip_h == (dir > 0))
			end
		end
		step(ps)
	end
	assert(shown > 30 and shown < 120 and not w.run_)

	-- It does not outlive the round.
	ps, w, cat = stage(2, dir)
	cat(-7 * dir, dir)
	assert(settle(ps) == "run")
	ps:begin_round_clear()
	assert(not w.run_ and w:mappy().run_speed_px_per_sec_ == nil)
end
print(("ok: D112 adrenaline, %d runs saved, %d won on foot, doors %d towards him and %d away"):format(runs, hops, toward, away))
