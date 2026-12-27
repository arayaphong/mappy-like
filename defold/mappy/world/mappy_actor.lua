-- Player movement, collisions and animation clocks. The draw module
-- samples this state without advancing the player.

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local control_events = require "mappy.core.control_events"
local rumble = require "mappy.core.rumble_events"
local numeric = require "mappy.support.numeric"
local mansion_layout = require "mappy.world.mansion_layout"
local draw = require "mappy.world.mappy_draw"
local ground = require "mappy.world.mappy_ground"
local rules = require "mappy.world.mappy_rules"
local trampoline_mod = require "mappy.world.trampoline"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local clamp = numeric.clamp
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local effective_rise_shaft = mansion_layout.effective_rise_shaft
local TrampolineDipPath = trampoline_mod.TrampolineDipPath

local function pts(list)
	local out = {}
	for i, p in ipairs(list) do
		out[i] = { x = p[1], y = p[2] }
	end
	return out
end

local kHopArc = pts({
	{ 0.0, 0.0 }, { 1.0, 0.0 }, { 1.0, -1.0 }, { 1.0, -2.0 }, { 2.0, -3.0 },
	{ 2.0, -4.0 }, { 3.0, -5.0 }, { 4.0, -6.0 }, { 5.0, -6.0 }, { 6.0, -7.0 },
	{ 7.0, -7.0 }, { 8.0, -7.0 }, { 9.0, -7.0 }, { 10.0, -7.0 }, { 11.0, -6.0 },
	{ 12.0, -6.0 }, { 13.0, -5.0 }, { 14.0, -4.0 }, { 14.0, -3.0 }, { 15.0, -2.0 },
	{ 15.0, -1.0 },
})

local kBounceArc = pts({
	{ 1.0, -1.0 }, { 2.0, -2.0 }, { 3.0, -2.0 }, { 4.0, -3.0 }, { 5.0, -3.0 },
	{ 6.0, -4.0 }, { 7.0, -4.0 }, { 8.0, -4.0 }, { 9.0, -4.0 }, { 10.0, -4.0 },
	{ 11.0, -4.0 }, { 12.0, -3.0 }, { 13.0, -3.0 }, { 14.0, -3.0 }, { 15.0, -2.0 },
	{ 16.0, -1.0 }, { 16.0, 0.0 }, { 17.0, 1.0 }, { 17.0, 2.0 },
})

local kFallThroughFirstDy = 3.0
local kFallThroughSecondDy = 2.0
local kFallThroughOutUy = 256.0
local kGroundFloorUy = 240.0

