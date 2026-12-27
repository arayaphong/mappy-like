-- Airborne motion for Meowky and Goro. The actor owns the state and clocks.
-- Contact with a ledge, trampoline or ceiling can change the next AI goal.
local constants = require "mappy.core.constants"
local ai = require "mappy.world.cat_ai"
local rules = require "mappy.world.cat_rules"
local motion = require "mappy.world.enemy_motion"
local layout = require "mappy.world.mansion_layout"
local clamp = require("mappy.support.numeric").clamp
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kCatLayoutOffsetX, kFloorSpacing = rules.kCatLayoutOffsetX, rules.kFloorSpacing
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local arshift = bit.arshift
local kFallThroughOutUy, kFallThroughRespawnUy = 256.0, 32.0
local kCeilingTriggerUy, kOpenSkyCeilingUy = 75.5, 40.0
local M = {}

function M.begin_hop_off_ledge(self, sh, dir)
	self.shaft_idx_ = sh.id
	self.arc_origin_wx_ = self.wx_
	self.arc_origin_uy_ = self.uy_
	self.arc_dir_ = dir
	self.facing_right_ = (dir > 0)
	self.anim_flip_ = (dir > 0)
	ai.leave_ledge(self)
	self.state_ = "hop_off_ledge"
	self.state_sec_ = 0.0
	self.hop_from_knock_ = false
end

function M.begin_shaft_fall(self, center_wx, start_uy)
	self.chimney_drop_ = false
	self.wx_ = center_wx
	self.uy_ = start_uy
	self.state_ = "shaft_fall"
	self.state_sec_ = 0.0
	self.anim_sec_ = 0.0
	self.aim_latch_done_ = false
	self.rise_tick_sec_ = 0.0
	self.move_dir_ = 0
	self.facing_right_ = false
	self.anim_count_ = 0
	self.anim_pose_ = 4
	self.anim_tick_sec_ = 0.0
end

