-- Lucky clover: a cat and Mappy have come out of the same shaft onto the same floor, and he
-- cannot win the chase on foot. The cat turns round, stands thinking, and hops back into the
-- shaft (docs/skills-plan.md, D114 in defold/divergences.yaml).
local draw_commands = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local rules = require "mappy.world.cat_rules"
local ways = require "mappy.world.ways_out"
local motion = require "mappy.world.enemy_motion"
local kSimStepSec, kRefW = constants.kSimStepSec, constants.kRefW
local kCatLayoutOffsetX = rules.kCatLayoutOffsetX
local abs, floor, max = math.abs, math.floor, math.max
local M = {}

M.kTogetherSec = 0.5 -- Between the two landings.
M.kShowSec = 1.5
-- From the turn until the cat can be back on this floor.
local kAwaySec = 2.0
local kMinThinkSec = 0.3
-- The dip in the trampoline, and the steps between one part of the way and the next.
local kDipSec = 13.0 * kSimStepSec
local kGoroItemPx = 16.5 -- This near to an item he forgets the chase.
local kLongestRunSteps = 600

-- The place somebody has just come out to, or nil. Two shafts in one column count as one.
local function landing(world, actor)
	local sec = actor.landed_sec_
	if not sec or sec > M.kTogetherSec + 1e-6 then return end
	local shaft = world.layout_.shafts[actor.shaft_idx_ + 1]
	return shaft and { sec = sec, wx = shaft.actor_center_wx, dir = actor.arc_dir_, uy = actor:uy() }
end

local function same_place(a, b)
	return a.dir == b.dir and abs(a.wx - b.wx) <= 3.0 and abs(a.uy - b.uy) <= 2.0
end

local function can_turn(cat)
	return cat:is_live_ai() and cat:is_hunting()
end

-- How the two go on if Mappy simply runs the way he faces, with every door opened in time.
function M.is_caught_on_foot(world, cat)
	local mappy = world.mappy_
	local dir = mappy:facing_right() and 1 or -1
	local mx, mv = mappy:wx(), mappy.walk_speed_px_per_sec_ * kSimStepSec
	-- It touched him in the step he landed. That counts if he is still there a step later.
	if world.mappy_caught_ and world.caught_by_cat_ and world.catch_recheck_
		and abs(cat:wx() - kCatLayoutOffsetX - world.catch_cat_wx_) <= 4.0
		and abs(world.catch_cat_wx_ - floor(mx + dir * mv + 1e-6)) <= 4.0 then
		return true
	end
	local cat_dir = cat:move_dir()
	if cat:state() == "idle" and not cat:is_goro() and cat.ai_role_ == "chaser" then
		-- It chooses its way once he has moved.
		cat_dir = floor(cat:wx() + 1e-6) - kCatLayoutOffsetX > floor(mx + dir * mv + 1e-6) and -1 or 1
	end
	local cx, cv = cat:wx(), cat_dir * cat.walk_speed_px_per_sec_ * kSimStepSec
	local cat_way = ways.shaft_distance(world, cat_dir, cx - kCatLayoutOffsetX)
	local way = ways.shaft_distance(world, dir)
	local wall
	if not way then
		for _, f in ipairs(world.layout_.floors) do
			if abs(f.uy - mappy:uy()) <= 2.0 and mx >= f.x_min - 1.0 and mx <= f.x_max + 1.0 then
				wall = dir > 0 and f.x_max or f.x_min
			end
		end
	end
	local starts_still = cat:state() == "idle"
	local taken = {}
	local function at(step) return mx + dir * mv * step end
	for step = 1, kLongestRunSteps do
		local x = at(step)
		if wall and (x - wall) * dir >= 0.0 then return true end
		-- The cat looks before it moves: first for an item, then for him.
		if cat:is_goro() then
			local from = floor(at(step - 1) + 1e-6)
			for i, item in ipairs(world.items_:items()) do
				local def = item.def
				if not item.collected and not taken[i] and abs(def.uy - cat:uy()) <= 2.0 then
					taken[i] = from >= def.wx - def.pickup_left_ext and from <= def.wx + def.pickup_right_ext
					if not taken[i] and abs(floor(cx + 1e-6) - def.wx) <= kGoroItemPx then return false end
				end
			end
		end
		-- A catch counts only if he is still there a step later.
		-- To the left a whole pixel over the edge is enough.
		if way and step * mv + (dir < 0 and 1.0 - 1e-6 or 0.0) >= way then return false end
		local cat_wx = floor(cx + 1e-6) - kCatLayoutOffsetX
		if (step > 1 or not starts_still) and abs(cat_wx - floor(at(step + 1) + 1e-6)) <= 4.0 then return true end
		cx = cx + cv
		if cat_way and abs(cx - cat:wx()) >= cat_way then return false end
	end
	return false
