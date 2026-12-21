-- Port of reimpl/src/world/gosenzo_actor.hpp / gosenzo_actor.cpp: the hurry-up pursuer coin.
-- State is the C++ state_name text. update() returns mappy_caught_out (the C++ out reference:
-- pass its value in, get it back, set when caught).

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"
local mansion_layout = require "mappy.world.mansion_layout"
local trampoline_mod = require "mappy.world.trampoline"

local kSimStepSec, kTimeEpsilon, kRefW = constants.kSimStepSec, constants.kTimeEpsilon, constants.kRefW
local idiv, imod, clamp = numeric.idiv, numeric.imod, numeric.clamp
local floor, abs, min = math.floor, math.abs, math.min
local shaft_serves_floor = mansion_layout.shaft_serves_floor
local drop_landing_uy = mansion_layout.drop_landing_uy
local TrampolineDipPath = trampoline_mod.TrampolineDipPath

local function pts(list)
	local out = {}
	for i, p in ipairs(list) do
		out[i] = { x = p[1], y = p[2] }
	end
	return out
end

local kHopArc = pts({
	{ 0.0, 0.0 },
	{ 1.0, 0.0 }, { 1.0, -1.0 }, { 1.0, -2.0 }, { 2.0, -3.0 }, { 2.0, -4.0 },
	{ 3.0, -5.0 }, { 4.0, -6.0 }, { 5.0, -6.0 }, { 6.0, -7.0 }, { 7.0, -7.0 },
	{ 8.0, -7.0 }, { 9.0, -7.0 }, { 10.0, -7.0 }, { 11.0, -6.0 }, { 12.0, -6.0 },
	{ 13.0, -5.0 }, { 14.0, -4.0 }, { 14.0, -3.0 }, { 15.0, -2.0 }, { 15.0, -1.0 },
	{ 15.0, 0.0 },
})
local kBounceArc = pts({
	{ 0.0, 0.0 },
	{ 1.0, -1.0 }, { 2.0, -2.0 }, { 3.0, -2.0 }, { 4.0, -3.0 }, { 5.0, -3.0 },
	{ 6.0, -4.0 }, { 7.0, -4.0 }, { 8.0, -4.0 }, { 9.0, -4.0 }, { 10.0, -4.0 },
	{ 11.0, -4.0 }, { 12.0, -3.0 }, { 13.0, -3.0 }, { 14.0, -3.0 }, { 15.0, -2.0 },
	{ 16.0, -1.0 }, { 16.0, 0.0 }, { 17.0, 1.0 }, { 17.0, 2.0 },
})
local kCeilingBounceDy = { 0.0, -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0 }

local kChimneyDropWx = 220.0
local kChimneySpawnUy = 16.0
local kTopDefaultFloorUy = 80.0
local kBottomFloorUy = 240.0
local kFloorSpacing = 32.0
local kHopDurationSec = 21.0 * kSimStepSec
local kBounceDurationSec = 20.0 * kSimStepSec
local kCeilingBounceDurationSec = 11.0 * kSimStepSec
local kTrapLandingWaitSteps = 60
local kInitialStandWaitSteps = 255
local kFloorCatchDy = 2.0
local kShaftCatchDy = 4.0
local kCeilingToFloorUy = 4.0

local function interpolate_1d(samples, sample_pos)
	local n = #samples
	local clamped = clamp(sample_pos, 0.0, n - 1)
	local i0 = floor(clamped)
	if i0 + 1 >= n then
		return samples[n]
	end
	local frac = clamped - i0
	return samples[i0 + 1] + (samples[i0 + 2] - samples[i0 + 1]) * frac
end

local function interpolate_2d(samples, sample_pos)
	local n = #samples
	local clamped = clamp(sample_pos, 0.0, n - 1)
	local i0 = floor(clamped)
	if i0 + 1 >= n then
		return samples[n]
	end
	local frac = clamped - i0
	local a, b = samples[i0 + 1], samples[i0 + 2]
	return { x = a.x + (b.x - a.x) * frac, y = a.y + (b.y - a.y) * frac }
end

local function shaft_has_floor_on_side(sh, dir)
	if dir < 0 then
		return sh.has_left_floors
	end
	return sh.has_right_floors
end

local function find_ledge_shaft(layout, wx, uy, move_dir)
	for _, s in ipairs(layout.shafts) do
		if shaft_serves_floor(s, uy) then
			if move_dir < 0 and s.has_right_floors and abs(wx - (s.right_ledge_wx + 1.0)) <= 3.0 then
				return s
			end
			if move_dir > 0 and s.has_left_floors and abs(wx - (s.left_ledge_wx + 1.0)) <= 3.0 then
				return s
			end
		end
	end
	return nil