local function step_hop(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	local off = motion.hop(self.state_sec_)
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
	self.uy_ = self.arc_origin_uy_ + off.y
	if self.state_sec_ + 1e-9 >= motion.kHopDurationSec then
		self:begin_shaft_fall(self.wx_, self.arc_origin_uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec)
	end
end

function M.land_on_floor_from_fall(self)
	self.walk_sec_, self.previous_walk_sec_ = 0.0, 0.0
	ai.chimney_landing(self)
end

-- A lower intact trampoline takes precedence over crossing a floor in the
-- same step. Both searches follow layout order, even with overlapping spans.
local function landing_below(self, ctx, bottom_uy, prev_uy)
	local wx = self.wx_ - kCatLayoutOffsetX
	local shafts, trampolines = ctx.layout.shafts, ctx.trampolines
	for i = 1, min(#shafts, #trampolines) do
		local sh = shafts[i]
		if sh.bottom_floor_uy > bottom_uy + 1.0 and self.uy_ + 1e-6 >= sh.bottom_floor_uy
			and abs(wx - sh.actor_center_wx) <= sh.tramp_w * 0.5 and not trampolines[i]:is_broken() then
			self.shaft_idx_ = i - 1
			return trampolines[i]
		end
	end
	for _, fl in ipairs(ctx.layout.floors) do
		if fl.uy > bottom_uy + 2.0 and wx >= fl.x_min - 1e-6 and wx <= fl.x_max + 1e-6
			and prev_uy < fl.uy + 1e-6 and self.uy_ + 1e-6 >= fl.uy then
			return nil, fl.uy
		end
	end
end

function M.step_shaft_fall(self, dt_sec, ctx)
	if self.chimney_rest_sec_ > 0.0 then
		ai.step_chimney_rest(self, dt_sec)
		return
	end
	local prev_uy = self.uy_
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	if self.uy_ + 1e-6 >= kFallThroughOutUy then
		local count = self.anim_count_
		self:begin_shaft_fall(rules.kChimneyDropWx, kFallThroughRespawnUy + self.shaft_speed_px_per_sec_ * kSimStepSec)
		self.chimney_drop_ = true
		self.anim_count_ = count
		return
	end
	if self.chimney_drop_ and abs(self.wx_ - rules.kChimneyDropWx) <= 2.0 then
		local landing
		landing, self.shaft_idx_ = layout.drop_landing_uy(ctx.layout, self.wx_ - kCatLayoutOffsetX,
			rules.kChimneySpawnUy, self.shaft_idx_)
		if landing > 0.0 and self.uy_ + 1e-6 >= landing then
			self.uy_ = landing
			self:land_on_floor_from_fall()
			return
		end
	end

	local index = self.shaft_idx_ + 1
	local sh, tr = ctx.layout.shafts[index], ctx.trampolines[index]
	local bottom = sh and sh.bottom_floor_uy or ctx.layout.bottom_floor_uy
	if tr and tr:is_broken() then
		local landing
		tr, landing = landing_below(self, ctx, bottom, prev_uy)
		if landing then
			self.uy_ = landing
			self:land_on_floor_from_fall()
			return
		end
	elseif self.uy_ + 1e-6 < bottom then
		tr = nil
	elseif not tr then
		self.state_ = "trampoline_rise"
		self.state_sec_ = 0.0
		return
	end
	-- Keep the previous pose on the landing step. Start the dip immediately.
	if tr then
		self.dip_path_:begin(tr, true)
		self.state_ = "trampoline_dip"
		self.state_sec_ = 0.0
		self:step_dip(ctx)
	else
		self:advance_fall_anim(dt_sec)
	end
end

local function fall_after_bounce(self, keep_count)
	local count = self.anim_count_
	local uy = 2.0 * floor((self.uy_ + 1e-6) / 2.0)
	self:begin_shaft_fall(self.wx_, uy + self.shaft_speed_px_per_sec_ * kSimStepSec)
	if keep_count then self.anim_count_ = count end
end

function M.step_dip(self, ctx)
	local st = self.dip_path_:step(ctx.trampolines[self.shaft_idx_ + 1], false, self.uy_, true)
	self.uy_ = st.uy
	if st.fell_through then
		fall_after_bounce(self, true)
	elseif st.ended then
		self.state_ = "trampoline_rise"
		self.state_sec_ = 0.0
	end
end

local function begin_ceiling_bounce(self, top_uy, plain, elapsed)
	self.ceil_base_uy_ = self.uy_
	self.ceil_from_plain_rise_ = plain
	self.state_ = "ceiling_bounce"
	self.state_sec_ = elapsed
	if elapsed > 0.0 then
		self.uy_ = self.ceil_base_uy_ + motion.ceiling_bounce_dy(elapsed)
	end
	self:enter_ceiling_bounce_ai(top_uy)
end

local function step_plain_rise(self, dt_sec, ctx)
	local sh = self.shaft_idx_ < #ctx.layout.shafts
		and layout.rise_shaft_view(ctx.layout, self.shaft_idx_, ctx.trampolines)
	local ceiling = self.house_cleared_ and kOpenSkyCeilingUy or (sh and sh.ceiling_bounce_uy)
	-- A known ceiling is tested before motion. Without a shaft the fallback
	-- threshold is tested after motion and the bounce starts next step.
	if ceiling and self.uy_ < ceiling + 1.0 - 1e-6 then
		begin_ceiling_bounce(self, sh and sh.top_floor_uy or ctx.layout.top_floor_uy, true, dt_sec)
		return
	end
	self.uy_ = self.uy_ - self.shaft_speed_px_per_sec_ * dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	self:advance_fall_anim(dt_sec)
	if not sh and self.uy_ <= kCeilingTriggerUy then
		begin_ceiling_bounce(self, ctx.layout.top_floor_uy, true, 0.0)
	end
end

local function step_ceiling_bounce(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	self.uy_ = self.ceil_base_uy_ + motion.ceiling_bounce_dy(self.state_sec_)
	if self.state_sec_ + 1e-9 >= motion.kCeilingBounceDurationSec + kSimStepSec then
		fall_after_bounce(self, self.ceil_from_plain_rise_)
	end
end

function M.begin_aimed_rise(self, dir, ctx)
	dir = ai.rise_direction(self, dir, ctx)
	self.arc_dir_ = (dir >= 0) and 1 or -1
	self.facing_right_ = (self.arc_dir_ > 0)
	self.state_ = "aimed_rise"
	self.state_sec_ = 0.0
	self.aim_latch_done_ = false
	self.rise_tick_sec_ = 0.0
end

local function try_exit(self, sh)
	local whole_uy = floor(self.uy_ + 1e-9)
	for uy = sh.bottom_floor_uy, sh.top_floor_uy - 1e-6, -kFloorSpacing do
		local above = uy - whole_uy
		if above >= 1.0 - 1e-9 and above <= 3.0 + 1e-9 then
			self.uy_ = self.uy_ - (3.0 - above)
			self.catch_floor_uy_ = uy
			self.arc_origin_wx_, self.arc_origin_uy_ = self.wx_, self.uy_
			self.state_sec_ = max(0.0, self.rise_tick_sec_)
			if layout.shaft_has_floor_on_side(sh, self.arc_dir_) then
				self.state_ = "bounce_to_floor"
			else
				self:begin_wall_rebound()
				local center_wx = sh.actor_center_wx + kCatLayoutOffsetX
				local off_center = floor(self.wx_ + 1e-6) - floor(center_wx + 1e-6)
				self.rebound_out_steps_ = clamp(5 - self.arc_dir_ * off_center, 1, 6)
			end
			return true
		end
	end
	return false
end

function M.step_aimed_rise(self, dt_sec, ctx)
	-- Spend the first step facing the exit. Carry any extra time into the rise.
	self.facing_right_ = (self.arc_dir_ > 0)
	local move_dt = dt_sec
	if not self.aim_latch_done_ then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 < kSimStepSec then
			return
		end
		self.aim_latch_done_ = true
		move_dt = max(0.0, self.state_sec_ - kSimStepSec)
		self.state_sec_ = 0.0
		if move_dt <= kTimeEpsilon then
			return
		end
	end
	self.rise_tick_sec_ = self.rise_tick_sec_ + move_dt
	local sh = layout.rise_shaft_view(ctx.layout, self.shaft_idx_, ctx.trampolines)
	local ceiling = sh.ceiling_bounce_uy - 0.5
	while self.rise_tick_sec_ + 1e-9 >= kSimStepSec do
		self.rise_tick_sec_ = self.rise_tick_sec_ - kSimStepSec
		if try_exit(self, sh) then return end
		self.uy_ = self.uy_ - self.shaft_speed_px_per_sec_ * kSimStepSec
		if self.uy_ <= ceiling then break end
	end
	if self.uy_ <= ceiling then
		begin_ceiling_bounce(self, sh.top_floor_uy, false, 0.0)
	end
end

local function exit_blocked(self, doors)
	local gx = floor(self.wx_ - 1.0 + 1e-6)
	local ahead = arshift(self.arc_dir_ < 0 and gx or gx + 15, 3)
	for _, door in ipairs(doors) do
		if not door:is_power() and door:is_closed() and abs(door:floor_uy() - self.catch_floor_uy_) < 6.0
			and rules.door_column(door:hinge_wx()) == ahead then
			return true
		end
	end
	return false
end

function M.step_bounce_to_floor(self, dt_sec, ctx)
	if exit_blocked(self, ctx.doors) then
		self:begin_wall_rebound()
		self:update_live_motion_wall_rebound(dt_sec)
		return
	end
	self.state_sec_ = self.state_sec_ + dt_sec
	local off = motion.bounce(self.state_sec_)
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
	self.uy_ = self.arc_origin_uy_ + off.y
	if self.state_sec_ + 1e-9 >= motion.kBounceDurationSec then
		self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * 18.0
		self.uy_ = self.catch_floor_uy_
		self.move_dir_ = self.arc_dir_
		self.facing_right_ = (self.arc_dir_ > 0)
		self.state_ = "idle"
		self.state_sec_ = 0.0
		self.anim_sec_ = 0.0
		self.walk_sec_, self.previous_walk_sec_ = 0.0, 0.0
		self.anim_count_ = 1
		self.anim_pose_ = 0
		self.anim_tick_sec_ = 0.0
		ai.finish_bounce(self, ctx.layout)
	end
end

function M.begin_wall_rebound(self)
	self.rebound_out_steps_ = 5
	ai.avoid_obstacle(self, self.catch_floor_uy_, -self.arc_dir_)
	if self:is_goro() then self.behind_items_ = false end
	self.state_ = "wall_rebound"
end

-- Move outward for 1-6 steps, hold for one, then retreat for four. Sample
-- the two vertical curves directly so a rebound needs no per-step path.
local kOutDy = { 0, -1, -2, -2, -3, -3, -3 }
local kBackDy = { 0, 1, 1, 2, 3 }

function M.update_live_motion_wall_rebound(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	local out = self.rebound_out_steps_
	local t = self.state_sec_ / kSimStepSec
	local forward = clamp(t, 0, out)
	local back = clamp(t - out - 1, 0, 4)
	local dy = motion.interpolate_1d(kOutDy, forward) + motion.interpolate_1d(kBackDy, back)
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * (forward - back)
	self.uy_ = self.arc_origin_uy_ + dy
	if self.state_sec_ + 1e-9 >= (out + 6) * kSimStepSec then
		local rebound_flip = self.facing_right_
		self:begin_shaft_fall(self.arc_origin_wx_ + self.arc_dir_ * (self.rebound_out_steps_ - 5),
			floor(self.arc_origin_uy_ + 1e-6) + 1.0 + self.shaft_speed_px_per_sec_ * kSimStepSec)
		self.anim_count_ = 0
		self.anim_flip_ = rebound_flip
	end
end

function M.step(self, dt_sec, ctx)
	local st = self.state_
	if st == "hop_off_ledge" then
		step_hop(self, dt_sec)
	elseif st == "shaft_fall" then
		self:step_shaft_fall(dt_sec, ctx)
	elseif st == "trampoline_dip" then
		self.state_sec_ = self.state_sec_ + dt_sec
		self:step_dip(ctx)
	elseif st == "trampoline_rise" then
		step_plain_rise(self, dt_sec, ctx)
	elseif st == "aimed_rise" then
		self:step_aimed_rise(dt_sec, ctx)
	elseif st == "ceiling_bounce" then
		step_ceiling_bounce(self, dt_sec)
	elseif st == "wall_rebound" then
		self:update_live_motion_wall_rebound(dt_sec)
	elseif st == "bounce_to_floor" then
		self:step_bounce_to_floor(dt_sec, ctx)
	end
end

return M
