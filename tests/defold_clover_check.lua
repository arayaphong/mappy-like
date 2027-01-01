-- D114: lucky clover. A cat that comes out of the same shaft with Mappy and would catch him on foot
-- turns round, stands thinking and hops back; a chase he can win costs nothing (docs/skills-plan.md).
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local PlayScene = require "mappy.scenes.play_scene"
local clover = require "mappy.world.clover"
local layout = require "mappy.world.mansion_layout"
local rules = require "mappy.world.cat_rules"
local fixtures = require "test.fixtures"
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

local function dead(ps) return ps:phase_name() ~= "active_play" end

local function active(round, skills)
	local ps = PlayScene.new()
	ps:start_single_round(round, { high_score = 0, reserve_lives = 2, skills = skills })
	for _ = 1, 4000 do
		if not dead(ps) then break end
		step(ps)
	end
	assert(not dead(ps))
	step(ps)
	local w = ps:world()
	ps.hurry_timer_sec_ = 1e6
	w.chimney_timer_.try_take_release_beat = function() return false end
	w.trap_floors_, w.bells_ = {}, {}
	local speeds = {}
	for _, c in ipairs(w:cats()) do
		speeds[c:kind_name()] = { c.walk_speed_px_per_sec_, c.shaft_speed_px_per_sec_, c.stun_duration_sec_ }
	end
	return ps, w, speeds
end

-- cats: { kind, steps after Mappy that it starts its last arc, shaft, floor, side }
local function leave(ps, w, speeds, shaft, uy, dir, cats, before)
	w:end_skills()
	w:clear_catch()
	if w:skills() then w:skills():refill() end
	w.doors_, w.cats_ = {}, {}
	for _, item in ipairs(w:items():items()) do item.collected = false end
	for _, tr in ipairs(w:trampolines()) do tr:reset_bounce() end
	local first = 0
	for _, c in ipairs(cats) do
		first = math.min(first, c[2])
		c.actor = w:cats()[w:spawn_live_cat(c[1], "chaser", 0, 0, dir) + 1]
		c.actor:configure_tuning(unpack(speeds[c[1]] or speeds.meowky))
		c.actor.state_ = "inactive"
	end
	w:mappy().state_ = "hidden"
	if before then before() end
	for at = first, 60 do
		for _, c in ipairs(cats) do
			if at == c[2] then fixtures.cat_leave_shaft(c.actor, w:layout(), c[3] or shaft, c[4] or uy, c[5] or dir) end
		end
		if at == 0 then fixtures.mappy_leave_shaft(w:mappy(), w:layout(), shaft, uy, dir) end
		step(ps, 1, dir)
		local all = at >= 0 and w:mappy():state() ~= "bounce_to_floor"
		for _, c in ipairs(cats) do all = all and at > c[2] and c.actor:state() ~= "bounce_to_floor" end
		if all or w.clover_ or dead(ps) then return end
	end
	error("nobody landed")
end

-- Every shaft, floor and side: what would happen without the skill, and what happens with it.
local lags = { -25, -12, -3, -1, 0, 2, 5, 10, 16, 22, 28 }
local opened, needless, missed, free = 0, 0, 0, 0
for _, round in ipairs { 1, 5, 9, 12, 16 } do
	local bare, bare_world, speeds = active(round, 0)
	local ps, w = active(round, 3)
	local m = w:mappy()
	for index, shaft in ipairs(w:layout().shafts) do
		for uy = shaft.bottom_floor_uy, shaft.top_floor_uy, -32 do
			for _, dir in ipairs { -1, 1 } do
				for n, lag in ipairs(lags) do
					local kind = (n + index) % 2 == 0 and speeds.goro and "goro" or "meowky"
					if layout.shaft_has_floor_on_side(shaft, dir) then
						local where = ("round %d shaft %d floor %g dir %d %s %d"):format(round, index, uy, dir, kind, lag)
						leave(bare, bare_world, speeds, index, uy, dir, { { kind, lag } })
						for _ = 1, 400 do
							if dead(bare) or not bare_world:mappy():is_on_floor() then break end
							step(bare, 1, dir)
						end
						local lost = dead(bare)
						if lost then bare, bare_world = active(round, 0) end

						local cats = { { kind, lag } }
						leave(ps, w, speeds, index, uy, dir, cats)
						local cat = cats[1].actor
						if w.clover_ then
							opened = opened + 1
							if not lost and not m:is_on_floor() then needless = needless + 1 end
							assert(not w:skills():is_ready("clover") and w:skills():is_ready("adrenaline"), where)
							assert(cat.turned_dir_ == -dir and cat:facing_right() == (dir < 0) and cat:state() == "idle", where)
							local stood, hopped = 0, false
							for _ = 1, 400 do
								if cat:state() == "idle" then stood = stood + 1 end
								step(ps, 1, dir)
								assert(not dead(ps), where)
								if cat:state() == "hop_off_ledge" then
									hopped = true
									break
								end
							end
							local want = math.max(0.3, 2.0 - clover.return_sec(w, cat))
							assert(hopped and cat.turned_dir_ and math.abs(stood * dt - want) <= 2 * dt, where .. " stood " .. stood)
							step(ps, 1, dir)
							assert(not cat.turned_dir_ and cat.charm_left_sec_)
							-- Without the skill he would have died here; now he gets away or comes to the wall.
							if not lost then
								local wall = bare_world:mappy():is_on_floor()
								assert(wall, where .. ": spent on a chase he wins on foot")
							end
						elseif lost then
							missed = missed + 1
						else
							free = free + 1
						end
						if dead(ps) then ps, w = active(round, 3) m = w:mappy() end
					end
				end
			end
		end
	end
