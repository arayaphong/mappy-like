-- D087: only ordinary buttons reach the test world after setup. The
-- predictions must agree with the full game, including fractional strides.
package.path = "defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local difficulty = require "mappy.world.round_difficulty"
local Controls = require "mappy.scenes.demo_controls"
local flight = require "mappy.scenes.demo_flight"
local dt = require("mappy.core.constants").kSimStepSec
local abs = math.abs

local function setup(round, x, y, right)
	local w = World.new()
	w:load(layout.make_round_layout(round))
	w:apply_difficulty(difficulty.make_round_difficulty(round))
	w:door_timer():set_running(true)
	w:mappy():spawn(x or 411, y or 240, right or false, 0)
	w:follow_mappy()
	return w
end

local function step(w, dir, door)
	w:advance_timers(dt)
	w:step(dt, { move_x = dir, action_door = door or false })
end

local function steps(sec)
	return math.floor(sec / dt + 0.5)
end

local function fly(w, f, reverse)
	local p = w:mappy()
	local dipped, rose
	for i = 0, steps(f.duration_sec) - 1 do
		if not dipped and p:state() == "trampoline_dip" then dipped = i end
		if not rose and p:state() == "trampoline_rise" then rose = i end
		local dir = reverse and -f.side or 0
		if f.aim_sec and i == steps(f.aim_sec) then dir = f.side end
		assert(not p:is_on_floor())
		step(w, dir)
	end
	assert(dipped == (f.dip_sec and steps(f.dip_sec)))
	assert(rose == steps(f.rise_sec))
	assert(p:is_on_floor() and p:wx() == f.wx and p:uy() == f.uy and p:shaft_idx() == f.shaft)
end

local function replay(w, path, x, y)
	local elapsed, p = 0, w:mappy()
	for _, leg in ipairs(path.legs) do
		local walk = leg.walk
		local press = 1
		for i = 1, steps(walk.duration_sec) do
			local door = walk.presses and walk.presses[press] == i
			if door then press = press + 1 end
			step(w, walk.dir, door)
		end
		elapsed = elapsed + steps(walk.duration_sec)
		if leg.flight then
			fly(w, leg.flight)
			elapsed = elapsed + steps(leg.flight.duration_sec)
		end
	end
	assert(abs(elapsed * dt - path.duration_sec) < 1e-8)
	assert(p:is_on_floor() and p:uy() == y and abs(p:wx() - x) < 1.5)
end

-- One search, ten destinations. Repeat with a warm graph, then replay
-- each route independently, keeping doors and springs live between legs.
local total, left, right, multi = 0, 0, 0, 0
local function check_round(round, x, rightward)
	assert(not difficulty.is_bonus_round(round))
	local w, c = setup(round, x, 240, rightward), Controls.new()
	local routes = c:routes(w):search(w)
	local times = {}
	for i, item in ipairs(w:items():items()) do
		times[i] = assert(routes:to(item.def.wx, item.def.uy)).duration_sec
	end
	assert(routes == c:routes(w):search(w))
	for i, item in ipairs(w:items():items()) do
		local d = item.def
		local path = assert(routes:to(d.wx, d.uy))
		assert(path.duration_sec == times[i])
		local live = setup(round, x, 240, rightward)
		replay(live, path, d.wx, d.uy)
		assert(live:items():items()[i].collected)
		for _, leg in ipairs(path.legs) do
			if leg.flight then
				if leg.flight.side < 0 then left = left + 1 else right = right + 1 end
			end
		end
		if #path.legs >= 3 then multi = multi + 1 end
		total = total + 1
	end
	assert(not routes:to(0, 0))
	assert(w:mappy():wx() == x and w:mappy():uy() == 240 and w:items():remaining_count() == 10)
	assert(w:door_timer():beats() == 0)
	for _, door in ipairs(w:doors()) do assert(door:is_closed()) end
	for _, tr in ipairs(w:trampolines()) do assert(tr:bounce_count() == 0 and tr:frame() == 0) end
	for _, trap in ipairs(w:trap_floors()) do assert(trap:state() == "armed" and trap:marks() == 0) end
	w:load(layout.make_round_layout(round))
	assert(routes ~= c:routes(w))
end
for _, round in ipairs({1, 4, 8, 12, 2, 5, 6, 9, 10, 13, 14, 16}) do
	check_round(round, 411, false)
	check_round(round, 30, true)
end
assert(total == 240 and left > 0 and right > 0 and multi > 0)