local function fall_out_uy_for(layout, shaft_idx, trampolines)
	local origin = layout.shafts[shaft_idx + 1]
	local out_uy = origin.bottom_floor_uy >= kGroundFloorUy - 1.0 and kFallThroughOutUy or origin.bottom_floor_uy + 32.0
	local origin_contact_uy = origin.tramp_uy - 21.0
	local next_contact_uy = 0.0
	local nxt = nil
	local n = min(#layout.shafts, #trampolines)
	for i = 0, n - 1 do
		if i ~= shaft_idx then
			local sh = layout.shafts[i + 1]
			local contact_uy = sh.tramp_uy - 21.0
			if not (abs(origin.actor_center_wx - sh.actor_center_wx) > 3.0
					or contact_uy <= origin_contact_uy + 1e-6
					or (nxt ~= nil and contact_uy >= next_contact_uy - 1e-6)) then
				nxt = trampolines[i + 1]
				next_contact_uy = contact_uy
			end
		end
	end
	if nxt ~= nil and not nxt:is_broken() and next_contact_uy >= out_uy - 1e-6 then
		out_uy = kFallThroughOutUy
	end
	return out_uy
end

local kDeepContactDy = 2.0
local kShallowDipY = { 241.0, 243.0, 245.0, 247.0 }
local kDeepDipY = { 242.0, 245.0, 247.0, 249.0, 251.0, 251.0 }

local kCeilingBounceDy = { -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0 }

local kWallReboundArc = pts({
	{ 1.0, -1.0 }, { 2.0, -2.0 }, { 3.0, -2.0 }, { 4.0, -3.0 }, { 5.0, -3.0 },
	{ 5.0, -3.0 },
	{ 4.0, -2.0 }, { 3.0, -2.0 }, { 2.0, -1.0 }, { 1.0, 0.0 },
})

local kWalkSpeedPxPerSec = constants.kMappyWalkSpeedPxPerSec
local kShaftSpeedPxPerSec = 2.0 / kSimStepSec
local kHopDurationSec = #kHopArc * kSimStepSec
local kBounceDurationSec = #kBounceArc * kSimStepSec
local kBounceResetSec = #kBounceArc * kSimStepSec
local kCeilingBounceDurationSec = #kCeilingBounceDy * kSimStepSec
local kWallReboundDurationSec = #kWallReboundArc * kSimStepSec
local kRiseStallDurationSec = 2.5 * kSimStepSec

-- A curve starts at step zero, stored at index one.
local function sample_curve(p, elapsed_sec)
	local n = #p
	local step = elapsed_sec / kSimStepSec
	if step <= 0.0 then
		return p[1]
	end
	if step >= n - 1 then
		return p[n]
	end
	local i0 = min(n - 2, floor(step))
	local frac = step - i0
	local a, b = p[i0 + 1], p[i0 + 2]
	return { x = a.x + (b.x - a.x) * frac, y = a.y + (b.y - a.y) * frac }
end

local function sample_scalar(vals, elapsed_sec)
	local n = #vals
	local step = elapsed_sec / kSimStepSec
	if step <= 0.0 then
		return vals[1]
	end
	if step >= n - 1 then
		return vals[n]
	end
	local i0 = min(n - 2, floor(step))
	local frac = step - i0
	return vals[i0 + 1] + (vals[i0 + 2] - vals[i0 + 1]) * frac
end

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
MappyActor.knock_after_door_press = ground.knock_after_door_press
MappyActor.door_knock_dir = ground.door_knock_dir
MappyActor.begin_door_knock = ground.begin_door_knock
MappyActor.thrown_lead_wx = ground.thrown_lead_wx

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
	self.opening_knock_dir_ = 0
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
	self.pending_rumble_ = {}
	self.ceiling_base_uy_ = 64.0
	self.walk_speed_px_per_sec_ = kWalkSpeedPxPerSec
	self.shaft_speed_px_per_sec_ = kShaftSpeedPxPerSec
end

function MappyActor:set_speeds(walk, shaft)
	self.walk_speed_px_per_sec_ = walk
	self.shaft_speed_px_per_sec_ = shaft
end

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

local function lands_on_broken(tr)
	return tr:bounce_count() >= 3
end

function MappyActor:fall_through_uy(step)
	local k = step - self.fall_contact_step_
	if k < 0 then
		return self.fall_start_uy_ - kDeepContactDy
	end
	if k == 0 then
		return self.fall_start_uy_ + kFallThroughFirstDy
	end
	local second = self.fall_start_uy_ + kFallThroughFirstDy + kFallThroughSecondDy
	if k == 1 then
		return second
	end
	local even = 2.0 * floor(second / 2.0)
	local step_dy = self.shaft_speed_px_per_sec_ * kSimStepSec
	return min(self.fall_out_uy_, even + step_dy * (k - 1))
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

function MappyActor:begin_rise(layout)
	local sh = layout.shafts[self.shaft_idx_ + 1]
	self.state_ = "trampoline_rise"
	self.state_sec_ = 0.0
	self.rise_stall_sec_ = 0.0
	self.rise_aim_dir_ = 0
	self.rise_latch_sec_ = 0.0
	self.rise_exit_ready_ = false
	self.rise_bounced_ = false
	self.rise_base_uy_ = self.uy_
	self.rise_facing_right_ = sh.has_right_floors and not sh.has_left_floors
	if not self.dip_from_floor0_ then
		self.facing_right_ = self.rise_facing_right_
	end
end

local function push(list, v)
	list[#list + 1] = v
end

-- Mappy always falls and rises in the middle of a shaft: the arc he is on ends there, whatever
-- fraction of a pixel, door or knock it began with. dx: how far it would end from the middle.
function MappyActor:settle_arc(dx, from_sec, to_sec)
	self.settle_dx_, self.settle_from_sec_, self.settle_to_sec_ = dx, from_sec, to_sec
end

function MappyActor:settled_dx()
	if self.settle_dx_ == 0.0 then
		return 0.0
	end
	local part = (self.state_sec_ - self.settle_from_sec_) / (self.settle_to_sec_ - self.settle_from_sec_)
	return self.settle_dx_ * clamp(part, 0.0, 1.0)
end

function MappyActor:start_hop_off_ledge(sh)
	self.shaft_idx_ = sh.id
	self.state_ = "hop_off_ledge"
	self.state_sec_ = 0.0
	local end_wx = self.arc_origin_wx_ + self.arc_dir_ * kHopArc[#kHopArc].x
	self:settle_arc(sh.actor_center_wx - end_wx, 0.0, kHopDurationSec - kSimStepSec)
end

function MappyActor:start_bounce_to_floor(arc_origin_wx, arc_origin_uy)
	self.arc_origin_wx_ = arc_origin_wx
	self.arc_origin_uy_ = arc_origin_uy
	self.arc_dir_ = self.rise_aim_dir_
	self.facing_right_ = (self.arc_dir_ > 0)
	self.state_ = "bounce_to_floor"
	self.state_sec_ = 0.0
	self.landing_reset_done_ = false
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * kBounceArc[1].x
	self.uy_ = self.arc_origin_uy_ + kBounceArc[1].y
end

function MappyActor:start_wall_rebound(arc_origin_wx, arc_origin_uy)
	self.arc_origin_wx_ = arc_origin_wx
	self.arc_origin_uy_ = arc_origin_uy
	self.arc_dir_ = self.rise_aim_dir_
	self.state_ = "wall_rebound"
	self.state_sec_ = 0.0
	self:settle_arc(0.0, 0.0, 0.0)
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * kWallReboundArc[1].x
	self.uy_ = self.arc_origin_uy_ + kWallReboundArc[1].y
end

-- Lands on trampoline index i (0-based) from a fall: the dip starts this step.
function MappyActor:land_in_dip(layout, trampolines, i, next_uy)
	local tr = trampolines[i + 1]
	self.dip_from_floor0_ = false
	self.dip_landing_pending_ = false
	self.state_sec_ = 0.0
	self.uy_ = next_uy
	self.dip_path_:begin(tr, false)
	local st = self.dip_path_:step(tr, true, self.uy_)
	self.uy_ = st.uy
	if st.ended then
		self:begin_rise(layout)
	end
end

function MappyActor:update(dt_sec, input, layout, doors, mansion_trampolines, sfx_out)
	local trampolines = self.entry_jump_ and self.entry_trampolines_ or mansion_trampolines
	self.walk_dir_ = 0
	self.door_held_col_ = -1
	self.landed_on_trampoline_ = self.land_points_next_step_
	self.land_points_next_step_ = false
	if self.state_ == "hidden" or dt_sec <= 0.0 then
		return
	end

	self.rise_aim_taken_now_ = false
	local state = self.state_
	local shaft_speed = self.shaft_speed_px_per_sec_

	-- The float loop continues across dips, rises and ceiling bounces. Only
	-- advance these visual clocks when the world actually steps the actor.
	self.float_sec_ = rules.is_floating(state) and self.float_sec_ + dt_sec or 0.0
	self.idle_sec_ = state == "on_floor" and not self.moving_visual_ and input.move_x == 0
		and self.idle_sec_ + dt_sec or 0.0

	if state == "on_floor" then
		ground.step_walk(self, dt_sec, input.move_x, layout, doors, mansion_trampolines)
		return
	elseif state == "hop_off_ledge" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + kTimeEpsilon >= kHopDurationSec then
			local sh = layout.shafts[self.shaft_idx_ + 1]
			self.wx_ = sh.actor_center_wx
			self.state_sec_ = 0.0
			self.knock_hop_ = false
			self.dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy
			local from_own_floor = self.arc_origin_uy_ >= sh.bottom_floor_uy - 1.0
			if from_own_floor and lands_on_broken(trampolines[self.shaft_idx_ + 1]) then
				self.state_ = "fall_through"
				self.land_points_next_step_ = not self.entry_jump_
				if not self.entry_jump_ then
					push(self.pending_rumble_, rumble.TrampolineBreak)
				end
				self.fall_pose_count_ = 0
				self.fall_out_uy_ = fall_out_uy_for(layout, self.shaft_idx_, trampolines)
				self.fall_start_uy_ = kDeepDipY[1] + self.dip_shift_uy_ + kDeepContactDy
				self.fall_contact_step_ = 1
				self.uy_ = self:fall_through_uy(0)
			elseif from_own_floor then
				self.state_ = "trampoline_dip"
				self.land_points_next_step_ = not self.entry_jump_
				self.dip_from_floor0_ = true
				self.dip_landing_pending_ = true
				self.uy_ = sh.bottom_floor_uy + shaft_speed * kSimStepSec
			else
				self.state_ = "shaft_fall"
				self.dip_from_floor0_ = false
				self.fall_pose_base_ = 0
				self.fall_start_uy_ = self.arc_origin_uy_ + shaft_speed * kSimStepSec
				self.uy_ = self.fall_start_uy_
			end
		else
			local off = sample_curve(kHopArc, self.state_sec_)
			self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x + self:settled_dx()
			self.uy_ = self.arc_origin_uy_ + off.y
		end
		return
	elseif state == "shaft_fall" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local next_uy = self.fall_start_uy_ + shaft_speed * self.state_sec_
		local sh = layout.shafts[self.shaft_idx_ + 1]
		local contact_uy = sh.tramp_uy - 21.0
		self.dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy
		local tr = trampolines[self.shaft_idx_ + 1]
		if next_uy + 1e-6 >= contact_uy and lands_on_broken(tr) then
			self.fall_pose_count_ = self.fall_pose_base_ + rules.step_at(self.state_sec_ - dt_sec)
			self.state_ = "fall_through"
			self.landed_on_trampoline_ = not self.entry_jump_
			if not self.entry_jump_ then
				push(self.pending_rumble_, rumble.TrampolineBreak)
			end
			self.fall_out_uy_ = fall_out_uy_for(layout, self.shaft_idx_, trampolines)
			self.state_sec_ = 0.0
			self.fall_start_uy_ = max(contact_uy, floor(next_uy + 1e-6))
			self.fall_contact_step_ = 0
			self.uy_ = self:fall_through_uy(0)
		elseif next_uy + 1e-6 >= contact_uy then
			self.fall_pose_count_ = self.fall_pose_base_ + rules.step_at(self.state_sec_ - dt_sec)
			self.state_ = "trampoline_dip"
			self.landed_on_trampoline_ = not self.entry_jump_
			if not self.entry_jump_ then
				push(self.pending_rumble_, rumble.trampoline_rumble_for_bounce_count(tr:bounce_count()))
			end
			self:land_in_dip(layout, trampolines, self.shaft_idx_, next_uy)
		else
			self.uy_ = next_uy
		end
		return
	elseif state == "trampoline_dip" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local tr = trampolines[self.shaft_idx_ + 1]
		if self.dip_landing_pending_ then
			self.dip_landing_pending_ = false
			if not self.entry_jump_ then
				push(self.pending_rumble_, rumble.trampoline_rumble_for_bounce_count(tr:bounce_count()))
			end
			self.uy_ = self.uy_ + shaft_speed * kSimStepSec
			self.dip_path_:begin(tr, false)
		end
		local st = self.dip_path_:step(tr, true, self.uy_)
		self.uy_ = st.uy
		if st.ended then
			self:begin_rise(layout)
		end
		return
	elseif state == "trampoline_rise" then
		if self.dip_from_floor0_ and self.state_sec_ < kTimeEpsilon then
			self.facing_right_ = self.rise_facing_right_
		end
		self.state_sec_ = self.state_sec_ + dt_sec

		local sh = effective_rise_shaft(layout, self.shaft_idx_, trampolines)

		if not self.rise_exit_ready_ then
			local latched_now = false
			if self.rise_aim_dir_ == 0 and input.move_x ~= 0 then
				self.rise_aim_dir_ = (input.move_x > 0) and 1 or -1
				self.facing_right_ = (self.rise_aim_dir_ > 0)
				self.rise_latch_sec_ = self.rise_latch_sec_ + dt_sec
				latched_now = true
				self.rise_aim_taken_now_ = true
			end

			local candidate_uy = self.rise_base_uy_ - shaft_speed * (self.state_sec_ - self.rise_latch_sec_)

			local own_floor_exit = self.rise_aim_dir_ ~= 0
				and mansion_layout.find_exit_floor_segment(layout, sh, self.rise_aim_dir_, sh.bottom_floor_uy) >= 0
				and candidate_uy >= sh.bottom_floor_uy - 7.0 - 1e-6
			if not own_floor_exit and self.uy_ < sh.ceiling_bounce_uy + 1.0 - 1e-6 then
				self.ceiling_pose_count_ = self:rise_pose_count()
				self.state_ = "ceiling_bounce"
				self.state_sec_ = 0.0
				self.ceiling_base_uy_ = self.uy_
				self.uy_ = self.ceiling_base_uy_ + kCeilingBounceDy[1]
				return
			end

			if self.rise_aim_dir_ ~= 0 then
				local f = 0
				while sh.bottom_floor_uy - 32.0 * f >= sh.top_floor_uy - 1e-6 do
					local fl_uy = sh.bottom_floor_uy - f * 32.0
					local fl_idx = mansion_layout.find_exit_floor_segment(layout, sh, self.rise_aim_dir_, fl_uy)
					if f == 0 then
						if latched_now and abs(self.uy_ - (fl_uy - 3.0)) < 1e-6 then
							self.bounce_base_uy_ = fl_uy
							self.target_floor_idx_ = fl_idx
							self.rise_stall_sec_ = dt_sec
							self.rise_exit_ready_ = true
							return
						end
						if candidate_uy > fl_uy - 5.0 + 1e-6 and candidate_uy < fl_uy - 3.0 - 1e-6 then
							self.uy_ = fl_uy - 3.0
							return
						end
						if not latched_now and fl_idx >= 0 and candidate_uy - 1e-6 <= fl_uy - 5.0
							and candidate_uy >= fl_uy - 7.0 - 1e-6 then
							self.target_floor_idx_ = fl_idx
							self.bounce_base_uy_ = fl_uy
							self:start_bounce_to_floor(self.entry_jump_ and sh.actor_center_wx or self.wx_, fl_uy - 3.0)
							return
						end
						if not latched_now and fl_idx < 0 and candidate_uy - 1e-6 <= fl_uy - 5.0
							and candidate_uy >= fl_uy - 7.0 - 1e-6 then
							self:start_wall_rebound(sh.actor_center_wx, fl_uy - 3.0)
							return
						end
					elseif floor(candidate_uy + 1e-6) <= fl_uy - 1.0 + 1e-6
						and floor(candidate_uy + 1e-6) >= fl_uy - 4.0 - 1e-6 then
						local caught_now = floor(candidate_uy + 1e-6) < fl_uy - 3.0
						self.uy_ = caught_now and (fl_uy - 3.0) or candidate_uy
						self.bounce_base_uy_ = fl_uy
						self.target_floor_idx_ = fl_idx
						self.rise_stall_sec_ = caught_now and 2.0 * dt_sec or dt_sec
						self.rise_exit_ready_ = true
						return
					end
					f = f + 1
				end
			end
			self.uy_ = candidate_uy
		else
			self.rise_stall_sec_ = self.rise_stall_sec_ + dt_sec
			if self.rise_stall_sec_ + kTimeEpsilon < kRiseStallDurationSec then
				self.uy_ = self.bounce_base_uy_ - 3.0
			elseif self.target_floor_idx_ < 0 then
				self:start_wall_rebound(sh.actor_center_wx, self.bounce_base_uy_ - 3.0)
			else
				self:start_bounce_to_floor(self.entry_jump_ and sh.actor_center_wx or self.wx_, self.bounce_base_uy_ - 3.0)
			end
		end
		return
	elseif state == "ceiling_bounce" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + kTimeEpsilon >= kCeilingBounceDurationSec then
			self.state_ = "shaft_fall"
			self.state_sec_ = 0.0
			self.fall_start_uy_ = 2.0 * floor((self.uy_ + 1e-6) / 2.0) + shaft_speed * kSimStepSec
			self.uy_ = self.fall_start_uy_
			self.facing_right_ = false
			self.fall_pose_base_ = self.ceiling_pose_count_ - 1
			return
		end
		self.uy_ = self.ceiling_base_uy_ + sample_scalar(kCeilingBounceDy, self.state_sec_)
		return
	elseif state == "door_knockback" then
		if ground.step_knockback(self, dt_sec, layout) then
			self:update(dt_sec, input, layout, doors, mansion_trampolines, sfx_out)
		end
		return
	elseif state == "wall_rebound" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + kTimeEpsilon >= kWallReboundDurationSec then
			self.state_ = "shaft_fall"
			self.state_sec_ = 0.0
			self.wx_ = layout.shafts[self.shaft_idx_ + 1].actor_center_wx
			self.fall_start_uy_ = self.arc_origin_uy_ + 1.0 + shaft_speed * kSimStepSec
			self.uy_ = self.fall_start_uy_
			self.facing_right_ = false
			self.fall_pose_base_ = 0
			return
		end
		local off = sample_curve(kWallReboundArc, self.state_sec_)
		self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x + self:settled_dx()
		self.uy_ = self.arc_origin_uy_ + off.y
		return
	elseif state == "fall_through" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local step = rules.step_at(self.state_sec_)
		local own = trampolines[self.shaft_idx_ + 1]
		if step >= self.fall_contact_step_ + 1 and own:bounce_count() == 3 and own:frame() ~= 11 then
			own:break_under_mappy()
		end
		local next_uy = self:fall_through_uy(step)
		local n = min(#layout.shafts, #trampolines)
		for i = 0, n - 1 do
			if not (i == self.shaft_idx_ or trampolines[i + 1]:is_broken()) then
				local sh = layout.shafts[i + 1]
				local contact_uy = sh.tramp_uy - 21.0
				if not (abs(self.wx_ - sh.actor_center_wx) > 3.0 or self.uy_ > contact_uy + 1e-6
						or next_uy + 1e-6 < contact_uy) then
					self.shaft_idx_ = i
					self.fall_pose_count_ = self.fall_pose_count_ + max(0, step - self.fall_contact_step_ - 3)
					self.state_ = "trampoline_dip"
					self.landed_on_trampoline_ = not self.entry_jump_
					if not self.entry_jump_ then
						push(self.pending_rumble_, rumble.trampoline_rumble_for_bounce_count(trampolines[i + 1]:bounce_count()))
					end
					self.dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy
					self:land_in_dip(layout, trampolines, i, next_uy)
					return
				end
			end
		end
		self.uy_ = next_uy
		if not self.fell_through_ and self.uy_ + 1e-6 >= self.fall_out_uy_ then
			self.fell_through_ = true
			trampolines[self.shaft_idx_ + 1]:on_fall_out_miss()
		end
		return
	elseif state == "trap_fall" then
		self.state_sec_ = self.state_sec_ + dt_sec
		self.uy_ = self.uy_ + shaft_speed * dt_sec
		if self.uy_ + kTimeEpsilon >= self.trap_land_uy_ then
			self.uy_ = self.trap_land_uy_
			self.fell_through_ = true
		end
		return
	elseif state == "bounce_to_floor" then
		if not self.entry_jump_ and self.uy_ > 48.0 + 1e-6 then
			local gx = floor(self.wx_ + 1.0 + 1e-6)
			local front_col = rules.front_column(gx, self.arc_dir_)
			local blocked = false
			for _, d in ipairs(doors) do
				if not d:is_power() and d:mappy_swing_frame() == 0
					and abs(d:floor_uy() - self.bounce_base_uy_) < 6.0
					and rules.door_column(d:hinge_wx()) == front_col then
					blocked = true
					break
				end
			end
			if blocked then
				self:settle_arc(0.0, 0.0, 0.0)
				if self.state_sec_ > 4.5 * kSimStepSec then
					self.arc_origin_wx_ = self.wx_ - self.arc_dir_ * 5.0
					self.arc_origin_uy_ = self.uy_ + 3.0
					self.state_sec_ = 4.0 * kSimStepSec
					local centre_wx = layout.shafts[self.shaft_idx_ + 1].actor_center_wx
					self:settle_arc(centre_wx - self.arc_origin_wx_, self.state_sec_, kWallReboundDurationSec - kSimStepSec)
				end
				self.state_ = "wall_rebound"
				self.state_sec_ = self.state_sec_ + dt_sec
				local off = sample_curve(kWallReboundArc, self.state_sec_)
				self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x + self:settled_dx()
				self.uy_ = self.arc_origin_uy_ + off.y
				return
			end
		end
		self.state_sec_ = self.state_sec_ + dt_sec
		if not self.landing_reset_done_ and self.state_sec_ + kTimeEpsilon >= kBounceResetSec then
			self.landing_reset_done_ = true
			trampolines[self.shaft_idx_ + 1]:reset_bounce()
		end
		if self.state_sec_ + kTimeEpsilon >= kBounceDurationSec then
			local fl = layout.floors[self.target_floor_idx_ + 1]
			self.state_ = "on_floor"
			self.floor_index_ = self.target_floor_idx_
			self.uy_ = fl.uy
			if self.entry_jump_ then
				self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * sample_curve(kBounceArc, kBounceDurationSec).x
				self.entry_jump_ = false
			else
				self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * 18.0
			end
			self.facing_right_ = (self.arc_dir_ > 0)
			self.moving_visual_ = true
			self:set_walk_anim(1, 0)
			self.state_sec_ = 0.0
			return
		end
		local off = sample_curve(kBounceArc, self.state_sec_)
		self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
		self.uy_ = self.arc_origin_uy_ + off.y
		return
	end
end

function MappyActor:begin_trap_fall(land_uy)
	self.state_ = "trap_fall"
	self.state_sec_ = 0.0
	self.moving_visual_ = false
	self.trap_land_uy_ = land_uy
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec
end

function MappyActor:shaft_lead_uy(dt_sec, layout, trampolines)
	local state = self.state_
	if state == "shaft_fall" or state == "fall_through" or state == "trap_fall" then
		return self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
	end
	if state == "trampoline_dip" and self.shaft_idx_ < #trampolines then
		local tr = trampolines[self.shaft_idx_ + 1]:copy()
		local path = self.dip_path_:copy()
		local uy = self.uy_
		if self.dip_landing_pending_ then
			uy = uy + self.shaft_speed_px_per_sec_ * kSimStepSec
			path:begin(tr, false)
		end
		return path:step(tr, true, uy).uy
	end
	if state == "trampoline_rise" and not self.rise_exit_ready_ and self.rise_aim_dir_ == 0 then
		return self.uy_ - self.shaft_speed_px_per_sec_ * dt_sec
	end
	if state == "trampoline_rise" then
		local nxt = self:copy()
		local tramps = {}
		for i, t in ipairs(trampolines) do
			tramps[i] = t:copy()
		end
		nxt:update(dt_sec, control_events.player_input(), layout, {}, tramps, {})
		return nxt.uy_
	end
	if state == "hop_off_ledge" and self.shaft_idx_ < #layout.shafts then
		local next_sec = self.state_sec_ + dt_sec
		if next_sec + kTimeEpsilon < kHopDurationSec then
			return self.arc_origin_uy_ + sample_curve(kHopArc, next_sec).y
		end
		local from_own_floor = self.arc_origin_uy_ >= layout.shafts[self.shaft_idx_ + 1].bottom_floor_uy - 1.0
		return from_own_floor and self.uy_ or self.arc_origin_uy_ + 2.0
	end
	if state == "bounce_to_floor" and not self.entry_jump_ then
		local next_sec = self.state_sec_ + dt_sec
		if next_sec + kTimeEpsilon >= kBounceDurationSec then
			return self.bounce_base_uy_
		end
		return self.arc_origin_uy_ + sample_curve(kBounceArc, next_sec).y
	end
	return self.uy_
end

function MappyActor:drain_rumble(out)
	event_queue.drain(self.pending_rumble_, out)
end

function MappyActor:rise_step()
	return rules.step_at(self.state_sec_)
end

-- Carry the rise count through a ceiling bounce even when no frame was drawn.
function MappyActor:rise_pose_count()
	local step = self:rise_step()
	return self.dip_from_floor0_ and step or self.fall_pose_count_ + step
end

return MappyActor