end
assert(missed < opened / 20 and opened > 300 and free > 300 and needless == 0, table.concat({ opened, free, needless }, " "))

-- Round 12, the middle shaft of the bottom floor, both ways.
local ps, w, speeds = active(12, 3)
local function at(dir, cats, before)
	if dead(ps) then ps, w = active(12, 3) end
	leave(ps, w, speeds, 4, 240, dir, cats, before)
	return cats
end
for _, dir in ipairs { -1, 1 } do
	local function ready() return w:skills():is_ready("clover") end
	-- One use turns both, also the one that comes after it opened. The third is too late.
	local cats = at(dir, { { "meowky", 4 }, { "meowky", 20 }, { "meowky", 45 } })
	assert(w.clover_ and cats[1].actor.turned_dir_ and not cats[2].actor.turned_dir_)
	step(ps, 18, dir)
	assert(cats[2].actor.turned_dir_ == -dir and w:skills():slots()[3].charges == 0)
	step(ps, 25, dir)
	assert(not cats[3].actor.turned_dir_)

	-- Another side, floor or shaft, or a cat that walks there already: nothing.
	for _, other in ipairs { { nil, nil, -dir }, { 4, 208, dir }, { dir > 0 and 7 or 2, 240, -dir } } do
		cats = at(dir, { { "meowky", 3, other[1], other[2], other[3] } })
		assert(not w.clover_ and ready() and not cats[1].actor.turned_dir_)
	end
	cats = at(dir, { { "meowky", -60 } })
	assert(not w.clover_ and ready())

	-- He walks through it while it thinks, and it does not hurt him. Nor after a second round trip of its own.
	cats = at(dir, { { "meowky", 4 } })
	local cat = cats[1].actor
	w:mappy():set_position(cat:wx() - 2 + 12 * dir, 240)
	for _ = 1, 14 do step(ps, 1, -dir) end
	assert(not dead(ps) and not w:is_mappy_caught() and cat:state() == "idle" and (w:mappy():wx() - cat:wx() + 2) * dir < 0)

	-- A door, a wave and a bell still hit it, and that ends the thinking.
	for _, hit in ipairs { function(c) c:hit_by_door(dir, true) end, function(c) c:sweep_by_microwave(dir, 200) end,
		function(c) c:hit_by_bell() end } do
		cats = at(dir, { { "meowky", 4 } })
		cat = cats[1].actor
		step(ps, 5, dir)
		assert(cat:state() == "idle" and cat:is_knockable() and not cat:is_hunting())
		hit(cat)
		step(ps, 1, dir)
		assert(not cat.turned_dir_ and cat:state() ~= "idle" and cat:state() ~= "walk")
		step(ps, 40, dir)
		assert(not cat.charm_sec_)
	end

	-- Resting: the next skill has its turn. Without any skill he dies.
	cats = at(dir, { { "meowky", 4 } }, function() w:skills():use("clover") end)
	for _ = 1, 200 do
		if w.run_ or dead(ps) or not w:mappy():is_on_floor() then break end
		step(ps, 1, dir)
	end
	assert(w.run_ and not w.clover_ and not cats[1].actor.turned_dir_)

	-- Goro too, and not when he is on his way to an item.
	cats = at(dir, { { "goro", 4 } }, function()
		for _, item in ipairs(w:items():items()) do item.collected = true end
		w:items().all_collected = function() return false end
	end)
	assert(w.clover_ and cats[1].actor.turned_dir_ == -dir)
	w:items().all_collected = nil

	-- Drawing reads only. The leaf and the sparks end by themselves, and a stopped game holds them.
	cats = at(dir, { { "meowky", 4 } })
	local leaf, sparks, gone = 0, 0, false
	for _ = 1, 200 do
		local one, two = new_list(), new_list()
		local before = w.clover_ and w.clover_.sec
		ps:collect_draw_commands(one)
		ps:collect_draw_commands(two)
		assert((w.clover_ and w.clover_.sec) == before and #one.sprites == #two.sprites)
		gone = true
		for i, cmd in ipairs(one.sprites) do
			if cmd.image == "fx/clover" then leaf, gone = leaf + 1, false end
			if cmd.charm_sec then sparks, gone = sparks + 1, false end
			assert(two.sprites[i].charm_sec == cmd.charm_sec and two.sprites[i].walk_x == cmd.walk_x)
		end
		step(ps, 1, w:mappy():is_on_floor() and dir or 0)
		if dead(ps) then break end
	end
	assert(math.abs(leaf * dt - clover.kShowSec) < 0.1 and sparks > 40 and gone)

	cats = at(dir, { { "meowky", 4 } })
	w:set_frozen(true)
	local sec, think = w.clover_.sec, cats[1].actor.think_sec_
	step(ps, 10)
	assert(w.clover_.sec == sec and cats[1].actor.think_sec_ == think)
	w:set_frozen(false)
	ps:begin_round_clear()
	assert(not w.clover_)
end

-- Not before it is won. With four, two uses before the rest.
for skills = 0, 4 do
	local one, world, v = active(12, skills)
	leave(one, world, v, 4, 240, 1, { { "meowky", 4 } })
	assert((world.clover_ ~= nil) == (skills >= 3))
	if skills == 4 then assert(world:skills():is_ready("clover")) end
end
print(("ok: D114 clover, %d cats sent back, none needlessly, %d chases won on foot, %d left to the other skills"):format(
	opened, free, missed))
