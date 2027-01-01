-- Mappy's motion during the bonus round. The scene owns the clock, score and event queues.
local course = require "mappy.scenes.bonus.course"
local rules = require "mappy.scenes.bonus.rules"
local lround = require("mappy.support.numeric").lround
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local floor, abs, min, max = math.floor, math.abs, math.min, math.max

local M = {}

local kBonusCamRightStopWx = 337.0
local kBonusCamMaxScrollPx = 232.0
local kTearFirstDy = 3.0
local kTearSecondDy = 2.0

-- Arc samples include the launch position. Only the leap has a fixed horizontal stride.
local kLeapDx = 2.0
local kLeapDy = {
	0, -3, -6, -8, -10, -12, -14, -15, -16, -17, -18, -19, -19,
	-19, -19, -19, -19, -18, -17, -16, -15, -14, -13, -11, -9,
}
local kReboundDy = { 0, 0, 0, 0, 1, 2, 4 }
local kCeilingBounceDy = { -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0 }

function M.reset(self)
	self.shaft_idx_ = course.kStartShaft
	self.active_tramp_idx_ = 0
	self.mappy_wx_ = course.kStartWx
	self.mappy_uy_ = course.kStartUy
	self.mappy_facing_right_ = false
	self.mappy_state_ = "shaft_fall"
	self.state_sec_ = 0.0
	self.ceil_base_uy_ = 36.0
	self.ceiling_step_ = 0
	self.anim_count_ = 0
	self.mappy_pose_ = 4
	self.fall_start_pending_ = false
	self.tear_steps_left_ = -1
	self.arc_origin_wx_ = self.mappy_wx_
	self.arc_origin_uy_ = self.mappy_uy_
	self.arc_dir_ = -1
	self.arc_step_ = 0
	self.leap_top_uy_ = 0.0
	self.camera_:reset(kBonusCamMaxScrollPx)
	self.camera_:lock_at(kBonusCamMaxScrollPx)
end

function M.nudge(self)
	self.mappy_uy_ = self.mappy_uy_ + rules.kShaftSpeedPxPerSec * kSimStepSec
end

-- Balloon contact is checked after motion, so the first downward step is still pending.
function M.on_red_balloon(self)
	if self.mappy_state_ == "trampoline_rise" then
		self.mappy_state_ = "shaft_fall"
		self.state_sec_ = 0.0
		self.fall_start_pending_ = true
	end
end

local function even_uy(uy)
	return 2.0 * floor(uy / 2.0 + 1e-9)
end

function M.begin_rise(self)
	self.mappy_state_ = "trampoline_rise"
	self.state_sec_ = 0.0
end

function M.advance_pose(self)
	self.anim_count_ = self.anim_count_ + 1
	if self.anim_count_ % 2 == 0 then
		self.mappy_pose_ = 4 + floor(self.anim_count_ / 4) % 2
		self.mappy_facing_right_ = false
	end
end

function M.sync_shaft_idx(self)
	self.shaft_idx_ = course.shaft_index(self.mappy_wx_)
end

function M.start_shaft_fall_from_arc(self)
	self.mappy_state_ = "shaft_fall"
	self.state_sec_ = 0.0
	self.fall_start_pending_ = false
	self.anim_count_ = 0
	self.mappy_uy_ = even_uy(self.mappy_uy_) + 2.0
	self.mappy_pose_ = 4
	self:sync_shaft_idx()
end

function M.scroll_camera_for_move(self, dir, dx)
	local scroll = self.camera_:scroll_px()
	if dir < 0 then
		if self.mappy_wx_ <= rules.kBonusCamLeftStopWx + 1e-6 then
			scroll = 1.0
		elseif self.mappy_wx_ < kBonusCamRightStopWx - 1e-6 then
			scroll = max(1.0, scroll - dx)
		end
	elseif dir > 0 then
		if self.mappy_wx_ >= kBonusCamRightStopWx - 1e-6 then
			scroll = kBonusCamMaxScrollPx
		elseif self.mappy_wx_ > rules.kBonusCamLeftStopWx + 1e-6 then
			scroll = min(kBonusCamMaxScrollPx, scroll + dx)
		end
	end
	self.camera_:set_scroll(scroll)