end

-- How long a cat that hops in now needs at least until it is back on this floor.
function M.return_sec(world, cat)
	local uy, net = cat:uy(), nil
	local own = world.layout_.shafts[cat.shaft_idx_ + 1].actor_center_wx
	for i, shaft in ipairs(world.layout_.shafts) do
		if abs(shaft.actor_center_wx - own) <= 3.0 and not world.trampolines_[i]:is_broken()
			and shaft.bottom_floor_uy >= uy - 2.0 and (not net or shaft.bottom_floor_uy < net) then
			net = shaft.bottom_floor_uy
		end
	end
	if not net then return kAwaySec end
	return motion.kHopDurationSec + 2.0 * (net - uy) / cat.shaft_speed_px_per_sec_ + kDipSec + motion.kBounceDurationSec
end

local function turn(world, cat)
	cat:turn_back(max(kMinThinkSec, kAwaySec - M.return_sec(world, cat)))
end

-- After everybody has moved. A cat caught up in the same step has not hurt him yet.
function M.step(world, dt_sec)
	local clover, mappy = world.clover_, world.mappy_
	if clover then
		clover.sec = clover.sec + dt_sec
		clover.open_sec = clover.open_sec - dt_sec
		if clover.sec >= M.kShowSec then world.clover_ = nil end
	end

	local own = mappy:is_on_floor() and landing(world, mappy)
	local opens = false
	if own and world.skills_:is_ready("clover") then
		for _, cat in ipairs(world.cats_) do
			local other = can_turn(cat) and landing(world, cat)
			if other and same_place(own, other) and (own.sec <= 0.0 or other.sec <= 0.0)
				and M.is_caught_on_foot(world, cat) then
				opens = true
				break
			end
		end
	end
	if opens then
		world.skills_:use("clover")
		clover = { sec = 0.0, place = own, open_sec = M.kTogetherSec - own.sec }
		world.clover_ = clover
	end
	if not clover or clover.open_sec < -1e-6 then return end
	for _, cat in ipairs(world.cats_) do
		local other = can_turn(cat) and landing(world, cat)
		if other and same_place(clover.place, other) and (opens or other.sec <= 0.0) then turn(world, cat) end
	end
	if opens and world.mappy_caught_ and world.caught_by_cat_ then world:clear_catch() end
end

-- The leaf over his head. defold/main/renderer/effects.lua draws it, and the sparks of the cats.
function M.emit_draw(world, out, cam, held)
	local clover, mappy = world.clover_, world.mappy_
	if not clover or not mappy:is_visible() then return end
	local cmd = draw_commands.image_cmd(out)
	cmd.image = "fx/clover"
	cmd.rel_x = cam:player_to_screen_x(mappy:wx()) / kRefW
	cmd.rel_y = cam.to_rel_y(mappy:uy())
	cmd.motion_sec, cmd.motion_held = clover.sec, held
	cmd.walk_x = cam:player_to_screen_x(mappy:wx())
	if mappy:is_on_floor() and mappy:walk_dir() ~= 0 then cmd.walk_prev_x = mappy:previous_walk() end
	out.sprites[#out.sprites + 1] = cmd
end

return M
