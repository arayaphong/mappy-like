-- Mappy and the cats of our game against the original's, scene by scene. Each scene stands for rows
-- of the behaviour matrix (docs/behavior-matrix.md); tools/behavior-scenes.py measures the original.
--   luajit tests/defold_behavior_scenes_check.lua [ROOT [TRACKS [first|print]]]
local root = arg[1] or "."
package.path = root .. "/defold/?.lua;" .. package.path
local World = require "mappy.world.mansion_world"
local layout = require "mappy.world.mansion_layout"
local difficulty = require "mappy.world.round_difficulty"
local ai = require "mappy.world.cat_ai"
local dt = require("mappy.core.constants").kSimStepSec
local files = arg[2] and { arg[2] } or { root .. "/tests/masters/cat-behaviors.lua", root .. "/tests/masters/mappy-behaviors.lua" }
local mode = arg[3]

-- Our places are one pixel right of the original's and 16 below: its screen has two rows of
-- characters above the house that ours does not count.
local kRight, kDown = 1, 16
-- Mappy's place is one pixel left of the original's.
local kMappyRight = -1
-- The original's door clock beats on the second step of a scene, its lead included, then every third.
local kDoorBeat = 1
local kOneStep = 2.5
-- Mappy is compared by the pixel he is drawn at. The two games round his fractions differently.
local kPixelEps = 0.1
-- The view follows whole pixels in the original, a step later.
local kViewSlack = 2.1
local kStill = { move_x = 0, action_door = false }

local kGroup = {
	idle = "stand", walk = "walk", hop_off_ledge = "hop", shaft_fall = "fall", trap_fall = "fall",
	trampoline_dip = "dip", trampoline_rise = "rise", ceiling_bounce = "rise", aimed_rise = "exit",
	bounce_to_floor = "exit", wall_rebound = "exit", door_knockback = "knocked", stunned = "knocked",
	fall_through = "fall", on_floor = "stand", hidden = "hidden",
	blinking = "knocked", trap_stunned = "trap", bell_stunned = "bell", swept_by_wave = "carried", chimney_wait = "parked",
}

local function shaft_at(house, x, y)
	for i, sh in ipairs(house.shafts) do
		if math.abs(x - 2 - sh.actor_center_wx) <= sh.tramp_w / 2 and y <= sh.bottom_floor_uy + 8
			and y >= sh.ceiling_bounce_uy - 8 then
			return i - 1
		end
	end
	error(("no shaft at %g,%g"):format(x, y))
end

local function add_cat(w, def)
	local dir = def["do"] == "left" and -1 or def["do"] == "right" and 1 or 0
	local x, y = def.x + kRight, def.y + kDown
	local index = w:spawn_live_cat(def.kind, def.kind == "goro" and "patrol" or "chaser", x, y, dir, def.climbs and -1 or 1)
	local cat = w:cats()[index + 1]
	if def.heads then cat.patrol_hdir_ = def.heads == "right" and 1 or -1 end
	if def.faces then cat.facing_right_ = def.faces == "right" end
	if def.mind == false or (def.kind == "goro" and def["do"] == "stand") then
		-- Goro has no plan to stand on open floor: he holds still here, as the original's does.
		function cat.update_goro_ai() end
		function cat.update_meowky_ai() end
	end
	if def.waits then ai.avoid_obstacle(cat, y, 1) end
	if def["do"] == "knock-left" or def["do"] == "knock-right" then
		-- As in the original's scenes, Goro was walking towards the door that knocks him.
		if not def.heads then cat.patrol_hdir_ = def["do"] == "knock-left" and 1 or -1 end
		cat:hit_by_door(def["do"] == "knock-right" and 1 or -1, true)
		cat.state_sec_ = -dt
	elseif def["do"] == "fall" then
		cat:begin_shaft_fall(x, y)
		cat.shaft_idx_ = shaft_at(w:layout(), x, y)
	elseif def["do"] == "rise" then
		cat.shaft_idx_ = shaft_at(w:layout(), x, y)
		cat.state_, cat.move_dir_ = "trampoline_rise", 0
	end
	return cat
end