end

local function find_exit_floor_segment(layout, sh, dir, target_uy)
	if not shaft_has_floor_on_side(sh, dir) then
		return -1
	end
	for i, f in ipairs(layout.floors) do
		if not (abs(f.uy - target_uy) > 2.0) then
			if dir < 0 and abs(f.x_max - sh.left_ledge_wx) <= 4.0 then
				return i - 1
			end
			if dir > 0 and abs(f.x_min - sh.right_ledge_wx) <= 4.0 then
				return i - 1
			end
		end
	end
	return -1
end

local GosenzoActor = {}
GosenzoActor.__index = GosenzoActor

function GosenzoActor.new()
	local g = setmetatable({ dip_path_ = TrampolineDipPath.new(), trap_land_uy_ = 240.0 }, GosenzoActor)
	g:reset()
	g.walk_speed_px_per_sec_ = 0.0
	g.shaft_speed_px_per_sec_ = 0.0
	return g
end

function GosenzoActor:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	c.dip_path_ = self.dip_path_:copy()
	return setmetatable(c, GosenzoActor)
end

function GosenzoActor:reset()
	self.state_ = "inactive"
	self.wx_ = kChimneyDropWx
	self.uy_ = kChimneySpawnUy
	self.walk_speed_px_per_sec_ = 1.125 / kSimStepSec
	self.shaft_speed_px_per_sec_ = 2.125 / kSimStepSec
	self.move_dir_ = -1
	self.facing_right_ = false
	self.chimney_drop_ = false
	self.state_sec_ = 0.0
	self.anim_sec_ = 0.0
	self.shaft_idx_ = 2
	self.arc_origin_wx_ = 0.0
	self.arc_origin_uy_ = kTopDefaultFloorUy
	self.arc_dir_ = 1
	self.target_floor_uy_ = kTopDefaultFloorUy
	self.dip_start_uy_ = kBottomFloorUy
	self.dip_duration_sec_ = 0.0
	self.ceil_base_uy_ = 76.0
	self.wait_steps_ = 0
	self.anim_steps_ = 0
	self.anim_pose_ = 4
	self.anim_flip_ = false
	self.rise_aim_dir_ = 0
	self.skip_wait_step_ = false
	self.ceiling_exit_ = false
	self.ceiling_exit_uy_ = kTopDefaultFloorUy
end

function GosenzoActor:is_walking() return self.state_ == "walk" end
function GosenzoActor:move_dir() return self.move_dir_ end
function GosenzoActor:is_active() return self.state_ ~= "inactive" end
function GosenzoActor:state() return self.state_ end
function GosenzoActor:state_name() return self.state_ end
function GosenzoActor:wx() return self.wx_ end
function GosenzoActor:uy() return self.uy_ end

function GosenzoActor:count_wait_step()
	if self.wait_steps_ > 0 then
		self.wait_steps_ = self.wait_steps_ - 1
	end
end

function GosenzoActor:advance_fall_anim()
	self:count_wait_step()
	self.anim_steps_ = self.anim_steps_ + 1
	if imod(self.anim_steps_, 2) == 0 then
		self.anim_pose_ = 4 + imod(idiv(self.anim_steps_, 4), 2)
		self.anim_flip_ = false
	end
end

function GosenzoActor:advance_walk_anim()
	self.anim_steps_ = self.anim_steps_ + 1
	if imod(self.anim_steps_, 2) == 0 then
		self.anim_pose_ = imod(idiv(self.anim_steps_, 2), 4)
		self.anim_flip_ = (self.move_dir_ > 0)
	end
end

function GosenzoActor:spawn(wx, uy, walk, shaft)
	self:reset()
	self.wx_ = wx
	self.uy_ = uy
	self.walk_speed_px_per_sec_ = walk
	self.shaft_speed_px_per_sec_ = shaft
	self.wait_steps_ = kInitialStandWaitSteps
	self:enter_chimney_drop()
end

function GosenzoActor:enter_chimney_drop()
	self.wx_ = kChimneyDropWx
	self.uy_ = kChimneySpawnUy
	self.state_ = "shaft_fall"
	self.chimney_drop_ = true
	self.shaft_idx_ = 2
	self.state_sec_ = 0.0
	self.anim_sec_ = 0.0
	self.anim_pose_ = 4
	self.anim_flip_ = false
end

