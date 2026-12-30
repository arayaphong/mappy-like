-- D074: use the public player methods so the same checks run on D073.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Player = require "mappy.world.mappy_actor"
local layout = require "mappy.world.mansion_layout"
local Door = require("mappy.world.door").Door
local Trampoline = require("mappy.world.trampoline").Trampoline
local rumble = require "mappy.core.rumble_events"
local dt = require("mappy.core.constants").kSimStepSec

local function player(x, dir)
	local p, house = Player.new(), layout.mansion_layout()
	p:spawn(x, 112, dir > 0, 0)
	house.floors = { layout.floor_segment(0, 112, 0, 448) }
	return p, house
end

local function step(p, house, dir, doors, elapsed)
	p:update(elapsed or dt, { move_x = dir }, house, doors or {}, {}, {})
end

-- Both orientations put the hinge at x=96.
local function door(right, height, power)
	return Door.new(right and 96 or 80, 104 + (height or 0), power or false, right)
end

local function closing(right, progress, power)
	local d = door(right, 0, power)
	assert(d:open())
	d.progress_ = 3
	d.fired_microwave_ = power or false
	assert(d:close())
	d.progress_ = progress
	return d
end

local function check_rumble(p, hit)
	local events = {}
	p:drain_rumble(events)
	assert(#events == (hit and 1 or 0))
	if hit then assert(events[1] == rumble.DoorHitMappy) end
	p:drain_rumble(events)
	assert(#events == (hit and 1 or 0))
end

local function held_step(dir)
	local edge = dir < 0 and 101 or 81
	for _, x in ipairs({ edge - 0.01, edge, edge + 0.25 }) do
		local p, house = player(x, dir)
		step(p, house, dir, { door(dir > 0) })
		assert(p:wx() == (x < edge and x + dir or x))
		assert(p:walk_dir() == dir and not p:can_be_knocked_by_press())
	end

	local cam = { player_to_screen_x = function(_, x) return x - 20 end }
	for _, release in ipairs({ true, false }) do
		local x = edge + 0.25
		local p, house = player(x, dir)
		p:set_walk_anim(1, 0)
		local d = door(release == (dir > 0))
		step(p, house, dir, { d })
		assert(p:wx() == x and d:open())
		p:knock_after_door_press({ d })
		assert(p:wx() == x) -- An unrelated opening does not release a step.
		local other = door(dir > 0, 6)
		assert(other:open())
		other:set_mappy_request()
		p:knock_after_door_press({ other })
		assert(p:wx() == x)
		d:set_mappy_request()
		p:knock_after_door_press({ d })
		p:finish_walk_step(cam)
		-- A door that opens towards him throws him instead.
		assert(p:is_on_floor() == release and p:thrown_dir() == (release and 0 or -dir))
		assert(p:wx() == (release and x + dir or x))
		assert(p.previous_walk_x_ == (release and x - 20 or nil))
		assert(math.abs(p.walk_sec_ - (release and dt or 0)) < 1e-9)
		check_rumble(p, not release)
	end
end

local function standing(dir)
	local right = dir < 0
	local p = player(right and 96 or 82, dir)
	local closed, preview = door(right), door(right)
	assert(preview:open())
	assert(p:door_knock_dir({ closed }, 0, 1, preview) == -dir)
	preview.progress_ = 2
	assert(p:door_knock_dir({ preview }, 0) == -dir)
	assert(p:door_knock_dir({ closing(right, 2), closed }, 0, 2, preview) == dir)
	assert(p:door_knock_dir({ closing(right, 3, true) }, 0) == 0)
	assert(p:door_knock_dir({ closing(right, 3) }, 0) == dir)
	-- The opening leaf of a Power Door leaves him alone.
	local power = door(right, 0, true)
	assert(power:open())
	power.progress_ = 2
	assert(p:door_knock_dir({ power }, 0) == 0)
	assert(closed:is_closed() and p:is_on_floor())
	check_rumble(p, false)
	p:knock_after_door_press({ preview })
	assert(p:thrown_dir() == -dir)
	check_rumble(p, true)
end

local function moving(dir)
	local x = dir < 0 and 100 or 80
	for _, height in ipairs({ -6, -5.99, 5.99, 6 }) do
		local p, house = player(x, -dir)
		local d = door(dir < 0, height)
		assert(d:open())
		step(p, house, dir, { d }) -- A turn counts at once.
		local hit = math.abs(height) < 6
		assert(p:thrown_dir() == (hit and -dir or 0))
		assert(p:wx() == (hit and x or x + dir))
		check_rumble(p, hit)
	end

	-- Shut, the door touches him at the hinge. The first beat brings the leaf one column out. From
	-- the second beat he walks under it.
	for swing = 0, 2 do
		for column = 0, 2 do
			local d = door(dir < 0)
			assert(d:open())
			d.progress_ = swing
			local m = player(x - dir * 8 * column, dir)
			local hit = swing < 2 and column <= swing
			assert(m:door_knock_dir({ d }, dir) == (hit and -dir or 0))
		end
	end

	-- The press comes before his step: a door that opens towards him throws him from where he was.
	local p, house = player(x, dir)
	local d = door(dir < 0)
	step(p, house, dir, { d })
	assert(d:open())
	d:set_mappy_request()
	assert(p:walker_press_push(d) == -dir)
	p:knock_after_door_press({ d })
	assert(p:thrown_dir() == -dir and p:wx() == x)
	check_rumble(p, true)

	-- Closing contact still sees the previous swing on the beat it closes.
	for _, opens in ipairs({ -1, 1 }) do
		local d = door(opens > 0)
		d.moved_by_beat_, d.closing_before_, d.progress_before_ = true, true, 1
		local hinge_x = dir < 0 and 95 or 80
		for offset = -1, 2 do
			local m = player(hinge_x + offset * opens * 8, dir)
			local touch = offset == 0 or offset == 1
			assert(m:door_knock_dir({ d }, dir) == (touch and -opens or 0))
		end
	end
end

local function ledges(dir)
	local edge = dir < 0 and 128 or 96
	local shaft = layout.shaft_def(0, 98, 261, 28, 112, true, 96, true, 128)
	local p, house = player(edge - dir + 0.25, dir)
	house.shafts = { shaft }
	step(p, house, dir)
	assert(p:state() == "hop_off_ledge" and p:wx() == edge + 0.25)
	assert(p.arc_origin_wx_ == p:wx() and p.arc_dir_ == dir and not p.knock_hop_)

	-- Middle sample on the lip, last sample beyond it, last sample on it.
	-- To the right the last sample cannot get a whole pixel past the edge, so the one before it
	-- lands on the edge instead. upper_lip() has the last one.
	for _, distance in ipairs({ 8, dir < 0 and 37.75 or 37, 38 }) do
		local x = edge - distance * dir
		p = player(x, dir)
		p.knock_dir_ = dir
		p:begin_door_knock()
		assert(p:thrown_lead_wx() == x + dir and p:wx() == x)
		local steps = distance == 8 and 2 or distance == 37 and 13 or 14
		for i = 1, steps do
			local lead = p:thrown_lead_wx()
			local from = p:wx()
			step(p, house, -dir, nil, dt / 2)
			assert(p:wx() == from)
			step(p, house, -dir, nil, dt / 2)
			assert(p:wx() == lead)
			if i == 8 then assert(p:wx() == x + 30 * dir) end
		end
		if distance == 38 then
			assert(p:thrown_dir() == dir and p:wx() == edge and p:thrown_lead_wx() == edge)
			step(p, house, -dir)
			assert(p:is_on_floor() and p:wx() == edge - dir and p:walk_dir() == -dir)
			assert(p.walk_from_wx_ == edge and p.walk_sec_ == 0)
		else
			assert(p:state() == "hop_off_ledge" and p.knock_hop_ and not p:facing_right())
			assert(p.arc_origin_wx_ == p:wx() and p.arc_dir_ == dir)
		end
		check_rumble(p, true)
	end
end

-- Thrown right beside a trampoline of this floor he stands on its lip, up to a few pixels over the
-- edge, and hops in when he walks on.
local function lip()
	for _, over in ipairs({ 0, 3 }) do
		local p, house = player(96 - 8 + over, 1)
		house.floors = { layout.floor_segment(0, 112, 0, 96) }
		house.shafts = { layout.shaft_def(0, 98, 261, 28, 112, true, 96, true, 128) }
		house.shafts[1].bottom_floor_uy = 112
		p.knock_dir_ = 1
		p:begin_door_knock()
		step(p, house, 0)
		step(p, house, 0)
		assert(p:state() == "on_floor" and p:wx() == 96 + over)
		step(p, house, 1)
		assert(p:state() == "hop_off_ledge" and p:wx() == 97 + over)
	end
end

-- A throw to the right that ends within the edge's own pixel leaves him standing on an upper floor
-- too, and he still hops in when he walks on.
local function upper_lip()
	local p, house = player(96 - 37.5, 1)
	house.shafts = { layout.shaft_def(0, 98, 261, 28, 112, true, 96, true, 128) }
	p.knock_dir_ = 1
	p:begin_door_knock()
	for _ = 1, 15 do step(p, house, 0) end
	assert(p:state() == "on_floor" and p:wx() == 96.5)
	step(p, house, 1)
	assert(p:state() == "hop_off_ledge" and p:wx() == 97.5)
end

local function floor_limit(dir)
	local edge = dir < 0 and 32 or 128
	local p, house = player(edge - dir * 0.25, dir)
	house.floors = { layout.floor_segment(0, 80, 0, 448), layout.floor_segment(1, 112, 32, 128) }
	step(p, house, dir)
	assert(p:is_on_floor() and p:wx() == edge and p.floor_index_ == 1)
	step(p, house, 0)
	assert(p:walk_dir() == 0 and p:can_be_knocked_by_press())
end

for _, dir in ipairs({ -1, 1 }) do
	floor_limit(dir)
	held_step(dir)
	standing(dir)
	moving(dir)
	ledges(dir)
end

lip()
upper_lip()

local p, house = player(442.25, -1)
p:set_position(442.25, 240)
p:set_entry_ledge_enabled(true)
house.shafts, house.entry_shaft = { layout.shaft_def(0, 413, 261, 28, 427) }, 0
local tr = Trampoline.new(413, 261, 28)
p:update(dt, { move_x = -1 }, house, {}, { tr }, {})
assert(p.entry_jump_ and p:state() == "hop_off_ledge" and p:shaft_idx() == 0)
assert(p:wx() == 442 and p.arc_origin_wx_ == 442 and p.settle_dx_ == 0)
assert(p.entry_trampolines_[1] and p.entry_trampolines_[1] ~= tr)
print("ok: D074 player steps, door prediction and release, knock timing, rumble, ledges and entry")