local function place_mappy(w, def)
	local m = w:mappy()
	local right = def["do"] == "right"
	if def.faces then right = def.faces == "right" end
	local x, y = def.x + kMappyRight, def.y + kDown
	m:spawn(x, y, right)
	if def["do"] == "fall" then
		m.state_, m.fall_start_uy_, m.shaft_idx_ = "shaft_fall", y, shaft_at(w:layout(), def.x + kRight, y)
	elseif def["do"] == "rise" then
		m.shaft_idx_ = shaft_at(w:layout(), def.x + kRight, y)
		m:begin_rise(w:layout())
	elseif def["do"] == "knock-left" or def["do"] == "knock-right" then
		m.knock_dir_ = def["do"] == "knock-right" and 1 or -1
		m:begin_door_knock()
		m.state_sec_ = -dt
	end
end

local function door_at(w, x, y)
	for i, d in ipairs(w:doors()) do
		if d:hinge_wx() == x and d:floor_uy() == y + kDown then return d, i - 1 end
	end
	error(("no door at %g,%g"):format(x, y))
end

local act, press = {}, {}
function act.open(w, e) door_at(w, e[2], e[3]):open() end
-- Mappy's button, on a door the scene names. It takes effect after the cats have moved, so it is
-- pressed one step after the original's request, which its cats see in the same frame.
function act.press() end
function press.press(w, e)
	local _, i = door_at(w, e[2], e[3])
	function w.door_for_press() return i end
	return { move_x = 0, action_door = true }
end
function act.tear(w, e)
	local tr = w:trampolines()[shaft_at(w:layout(), e[2] + kRight, e[3] + kDown) + 1]
	tr.bounce_count_, tr.torn_ = 4, true
end
function act.wear(w, e)
	w:trampolines()[shaft_at(w:layout(), e[2] + kRight, e[3] + kDown) + 1].bounce_count_ = e[4]
end
function act.bell(w, e)
	for _, b in ipairs(w:bells()) do
		if b:wx() == e[2] + kRight then b.state_, b.uy_ = "falling", e[3] + kDown - 4 end
	end
end
-- The original's trap task draws the hole after its cats have moved.
function act.hole() end
function press.hole(w, e)
	for _, t in ipairs(w:trap_floors()) do
		if t:column() == e[2] / 8 and t:floor_uy() == e[3] + kDown then t:open() end
	end
end
-- Our cats run one step ahead of Mappy, whose picture is that much later in the original.
function act.throw_mappy() end
function press.throw_mappy(w, e)
	local m = w:mappy()
	m.knock_dir_ = e[2]
	m:begin_door_knock()
	m.state_sec_ = -dt
end
-- The round is over with a wave in view: only the wave and the cats it carries still move.
function act.clear(w)
	w.cats_parked_check_ = true
	function w.step(self, dt_sec) self:step_microwave_only(dt_sec) end
end
function act.aim(w, e) w:cats()[1]:begin_aimed_rise(e[2]) end
function act.aim_floor(w, e) w:cats()[1].target_floor_uy_ = e[2] + kDown end

local function play(scene, step_done)
	local w = World.new()
	w:load(layout.make_round_layout(scene.round))
	w:apply_difficulty(difficulty.make_round_difficulty(scene.round))
	w:hud().score_enabled = true
	w:set_catch_grace(true)
	local plays = scene.mappy and scene.mappy.x and scene.mappy
	local mappy = not plays and scene.mappy or { 384, 224 }
	w:mappy():spawn(mappy[1] - 1, mappy[2] + kDown, false)
	w:camera():follow(w:mappy():wx())
	w:door_timer():set_running(true)
	w:advance_timers(kDoorBeat * dt)
	local actors, events, presses = {}, scene.events or {}, {}
	local stick = plays and plays.stick or {}
	for _, k in ipairs(plays and plays.press or {}) do presses[k] = true end
	local move_x = 0
	-- Our cats and doors run one step ahead of Mappy, so his scenes start one step before him.
	local before_him = plays and 0 or 1
	for k = before_him - (scene.lead or 0), scene.steps do
		if k == before_him then
			for i, def in ipairs(scene.cats or {}) do actors[i] = add_cat(w, def) end
		end
		if k == 1 then
			if plays then
				local cats = actors
				actors = { w:mappy(), w:camera(), unpack(cats) }
				place_mappy(w, plays)
				w:camera():forget_target()
				w:camera():follow(w:mappy():wx())
			end
		end
		if stick[k] then move_x = stick[k] == "left" and -1 or stick[k] == "right" and 1 or 0 end
		local input = plays and k >= 1 and { move_x = move_x, action_door = presses[k] or false } or kStill
		for _, e in ipairs(events[k] or {}) do act[e[1]](w, e) end
		for _, e in ipairs(events[k - 1] or {}) do input = press[e[1]] and press[e[1]](w, e) or input end
		w:advance_timers(dt)
		w:step(dt, input)
		if k >= 1 then step_done(k, actors, w) end
	end
