-- Ground movement, door contact and knockback. The mansion applies the
-- actual press between a player's movement and the end of the stride.
local constants = require "mappy.core.constants"
local rumble = require "mappy.core.rumble_events"
local numeric = require "mappy.support.numeric"
local rules = require "mappy.world.mappy_rules"
local shaft_serves_floor = require("mappy.world.mansion_layout").shaft_serves_floor
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kWalkSpeedPxPerSec = constants.kMappyWalkSpeedPxPerSec
local idiv, imod, clamp = numeric.idiv, numeric.imod, numeric.clamp
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local band = bit.band
local M = {}

local kDoorKnockDx = {
	0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
	30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
}
local kDoorKnockDxSize = #kDoorKnockDx
local kLipPx = 8.0

function M.walk_anim_step(self)
	self.walk_steps_ = self.walk_steps_ + 1
	if imod(self.walk_steps_, 2) == 0 then
		self.walk_pose_ = imod(idiv(self.walk_steps_, 2), 4)
	end
end

local function reset_stride(self, sec)
	self.walk_sec_ = sec
	self.previous_walk_sec_ = self.walk_sec_
	self.walk_from_wx_, self.previous_walk_x_ = nil, nil
end

function M.set_walk_anim(self, step_count, pose)
	self.walk_steps_ = max(0, step_count)
	self.walk_pose_ = pose
	self.walk_step_accum_sec_ = 0.0
	-- Scripted entrances can start partway through the M02 clip.
	reset_stride(self, max(0, self.walk_steps_ - 1) * kSimStepSec)
end

-- Finish the step after a door press can release a blocked move, but before
-- the camera follows. World travel sets the stride even when the camera
-- keeps the player in the same screen column.
function M.finish_walk_step(self, cam)
	local from = self.walk_from_wx_
	self.walk_from_wx_ = nil
	self.previous_walk_sec_ = self.walk_sec_
	self.previous_walk_x_ = nil
	if from and self:is_on_floor() and self.wx_ ~= from then
		self.walk_sec_ = self.walk_sec_ + abs(self.wx_ - from) / kWalkSpeedPxPerSec
		self.previous_walk_x_ = rules.screen_x(cam, from, self.entry_ledge_enabled_)
	end
end

function M.find_floor_segment_at(self, layout, wx, uy)
	for i, f in ipairs(layout.floors) do
		if abs(f.uy - uy) <= 2.0 and wx + 2.0 >= f.x_min and wx - 2.0 <= f.x_max then
			return i - 1
		end
	end
	return -1
end

local function same_floor(self, d)
	return abs(d:floor_uy() - self.uy_) < 6.0
end

-- How many columns the leaf covers beyond the hinge, for a Mappy who stands still. Half open, a leaf
-- that opens right does not count its outer column.
local function standing_reach(d, swing)
	if swing == 0 then return 0 end
	if swing == 1 or swing == 5 then return d:opens_right() and 0 or 1 end
	return 2
end

-- What a door that moves does to him. ahead: columns from the hinge to his front, the way it opens.
local function door_push(d, dir, standing, ahead)
	local swing, opens = d:mappy_swing_frame(), d:opens_right() and 1 or -1
	if standing then
		if opens == dir or ahead > standing_reach(d, swing) or d:shows_power_leaf() then return 0 end
		return swing <= 2 and -dir or dir
	end
	-- A walker passes under the leaf from its second beat until its last.
	if ahead > 1 then return 0 end
	if swing == 5 then return -opens end
	return opens == -dir and swing <= 1 and ahead <= swing and -dir or 0
end

-- A standing preview substitutes only the pressed door. Any other swinging
-- door still participates in the same order as on the live step.
function M.door_knock_dir(self, doors, walk_dir, preview_index, preview_door)
	local standing = walk_dir == 0
	local dir = standing and (self.facing_right_ and 1 or -1) or walk_dir
	local front = rules.front_column(floor(self.wx_ + 1.0 + 1e-6), dir)
	for i, door in ipairs(doors) do
		local d = i == preview_index and preview_door or door
		if same_floor(self, d) and d:mappy_sees_moving() then
			local ahead = (front - rules.door_column(d:hinge_wx())) * (d:opens_right() and 1 or -1)
			local push = ahead >= 0 and door_push(d, dir, standing, ahead) or 0
			if push ~= 0 then return push end
		end
	end
	return 0
end