-- Exercise the graph from every item to every other item, preserving
-- cached edges between searches. No leg is allowed to teleport the actor.
local pairs_checked = 0
for round = 1, 16 do
	if not difficulty.is_bonus_round(round) then
		local w = setup(round)
		local routes = Controls.new():routes(w)
		for i, start in ipairs(w:items():items()) do
			local d, facing = start.def, i % 2 == 1
			w:mappy():spawn(d.wx, d.uy, facing, 0)
			w:follow_mappy()
			routes:search(w)
			for j, goal in ipairs(w:items():items()) do
				if i ~= j then
					local x, y = goal.def.wx, goal.def.uy
					local live = setup(round, d.wx, d.uy, facing)
					replay(live, assert(routes:to(x, y)), x, y)
					assert(live:items():items()[j].collected)
					pairs_checked = pairs_checked + 1
				end
			end
		end
	end
end
assert(pairs_checked == 1080)

-- Skip four openings. Once a direction is taken, even continuous opposite
-- input cannot redirect the flight. The next search must keep that landing.
for dir = -1, 1, 2 do
	local w = setup(1, 131, 240, true)
	step(w, 1)
	local p = w:mappy()
	local choices = flight.exits(w, p)
	assert(#choices == 12)
	local selected
	for _, f in ipairs(choices) do
		if f.uy == 112 and f.side == dir then selected = f end
	end
	for _ = 1, steps(selected.aim_sec) do step(w, 0) end
	assert(p:rise_aim_dir() == 0)
	step(w, dir)
	local locked = flight.exits(w, p)
	assert(#locked == 1 and not locked[1].aim_sec and locked[1].side == dir and locked[1].uy == 112)
	local route = Controls.new():routes(w):search(w):to(selected.wx, selected.uy)
	assert(route.legs[1].flight.side == dir and #route.legs == 2)
	fly(w, locked[1], true)
end

-- In a split shaft, a torn upper trampoline joins the two sections.
-- A torn bottom trampoline with nothing below it has no safe landing.
for _, wear in ipairs({0, 3, 4}) do
	local w = setup(2, 28, 176)
	local springs = w:trampolines()
	for _ = 1, wear do springs[1]:increment_bounce() end
	step(w, -1)
	step(w, -1)
	local choices = flight.exits(w, w:mappy())
	assert(springs[1]:bounce_count() == wear and springs[2]:bounce_count() == 0)
	assert(choices[1].shaft == (wear == 0 and 0 or 1))
	assert(choices[1].uy == (wear == 0 and 176 or 240))
	fly(w, choices[#choices])
end

do
	local w = setup(1, 30, 240)
	local routes = Controls.new():routes(w):search(w)
	local short = assert(routes:to(29, 80))
	assert(short.legs[1].walk.dir == -1)
	for _ = 1, 4 do w:trampolines()[1]:increment_bounce() end
	local detour = assert(routes:search(w):to(29, 80))
	assert(detour.legs[1].walk.dir == 1 and detour.duration_sec > short.duration_sec)
	replay(w, detour, 29, 80)
end

-- A closed door right against a shaft can reject a landing even when
-- the floor exists. Opening it makes that exact exit available again.
do
	local w = setup(2, 275, 240, true)
	step(w, 1)
	local function right_exit()
		for _, f in ipairs(flight.exits(w, w:mappy())) do
			if f.side == 1 and f.uy == 176 then return f end
		end
	end
	assert(not right_exit())
	for _, d in ipairs(w:doors()) do
		if d:hinge_wx() == 312 and d:floor_uy() == 176 then d:open() end
	end
	for _ = 1, 16 do step(w, 0) end
	fly(w, assert(right_exit()))
end

-- Same crossing before and after an actual press. A new query must
-- remove the press when the panel is already open.
do
	local w = setup(1, 44, 176, true)
	local routes = Controls.new():routes(w)
	local closed = routes:search(w):to(110, 176)
	assert(#closed.legs[1].walk.presses == 1)
	replay(w, closed, 110, 176)
	local back = routes:search(w):to(44, 176)
	assert(#back.legs == 1 and not back.legs[1].walk.presses)
	replay(w, back, 44, 176)
end

do
	local w = setup(12, 277, 80, true)
	local routes = Controls.new():routes(w)
	local direct = routes:search(w):to(342, 80)
	assert(#direct.legs == 1)
	replay(w, direct, 342, 80)
	local trap = w:trap_floors()[1]
	assert(trap:state() == "open")
	local detour = assert(routes:search(w):to(277, 80))
	assert(#detour.legs > 1)
	local remaining = trap:open_steps()
	replay(w, detour, 277, 80)
	assert(remaining > 0 and trap:state() == "closed")
	assert(#routes:search(w):to(342, 80).legs == 1)
end
print(("ok: %d targets, %d multi-shaft routes, %d left / %d right exits, %d item pairs, lock, breaks, doors, traps")
	:format(total, multi, left, right, pairs_checked))
