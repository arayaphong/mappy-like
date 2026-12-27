-- D065: repeated, held and skipped draws all read the same player state.
package.path = (arg[1] or ".") .. "/defold/?.lua;" .. package.path
local Player = require "mappy.world.mappy_actor"
local Camera = require "mappy.world.camera"
local dc = require "mappy.core.draw_commands"
local constants = require "mappy.core.constants"
local layout = require("mappy.world.mansion_layout").make_round_layout(1)
local dt = constants.kSimStepSec
local player, camera = Player.new(), Camera.new()
camera:lock_unclamped(0)

local function read_only(object)
	return setmetatable({}, {
		__index = object,
		__newindex = function(_, key) error("drawing changed " .. key) end,
	})
end

local actor, cam = read_only(player), read_only(camera)
local reused = dc.reusable_draw_list()
local function picture(caught_sec)
	local snapshot = dc.frame_draw_list()
	actor:emit_draw(snapshot, cam, false, caught_sec)
	local cmd = snapshot.sprites[1]
	assert(#snapshot.sprites == 1 and cmd.frame_index == actor:pose_index())
	dc.clear(reused)
	actor:emit_draw(reused, cam, true, caught_sec)
	local held = reused.sprites[1]
	assert(held.motion_held and held.mappy_act == cmd.mappy_act and held.motion_sec == cmd.motion_sec)
	dc.clear(reused)
	actor:emit_draw(reused, cam, false, caught_sec)
	local again = reused.sprites[1]
	for k, v in pairs(cmd) do assert(again[k] == v, k) end
	for k, v in pairs(again) do assert(cmd[k] == v, k) end
	return cmd
end

local function expect_hidden()
	dc.clear(reused)
	actor:emit_draw(reused, cam)
	assert(#reused.sprites == 0)
end

-- A hidden actor emits nothing. Keep partial sprites at either screen edge.
expect_hidden()
player:spawn(-16, 208, false, 0)
expect_hidden()
player:set_position(-15, 208)
assert(picture().rel_x < 0)
player:set_position(constants.kRefW - 0.25, 208)
assert(picture().rel_x < 1)
player:set_position(constants.kRefW, 208)
expect_hidden()

-- The entry ledge offsets both ends of a step, even at fractional coordinates.
player:spawn(55.25, 208, true, player:find_floor_segment_at(layout, 55.25, 208))
player:set_entry_ledge_enabled(true)
player:set_walk_anim(1, 0)
player:update(dt, { move_x = 1 }, layout, {}, {}, {})
player:finish_walk_step(camera)
local walk = picture()
assert(walk.mappy_act == 2 and walk.walk_prev_x == 57.25 and walk.walk_x == 58.25)
assert(walk.walk_prev_sec == 0 and math.abs(walk.motion_sec - dt) < 1e-9)
assert(math.abs(walk.rel_x * constants.kRefW - 58) < 1e-9)
local caught = picture(0)
assert(caught.mappy_act == 6 and caught.motion_held and not caught.walk_x)
assert(picture().walk_x == walk.walk_x)

-- Facing changes only once a full fall step has elapsed.
player:set_entry_ledge_enabled(false)
player:begin_trap_fall(240)
player:update(dt / 2, {}, layout, {}, {}, {})
assert(picture().flip_h)
player:update(dt / 2, {}, layout, {}, {}, {})
local fall = picture()
assert(not fall.flip_h and fall.frame_index == 5 and fall.mappy_act == 3)

-- The last pose holds for the two steps leading into the bottom of a torn shaft.
player.state_ = "fall_through"
player.fall_start_uy_, player.fall_out_uy_ = 240, 256
for step = 4, 7 do
	player.state_sec_ = step * dt
	player.uy_ = player:fall_through_uy(step)
	assert(actor:fall_through_pose_steps() == (step == 4 and 3 or 4))
	assert(picture().frame_index == (step == 4 and 5 or 4))
end

-- On a deep bounce the last dip wins over the exit pose for exactly one step.
player.state_, player.state_sec_ = "trampoline_rise", 0
player.dip_from_floor0_, player.rise_aim_dir_ = true, 1
assert(picture().frame_index == 4)
player.state_sec_ = dt
local aim = picture()
assert(aim.frame_index == 7 and aim.mappy_act == 4 and aim.motion_sec == 0 and aim.motion_held)

-- Skipping the entire rise must still carry the correct pose into the ceiling bounce.
local function rise_to_ceiling(sample)
	local shaft = layout.shafts[1]
	player:spawn(shaft.actor_center_wx, shaft.bottom_floor_uy, false, 0)
	player.shaft_idx_ = shaft.id
	player:begin_rise(layout)
	player.fall_pose_count_ = 3
	for _ = 1, 150 do
		player:update(dt, { move_x = 0 }, layout, {}, {}, {})
		if player:state() == "ceiling_bounce" then break end
		if sample then picture() end
	end
	assert(player:state() == "ceiling_bounce")
	return picture()
end
local sampled, skipped = rise_to_ceiling(true), rise_to_ceiling(false)
assert(sampled.mappy_act == 3 and skipped.mappy_act == 3)
assert(skipped.frame_index == sampled.frame_index and skipped.motion_sec == sampled.motion_sec)
print("ok: D065 player drawing is read-only across stride, capture, falls, exit aim and skipped rise")
