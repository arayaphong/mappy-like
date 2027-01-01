-- Player state and animation clocks. Ground and shaft movement update
-- the same actor. Drawing only reads it.

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local draw = require "mappy.world.mappy_draw"
local ground = require "mappy.world.mappy_ground"
local shaft = require "mappy.world.mappy_shaft"
local rules = require "mappy.world.mappy_rules"
local TrampolineDipPath = require("mappy.world.trampoline").TrampolineDipPath

local kWalkSpeedPxPerSec = constants.kMappyWalkSpeedPxPerSec
local kShaftSpeedPxPerSec = 2.0 / constants.kSimStepSec

local MappyActor = {}
MappyActor.__index = MappyActor

-- Preserve the actor interface used by the world, demo and replay tools.
MappyActor.in_deep_dip_end = draw.in_deep_dip_end
MappyActor.fall_through_pose_steps = draw.fall_through_pose_steps
MappyActor.pose_index = draw.pose_index
MappyActor.motion = draw.motion
MappyActor.emit_draw = draw.emit_draw
MappyActor.walk_anim_step = ground.walk_anim_step
MappyActor.set_walk_anim = ground.set_walk_anim
MappyActor.finish_walk_step = ground.finish_walk_step
MappyActor.find_floor_segment_at = ground.find_floor_segment_at
MappyActor.can_be_knocked_by_press = ground.can_be_knocked_by_press
MappyActor.walker_press_push = ground.walker_press_push
MappyActor.knock_after_door_press = ground.knock_after_door_press
MappyActor.door_knock_dir = ground.door_knock_dir
MappyActor.begin_door_knock = ground.begin_door_knock
MappyActor.thrown_lead_wx = ground.thrown_lead_wx
MappyActor.settle_arc = shaft.settle_arc
MappyActor.settled_dx = shaft.settled_dx
MappyActor.start_hop_off_ledge = shaft.start_hop_off_ledge
MappyActor.start_bounce_to_floor = shaft.start_bounce_to_floor
MappyActor.start_wall_rebound = shaft.start_wall_rebound
MappyActor.fall_through_uy = shaft.fall_through_uy
MappyActor.begin_rise = shaft.begin_rise
MappyActor.land_in_dip = shaft.land_in_dip
MappyActor.begin_trap_fall = shaft.begin_trap_fall
MappyActor.rise_step = shaft.rise_step
MappyActor.rise_pose_count = shaft.rise_pose_count
MappyActor.shaft_lead_uy = shaft.shaft_lead_uy

function MappyActor.new()
	local m = setmetatable({
		-- Initial values for fields that reset() leaves alone.
		dip_shift_uy_ = 0.0,
		fall_out_uy_ = 256.0,
		fall_pose_count_ = 0,
		fall_pose_base_ = 0,
		knock_origin_wx_ = 0.0,
		knock_dir_ = 0,
		door_held_col_ = -1,
		step_from_wx_ = 0.0,
		door_held_next_wx_ = 0.0,
		ceiling_pose_count_ = 0,
		rise_aim_taken_now_ = false,
		dip_path_ = TrampolineDipPath.new(),
		rise_base_uy_ = 249.0,
		rise_facing_right_ = false,
		walk_dir_ = 0,
		trap_land_uy_ = 240.0,
		entry_trampolines_ = {},
		pending_rumble_ = {},
		rise_latch_sec_ = 0.0,
	}, MappyActor)
	m:reset()
	m.walk_speed_px_per_sec_ = 0.0
	m.shaft_speed_px_per_sec_ = 0.0
	return m
end

-- Predictions must not advance the live dip, trampolines or rumble queue.
function MappyActor:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	c.dip_path_ = self.dip_path_:copy()
	local et = {}
	for i, t in ipairs(self.entry_trampolines_) do
		et[i] = t:copy()
	end
	c.entry_trampolines_ = et
	local pr = {}
	for i, e in ipairs(self.pending_rumble_) do
		pr[i] = e
	end
	c.pending_rumble_ = pr
	return setmetatable(c, MappyActor)
end

function MappyActor:reset()
	self.state_ = "hidden"
	self.wx_ = 0.0
	self.uy_ = 240.0
	self.facing_right_ = true
	self.knock_hop_ = false
	self.floor_index_ = 0
	self:set_walk_anim(0, 0)
	self.state_sec_ = 0.0
	self.idle_sec_, self.float_sec_ = 0.0, 0.0
	self.moving_visual_ = false
	self.pose_override_ = -1
	self.shaft_idx_ = 0
	self.arc_origin_wx_ = 0.0
	self.arc_origin_uy_ = 176.0
	self.arc_dir_ = 1
	self:settle_arc(0.0, 0.0, 0.0)
	self.fall_start_uy_ = 178.0
	self.fall_contact_step_ = 0
	self.dip_from_floor0_ = false
	self.target_floor_idx_ = 0
	self.bounce_base_uy_ = 240.0
	self.rise_aim_dir_ = 0
	self.rise_stall_sec_ = 0.0
	self.rise_exit_ready_ = false
	self.rise_bounced_ = false
	self.landing_reset_done_ = false
	self.fell_through_ = false
	self.landed_on_trampoline_ = false
	self.land_points_next_step_ = false
	self.dip_landing_pending_ = false
	self.entry_ledge_enabled_ = false
	self.entry_jump_ = false
	self.run_speed_px_per_sec_ = nil
	self.landed_sec_ = nil -- Since he came out of a shaft.
	self.pending_rumble_ = {}
	self.ceiling_base_uy_ = 64.0
	self.walk_speed_px_per_sec_ = kWalkSpeedPxPerSec
	self.shaft_speed_px_per_sec_ = kShaftSpeedPxPerSec