end

local function unpack_track(text)
	local out, x, y, state = {}, nil, nil, nil
	for word in text:gmatch("%S+") do
		local s, a, b = word:match("^(%w+)@(-?[%d.]+),(-?[%d.]+)$")
		if s then
			state, x, y = s, tonumber(a), tonumber(b)
			out[#out + 1] = { x, y, state }
		else
			local dx, dy, n = word:match("^(-?[%d.e-]+),(-?[%d.e-]+)x?(%d*)$")
			for _ = 1, tonumber(n) or 1 do
				x, y = x + tonumber(dx), y + tonumber(dy)
				out[#out + 1] = { x, y, state }
			end
		end
	end
	return out
end

-- Points and score signs, in the order they came. The games may be this many steps apart.
local kSignSteps = 2

local function note_points_and_signs(w, k, scores, signs, shown, before)
	local got = w:hud().score_1up - before
	if got ~= (#scores > 0 and scores[#scores][2] or 0) then scores[#scores + 1] = { k, got } end
	for _, sign in ipairs(w.stun_signs_) do
		if not shown[sign] and sign.age_steps > 0 then
			shown[sign] = { k, k, sign.wx - kRight, sign.uy - kDown }
			signs[#signs + 1] = shown[sign]
		elseif shown[sign] then
			shown[sign][2] = k
		end
	end
end

local function list_difference(what, want, got, steps)
	for i = 1, math.max(#want, #got) do
		local a, b = want[i], got[i]
		local same = a and b
		for j = 1, same and #a or 0 do
			-- The columns before the values are step numbers. A sign cut off by the end of the scene has no end.
			local slack = j <= steps and kSignSteps or 0
			same = same and math.abs(a[j] - b[j]) <= slack
		end
		if not same then
			return ("%s %d: original %s  ours %s"):format(what, i, a and table.concat(a, ",") or "none",
				b and table.concat(b, ",") or "none")
		end
	end
end

-- What happens in the house, as the tool logs the original's: doors, wear, holes and Mappy's end.
local function house_state(w)
	local now = {}
	for i, d in ipairs(w:doors()) do
		now[i] = { ("door %d,%d "):format(d:hinge_wx(), d:floor_uy() - kDown),
			d:is_closed() and "shut" or d:is_open() and "open" or "moves" }
	end
	for i, tr in ipairs(w:trampolines()) do
		local sh = w:layout().shafts[i]
		now[#now + 1] = { ("wear %d,%d "):format(sh.actor_center_wx + kRight, sh.bottom_floor_uy - kDown), tr:bounce_count() }
	end
	for _, t in ipairs(w:trap_floors()) do
		now[#now + 1] = { ("hole %d,%d"):format(t:column() * 8, t:floor_uy() - kDown), t:state() == "armed" and "none" or "" }
	end
	now[#now + 1] = { "caught", w:is_mappy_caught() and "" or "none" }
	return now
end

local function note_house(log, k, before, now)
	for i, thing in ipairs(now) do
		if before[i][2] ~= thing[2] then log[#log + 1] = { k, thing[1] .. thing[2] } end
	end
end

-- The same thing twice keeps its order; things of one step may come in any order.
local function sorted_log(log)
	local out = {}
	for i, e in ipairs(log) do out[i] = { e[1], e[2] } end
	table.sort(out, function(a, b) return a[2] < b[2] or a[2] == b[2] and a[1] < b[1] end)
	return out
end

local function log_difference(want, got)
	want, got = sorted_log(want), sorted_log(got)
	for i = 1, math.max(#want, #got) do
		local a, b = want[i], got[i]
		if not (a and b and a[2] == b[2] and math.abs(a[1] - b[1]) <= kSignSteps) then
			return ("house: original %s  ours %s"):format(a and "step " .. a[1] .. " " .. a[2] or "nothing",
				b and "step " .. b[1] .. " " .. b[2] or "nothing")
		end
	end
end

local function pixels_apart(a, b)
	local apart = math.abs(math.floor(a) - math.floor(b))
	return math.abs(a - b) <= kPixelEps and 0 or apart
end

-- Where the original has Mappy one step before or after.
local function one_step_apart(track, k, x, y, state)
	for _, near in ipairs({ track[k - 1] or false, track[k + 1] or false }) do
		if near and near[3] == state and pixels_apart(x, near[1]) == 0 and pixels_apart(y, near[2]) == 0 then return true end
	end
	return false
end

local function actor_place(w, actor)
	if actor == w:camera() then return actor:scroll_px() - 1, 0, "view" end
	if actor ~= w:mappy() then
		local state = kGroup[actor:state()] or actor:state()
		-- The original parks the cats of a finished round in a state of their own.
		if w.cats_parked_check_ and state ~= "carried" and state ~= "parked" then state = "hop" end
		return actor:wx() - kRight, actor:uy() - kDown, state
	end
	local state = kGroup[actor:state()] or actor:state()
	-- The original calls the two steps in which the trampoline tears a dip.
	if actor:state() == "fall_through" and actor.state_sec_ < (actor.fall_contact_step_ + 1.5) * dt then state = "dip" end
	if state == "stand" and actor.moving_visual_ then state = "walk" end
	-- The original calls it leaving from the moment he steers.
	if actor:state() == "trampoline_rise" and actor:rise_aim_dir() ~= 0 then state = "exit" end
	return actor:wx() - kMappyRight, actor:uy() - kDown, state
end

local function check(scene)
	local tracks, late, off, first = {}, {}, {}, nil
	for i, text in ipairs(scene.tracks) do tracks[i] = unpack_track(text) end
	local scores, signs, shown = {}, {}, {}
	local log, house = {}, nil
	local ok, err = pcall(play, scene, function(k, actors, w)
		-- A lost Mappy ends the scene. The log says when that was.
		if scene.log and k > #tracks[1] + 1 + kSignSteps then return end
		note_points_and_signs(w, k, scores, signs, shown, 0)
		if scene.log then
			local now = house_state(w)
			note_house(log, k, house or now, now)
			house = now
		end
		for i, actor in ipairs(actors) do
			local cat = actor ~= w:mappy() and actor ~= w:camera()
			local want = tracks[i][scene.log and cat and k + 1 or k]
			if want then
				local x, y, state = actor_place(w, actor)
				-- The two games run a frame's tasks in another order, so a change may show one step early
				-- or late: the name of the state, or a single step of the walk or fall it ends.
				late[i] = state ~= want[3] and (late[i] or 0) + 1 or 0
				local dx, dy = math.abs(x - want[1]), math.abs(y - want[2])
				local slack = actor == w:camera() and kViewSlack or 0.02
				if actor == w:mappy() then dx, dy = pixels_apart(x, want[1]), pixels_apart(y, want[2]) end
				off[i] = (dx > slack or dy > slack) and (off[i] or 0) + 1 or 0
				local same = late[i] < 2 and off[i] < 2 and dx < kOneStep and dy < kOneStep
					or actor == w:mappy() and one_step_apart(tracks[i], k, x, y, state)
				local line = ("%s step %d %s: original %s %.3f,%.3f  ours %s %.3f,%.3f %s"):format(scene.name, k,
					actor == w:mappy() and "mappy" or actor == w:camera() and "view" or "cat " .. (scene.log and i - 2 or i),
					want[3], want[1], want[2], actor.state and actor:state() or state, x, y, same and "" or "<--")
				if mode == "print" then print(line) end
				if not same and not first then first = line end
			end
		end
	end)
	if not ok then first = scene.name .. ": " .. tostring(err) end
	if not first then
		local other = list_difference("points", scene.scores, scores, 1) or list_difference("sign", scene.signs, signs, 2)
			or scene.log and log_difference(scene.log, log)
		first = other and scene.name .. " " .. other
	end
	return first
end

local scenes, bad, known = {}, 0, 0
for _, file in ipairs(files) do
	for _, scene in ipairs(dofile(file)) do scenes[#scenes + 1] = scene end
end
for _, scene in ipairs(scenes) do
	local difference = check(scene)
	if mode then
		print(difference or scene.name .. ": same")
	elseif scene.known_difference then
		known = known + 1
		-- A known difference is a bug still open. Drop the field once our game agrees.
		if not difference then
			bad = bad + 1
			print(scene.name .. ": agrees now, so remove known_difference")
		end
	elseif difference then
		bad = bad + 1
		print(difference)
	end
end
if not mode then
	assert(bad == 0, bad .. " scenes differ from the original")
	print(("ok %d scenes (%d known differences)"):format(#scenes, known))
end