function M.begin_door_knock(self)
	self.state_ = "door_knockback"
	self.state_sec_ = 0.0
	self.knock_origin_wx_ = self.wx_
	self.moving_visual_ = false
	self.facing_right_ = self.knock_dir_ < 0
	self.pending_rumble_[#self.pending_rumble_ + 1] = rumble.DoorHitMappy
end

function M.can_be_knocked_by_press(self)
	return self.state_ == "on_floor" and not self.moving_visual_
end

-- The original presses before he moves, so a door right in front that opens towards a walker throws
-- him from where the step began.
function M.walker_press_push(self, d)
	if self.state_ ~= "on_floor" or not self.moving_visual_ or not same_floor(self, d)
		or not d:mappy_request_pending() or not d:mappy_sees_moving() then
		return 0
	end
	local dir = self.walk_dir_
	local front = rules.front_column(floor(self.step_from_wx_ + 1.0 + 1e-6), dir)
	return front == rules.door_column(d:hinge_wx()) and door_push(d, dir, false, 0) or 0
end

function M.knock_after_door_press(self, doors)
	for _, d in ipairs(doors) do
		local push = self:walker_press_push(d)
		if push ~= 0 then
			self.wx_, self.knock_dir_ = self.step_from_wx_, push
			self:begin_door_knock()
			return
		end
	end
	if self.state_ == "on_floor" and self.moving_visual_ and self.door_held_col_ >= 0 then
		for _, d in ipairs(doors) do
			if same_floor(self, d) and d:mappy_request_pending()
				and rules.door_column(d:hinge_wx()) == self.door_held_col_ then
				if d:opens_right() == self.facing_right_ then
					self.wx_ = self.door_held_next_wx_
				end
				return
			end
		end
		return
	end
	if not self:can_be_knocked_by_press() then return end
	self.knock_dir_ = self:door_knock_dir(doors, 0)
	if self.knock_dir_ ~= 0 then self:begin_door_knock() end
end

local function hold_at_hinge(self, doors, dir, next_wx)
	local gx = floor(self.wx_ + 1.0 + 1e-6)
	if band(gx, 7) < (dir < 0 and 6 or 2) then return next_wx end
	local front = rules.front_column(gx, dir)
	for _, d in ipairs(doors) do
		if d:is_closed() and same_floor(self, d) and front == rules.door_column(d:hinge_wx()) then
			self.door_held_col_ = front
			self.door_held_next_wx_ = next_wx
			next_wx = self.wx_
		end
	end
	return next_wx
end

-- The scripted entrance uses a private set of trampolines and a fixed
-- takeoff point. It does not settle towards the normal shaft centre.
local function start_entry_jump(self, layout, trampolines)
	self.shaft_idx_ = layout.entry_shaft
	self.arc_origin_wx_ = 442.0
	self.arc_origin_uy_ = self.uy_
	self.arc_dir_ = -1
	self.wx_ = self.arc_origin_wx_
	self.entry_jump_ = true
	local copies = {}
	for i, tr in ipairs(trampolines) do
		copies[i] = tr:copy()
	end
	self.entry_trampolines_ = copies
	self.state_ = "hop_off_ledge"
	self.state_sec_ = 0.0
	self:settle_arc(0.0, 0.0, 0.0)
end

local function leave_floor(self, shaft, wx, dir)
	self.wx_ = wx
	self.arc_origin_wx_ = wx
	self.arc_origin_uy_ = self.uy_
	self.arc_dir_ = dir
	self:start_hop_off_ledge(shaft)
end

local function walk_to(self, layout, dir, next_wx)
	local fl_idx = self:find_floor_segment_at(layout, self.wx_, self.uy_)
	-- Check the whole pixel but keep the full position for the hop.
	local whole = floor(next_wx + 1e-6)
	for _, s in ipairs(layout.shafts) do
		if shaft_serves_floor(s, self.uy_) then
			if dir < 0 and s.has_right_floors
				and self.wx_ >= s.right_ledge_wx - 1e-6 and whole <= s.right_ledge_wx + 1e-6 then
				return leave_floor(self, s, next_wx, -1)
			end
			-- A door can leave him standing on the lip itself.
			local lip = abs(s.bottom_floor_uy - self.uy_) <= 2.0 and kLipPx or 0.0
			if dir > 0 and s.has_left_floors
				and floor(self.wx_ + 1e-6) <= s.left_ledge_wx + lip and whole >= s.left_ledge_wx - 1e-6 then
				return leave_floor(self, s, next_wx, 1)
			end
		end
	end

	if fl_idx >= 0 then
		local fl = layout.floors[fl_idx + 1]
		self.wx_ = clamp(next_wx, fl.x_min, fl.x_max)
		self.floor_index_ = fl_idx
	else
		self.wx_ = next_wx
	end
	self.walk_dir_ = dir
end

function M.step_walk(self, dt_sec, dir, layout, doors, trampolines)
	-- A turn counts at once.
	-- Nothing throws him back from a run on adrenaline.
	local run_speed = self.run_speed_px_per_sec_
	self.knock_dir_ = run_speed and 0 or self:door_knock_dir(doors, dir)
	if self.knock_dir_ ~= 0 then
		self:begin_door_knock()
		return
	end
	if dir == 0 then
		self.moving_visual_ = false
		self.walk_pose_ = rules.kStandPose
		return
	end
	self.facing_right_ = (dir > 0)
	self.step_from_wx_ = self.wx_
	self.moving_visual_ = true
	-- A fresh spawn establishes the first planted pose at clip time zero.
	self.walk_from_wx_ = self.walk_steps_ > 0 and self.wx_ or nil
	self.walk_step_accum_sec_ = self.walk_step_accum_sec_ + dt_sec
	while self.walk_step_accum_sec_ + kTimeEpsilon >= kSimStepSec do
		self.walk_step_accum_sec_ = self.walk_step_accum_sec_ - kSimStepSec
		self:walk_anim_step()
	end

	local next_wx = self.wx_ + dir * (run_speed or self.walk_speed_px_per_sec_) * dt_sec
	next_wx = hold_at_hinge(self, doors, dir, next_wx)
	if self.entry_ledge_enabled_ and dir < 0 and abs(self.uy_ - layout.bottom_floor_uy) <= 2.0
		and #layout.shafts > 0 and self.wx_ >= 442.0 - 1e-6 and next_wx <= 442.0 + 1e-6 then
		start_entry_jump(self, layout, trampolines)
		return
	end
	walk_to(self, layout, dir, next_wx)
end

local function knock_wx(self, step)
	local dx = kDoorKnockDx[min(step + 1, kDoorKnockDxSize)]
	return self.knock_origin_wx_ + self.knock_dir_ * dx
end

function M.thrown_lead_wx(self)
	if self.state_ ~= "door_knockback" then return self.wx_ end
	return knock_wx(self, rules.step_at(self.state_sec_ + kSimStepSec))
end

-- Reaching the lip exactly starts a hop, except on the last sample of
-- knockback. On that sample the player must actually pass the edge.
local function knocked_off(s, dir, from, wx, last)
	if dir < 0 and s.has_right_floors and from > s.right_ledge_wx + 1e-6 then
		if last then return wx < s.right_ledge_wx - 1e-6 end
		return wx <= s.right_ledge_wx + 1e-6
	end
	if dir > 0 and s.has_left_floors and from < s.left_ledge_wx - 1e-6 then
		-- To the right only a whole pixel past the edge counts then.
		if last then return floor(wx + 1e-6) > s.left_ledge_wx end
		return wx >= s.left_ledge_wx - 1e-6
	end
	return false
end

function M.stand_after_knock(self)
	self.state_ = "on_floor"
	self.state_sec_ = 0.0
	self.moving_visual_ = false
	self.walk_pose_ = rules.kStandPose
	self.walk_steps_ = 1
	reset_stride(self, 0.0)
end

-- Return true only when normal input should resume in this same update.
function M.step_knockback(self, dt_sec, layout)
	self.state_sec_ = self.state_sec_ + dt_sec
	local step = rules.step_at(self.state_sec_)
	local from = self.wx_
	self.wx_ = knock_wx(self, step)
	if step >= kDoorKnockDxSize then
		M.stand_after_knock(self)
		return true
	end
	local last = step == kDoorKnockDxSize - 1
	for _, s in ipairs(layout.shafts) do
		if shaft_serves_floor(s, self.uy_) and knocked_off(s, self.knock_dir_, from, self.wx_, last) then
			-- Thrown right beside a trampoline of this very floor he comes to a stand on its lip.
			if self.knock_dir_ > 0 and abs(s.bottom_floor_uy - self.uy_) <= 2.0 then
				M.stand_after_knock(self)
				break
			end
			self.facing_right_ = false
			self.knock_hop_ = true
			leave_floor(self, s, self.wx_, self.knock_dir_)
			break
		end
	end
	return false
end

return M