function GosenzoActor:begin_trap_fall(land_uy)
	if self.state_ ~= "walk" then
		return
	end
	self.state_ = "trap_fall"
	self.state_sec_ = 0.0
	self.trap_land_uy_ = land_uy
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec
end

function GosenzoActor:test_place_walking(wx, uy, dir)
	self.wx_ = wx
	self.uy_ = uy
	self.move_dir_ = (dir >= 0) and 1 or -1
	self.facing_right_ = (self.move_dir_ > 0)
	self.state_ = "walk"
	self.state_sec_ = 0.0
	self.chimney_drop_ = false
	self.wait_steps_ = 0
	self.anim_pose_ = 4
	self.anim_flip_ = false
	self.rise_aim_dir_ = 0
	self.skip_wait_step_ = false
end

function GosenzoActor:find_floor_at(layout, wx, uy)
	for _, fl in ipairs(layout.floors) do
		if abs(fl.uy - uy) <= 2.0 and wx + 2.0 >= fl.x_min + 1.0 and wx - 2.0 <= fl.x_max + 1.0 then
			return fl
		end
	end
	return nil
end

function GosenzoActor:update(dt_sec, layout, doors, trampolines, mappy_wx, mappy_uy, mappy_in_air, mappy_caught_out)
	if self.state_ == "inactive" or dt_sec <= 0.0 then
		return mappy_caught_out
	end
	if self.state_ ~= "stand" then
		local dy_tol = (self.state_ == "walk") and kFloorCatchDy or kShaftCatchDy
		local dy = floor(mappy_uy + 1e-6) - floor(self.uy_ + 1e-6)
		local dx = (floor(mappy_wx + 1e-6) + 1.0) - floor(self.wx_ + 1e-6)
		if abs(dy) <= dy_tol and abs(dx) <= 4.0 then
			mappy_caught_out = true
		end
	end

	local st = self.state_
	if st == "stand" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.skip_wait_step_ then
			self.skip_wait_step_ = false
			return mappy_caught_out
		end
		self:count_wait_step()
		if self.wait_steps_ == 0 then
			self.move_dir_ = (mappy_wx >= self.wx_) and 1 or -1
			self.facing_right_ = (self.move_dir_ > 0)
			self.state_ = "walk"
			self.state_sec_ = 0.0
		end
	elseif st == "walk" then
		self:step_walk(dt_sec, layout, doors, mappy_wx, mappy_uy)
	elseif st == "trap_fall" then
		self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		if self.uy_ + 1e-9 >= self.trap_land_uy_ then
			self.uy_ = self.trap_land_uy_
			self.state_ = "stand"
			self.state_sec_ = 0.0
			self.wait_steps_ = kTrapLandingWaitSteps
			self.skip_wait_step_ = true
			return mappy_caught_out
		end
		self:count_wait_step()
	elseif st == "hop_off_ledge" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local t = min(1.0, self.state_sec_ / kHopDurationSec)
		local off = interpolate_2d(kHopArc, t * (#kHopArc - 1))
		self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
		self.uy_ = self.arc_origin_uy_ + off.y
		if self.state_sec_ + 1e-9 >= kHopDurationSec then
			self.uy_ = self.arc_origin_uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec
			self.chimney_drop_ = false
			self.state_ = "shaft_fall"
			self.state_sec_ = 0.0
			self.anim_sec_ = kSimStepSec
			self.anim_steps_ = 0
			self.anim_pose_ = 4
			self.anim_flip_ = (self.arc_dir_ > 0)
		end
	elseif st == "shaft_fall" then
		self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		local chimney_floor_uy = -1.0
		if self.chimney_drop_ then
			chimney_floor_uy, self.shaft_idx_ = drop_landing_uy(layout, self.wx_, kChimneySpawnUy, self.shaft_idx_)
			if chimney_floor_uy < 0.0 then
				self.chimney_drop_ = false
			end
		end
		if self.chimney_drop_ and self.uy_ >= chimney_floor_uy then
			self.uy_ = chimney_floor_uy
			self.chimney_drop_ = false
			self.state_ = "stand"
			self.state_sec_ = 0.0
			self.skip_wait_step_ = true
			self.ceiling_exit_ = false
			return mappy_caught_out
		end
		local prev_wait, prev_anim, prev_pose, prev_flip = self.wait_steps_, self.anim_steps_, self.anim_pose_, self.anim_flip_
		self:advance_fall_anim()

		local shaft_bottom_uy = (self.shaft_idx_ < #layout.shafts) and layout.shafts[self.shaft_idx_ + 1].bottom_floor_uy
			or layout.bottom_floor_uy
		if self.uy_ >= shaft_bottom_uy then
			local pit_broken = self.shaft_idx_ < #trampolines and trampolines[self.shaft_idx_ + 1]:is_broken()
			if pit_broken then
				if self.uy_ >= shaft_bottom_uy + 16.0 then
					self:enter_chimney_drop()
				end
				return mappy_caught_out
			end
			self.wait_steps_ = prev_wait
			self.anim_steps_ = prev_anim
			self.anim_pose_ = prev_pose
			self.anim_flip_ = prev_flip
			self.state_sec_ = 0.0
			if self.shaft_idx_ < #trampolines then
				self.dip_path_:begin(trampolines[self.shaft_idx_ + 1], false)
				self.state_ = "trampoline_dip"
				self:step_dip(trampolines)
			else
				self.state_ = "trampoline_rise"
			end
		end
	elseif st == "trampoline_dip" then
		self.state_sec_ = self.state_sec_ + dt_sec
		self:step_dip(trampolines)
	elseif st == "trampoline_rise" then
		local prev_uy = self.uy_
		local known = self.shaft_idx_ < #layout.shafts
		if known and self.rise_aim_dir_ == 0 then
			local sh = layout.shafts[self.shaft_idx_ + 1]
			local want_aim
			if self.ceiling_exit_ then
				want_aim = prev_uy <= self.ceiling_exit_uy_ + 2.0
			else
				want_aim = floor(mappy_uy + 1e-6) >= floor(prev_uy + 1e-6)
			end
			if want_aim then
				local want_dir = (mappy_wx >= self.wx_) and 1 or -1
				if not shaft_has_floor_on_side(sh, want_dir) then
					want_dir = -want_dir
				end
				self.rise_aim_dir_ = want_dir
				return mappy_caught_out
			end
		end
		if known and self.rise_aim_dir_ ~= 0 then
			local sh = layout.shafts[self.shaft_idx_ + 1]
			local f = 0
			while sh.bottom_floor_uy - kFloorSpacing * f >= sh.top_floor_uy - 1e-6 do
				local fl_uy = sh.bottom_floor_uy - f * kFloorSpacing
				if prev_uy <= fl_uy - 0.5 and prev_uy >= fl_uy - 4.0 then
					local want_dir = self.rise_aim_dir_
					local fl_idx = find_exit_floor_segment(layout, sh, want_dir, fl_uy)
					if fl_idx < 0 then
						want_dir = -want_dir
						fl_idx = find_exit_floor_segment(layout, sh, want_dir, fl_uy)
					end
					if fl_idx >= 0 then
						self.target_floor_uy_ = fl_uy
						self.arc_origin_wx_ = self.wx_
						self.arc_origin_uy_ = fl_uy - 3.0
						self.uy_ = self.arc_origin_uy_
						self.arc_dir_ = want_dir
						self.facing_right_ = (self.arc_dir_ > 0)
						self.state_ = "bounce_to_floor"
						self.state_sec_ = 0.0
						self.rise_aim_dir_ = 0
						return mappy_caught_out
					end
				end
				f = f + 1
			end
		end
		self.uy_ = self.uy_ - self.shaft_speed_px_per_sec_ * dt_sec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		if self.rise_aim_dir_ == 0 then
			self:advance_fall_anim()
		end
		if known then
			local sh = layout.shafts[self.shaft_idx_ + 1]
			if self.uy_ <= sh.ceiling_bounce_uy then
				self.ceiling_exit_ = true
				self.ceiling_exit_uy_ = sh.ceiling_bounce_uy + kCeilingToFloorUy
				self.ceil_base_uy_ = self.uy_
				self.state_ = "ceiling_bounce"
				self.state_sec_ = 0.0
				self.rise_aim_dir_ = 0
			end
		end
	elseif st == "ceiling_bounce" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local t = min(1.0, self.state_sec_ / kCeilingBounceDurationSec)
		self.uy_ = self.ceil_base_uy_ + interpolate_1d(kCeilingBounceDy, t * (#kCeilingBounceDy - 1))
		if self.state_sec_ + 1e-9 >= kCeilingBounceDurationSec + kSimStepSec then
			self.uy_ = 2.0 * floor((self.uy_ + 1e-6) / 2.0) + self.shaft_speed_px_per_sec_ * kSimStepSec
			self.chimney_drop_ = false
			self.state_ = "shaft_fall"
			self.state_sec_ = 0.0
			self.anim_pose_ = 4
			self.anim_flip_ = false
		end
	elseif st == "bounce_to_floor" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local step = self.state_sec_ / kSimStepSec
		local off = interpolate_2d(kBounceArc, step)
		self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
		self.uy_ = self.arc_origin_uy_ + off.y
		if self.state_sec_ + 1e-9 >= kBounceDurationSec then
			self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * 18.0
			self.uy_ = self.target_floor_uy_
			self.move_dir_ = self.arc_dir_
			self.facing_right_ = (self.move_dir_ > 0)
			self.state_ = "walk"
			self.state_sec_ = 0.0
			self.anim_steps_ = 0
			self.anim_pose_ = 0
			self.anim_flip_ = (self.arc_dir_ > 0)
			self.ceiling_exit_ = false
		end
	end
	return mappy_caught_out
end

function GosenzoActor:step_walk(dt_sec, layout, doors, mappy_wx, mappy_uy)
	local fl = self:find_floor_at(layout, self.wx_, self.uy_)
	if abs(mappy_uy - self.uy_) <= kFloorCatchDy then
		self.move_dir_ = (mappy_wx >= self.wx_) and 1 or -1
	end
	self.facing_right_ = (self.move_dir_ > 0)

	local whole_wx = floor(self.wx_ + 1e-6)
	local probe_wx = (self.move_dir_ < 0) and whole_wx or (whole_wx + 15.0)
	for _, d in ipairs(doors) do
		if not (abs(d:floor_uy() - self.uy_) > 2.0) then
			local hinge = d:hinge_wx()
			if d:is_closed() and probe_wx >= hinge - 0.5 and probe_wx < hinge + 7.5 then
				d:open()
			end
		end
	end

	self.wx_ = self.wx_ + self.move_dir_ * self.walk_speed_px_per_sec_ * dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	self:advance_walk_anim()

	if fl ~= nil then
		local min_wx = fl.x_min + 1.0
		local max_wx = fl.x_max + 1.0
		if (self.move_dir_ < 0 and floor(self.wx_ + 1e-6) <= min_wx) or (self.move_dir_ > 0 and self.wx_ + 1e-6 >= max_wx) then
			local sh = find_ledge_shaft(layout, self.wx_, self.uy_, self.move_dir_)
			if sh ~= nil then
				self.shaft_idx_ = sh.id
				self.arc_origin_wx_ = self.wx_
				self.arc_origin_uy_ = self.uy_
				self.arc_dir_ = self.move_dir_
				self.state_ = "hop_off_ledge"
				self.state_sec_ = 0.0
				return
			end
			self.wx_ = clamp(self.wx_, min_wx, max_wx)
			self.move_dir_ = -self.move_dir_
			self.facing_right_ = (self.move_dir_ > 0)
		end
	end
end

function GosenzoActor:step_dip(trampolines)
	local st = self.dip_path_:step(trampolines[self.shaft_idx_ + 1], false, self.uy_)
	self.uy_ = st.uy
	if st.ended then
		self.state_ = "trampoline_rise"
		self.state_sec_ = 0.0
		self.rise_aim_dir_ = 0
	end
end

function GosenzoActor:emit_draw(out, cam)
	local st = self.state_
	if st == "inactive" then
		return
	end
	if st == "shaft_fall" and self.chimney_drop_ and self.anim_sec_ < kTimeEpsilon then
		return
	end
	local sx = cam:sprite_to_screen_x(floor(self.wx_ + 1e-6) + 1.0)
	if sx + 16.0 <= 0.0 or sx >= kRefW then
		return
	end
	local sp, flip_h = 0, false
	if st == "walk" then
		sp, flip_h = self.anim_pose_, self.anim_flip_
	elseif st == "hop_off_ledge" or st == "bounce_to_floor" then
		sp, flip_h = 7, (self.arc_dir_ > 0)
	elseif st == "stand" or st == "shaft_fall" or st == "trap_fall" or st == "trampoline_dip" then
		sp, flip_h = self.anim_pose_, self.anim_flip_
	elseif st == "trampoline_rise" then
		if self.rise_aim_dir_ ~= 0 then
			sp, flip_h = 7, (self.rise_aim_dir_ > 0)
		else
			sp, flip_h = self.anim_pose_, false
		end
	elseif st == "ceiling_bounce" then
		sp, flip_h = self.anim_pose_, false
	end
	local cmd = draw_commands.image_cmd()
	cmd.image = "sprites/gosenzo"
	cmd.frame_index = sp
	cmd.frame_w = 16
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(floor(self.uy_ + 1e-6))
	cmd.flip_h = flip_h
	out.sprites[#out.sprites + 1] = cmd
end

return GosenzoActor
