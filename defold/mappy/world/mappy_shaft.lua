-- Mappy's airborne movement in the mansion. The ground code supplies
-- the takeoff point. Trampolines advance separately at the end of the step.
local constants = require "mappy.core.constants"
local rumble = require "mappy.core.rumble_events"
local rules = require "mappy.world.mappy_rules"
local mansion_layout = require "mappy.world.mansion_layout"
local clamp = require("mappy.support.numeric").clamp
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local M = {}

-- Sample zero is the pose when the arc starts. The hop starts at the
-- ledge, while an exit or a rebound starts one pixel above its origin.
local kHopArc = {
	x = { 0, 1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 14, 15, 15 },
	y = { 0, 0, -1, -2, -3, -4, -5, -6, -6, -7, -7, -7, -7, -7, -6, -6, -5, -4, -3, -2, -1 },
}
local kBounceArc = {
	x = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 16, 17, 17 },
	y = { -1, -2, -2, -3, -3, -4, -4, -4, -4, -4, -4, -3, -3, -3, -2, -1, 0, 1, 2 },
}
local kWallReboundArc = {
	x = { 1, 2, 3, 4, 5, 5, 4, 3, 2, 1 },
	y = { -1, -2, -2, -3, -3, -3, -2, -2, -1, 0 },
}
local kCeilingBounceDy = { -2, -3, -4, -5, -5, -5, -5, -4, -3, -2, 0 }
local kHopDurationSec = #kHopArc.x * kSimStepSec
local kBounceDurationSec = #kBounceArc.x * kSimStepSec
local kWallReboundDurationSec = #kWallReboundArc.x * kSimStepSec
local kCeilingBounceDurationSec = #kCeilingBounceDy * kSimStepSec
local kRiseStallDurationSec = 2.5 * kSimStepSec
local kGroundFloorUy = 240.0
local kFallThroughOutUy = 256.0
local kDeepContactDy = 2.0
local kFallThroughFirstDy = 3.0
local kFallThroughSecondDy = 2.0

local function sample(values, elapsed_sec)
	local step = elapsed_sec / kSimStepSec
	if step <= 0 then return values[1] end
	if step >= #values - 1 then return values[#values] end
	local i = floor(step)
	return values[i + 1] + (values[i + 2] - values[i + 1]) * (step - i)
end

-- The hop and wall rebound converge on the shaft centre, even when
-- a door hit or a fractional stride changes the starting position.
function M.settle_arc(self, dx, from_sec, to_sec)
	self.settle_dx_, self.settle_from_sec_, self.settle_to_sec_ = dx, from_sec, to_sec
end

function M.settled_dx(self)
	if self.settle_dx_ == 0.0 then
		return 0.0
	end
	local part = (self.state_sec_ - self.settle_from_sec_) / (self.settle_to_sec_ - self.settle_from_sec_)
	return self.settle_dx_ * clamp(part, 0.0, 1.0)
end