end

local function step_dip_path(self, tr)
	local step = self.dip_path_:step(tr, true, self.mappy_uy_)
	self.mappy_uy_ = step.uy
	if step.ended then
		self:begin_rise()
	end
end

-- On his way down with no spring left to catch him. Only the bottom or Goro's balloon ends that.
function M.is_falling_out(self)
	local tearing = self.mappy_state_ == "trampoline_dip" and self.tear_steps_left_ >= 0
	if not tearing and self.mappy_state_ ~= "shaft_fall" then return false end
	return not course.has_spring_below(self.trampolines_, self.mappy_wx_, self.mappy_uy_,
		tearing and self.active_tramp_idx_ or nil)
end

local function step_fall(self, dt_sec)
	local prev_anim_count = self.anim_count_
	local prev_pose = self.mappy_pose_
	if self.fall_start_pending_ then
		self.fall_start_pending_ = false
		self.mappy_uy_ = even_uy(self.mappy_uy_) + rules.kShaftSpeedPxPerSec * dt_sec
		self.mappy_pose_ = 4
	else
		self.mappy_uy_ = self.mappy_uy_ + rules.kShaftSpeedPxPerSec * dt_sec
		self:advance_pose()
	end
	local tr, index = course.landing(self.trampolines_, self.mappy_wx_, self.mappy_uy_)
	if tr then
		self.anim_count_, self.mappy_pose_ = prev_anim_count, prev_pose
		self.active_tramp_idx_ = index
		self.mappy_state_ = "trampoline_dip"
		self.state_sec_ = 0.0
		local count = tr:bounce_count()
		if count >= 3 then
			self.tear_steps_left_ = 1
			self.mappy_uy_ = self.mappy_uy_ + kTearFirstDy
		else
			self.dip_path_:begin(tr, false)
			step_dip_path(self, tr)
		end
		return "landed", count
	elseif self.mappy_uy_ >= course.kShaftBottom then
		self.mappy_pose_ = 4
		return "fell_out"
	end
end