end

function MappyActor:set_speeds(walk, shaft)
	self.walk_speed_px_per_sec_ = walk
	self.shaft_speed_px_per_sec_ = shaft
end

function MappyActor:land_from_throw()
	if self.state_ == "door_knockback" then ground.stand_after_knock(self) end
end

-- For a run on adrenaline, nil to walk again.
function MappyActor:set_run_speed(px_per_sec) self.run_speed_px_per_sec_ = px_per_sec end
function MappyActor:walk_sec() return self.walk_sec_ end
-- Where his last step started on the picture and in the clip, for drawing between steps.
function MappyActor:previous_walk() return self.previous_walk_x_, self.previous_walk_sec_ end

function MappyActor:spawn(wx, uy, facing_right, floor_index)
	local saved_walk = (self.walk_speed_px_per_sec_ > 0.0) and self.walk_speed_px_per_sec_ or kWalkSpeedPxPerSec
	local saved_shaft = (self.shaft_speed_px_per_sec_ > 0.0) and self.shaft_speed_px_per_sec_ or kShaftSpeedPxPerSec
	self:reset()
	self.walk_speed_px_per_sec_ = saved_walk
	self.shaft_speed_px_per_sec_ = saved_shaft
	self.state_ = "on_floor"
	self.wx_ = wx
	self.uy_ = uy
	self.facing_right_ = facing_right
	self.floor_index_ = floor_index
end

function MappyActor:set_pose_override(sp) self.pose_override_ = sp end
function MappyActor:clear_pose_override() self.pose_override_ = -1 end

function MappyActor:set_moving_visual(moving) self.moving_visual_ = moving end
function MappyActor:nudge_x(dx) self.wx_ = self.wx_ + dx end
function MappyActor:set_position(wx, uy)
	self.wx_ = wx
	self.uy_ = uy
end
function MappyActor:set_facing_right(right) self.facing_right_ = right end
function MappyActor:set_entry_ledge_enabled(enabled) self.entry_ledge_enabled_ = enabled end
function MappyActor:state() return self.state_ end
function MappyActor:state_name() return self.state_ end
function MappyActor:took_rise_aim_now() return self.rise_aim_taken_now_ end
function MappyActor:rise_aim_dir() return self.rise_aim_dir_ end
function MappyActor:is_visible() return self.state_ ~= "hidden" end
function MappyActor:is_on_floor() return self.state_ == "on_floor" end
-- Also while a door throws him along it.
function MappyActor:is_still_on_floor() return self:is_on_floor() or self.state_ == "door_knockback" end
function MappyActor:in_shaft_for_cats()
	return self.state_ ~= "on_floor" and not (self.state_ == "wall_rebound" and self.arc_dir_ > 0)
end
function MappyActor:fell_through() return self.fell_through_ end
function MappyActor:landed_on_trampoline() return self.landed_on_trampoline_ end
function MappyActor:walk_dir() return self.walk_dir_ end
function MappyActor:wx() return self.wx_ end
function MappyActor:uy() return self.uy_ end
function MappyActor:facing_right() return self.facing_right_ end
function MappyActor:thrown_dir() return self.state_ == "door_knockback" and self.knock_dir_ or 0 end
function MappyActor:shaft_idx() return self.shaft_idx_ end

function MappyActor:update(dt_sec, input, layout, doors, mansion_trampolines, sfx_out)
	self.walk_dir_ = 0
	self.door_held_col_ = -1
	if self.landed_sec_ then self.landed_sec_ = self.landed_sec_ + dt_sec end
	self.landed_on_trampoline_ = self.land_points_next_step_
	self.land_points_next_step_ = false
	if self.state_ == "hidden" or dt_sec <= 0.0 then
		return
	end

	self.rise_aim_taken_now_ = false
	local state = self.state_

	-- The float loop continues across dips, rises and ceiling bounces. Only
	-- advance these visual clocks when the world actually steps the actor.
	self.float_sec_ = rules.is_floating(state) and self.float_sec_ + dt_sec or 0.0
	self.idle_sec_ = state == "on_floor" and not self.moving_visual_ and input.move_x == 0
		and self.idle_sec_ + dt_sec or 0.0

	if state == "on_floor" then
		ground.step_walk(self, dt_sec, input.move_x, layout, doors, mansion_trampolines)
	elseif state == "door_knockback" then
		if ground.step_knockback(self, dt_sec, layout) then
			self:update(dt_sec, input, layout, doors, mansion_trampolines, sfx_out)
		end
	else
		shaft.step(self, dt_sec, input, layout, doors, mansion_trampolines)
	end
end

function MappyActor:queue_rumble(event)
	self.pending_rumble_[#self.pending_rumble_ + 1] = event
end

function MappyActor:drain_rumble(out)
	event_queue.drain(self.pending_rumble_, out)
end

return MappyActor