function M.start_hop_off_ledge(self, sh)
	self.shaft_idx_ = sh.id
	self.state_ = "hop_off_ledge"
	self.state_sec_ = 0.0
	local end_wx = self.arc_origin_wx_ + self.arc_dir_ * kHopArc.x[#kHopArc.x]
	self:settle_arc(sh.actor_center_wx - end_wx, 0.0, kHopDurationSec - kSimStepSec)
end

function M.start_bounce_to_floor(self, arc_origin_wx, arc_origin_uy)
	self.arc_origin_wx_ = arc_origin_wx
	self.arc_origin_uy_ = arc_origin_uy
	self.arc_dir_ = self.rise_aim_dir_
	self.facing_right_ = (self.arc_dir_ > 0)
	self.state_ = "bounce_to_floor"
	self.state_sec_ = 0.0
	self.landing_reset_done_ = false
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * kBounceArc.x[1]
	self.uy_ = self.arc_origin_uy_ + kBounceArc.y[1]
end

function M.start_wall_rebound(self, arc_origin_wx, arc_origin_uy)
	self.arc_origin_wx_ = arc_origin_wx
	self.arc_origin_uy_ = arc_origin_uy
	self.arc_dir_ = self.rise_aim_dir_
	self.state_ = "wall_rebound"
	self.state_sec_ = 0.0
	self:settle_arc(0.0, 0.0, 0.0)
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * kWallReboundArc.x[1]
	self.uy_ = self.arc_origin_uy_ + kWallReboundArc.y[1]
end

local function follow_arc(self, arc)
	local dx = self.arc_dir_ * sample(arc.x, self.state_sec_)
	self.wx_ = self.arc_origin_wx_ + dx
	if arc ~= kBounceArc then self.wx_ = self.wx_ + self:settled_dx() end
	self.uy_ = self.arc_origin_uy_ + sample(arc.y, self.state_sec_)
end

local function start_fall(self, base_uy, pose_base)
	self.state_ = "shaft_fall"
	self.state_sec_ = 0.0
	self.fall_start_uy_ = base_uy + self.shaft_speed_px_per_sec_ * kSimStepSec
	self.uy_ = self.fall_start_uy_
	self.fall_pose_base_ = pose_base
end

-- The nearest trampoline below determines whether this drop can
-- continue past the usual miss height, even if a lower one is intact.
local function fall_out_uy_for(layout, shaft_idx, trampolines)
	local origin = layout.shafts[shaft_idx + 1]
	local out_uy = origin.bottom_floor_uy >= kGroundFloorUy - 1.0 and kFallThroughOutUy or origin.bottom_floor_uy + 32.0
	local origin_contact_uy = origin.tramp_uy - 21.0
	local nearest, nearest_uy
	for i = 1, min(#layout.shafts, #trampolines) do
		local sh = layout.shafts[i]
		local contact_uy = sh.tramp_uy - 21.0
		if abs(origin.actor_center_wx - sh.actor_center_wx) <= 3.0
			and contact_uy > origin_contact_uy + 1e-6 and (not nearest or contact_uy < nearest_uy - 1e-6) then
			nearest, nearest_uy = trampolines[i], contact_uy
		end
	end
	if nearest and not nearest:is_broken() and nearest_uy >= out_uy - 1e-6 then
		return kFallThroughOutUy
	end
	return out_uy
end

function M.fall_through_uy(self, step)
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

local function start_fall_through(self, layout, trampolines, start_uy, contact_step)
	self.state_ = "fall_through"
	self.state_sec_ = 0.0
	self.fall_start_uy_ = start_uy
	self.fall_contact_step_ = contact_step
	self.fall_out_uy_ = fall_out_uy_for(layout, self.shaft_idx_, trampolines)
	self.uy_ = self:fall_through_uy(0)
	if not self.entry_jump_ then
		self.pending_rumble_[#self.pending_rumble_ + 1] = rumble.TrampolineBreak
	end
end

local function step_hop(self, dt_sec, layout, trampolines)
	self.state_sec_ = self.state_sec_ + dt_sec
	if self.state_sec_ + kTimeEpsilon < kHopDurationSec then
		follow_arc(self, kHopArc)
		return
	end
	local sh = layout.shafts[self.shaft_idx_ + 1]
	self.wx_ = sh.actor_center_wx
	self.knock_hop_ = false
	self.dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy
	if self.arc_origin_uy_ < sh.bottom_floor_uy - 1.0 then
		self.dip_from_floor0_ = false
		start_fall(self, self.arc_origin_uy_, 0)
		return
	end

	-- Stepping off the trampoline's own floor defers the score and
	-- the first dip step. A fourth contact signals the break immediately.
	self.land_points_next_step_ = not self.entry_jump_
	self.state_sec_ = 0.0
	if trampolines[self.shaft_idx_ + 1]:bounce_count() >= 3 then
		self.fall_pose_count_ = 0
		local contact = kGroundFloorUy + kDeepContactDy + self.dip_shift_uy_
		start_fall_through(self, layout, trampolines, contact + kDeepContactDy, 1)
	else
		self.state_ = "trampoline_dip"
		self.dip_from_floor0_ = true
		self.dip_landing_pending_ = true
		self.uy_ = sh.bottom_floor_uy + self.shaft_speed_px_per_sec_ * kSimStepSec
	end
end

function M.begin_rise(self, layout)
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

local function bounce_rumble(self, tr)
	if not self.entry_jump_ then
		local event = rumble.trampoline_rumble_for_bounce_count(tr:bounce_count())
		self.pending_rumble_[#self.pending_rumble_ + 1] = event
	end
end

local function follow_dip(self, layout, tr)
	local st = self.dip_path_:step(tr, true, self.uy_)
	self.uy_ = st.uy
	if st.ended then self:begin_rise(layout) end
end

-- Lands on trampoline index i (0-based) from a fall: the dip starts this step.
function M.land_in_dip(self, layout, trampolines, i, next_uy)
	local tr = trampolines[i + 1]
	self.dip_from_floor0_ = false
	self.dip_landing_pending_ = false
	self.state_sec_ = 0.0
	self.uy_ = next_uy
	self.dip_path_:begin(tr, false)
	follow_dip(self, layout, tr)
end

local function land_from_fall(self, layout, trampolines, next_uy)
	self.state_ = "trampoline_dip"
	self.landed_on_trampoline_ = not self.entry_jump_
	bounce_rumble(self, trampolines[self.shaft_idx_ + 1])
	self:land_in_dip(layout, trampolines, self.shaft_idx_, next_uy)
end

local function step_fall(self, dt_sec, layout, trampolines)
	self.state_sec_ = self.state_sec_ + dt_sec
	local next_uy = self.fall_start_uy_ + self.shaft_speed_px_per_sec_ * self.state_sec_
	local sh = layout.shafts[self.shaft_idx_ + 1]
	local contact_uy = sh.tramp_uy - 21.0
	self.dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy
	if next_uy + 1e-6 < contact_uy then
		self.uy_ = next_uy
		return
	end
	self.fall_pose_count_ = self.fall_pose_base_ + rules.step_at(self.state_sec_ - dt_sec)
	if trampolines[self.shaft_idx_ + 1]:bounce_count() >= 3 then
		self.landed_on_trampoline_ = not self.entry_jump_
		start_fall_through(self, layout, trampolines, max(contact_uy, floor(next_uy + 1e-6)), 0)
	else
		land_from_fall(self, layout, trampolines, next_uy)
	end
end

local function step_dip(self, dt_sec, layout, trampolines)
	self.state_sec_ = self.state_sec_ + dt_sec
	local tr = trampolines[self.shaft_idx_ + 1]
	if self.dip_landing_pending_ then
		self.dip_landing_pending_ = false
		bounce_rumble(self, tr)
		self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec
		self.dip_path_:begin(tr, false)
	end
	follow_dip(self, layout, tr)
end

local function step_fall_through(self, dt_sec, layout, trampolines)
	self.state_sec_ = self.state_sec_ + dt_sec
	local step = rules.step_at(self.state_sec_)
	local own = trampolines[self.shaft_idx_ + 1]
	if step >= self.fall_contact_step_ + 1 and own:bounce_count() == 3 and own:frame() ~= 11 then
		own:break_under_mappy()
	end
	local next_uy = self:fall_through_uy(step)
	-- A lower trampoline can catch Mappy on the very step of a miss.
	for i = 1, min(#layout.shafts, #trampolines) do
		local sh = layout.shafts[i]
		local contact_uy = sh.tramp_uy - 21.0
		if i ~= self.shaft_idx_ + 1 and not trampolines[i]:is_broken()
			and abs(self.wx_ - sh.actor_center_wx) <= 3.0
			and self.uy_ <= contact_uy + 1e-6 and next_uy + 1e-6 >= contact_uy then
			self.shaft_idx_ = i - 1
			self.fall_pose_count_ = self.fall_pose_count_ + max(0, step - self.fall_contact_step_ - 3)
			self.dip_shift_uy_ = sh.bottom_floor_uy - kGroundFloorUy
			land_from_fall(self, layout, trampolines, next_uy)
			return
		end
	end
	self.uy_ = next_uy
	if not self.fell_through_ and self.uy_ + 1e-6 >= self.fall_out_uy_ then
		self.fell_through_ = true
		own:on_fall_out_miss()
	end
end

function M.begin_trap_fall(self, land_uy)
	self.state_ = "trap_fall"
	self.state_sec_ = 0.0
	self.moving_visual_ = false
	self.trap_land_uy_ = land_uy
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec
end

local function step_trap_fall(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
	if self.uy_ + kTimeEpsilon >= self.trap_land_uy_ then
		self.uy_ = self.trap_land_uy_
		self.fell_through_ = true
	end
end

function M.rise_step(self)
	return rules.step_at(self.state_sec_)
end

-- Carry the rise count through a ceiling bounce even when no frame was drawn.
function M.rise_pose_count(self)
	local step = self:rise_step()
	return self.dip_from_floor0_ and step or self.fall_pose_count_ + step
end

-- The caller either commits the exit or just reads the next height for
-- the cats. A missing segment means the exit leads into a wall.
local function exit_step(floor_uy, index, stall_sec)
	local arc = index < 0 and kWallReboundArc or kBounceArc
	return floor_uy - 3.0 + arc.y[1], "exit", floor_uy, index, stall_sec
end

-- Pure calculation shared by movement and prediction. Only a pause or
-- an exit needs a floor, a segment index and time spent at the opening.
local function next_rise(self, layout, sh, elapsed, dt_sec, latched_now)
	if self.rise_exit_ready_ then
		local base, index = self.bounce_base_uy_, self.target_floor_idx_
		local stall = self.rise_stall_sec_ + dt_sec
		if stall + kTimeEpsilon < kRiseStallDurationSec then
			return base - 3.0, "pause", base, index, stall
		end
		return exit_step(base, index, stall)
	end

	local dir = self.rise_aim_dir_
	local candidate = self.rise_base_uy_ - self.shaft_speed_px_per_sec_ * (elapsed - self.rise_latch_sec_)
	local bottom = sh.bottom_floor_uy
	local index = dir ~= 0 and mansion_layout.find_exit_floor_segment(layout, sh, dir, bottom) or -1
	local can_exit_here = index >= 0 and candidate >= bottom - 7.0 - 1e-6
	if not can_exit_here and self.uy_ < sh.ceiling_bounce_uy + 1.0 - 1e-6 then
		return self.uy_ + kCeilingBounceDy[1], "ceiling"
	end
	if dir == 0 then return candidate end

	-- At the trampoline's own floor a newly chosen direction can hold
	-- the lip, but only a direction chosen earlier can launch straight out.
	if latched_now and abs(self.uy_ - (bottom - 3.0)) < 1e-6 then
		return self.uy_, "pause", bottom, index, dt_sec
	end
	if candidate > bottom - 5.0 + 1e-6 and candidate < bottom - 3.0 - 1e-6 then
		return bottom - 3.0
	end
	if not latched_now and candidate - 1e-6 <= bottom - 5.0 and candidate >= bottom - 7.0 - 1e-6 then
		return exit_step(bottom, index)
	end

	-- Higher floors use the whole pixel. Entering at the far edge has
	-- already consumed a second step of the pause.
	local whole = floor(candidate + 1e-6)
	for level = bottom - 32.0, sh.top_floor_uy - 1e-6, -32.0 do
		if whole <= level - 1.0 + 1e-6 and whole >= level - 4.0 - 1e-6 then
			local caught = whole < level - 3.0
			local target = mansion_layout.find_exit_floor_segment(layout, sh, dir, level)
			return caught and level - 3.0 or candidate, "pause", level, target, caught and 2.0 * dt_sec or dt_sec
		end
	end
	return candidate
end

local function step_rise(self, dt_sec, input, layout, trampolines)
	if self.dip_from_floor0_ and self.state_sec_ < kTimeEpsilon then
		self.facing_right_ = self.rise_facing_right_
	end
	self.state_sec_ = self.state_sec_ + dt_sec
	local latched_now = not self.rise_exit_ready_ and self.rise_aim_dir_ == 0 and input.move_x ~= 0
	if latched_now then
		self.rise_aim_dir_ = input.move_x > 0 and 1 or -1
		self.facing_right_ = self.rise_aim_dir_ > 0
		self.rise_latch_sec_ = self.rise_latch_sec_ + dt_sec
		self.rise_aim_taken_now_ = true
	end

	local sh = mansion_layout.rise_shaft_view(layout, self.shaft_idx_, trampolines)
	local uy, action, level, index, stall = next_rise(self, layout, sh, self.state_sec_, dt_sec, latched_now)
	if action == "ceiling" then
		self.ceiling_pose_count_ = self:rise_pose_count()
		self.state_ = "ceiling_bounce"
		self.state_sec_ = 0.0
		self.ceiling_base_uy_ = self.uy_
	elseif action == "pause" then
		self.rise_exit_ready_ = true
		self.bounce_base_uy_, self.target_floor_idx_ = level, index
		self.rise_stall_sec_ = stall
	elseif action == "exit" then
		if stall then self.rise_stall_sec_ = stall end
		if index < 0 then
			self:start_wall_rebound(sh.actor_center_wx, level - 3.0)
		else
			self.bounce_base_uy_, self.target_floor_idx_ = level, index
			self:start_bounce_to_floor(self.entry_jump_ and sh.actor_center_wx or self.wx_, level - 3.0)
		end
		return
	end
	self.uy_ = uy
end

local function step_ceiling(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	if self.state_sec_ + kTimeEpsilon >= kCeilingBounceDurationSec then
		local base = 2.0 * floor((self.uy_ + 1e-6) / 2.0)
		start_fall(self, base, self.ceiling_pose_count_ - 1)
		self.facing_right_ = false
		return
	end
	self.uy_ = self.ceiling_base_uy_ + sample(kCeilingBounceDy, self.state_sec_)
end

local function step_wall(self, dt_sec, layout)
	self.state_sec_ = self.state_sec_ + dt_sec
	if self.state_sec_ + kTimeEpsilon >= kWallReboundDurationSec then
		self.wx_ = layout.shafts[self.shaft_idx_ + 1].actor_center_wx
		start_fall(self, self.arc_origin_uy_ + 1.0, 0)
		self.facing_right_ = false
		return
	end
	follow_arc(self, kWallReboundArc)
end

local function door_blocks_exit(self, doors)
	if self.entry_jump_ or self.uy_ <= 48.0 + 1e-6 then return false end
	local front = rules.front_column(floor(self.wx_ + 1.0 + 1e-6), self.arc_dir_)
	for _, d in ipairs(doors) do
		if not d:is_power() and d:mappy_swing_frame() == 0
			and abs(d:floor_uy() - self.bounce_base_uy_) < 6.0
			and rules.door_column(d:hinge_wx()) == front then
			return true
		end
	end
	return false
end

local function rebound_from_door(self, dt_sec, layout)
	self:settle_arc(0.0, 0.0, 0.0)
	if self.state_sec_ > 4.5 * kSimStepSec then
		-- A late hit joins the return arc at its peak.
		self.arc_origin_wx_ = self.wx_ - self.arc_dir_ * 5.0
		self.arc_origin_uy_ = self.uy_ + 3.0
		self.state_sec_ = 4.0 * kSimStepSec
		local centre = layout.shafts[self.shaft_idx_ + 1].actor_center_wx
		self:settle_arc(centre - self.arc_origin_wx_, self.state_sec_, kWallReboundDurationSec - kSimStepSec)
	end
	self.state_ = "wall_rebound"
	self.state_sec_ = self.state_sec_ + dt_sec
	follow_arc(self, kWallReboundArc)
end

local function step_exit(self, dt_sec, layout, doors, trampolines)
	if door_blocks_exit(self, doors) then
		rebound_from_door(self, dt_sec, layout)
		return
	end

	self.state_sec_ = self.state_sec_ + dt_sec
	if self.state_sec_ + kTimeEpsilon < kBounceDurationSec then
		follow_arc(self, kBounceArc)
		return
	end

	if not self.landing_reset_done_ then
		self.landing_reset_done_ = true
		trampolines[self.shaft_idx_ + 1]:reset_bounce()
	end
	self.state_ = "on_floor"
	self.floor_index_ = self.target_floor_idx_
	self.uy_ = layout.floors[self.floor_index_ + 1].uy
	local dx = self.entry_jump_ and kBounceArc.x[#kBounceArc.x] or 18.0
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * dx
	self.landed_sec_ = not self.entry_jump_ and 0.0 or nil
	self.entry_jump_ = false
	self.facing_right_ = self.arc_dir_ > 0
	self.moving_visual_ = true
	self:set_walk_anim(1, 0)
	self.state_sec_ = 0.0
end

function M.step(self, dt_sec, input, layout, doors, mansion_trampolines)
	local state = self.state_
	local trampolines = self.entry_jump_ and self.entry_trampolines_ or mansion_trampolines
	if state == "hop_off_ledge" then
		step_hop(self, dt_sec, layout, trampolines)
	elseif state == "shaft_fall" then
		step_fall(self, dt_sec, layout, trampolines)
	elseif state == "trampoline_dip" then
		step_dip(self, dt_sec, layout, trampolines)
	elseif state == "trampoline_rise" then
		step_rise(self, dt_sec, input, layout, trampolines)
	elseif state == "ceiling_bounce" then
		step_ceiling(self, dt_sec)
	elseif state == "wall_rebound" then
		step_wall(self, dt_sec, layout)
	elseif state == "fall_through" then
		step_fall_through(self, dt_sec, layout, trampolines)
	elseif state == "trap_fall" then
		step_trap_fall(self, dt_sec)
	elseif state == "bounce_to_floor" then
		step_exit(self, dt_sec, layout, doors, trampolines)
	end
end

-- The cats use a one-step lead. A free rise keeps a simple velocity
-- estimate. Once aimed, include stalls and possible rebounds as well.
function M.shaft_lead_uy(self, dt_sec, layout, trampolines)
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
	if state == "trampoline_rise" and dt_sec > 0 then
		local active = self.entry_jump_ and self.entry_trampolines_ or trampolines
		local sh = mansion_layout.rise_shaft_view(layout, self.shaft_idx_, active)
		local uy = next_rise(self, layout, sh, self.state_sec_ + dt_sec, dt_sec, false)
		return uy
	end
	if state == "hop_off_ledge" and self.shaft_idx_ < #layout.shafts then
		local next_sec = self.state_sec_ + dt_sec
		if next_sec + kTimeEpsilon < kHopDurationSec then
			return self.arc_origin_uy_ + sample(kHopArc.y, next_sec)
		end
		local from_own_floor = self.arc_origin_uy_ >= layout.shafts[self.shaft_idx_ + 1].bottom_floor_uy - 1.0
		return from_own_floor and self.uy_ or self.arc_origin_uy_ + 2.0
	end
	if state == "bounce_to_floor" and not self.entry_jump_ then
		local next_sec = self.state_sec_ + dt_sec
		if next_sec + kTimeEpsilon >= kBounceDurationSec then
			return self.bounce_base_uy_
		end
		return self.arc_origin_uy_ + sample(kBounceArc.y, next_sec)
	end
	return self.uy_
end

return M