local function step_dip(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	local tr = self.trampolines_[self.active_tramp_idx_ + 1]
	if self.tear_steps_left_ > 0 then
		self.tear_steps_left_ = self.tear_steps_left_ - 1
		self.mappy_uy_ = self.mappy_uy_ + kTearSecondDy
		tr:break_under_mappy()
	elseif self.tear_steps_left_ == 0 then
		self.tear_steps_left_ = -1
		self.mappy_state_ = "shaft_fall"
		self.fall_start_pending_ = true
		return step_fall(self, dt_sec)
	else
		step_dip_path(self, tr)
	end
end

local function step_rise(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	if self.mappy_uy_ <= course.rise_limit(self.trampolines_, self.mappy_wx_, self.mappy_uy_) + 1e-6 then
		self.ceil_base_uy_ = self.mappy_uy_
		self.ceiling_step_ = 0
		self.mappy_uy_ = self.ceil_base_uy_ + kCeilingBounceDy[1]
		self.mappy_state_ = "ceiling_bounce"
		self.state_sec_ = 0.0
		return
	end
	if self.live_move_x_ ~= 0 then
		self.mappy_facing_right_ = self.live_move_x_ > 0
		self.arc_dir_ = self.mappy_facing_right_ and 1 or -1
		self.arc_origin_wx_ = self.mappy_wx_
		self.arc_origin_uy_ = self.mappy_uy_
		self.leap_from_wx_ = self.mappy_wx_
		self.leap_top_uy_ = course.leap_limit(self.trampolines_, self.mappy_wx_, self.mappy_uy_, self.arc_dir_)
		self.arc_step_ = 0
		self.mappy_state_ = "leap_arc"
		self.state_sec_ = 0.0
		return
	end
	self.mappy_uy_ = self.mappy_uy_ - rules.kShaftSpeedPxPerSec * dt_sec
	self:advance_pose()
end

local function step_ceiling(self, dt_sec)
	self.ceiling_step_ = self.ceiling_step_ + 1
	if self.ceiling_step_ >= #kCeilingBounceDy then
		self.mappy_state_ = "shaft_fall"
		self.state_sec_ = 0.0
		self.fall_start_pending_ = true
		return step_fall(self, dt_sec)
	end
	self.mappy_uy_ = self.ceil_base_uy_ + kCeilingBounceDy[self.ceiling_step_ + 1]
end

local function begin_rebound(self)
	self.arc_origin_wx_ = self.mappy_wx_
	self.arc_origin_uy_ = self.mappy_uy_
	self.arc_step_ = 0
	self.mappy_state_ = "wall_rebound"
	self.state_sec_ = 0.0
end

local function step_leap(self)
	if course.leap_blocked(self.mappy_wx_, self.mappy_uy_, self.arc_dir_) then
		begin_rebound(self)
		return
	end
	self.arc_step_ = self.arc_step_ + 1
	self.mappy_wx_ = self.arc_origin_wx_ + self.arc_dir_ * kLeapDx * self.arc_step_
	self.mappy_uy_ = max(self.leap_top_uy_, self.arc_origin_uy_ + kLeapDy[self.arc_step_ + 1])
	self:scroll_camera_for_move(self.arc_dir_, kLeapDx)
	self:sync_shaft_idx()
	if self.arc_step_ >= #kLeapDy - 1 then
		self:start_shaft_fall_from_arc()
	elseif course.at_outer_edge(self.mappy_wx_) then
		begin_rebound(self)
	end
end

local function step_rebound(self)
	self.arc_step_ = self.arc_step_ + 1
	local duration = #kReboundDy - 1
	-- Evenly back to the middle of the shaft: Mappy always falls and rises there.
	local from_wx = self.mappy_wx_
	self.mappy_wx_ = lround(self.arc_origin_wx_
		+ (self.leap_from_wx_ - self.arc_origin_wx_) * self.arc_step_ / duration)
	self.mappy_uy_ = self.arc_origin_uy_ + kReboundDy[self.arc_step_ + 1]
	self:scroll_camera_for_move(-self.arc_dir_, abs(self.mappy_wx_ - from_wx))
	self:sync_shaft_idx()
	if self.arc_step_ >= duration then
		self:start_shaft_fall_from_arc()
	end
end

local steps = {
	shaft_fall = step_fall,
	trampoline_dip = step_dip,
	trampoline_rise = step_rise,
	ceiling_bounce = step_ceiling,
	leap_arc = step_leap,
	wall_rebound = step_rebound,
}

-- A ceiling bounce or tear can finish with an immediate fall. Propagate its result once.
function M.step(self, dt_sec)
	local step = steps[self.mappy_state_]
	if step then
		return step(self, dt_sec)
	end
end

-- During Goro's reveal the jump follows his clock, independent of steering and walls.
function M.start_ledge_jump(self)
	self.arc_origin_wx_, self.arc_origin_uy_ = self.mappy_wx_, self.mappy_uy_
	self.mappy_state_ = "leap_arc"
	self.mappy_facing_right_ = false
end

function M.step_ledge_jump(self, step)
	if step <= rules.kLandingSteps then
		local t = step / rules.kLandingSteps
		self.mappy_wx_ = self.arc_origin_wx_ + (course.kLedgeWx - self.arc_origin_wx_) * t
		self.mappy_uy_ = self.arc_origin_uy_ + (course.kLedgeUy - self.arc_origin_uy_) * t - 40 * t * (1 - t)
		if step == rules.kLandingSteps then
			self.mappy_state_ = "on_floor"
			self.mappy_pose_ = 1
			self.mappy_facing_right_ = true
		end
	end
end

return M
