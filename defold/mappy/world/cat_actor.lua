-- the cats (Meowky and Goro), scripted
-- for the how-to and live with the game's brain and motion.
-- Enums are the C++ names as text: kind "meowky"/"goro", control "scripted"/"live", role
-- "chaser"/"roamer"/"patrol", state = state_name() text, goal snake_case of AiGoal.
-- The live context is a table (see update_live): its out fields (mappy_caught_out,
-- door_knock_bonus_out, goro_surprise_bonus_out, caught_by_cat, caught_cat_wx/uy) are
-- written here and read back by the caller.

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"
local motion = require "mappy.world.enemy_motion"
local mansion_layout = require "mappy.world.mansion_layout"
local trampoline_mod = require "mappy.world.trampoline"

local kSimStepSec, kTimeEpsilon, kRefW = constants.kSimStepSec, constants.kTimeEpsilon, constants.kRefW
local idiv, imod, clamp = numeric.idiv, numeric.imod, numeric.clamp
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local band, arshift = bit.band, bit.arshift
local effective_rise_shaft = mansion_layout.effective_rise_shaft
local shaft_serves_floor = mansion_layout.shaft_serves_floor
local drop_landing_uy = mansion_layout.drop_landing_uy
local TrampolineDipPath = trampoline_mod.TrampolineDipPath

local kScriptedKnockbackDx = {
	0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
	30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
}
local kLiveKnockbackDx = kScriptedKnockbackDx

local kWallReboundPath = motion.points({
	{ 0.0, 0.0 },
	{ 1.0, -1.0 }, { 2.0, -2.0 }, { 3.0, -2.0 }, { 4.0, -3.0 }, { 5.0, -3.0 },
	{ 5.0, -3.0 },
	{ 4.0, -2.0 }, { 3.0, -2.0 }, { 2.0, -1.0 }, { 1.0, 0.0 },
})

local kScriptedWalkSpeedPxPerSec = 1.0 / kSimStepSec
local kMeowkyWalkSpeedPxPerSec = constants.kMeowkyWalkSpeedPxPerSec
local kGameOverWalkSpeedPxPerSec = 1.5 / kSimStepSec
local kMeowkyShaftSpeedPxPerSec = 1.875 / kSimStepSec
local kGoroWalkSpeedPxPerSec = constants.kGoroWalkSpeedPxPerSec
local kGoroShaftSpeedPxPerSec = 2.0 / kSimStepSec
local kWaveCarrySpeedPxPerSec = 1.25 / kSimStepSec

local kScriptedSweepDurationSec = 83.0 * kSimStepSec
local kKnockbackDurationSec = 14.0 * kSimStepSec
local kStunDurationSec = 180.0 * kSimStepSec
local kBlinkDurationSec = 45.0 * kSimStepSec
local kBellStunSec = 211.0 * kSimStepSec
local kTrapStunSec = 210.0 * kSimStepSec
local kTrapStunnedFrame = 8
local kGoroItemHideSec = 120.0 * kSimStepSec
local kGoroSurpriseSec = 90.0 * kSimStepSec
local kGoroSignOffset = 8.0
local kGoroSurpriseFrame = 10
local kGoroSignFrame = 11
local kGoroSignWalkFrame = 12
local kGoroChimneyRestSec = 256.0 * kSimStepSec

local kChimneyDropWx = 221.0
-- All four roof openings and the central trampoline share this world axis.
local kRoofCenterWx = 228.0
local kRoofTopUy, kRoofBottomUy = 24.0, 64.0
local kChimneySpawnUy = 16.0
local kFallThroughOutUy = 256.0
local kFallThroughRespawnUy = 32.0
local kChimneyDropPoseCount = 1
local kTopFloorUy = 80.0
local kBottomFloorUy = 240.0
local kFloorSpacing = 32.0
local kCeilingToFloorUy = 4.0
local kCeilingTriggerUy = 75.5
local kOpenSkyCeilingUy = 40.0
local kCatLayoutOffsetX = 2.0

-- Returns scan (0, 1, 2) and the item's x.
local function scan_goro_items(wx, uy, items)
	for _, inst in ipairs(items) do
		if not inst.collected and not (abs(inst.def.uy - uy) > 2.0) then
			local dx = floor(wx + 1e-6) - inst.def.wx
			if abs(dx) <= 2.5 then
				return 2, inst.def.wx
			end
			if abs(dx) <= 16.5 then
				return 1, inst.def.wx
			end
		end
	end
	return 0, 0.0
end

local function col_of(x)
	return floor(x / 8.0 + 1e-6)
end

local function front_on_open_leaf(d, wx, move_dir)
	local gx = floor(wx - 1.0 + 1e-6)
	local hinge_col = col_of(d:hinge_wx())
	if d:opens_right() then
		local front_col = arshift(gx + 15, 3)
		return move_dir > 0 and (front_col == hinge_col + 1 or front_col == hinge_col + 2)
	end
	local front_col = arshift(gx, 3)
	return move_dir < 0 and (front_col == hinge_col - 1 or front_col == hinge_col - 2)
end

local CatActor = {}
CatActor.__index = CatActor

function CatActor.new()
	local c = setmetatable({
		-- members reset() leaves alone, with their C++ defaults
		frozen_frame_ = 0,
		frozen_flip_ = false,
		trap_land_uy_ = 240.0,
		trap_landed_ = false,
		trap_land_delay_ = false,
		pre_walk_anim_count_ = 0,
		hop_from_knock_ = false,
		step_start_wx_ = 0.0,
		prev_step_start_wx_ = 0.0,
		step_start_walking_ = false,
		prev_step_start_walking_ = false,
		rebound_out_steps_ = 5,
		ceil_from_plain_rise_ = false,
		dip_path_ = TrampolineDipPath.new(),
	}, CatActor)
	c:reset()
	c.walk_speed_px_per_sec_ = 0.0
	c.shaft_speed_px_per_sec_ = 0.0
	c.stun_duration_sec_ = 0.0
	c.goro_hide_duration_sec_ = 0.0
	return c
end

function CatActor:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	c.dip_path_ = self.dip_path_:copy()
	return setmetatable(c, CatActor)
end

function CatActor:reset()
	self.kind_ = "meowky"
	self.control_mode_ = "scripted"
	self.ai_role_ = "chaser"
	self.ai_slot_ = 0
	self.anim_count_ = 0
	self.anim_pose_ = 0
	self.anim_flip_ = false
	self.anim_tick_sec_ = 0.0
	self.state_ = "inactive"

	self.wx_ = 0.0
	self.uy_ = kBottomFloorUy
	self.walk_speed_px_per_sec_ = kScriptedWalkSpeedPxPerSec
	self.shaft_speed_px_per_sec_ = kMeowkyShaftSpeedPxPerSec
	self.stun_duration_sec_ = kStunDurationSec
	self.goro_hide_duration_sec_ = kGoroItemHideSec
	self.float_sec_ = 0.0
	self.frozen_act_, self.frozen_sec_, self.frozen_right_ = nil, nil, nil
	self.surprise_sec_ = 0.0
	self.sign_wx_ = 0.0
	self.sign_uy_ = 0.0
	self.facing_right_ = false
	self.move_dir_ = -1
	self.state_sec_ = 0.0
	self.anim_sec_ = 0.0
	self.walk_sec_, self.previous_walk_sec_ = 0.0, 0.0
	self.sweep_start_wx_ = 0.0

	self.ai_goal_ = "chase_mappy"
	self.obstacle_floor_uy_ = kBottomFloorUy
	self.target_floor_uy_ = kBottomFloorUy
	self.escape_dir_ = 1
	self.patrol_hdir_ = -1
	self.patrol_vdir_ = 1
	self.waiting_for_rise_ = false
	self.waiting_for_ceil_dip_ = false
	self.behind_items_ = false
	self.sitting_pose_ = false
	self.bumped_ = false
	self.hide_timer_sec_ = 0.0
	self.chimney_rest_sec_ = 0.0
	self.chimney_beats_ = 0
	self.chimney_checked_step_ = -1
	self.chimney_drop_ = false
	self.house_cleared_ = false

	self.waiting_door_idx_ = -1
	self.shaft_idx_ = 0
	self.arc_origin_wx_ = 0.0
	self.arc_origin_uy_ = 0.0
	self.arc_dir_ = 1
	self.catch_floor_uy_ = kBottomFloorUy
	self.ceil_base_uy_ = kTopFloorUy
	self.dip_start_uy_ = kBottomFloorUy
	self.dip_duration_sec_ = 0.0
	self.aim_latch_done_ = false
	self.rise_tick_sec_ = 0.0
	self.knock_origin_wx_ = 0.0
	self.knock_dir_ = -1
end

function CatActor:spawn(kind, wx, uy, facing_right)
	self:reset()
	self.kind_ = kind
	self.control_mode_ = "scripted"
	self.state_ = "walk"
	self.wx_ = wx
	self.uy_ = uy
	self.walk_speed_px_per_sec_ = kScriptedWalkSpeedPxPerSec
	self.facing_right_ = facing_right
	self.move_dir_ = facing_right and 1 or -1
end

function CatActor:spawn_live(kind, role, wx, uy, initial_hdir, initial_vdir)
	initial_vdir = initial_vdir or 1
	self:reset()
	self.kind_ = kind
	self.control_mode_ = "live"
	self.ai_role_ = role
	self.wx_ = wx
	self.uy_ = uy
	self.walk_speed_px_per_sec_ = (kind == "goro") and kGoroWalkSpeedPxPerSec or kMeowkyWalkSpeedPxPerSec
	self.shaft_speed_px_per_sec_ = (kind == "goro") and kGoroShaftSpeedPxPerSec or kMeowkyShaftSpeedPxPerSec
	self.move_dir_ = (initial_hdir > 0) and 1 or ((initial_hdir < 0) and -1 or 0)
	self.facing_right_ = false
	self.state_ = (self.move_dir_ ~= 0) and "walk" or "idle"
	self.patrol_hdir_ = (self.move_dir_ ~= 0) and self.move_dir_ or -1
	self.patrol_vdir_ = (initial_vdir >= 0) and 1 or -1
	self.target_floor_uy_ = uy
	self.ai_goal_ = (kind == "goro") and "patrol" or "chase_mappy"
end

function CatActor:set_ai_slot(slot) self.ai_slot_ = slot end

function CatActor:configure_tuning(walk, shaft, stun_hide_sec)
	self.walk_speed_px_per_sec_ = walk
	self.shaft_speed_px_per_sec_ = shaft
	self.stun_duration_sec_ = stun_hide_sec
	self.goro_hide_duration_sec_ = kGoroItemHideSec
end

function CatActor:boost_walk_speed(add)
	self.walk_speed_px_per_sec_ = self.walk_speed_px_per_sec_ + add
end

function CatActor:take_trap_landing()
	local landed = self.trap_landed_
	self.trap_landed_ = false
	return landed
end

function CatActor:is_walking() return self.state_ == "walk" and self.move_dir_ ~= 0 end
function CatActor:is_active() return self.state_ ~= "inactive" end
function CatActor:is_live_ai() return self.control_mode_ == "live" end
function CatActor:is_knockable() return self.state_ == "idle" or self.state_ == "walk" end
function CatActor:is_swept() return self.state_ == "swept_by_wave" or self.state_ == "chimney_wait" end
function CatActor:is_wave_carried() return self.state_ == "swept_by_wave" end
function CatActor:is_chimney_waiting() return self.state_ == "chimney_wait" end
function CatActor:is_bell_stunned() return self.state_ == "bell_stunned" end
function CatActor:draws_behind_items() return self.behind_items_ end
function CatActor:is_goro() return self.kind_ == "goro" end
function CatActor:kind_name() return self.kind_ end
function CatActor:state() return self.state_ end
function CatActor:state_name() return self.state_ end
function CatActor:wx() return self.wx_ end
function CatActor:uy() return self.uy_ end
function CatActor:move_dir() return self.move_dir_ end
function CatActor:facing_right() return self.facing_right_ end
function CatActor:is_hiding()
	return self.ai_goal_ == "hiding_behind_item" or self.ai_goal_ == "surprised_behind_item"
end
function CatActor:is_sitting() return self.sitting_pose_ end
function CatActor:is_surprised() return self.ai_goal_ == "surprised_behind_item" end

function CatActor:hit_by_door(dir, walked_in)
	if self.state_ == "inactive" or self:is_swept() then
		return
	end
	self.knock_dir_ = (dir >= 0) and 1 or -1
	self.knock_origin_wx_ = self.wx_
	self.state_sec_ = 0.0
	self.behind_items_ = false
	self.sitting_pose_ = false

	if self.control_mode_ == "scripted" then
		self.move_dir_ = self.knock_dir_
		self.state_ = "door_knockback"
		self.wx_ = self.knock_origin_wx_ + self.knock_dir_
		return
	end

	self.facing_right_ = (self.knock_dir_ < 0)
	self.move_dir_ = self.knock_dir_
	self.state_ = "door_knockback"
	if walked_in then
		self.state_sec_ = 0.0
	else
		self.wx_ = self.knock_origin_wx_ + self.knock_dir_ * 1.0
		self.state_sec_ = kSimStepSec
	end
	self.obstacle_floor_uy_ = self.uy_
	self.escape_dir_ = -self.knock_dir_
	if self.kind_ == "goro" then
		self.patrol_hdir_ = -self.knock_dir_
		self.target_floor_uy_ = self.uy_
		self.waiting_for_rise_ = true
		self.ai_goal_ = "patrol"
	else
		self.ai_goal_ = "avoid_obstacle_floor"
		self.waiting_for_rise_ = true
	end
end

function CatActor:knock_by_shut_press(d)
	if self.control_mode_ ~= "live" or self.state_ ~= "walk" or not self.step_start_walking_
		or not self.prev_step_start_walking_ or d:is_power() or abs(d:floor_uy() - self.uy_) > 2.0 then
		return 0
	end
	local shut_dir = d:opens_right() and -1 or 1
	local hinge = d:hinge_wx()
	if self.move_dir_ ~= shut_dir then
		local swung = d:has_swung_shut() or (d:takes_shut_step_now() and d:took_press_beat())
		if not swung or not front_on_open_leaf(d, self.step_start_wx_, self.move_dir_) then
			return 0
		end
		self.wx_ = self.step_start_wx_
		self:hit_by_door(shut_dir, true)
		return 2
	end
	local whole_wx = floor(self.prev_step_start_wx_ + 1e-6)
	local in_swing
	if self.move_dir_ < 0 then
		in_swing = whole_wx >= hinge + 1.0 and whole_wx < hinge + 25.0
	else
		in_swing = whole_wx >= hinge - 30.0 and whole_wx < hinge - 6.0
	end
	if not in_swing then
		local next_wx = floor(self.step_start_wx_ + 1e-6)
		local next_in_swing
		if self.move_dir_ < 0 then
			next_in_swing = next_wx >= hinge + 1.0 and next_wx < hinge + 25.0
		else
			next_in_swing = next_wx >= hinge - 30.0 and next_wx < hinge - 6.0
		end
		if not next_in_swing then
			return 0
		end
		self.wx_ = self.step_start_wx_
		self:hit_by_door(shut_dir, true)
		return 2
	end
	self.wx_ = self.prev_step_start_wx_
	self:hit_by_door(shut_dir, false)
	return 1
end

local function floating(st)
	return st == "shaft_fall" or st == "trap_fall" or st == "trampoline_dip"
		or st == "trampoline_rise" or st == "ceiling_bounce"
end

-- The two rigs share a movement clock but have different clip orders.
local goro_clips = { walk = 2, float = 3, leap = 4, hit = 5, speed = kGoroWalkSpeedPxPerSec }
local meowky_clips = { walk = 1, float = 2, leap = 3, hit = 4, speed = kMeowkyWalkSpeedPxPerSec }

-- Action, clip time, mirror, hold, optional interpolation rate.
local function cat_motion(self, frame, held, game_over)
	local st = self.state_
	if (self:is_swept() or st == "bell_stunned") and self.frozen_act_ then
		return self.frozen_act_, self.frozen_sec_, self.frozen_right_, true
	end
	local goro = self.kind_ == "goro"
	local clips = goro and goro_clips or meowky_clips
	-- Cells 8/10 are Goro sitting or surprised, but a second pair of
	-- knockdown/blink cells for Meowky after a bump or a trap.
	local hit = frame == 6 or frame == 9 or (not goro and (frame == 8 or frame == 10))
	if goro and st == "idle" and self.surprise_sec_ > kSimStepSec + 1e-9 then
		return 6, kGoroSurpriseSec - self.surprise_sec_, false, held
	elseif st == "walk" and not hit then
		local rate = (game_over and kGameOverWalkSpeedPxPerSec or self.walk_speed_px_per_sec_) / clips.speed
		-- A speed change must not retime steps already taken.
		local sec = self.control_mode_ == "live" and self.walk_sec_ or self.anim_sec_ * rate
		return clips.walk, sec, self.move_dir_ > 0, held, not held and rate ~= 1 and rate or nil
	elseif st == "hop_off_ledge" or frame == 7 then
		return clips.leap, self.state_sec_, self.arc_dir_ > 0, held or st == "aimed_rise"
	elseif goro and (frame == 8 or frame == kGoroSurpriseFrame) then
		if self.chimney_rest_sec_ > 0 then
			return 1, kGoroChimneyRestSec - self.chimney_rest_sec_, false, held
		elseif self.ai_goal_ == "hiding_behind_item" then
			return 1, self.goro_hide_duration_sec_ - self.hide_timer_sec_, false, held
		end
		return 1, 0, false, true
	elseif frame == 4 or frame == 5 then
		return clips.float, self.float_sec_, false, held or not floating(st)
	elseif hit then
		-- Fit only the middle stun phase to the difficulty or trap duration.
		-- Preserve impact, blink and the final visible pose after recovery.
		local t = max(0, self.state_sec_)
		local rate, right = nil, self.facing_right_
		if st == "stunned" or st == "trap_stunned" then
			local speed = kStunDurationSec / (st == "trap_stunned" and kTrapStunSec or self.stun_duration_sec_)
			t = kKnockbackDurationSec + t * speed
			if self.control_mode_ == "scripted" then held = true end
			if not held and speed ~= 1 then rate = speed end
		elseif st == "blinking" then
			t = kKnockbackDurationSec + kStunDurationSec + t
		elseif st ~= "door_knockback" then
			t = kKnockbackDurationSec + kStunDurationSec + kBlinkDurationSec
			right = self.anim_flip_
			held = true
		end
		return clips.hit, t, right, held, rate
	end
	return clips.walk, 0, self.move_dir_ > 0, true
end

local function freeze_pose(self)
	local act, sec, right = cat_motion(self, self.frozen_frame_, true)
	-- A loose score sign stays where it was awarded as the body moves on.
	if act == 6 then act, sec = 1, 0 end
	self.frozen_act_, self.frozen_sec_, self.frozen_right_ = act, sec, right
end

function CatActor:sweep_by_microwave(dir)
	local st = self.state_
	if st == "inactive" or self:is_swept() or st == "bell_stunned" or st == "trap_stunned" then
		return
	end
	if st == "blinking" then
		self.frozen_frame_ = self.bumped_ and 8 or 6
	else
		self.frozen_frame_ = self:select_sprite_frame()
	end
	self.frozen_flip_ = self.facing_right_
	freeze_pose(self)
	self.move_dir_ = (dir >= 0) and 1 or -1
	self.state_sec_ = 0.0
	self.behind_items_ = false
	self.sitting_pose_ = false
	self.waiting_door_idx_ = -1

	if self.control_mode_ == "scripted" then
		self.state_ = "swept_by_wave"
		self.sweep_start_wx_ = self.wx_ + self.move_dir_ * 2.0
		self.wx_ = self.sweep_start_wx_
		return
	end
	self.state_ = "swept_by_wave"
end

function CatActor:enter_chimney_wait(slot_index, chimney_timer, restarts_cooldown)
	if restarts_cooldown == nil then
		restarts_cooldown = true
	end
	if self.control_mode_ ~= "live" or self.state_ == "inactive" then
		return
	end
	if self.state_ == "swept_by_wave" then
		self.wx_ = self.wx_ - self.move_dir_ * kWaveCarrySpeedPxPerSec * kSimStepSec
	end
	self.state_ = "chimney_wait"
	self.state_sec_ = 0.0
	self.chimney_beats_ = 4 + max(0, slot_index)
	self.chimney_checked_step_ = chimney_timer:steps()
	if restarts_cooldown then
		chimney_timer:restart_cooldown()
		self.chimney_checked_step_ = self.chimney_checked_step_ + 1
	end
	self.wx_ = kChimneyDropWx + (self.wx_ - floor(self.wx_ + 1e-9))
	self.uy_ = kChimneySpawnUy + (self.uy_ - floor(self.uy_ + 1e-9))
	self.move_dir_ = 0
	self.behind_items_ = false
	self.sitting_pose_ = false
end

function CatActor:hit_by_bell()
	local st = self.state_
	if self.control_mode_ ~= "live" or st == "inactive" or st == "chimney_wait" or st == "bell_stunned"
		or st == "trap_stunned" then
		return false
	end
	self.frozen_frame_ = self:select_sprite_frame()
	freeze_pose(self)
	self.state_ = "bell_stunned"
	self.state_sec_ = 0.0
	self.waiting_door_idx_ = -1
	return true
end

function CatActor:begin_trap_fall(land_uy)
	if self.control_mode_ ~= "live" or self.state_ ~= "walk" then
		return
	end
	self.state_ = "trap_fall"
	self.state_sec_ = 0.0
	self.trap_land_uy_ = land_uy
	self.waiting_door_idx_ = -1
	self.behind_items_ = false
	self.sitting_pose_ = false
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec
	self.anim_count_ = self.pre_walk_anim_count_
	self.anim_pose_ = 4
	self.anim_tick_sec_ = 0.0
end

function CatActor:nudge_x(dx)
	self.wx_ = self.wx_ + dx
end

function CatActor:update_scripted(dt_sec)
	if self.control_mode_ ~= "scripted" or dt_sec <= 0.0 then
		return
	end
	local st = self.state_
	if st == "walk" then
		self.state_sec_ = self.state_sec_ + dt_sec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		self.wx_ = self.wx_ + self.move_dir_ * self.walk_speed_px_per_sec_ * dt_sec
	elseif st == "door_knockback" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + kTimeEpsilon >= kKnockbackDurationSec then
			self.wx_ = self.knock_origin_wx_ + self.knock_dir_ * kScriptedKnockbackDx[#kScriptedKnockbackDx] + self.knock_dir_
			self.state_ = "stunned"
			self.state_sec_ = 0.0
		else
			local t = self.state_sec_ / kKnockbackDurationSec
			local dx = motion.interpolate_1d(kScriptedKnockbackDx, t * (#kScriptedKnockbackDx - 1))
			self.wx_ = self.knock_origin_wx_ + self.knock_dir_ * dx + self.knock_dir_
		end
	elseif st == "swept_by_wave" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + kTimeEpsilon >= kScriptedSweepDurationSec then
			self.state_ = "inactive"
		else
			local step = floor(self.state_sec_ * kWaveCarrySpeedPxPerSec + 1e-6)
			self.wx_ = self.sweep_start_wx_ + self.move_dir_ * step
		end
	end
end

function CatActor:touches_mappy(ctx)
	return abs(self.uy_ - ctx.mappy_uy) <= 2.0 and abs((self.wx_ - kCatLayoutOffsetX) - ctx.mappy_wx) <= 4.5
end

function CatActor:reaches_mappy_at(mappy_wx, mappy_uy)
	if floor(self.uy_ + 1e-6) ~= floor(mappy_uy + 1e-6) then
		return false
	end
	local dx = floor(self.wx_ + 1e-6) - kCatLayoutOffsetX - floor(mappy_wx + 1e-6)
	return abs(dx) <= 4.0
end

function CatActor:check_catch_mappy(ctx)
	if self.state_ ~= "walk" then
		return
	end
	if self.chimney_rest_sec_ > 0.0 then
		return
	end
	if ctx.mappy_thrown_dir ~= 0 then
		if self:reaches_mappy_at(ctx.mappy_thrown_lead_wx, ctx.mappy_uy) then
			self:hit_by_door(ctx.mappy_thrown_dir, true)
			self.bumped_ = true
			self.state_sec_ = -kSimStepSec
		end
		return
	end
	if self:reaches_mappy_at(ctx.mappy_catch_wx, ctx.mappy_uy) then
		ctx.mappy_caught_out = true
		ctx.caught_by_cat = true
		ctx.caught_cat_wx = floor(self.wx_ + 1e-6) - kCatLayoutOffsetX
		ctx.caught_cat_uy = floor(self.uy_ + 1e-6)
	end
end

function CatActor:begin_hop_off_ledge(sh, dir)
	self.shaft_idx_ = sh.id
	self.arc_origin_wx_ = self.wx_
	self.arc_origin_uy_ = self.uy_
	self.arc_dir_ = dir
	self.facing_right_ = (dir > 0)
	self.anim_flip_ = (dir > 0)
	self.behind_items_ = false
	self.sitting_pose_ = false
	if self.kind_ == "goro" and not self.waiting_for_rise_ then
		self.target_floor_uy_ = self.uy_
	end
	self.state_ = "hop_off_ledge"
	self.state_sec_ = 0.0
	self.hop_from_knock_ = false
end

function CatActor:begin_shaft_fall(center_wx, start_uy)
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

function CatActor:begin_aimed_rise(dir, ctx)
	if ctx.demo_cat_script ~= nil then
		local recorded
		if self:is_goro() then
			recorded = ctx.demo_cat_script:goro_next_side("rise")
		else
			recorded = ctx.demo_cat_script:meowky_next_side(self.ai_slot_, "rise")
		end
		if recorded then
			dir = recorded
		end
	end
	self.arc_dir_ = (dir >= 0) and 1 or -1
	self.facing_right_ = (self.arc_dir_ > 0)
	self.state_ = "aimed_rise"
	self.state_sec_ = 0.0
	self.aim_latch_done_ = false
	self.rise_tick_sec_ = 0.0
end

function CatActor.ceiling_floor_uy(layout, shaft_idx)
	if shaft_idx >= #layout.shafts then
		return kTopFloorUy
	end
	return layout.shafts[shaft_idx + 1].ceiling_bounce_uy + kCeilingToFloorUy
end

function CatActor:mappy_side(ctx)
	local dx = floor(self.wx_ + 1e-6) - kCatLayoutOffsetX - floor(ctx.mappy_wx + 1e-6)
	return (dx > 0.0) and -1 or 1
end

function CatActor:choose_side(ctx)
	if ctx.demo_cat_script ~= nil then
		local side = ctx.demo_cat_script:meowky_next_side(self.ai_slot_, "floor")
		if side then
			return side
		end
	end
	if self.ai_role_ == "chaser" then
		local held = ctx.side_choices and ctx.side_choices.at_step(self.ai_slot_)
		if held then
			return held
		end
		return self:mappy_side(ctx)
	end
	local side = ctx.side_choices and ctx.side_choices.pop(self.ai_slot_)
	if not side then
		side = math.random(2) == 1 and -1 or 1
	end
	return side
end

function CatActor:update_meowky_ai(ctx)
	self:check_catch_mappy(ctx)
	local goal = self.ai_goal_
	if goal == "chase_mappy" then
		if self.state_ == "idle" then
			if self.ai_role_ == "chaser" or self.move_dir_ == 0 then
				self.move_dir_ = self:choose_side(ctx)
			end
			if self.move_dir_ ~= 0 then
				self.facing_right_ = (self.move_dir_ > 0)
				self.state_ = "walk"
				self.state_sec_ = 0.0
			end
		elseif self.state_ == "trampoline_rise" and floor(self.uy_ + 1e-6) <= floor(ctx.mappy_shaft_lead_uy + 1e-6) then
			self:begin_aimed_rise(self:mappy_side(ctx), ctx)
		end
	elseif goal == "avoid_obstacle_floor" then
		if self.state_ ~= "trampoline_rise" then
			return
		end
		if self.waiting_for_rise_ then
			self.waiting_for_rise_ = false
			if ctx.mappy_in_air then
				self.ai_goal_ = "chase_mappy"
				return
			end
			self.target_floor_uy_ = (self.obstacle_floor_uy_ <= 160.0)
				and (self.obstacle_floor_uy_ + kFloorSpacing)
				or (self.obstacle_floor_uy_ - kFloorSpacing)
			return
		end
		if floor(self.uy_ + 1e-6) <= self.target_floor_uy_ then
			self:begin_aimed_rise(self.escape_dir_, ctx)
			self.ai_goal_ = "chase_mappy"
		end
	elseif goal == "recover_from_ceiling" then
		if self.state_ == "trampoline_dip" then
			self.waiting_for_ceil_dip_ = false
		elseif not self.waiting_for_ceil_dip_ and self.state_ == "trampoline_rise" then
			local ceil_fl_uy
			if self.shaft_idx_ < #ctx.layout.shafts then
				ceil_fl_uy = effective_rise_shaft(ctx.layout, self.shaft_idx_, ctx.trampolines).ceiling_bounce_uy + kCeilingToFloorUy
			else
				ceil_fl_uy = CatActor.ceiling_floor_uy(ctx.layout, self.shaft_idx_)
			end
			if floor(self.uy_ + 1e-6) <= ceil_fl_uy then
				self:begin_aimed_rise(self:mappy_side(ctx), ctx)
				self.ai_goal_ = "chase_mappy"
			end
		end
	else
		self.ai_goal_ = "chase_mappy"
	end
end

function CatActor:goro_surprised_tick(dt_sec, ctx)
	self.hide_timer_sec_ = self.hide_timer_sec_ - dt_sec
	if self.hide_timer_sec_ <= 1e-9 then
		if ctx.demo_cat_script ~= nil then
			local s = ctx.demo_cat_script:goro_next_side("resume")
			if s then
				self.patrol_hdir_ = s
			end
		end
		self.move_dir_ = self.patrol_hdir_
		self.facing_right_ = (self.move_dir_ > 0)
		self.state_ = "walk"
		self.state_sec_ = 0.0
		self.ai_goal_ = "leave_item"
	end
end

function CatActor:update_goro_ai(dt_sec, ctx)
	local highest_floor_uy = ctx.layout.top_floor_uy
	if self.surprise_sec_ > 0.0 then
		self.surprise_sec_ = max(0.0, self.surprise_sec_ - dt_sec)
	end
	if self.surprise_sec_ > 0.0 and self.state_ == "idle" then
		self.sign_wx_ = self.wx_ - kGoroSignOffset
		self.sign_uy_ = self.uy_ - kGoroSignOffset
	end
	if self.uy_ < highest_floor_uy + 2.0 and self.state_ == "walk" then
		self.patrol_vdir_ = 1
	elseif self.uy_ > ctx.layout.bottom_floor_uy - 2.0 and self.state_ == "walk" then
		self.patrol_vdir_ = -1
	end

	local goal = self.ai_goal_
	if goal == "patrol" then
		if self.state_ == "idle" or self.state_ == "walk" then
			if not self.waiting_for_rise_ then
				local scan = scan_goro_items(self.wx_, self.uy_, ctx.items)
				if scan == 1 then
					self.behind_items_ = true
					self.ai_goal_ = "approach_item"
					return
				end
			end
			if not self.waiting_for_rise_ then
				self:check_catch_mappy(ctx)
			end
			if self.state_ == "idle" then
				self.move_dir_ = self.patrol_hdir_
				self.facing_right_ = (self.move_dir_ > 0)
				self.state_ = "walk"
				self.state_sec_ = 0.0
			end
		elseif self.state_ == "trampoline_rise" then
			if self.waiting_for_ceil_dip_ then
				return
			end
			local goal_uy = self.target_floor_uy_
			if self.waiting_for_rise_ then
				goal_uy = min(self.target_floor_uy_ + self.patrol_vdir_ * kFloorSpacing, ctx.layout.bottom_floor_uy)
			end
			if floor(self.uy_ + 1e-6) <= goal_uy then
				self.waiting_for_rise_ = false
				self:begin_aimed_rise(self.patrol_hdir_, ctx)
			end
		elseif self.state_ == "trampoline_dip" then
			self.waiting_for_ceil_dip_ = false
		end
	elseif goal == "approach_item" then
		local scan, item_wx = scan_goro_items(self.wx_, self.uy_, ctx.items)
		if self.waiting_for_rise_ then
			self.ai_goal_ = "patrol"
		elseif scan == 2 then
			self.wx_ = item_wx + (self.wx_ - floor(self.wx_ + 1e-6))
			self.move_dir_ = 0
			self.state_ = "idle"
			self.sitting_pose_ = true
			self.facing_right_ = false
			self.hide_timer_sec_ = self.goro_hide_duration_sec_
			self.ai_goal_ = "hiding_behind_item"
		end
	elseif goal == "hiding_behind_item" then
		if self:touches_mappy(ctx) then
			ctx.goro_surprise_bonus_out = ctx.goro_surprise_bonus_out + 1
			self.surprise_sec_ = kGoroSurpriseSec
			self.sign_wx_ = self.wx_ - kGoroSignOffset
			self.sign_uy_ = self.uy_ - kGoroSignOffset
			self.hide_timer_sec_ = kGoroSurpriseSec - kSimStepSec
			self.ai_goal_ = "surprised_behind_item"
			return
		end
		self:goro_surprised_tick(dt_sec, ctx)
	elseif goal == "surprised_behind_item" then
		self:goro_surprised_tick(dt_sec, ctx)
	elseif goal == "trap_landed" then
		if self.trap_land_delay_ then
			self.trap_land_delay_ = false
			return
		end
		ctx.goro_surprise_bonus_out = ctx.goro_surprise_bonus_out + 1
		self.surprise_sec_ = kGoroSurpriseSec
		self.sign_wx_ = self.wx_ - kGoroSignOffset
		self.sign_uy_ = self.uy_ - kGoroSignOffset
		self.hide_timer_sec_ = kGoroSurpriseSec - kSimStepSec
		self.ai_goal_ = "surprised_behind_item"
		self.sitting_pose_ = true
	elseif goal == "leave_item" then
		if scan_goro_items(self.wx_, self.uy_, ctx.items) == 0 then
			self.behind_items_ = false
			self.ai_goal_ = "patrol"
		end
	else
		self.ai_goal_ = "patrol"
	end
end

-- Pose counter fields saved before a step's fall animation, put back on a landing step.
local function save_anim(self)
	return self.anim_count_, self.anim_pose_, self.anim_flip_, self.anim_tick_sec_
end

local function restore_anim(self, count, pose, flip, tick)
	self.anim_count_ = count
	self.anim_pose_ = pose
	self.anim_flip_ = flip
	self.anim_tick_sec_ = tick
end

function CatActor:land_on_floor_from_fall()
	self.walk_sec_, self.previous_walk_sec_ = 0.0, 0.0
	if self.kind_ == "goro" then
		self.sitting_pose_ = true
		self.facing_right_ = false
		self.chimney_rest_sec_ = kGoroChimneyRestSec
	else
		self.state_ = "idle"
		self.move_dir_ = 0
		self.ai_goal_ = "chase_mappy"
	end
end

function CatActor:enter_ceiling_bounce_ai(top_uy)
	self.waiting_for_ceil_dip_ = true
	if self.kind_ == "goro" then
		self.target_floor_uy_ = top_uy - self.patrol_vdir_ * kFloorSpacing
		self.waiting_for_rise_ = true
		self.ai_goal_ = "patrol"
		self.behind_items_ = false
		self.sitting_pose_ = false
	else
		self.ai_goal_ = "recover_from_ceiling"
	end
end

function CatActor:step_live_physics(dt_sec, ctx)
	if self.waiting_door_idx_ >= 0 then
		local idx = self.waiting_door_idx_
		if idx >= #ctx.doors or not ctx.doors[idx + 1]:is_opening() then
			self.waiting_door_idx_ = -1
		end
	end

	local st = self.state_
	if st == "inactive" or st == "idle" then
		return
	elseif st == "chimney_wait" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local timer = ctx.chimney_timer
		if timer ~= nil and timer:steps() ~= self.chimney_checked_step_ then
			self.chimney_checked_step_ = timer:steps()
			if timer:try_take_release_beat() then
				self.chimney_beats_ = self.chimney_beats_ - 1
				if self.chimney_beats_ <= 0 then
					self.chimney_beats_ = -1
				end
			end
		end
		if self.chimney_beats_ < 0 then
			self:begin_shaft_fall(self.wx_, kChimneySpawnUy)
			self.chimney_drop_ = true
			self.anim_count_ = kChimneyDropPoseCount
			self.anim_flip_ = self.frozen_flip_
			self.ai_goal_ = (self.kind_ == "goro") and "patrol" or "chase_mappy"
			self.waiting_for_rise_ = false
			self.waiting_for_ceil_dip_ = false
			self:step_live_physics(dt_sec, ctx)
			return
		end
	elseif st == "swept_by_wave" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ > kSimStepSec + 1e-9 then
			self.wx_ = self.wx_ + self.move_dir_ * kWaveCarrySpeedPxPerSec * dt_sec
		end
	elseif st == "door_knockback" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local t = min(1.0, self.state_sec_ / kKnockbackDurationSec)
		local dx = motion.interpolate_1d(kLiveKnockbackDx, t * (#kLiveKnockbackDx - 1))
		self.wx_ = self.knock_origin_wx_ + self.knock_dir_ * dx
		do
			local whole_wx = floor(self.wx_ + 1e-6)
			local probe_wx = (self.knock_dir_ < 0) and (whole_wx - 1.0) or (whole_wx + 14.0)
			for _, d in ipairs(ctx.doors) do
				if not (d:is_power() or not d:is_closed() or abs(d:floor_uy() - self.uy_) > 2.0) then
					local hinge = d:hinge_wx()
					if probe_wx >= hinge - 0.5 and probe_wx < hinge + 7.5 then
						d:open()
					end
				end
			end
		end
		for _, fl in ipairs(ctx.layout.floors) do
			if not (abs(fl.uy - self.uy_) > 2.0) then
				local min_wx = fl.x_min + kCatLayoutOffsetX
				local max_wx = fl.x_max + kCatLayoutOffsetX
				local from_wx = self.knock_origin_wx_
				if not (from_wx < min_wx - 2.0 or from_wx > max_wx + 2.0) then
					if (self.knock_dir_ < 0 and floor(self.wx_ + 1e-6) <= min_wx) or (self.knock_dir_ > 0 and self.wx_ >= max_wx) then
						local edge_wx = (self.knock_dir_ < 0) and min_wx or max_wx
						local sh = mansion_layout.find_ledge_shaft(ctx.layout, edge_wx, self.uy_, self.knock_dir_, kCatLayoutOffsetX)
						if sh ~= nil and self.knock_dir_ > 0 and abs(sh.bottom_floor_uy - self.uy_) <= 2.0 then
							self.state_sec_ = kKnockbackDurationSec
						else
							if sh == nil then
								self.wx_ = edge_wx
							end
							if sh ~= nil then
								self.move_dir_ = self.knock_dir_
								self:begin_hop_off_ledge(sh, self.knock_dir_)
								self.anim_flip_ = false
								self.hop_from_knock_ = true
								self.bumped_ = false
								return
							end
							self.state_sec_ = kKnockbackDurationSec
						end
					end
					break
				end
			end
		end
		if self.state_sec_ + 1e-9 >= kKnockbackDurationSec then
			self.state_ = "stunned"
			self.state_sec_ = 0.0
		end
	elseif st == "stunned" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 >= self.stun_duration_sec_ then
			self.state_ = "blinking"
			self.state_sec_ = 0.0
		end
	elseif st == "blinking" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 >= kBlinkDurationSec then
			self.state_ = "walk"
			self.state_sec_ = 0.0
			self.anim_count_ = 0
			self.anim_pose_ = self.bumped_ and 8 or 6
			self.bumped_ = false
			self.anim_flip_ = self.facing_right_
			self.anim_tick_sec_ = 0.0
			self.move_dir_ = self.knock_dir_
			self.facing_right_ = (self.move_dir_ > 0)
		end
	elseif st == "trap_fall" then
		self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		if self.uy_ + 1e-9 >= self.trap_land_uy_ then
			self.state_sec_ = 0.0
			if self.kind_ == "goro" then
				self.uy_ = self.trap_land_uy_
				self.state_ = "idle"
				self.patrol_hdir_ = self.facing_right_ and 1 or -1
				self.ai_goal_ = "trap_landed"
				self.trap_land_delay_ = true
				self.waiting_for_rise_ = false
				self.waiting_for_ceil_dip_ = false
			else
				self.state_ = "trap_stunned"
				self.trap_landed_ = true
			end
		else
			self:advance_fall_anim(dt_sec)
		end
	elseif st == "trap_stunned" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 >= kTrapStunSec then
			self.uy_ = self.trap_land_uy_
			self.walk_sec_, self.previous_walk_sec_ = 0.0, 0.0
			self.state_ = "idle"
			self.state_sec_ = 0.0
			self.ai_goal_ = "chase_mappy"
			self.waiting_for_rise_ = false
			self.waiting_for_ceil_dip_ = false
		end
	elseif st == "bell_stunned" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 < kBellStunSec then
			return
		end
		for _, fl in ipairs(ctx.layout.floors) do
			local fx = self.wx_ - kCatLayoutOffsetX
			if abs(self.uy_ - fl.uy) <= 0.5 and fx >= fl.x_min - 1e-6 and fx <= fl.x_max + 1e-6 then
				self.uy_ = fl.uy
				self.state_ = "walk"
				self.state_sec_ = 0.0
				self.move_dir_ = self.facing_right_ and 1 or -1
				return
			end
		end
		for _, sh in ipairs(ctx.layout.shafts) do
			local center_wx = sh.actor_center_wx + kCatLayoutOffsetX
			if abs(self.wx_ - center_wx) <= sh.tramp_w * 0.5 and shaft_serves_floor(sh, self.uy_) then
				self.shaft_idx_ = sh.id
				self:begin_shaft_fall(center_wx, self.uy_)
				return
			end
		end
		self.state_ = "walk"
		self.state_sec_ = 0.0
		self.move_dir_ = self.facing_right_ and 1 or -1
	elseif st == "hop_off_ledge" then
		self.state_sec_ = self.state_sec_ + dt_sec
		local off = motion.hop(self.state_sec_)
		self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
		self.uy_ = self.arc_origin_uy_ + off.y
		if self.state_sec_ + 1e-9 >= motion.kHopDurationSec then
			self:begin_shaft_fall(self.wx_, self.arc_origin_uy_ + self.shaft_speed_px_per_sec_ * kSimStepSec)
		end
	elseif st == "shaft_fall" then
		self:step_shaft_fall(dt_sec, ctx)
	elseif st == "trampoline_dip" then
		self.state_sec_ = self.state_sec_ + dt_sec
		self:step_dip(ctx)
	elseif st == "trampoline_rise" then
		local known_shaft = self.shaft_idx_ < #ctx.layout.shafts
		local merged_shaft = known_shaft and effective_rise_shaft(ctx.layout, self.shaft_idx_, ctx.trampolines)
			or mansion_layout.shaft_def()
		local ceiling_uy
		if self.house_cleared_ then
			ceiling_uy = kOpenSkyCeilingUy
		else
			ceiling_uy = known_shaft and merged_shaft.ceiling_bounce_uy or -1.0e9
		end
		local ceiling_now = (known_shaft or self.house_cleared_) and self.uy_ < ceiling_uy + 1.0 - 1e-6
		if not ceiling_now then
			self.uy_ = self.uy_ - self.shaft_speed_px_per_sec_ * dt_sec
			self.anim_sec_ = self.anim_sec_ + dt_sec
			self:advance_fall_anim(dt_sec)
		end
		if ceiling_now or (not known_shaft and self.uy_ <= kCeilingTriggerUy) then
			self.ceil_base_uy_ = self.uy_
			self.ceil_from_plain_rise_ = true
			self.state_ = "ceiling_bounce"
			self.state_sec_ = ceiling_now and dt_sec or 0.0
			if ceiling_now then
				self.uy_ = self.ceil_base_uy_ + motion.ceiling_bounce_dy(self.state_sec_)
			end
			local top_uy = known_shaft and merged_shaft.top_floor_uy or ctx.layout.top_floor_uy
			self:enter_ceiling_bounce_ai(top_uy)
		end
	elseif st == "aimed_rise" then
		self:step_aimed_rise(dt_sec, ctx)
	elseif st == "ceiling_bounce" then
		self.state_sec_ = self.state_sec_ + dt_sec
		self.uy_ = self.ceil_base_uy_ + motion.ceiling_bounce_dy(self.state_sec_)
		if self.state_sec_ + 1e-9 >= motion.kCeilingBounceDurationSec + kSimStepSec then
			local count = self.anim_count_
			self:begin_shaft_fall(self.wx_, 2.0 * floor((self.uy_ + 1e-6) / 2.0) + self.shaft_speed_px_per_sec_ * kSimStepSec)
			if self.ceil_from_plain_rise_ then
				self.anim_count_ = count
			end
		end
	elseif st == "wall_rebound" then
		self:update_live_motion_wall_rebound(dt_sec)
	elseif st == "bounce_to_floor" then
		self:step_bounce_to_floor(dt_sec, ctx)
	elseif st == "walk" then
		self:step_walk(dt_sec, ctx)
	end
end

function CatActor:step_shaft_fall(dt_sec, ctx)
	if self.chimney_rest_sec_ > 0.0 then
		self.chimney_rest_sec_ = self.chimney_rest_sec_ - dt_sec
		if self.chimney_rest_sec_ <= 0.0 then
			self.chimney_rest_sec_ = 0.0
			self.sitting_pose_ = false
			self.move_dir_ = -1
			self.patrol_hdir_ = -1
			self.patrol_vdir_ = 1
			self.facing_right_ = false
			self.state_ = "walk"
			self.state_sec_ = 0.0
			self.ai_goal_ = "patrol"
		end
		return
	end

	local prev_uy = self.uy_
	self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	local c0, p0, f0, t0 = save_anim(self)
	self:advance_fall_anim(dt_sec)

	if self.uy_ + 1e-6 >= kFallThroughOutUy then
		self:begin_shaft_fall(kChimneyDropWx, kFallThroughRespawnUy + self.shaft_speed_px_per_sec_ * kSimStepSec)
		self.chimney_drop_ = true
		self.anim_count_ = c0
		self.anim_flip_ = f0
		return
	end

	local chimney_floor_uy = -1.0
	if self.chimney_drop_ and abs(self.wx_ - kChimneyDropWx) <= 2.0 then
		chimney_floor_uy, self.shaft_idx_ = drop_landing_uy(ctx.layout, self.wx_ - kCatLayoutOffsetX, kChimneySpawnUy, self.shaft_idx_)
	end
	if chimney_floor_uy > 0.0 and self.uy_ + 1e-6 >= chimney_floor_uy then
		self.uy_ = chimney_floor_uy
		restore_anim(self, c0, p0, f0, t0)
		self:land_on_floor_from_fall()
		return
	end

	local layout, trampolines = ctx.layout, ctx.trampolines
	local shaft_bottom_uy = (self.shaft_idx_ < #layout.shafts) and layout.shafts[self.shaft_idx_ + 1].bottom_floor_uy
		or layout.bottom_floor_uy
	local own_trampoline_torn = self.shaft_idx_ < #trampolines and trampolines[self.shaft_idx_ + 1]:is_broken()
	if not own_trampoline_torn and self.uy_ + 1e-6 >= shaft_bottom_uy then
		restore_anim(self, c0, p0, f0, t0)
		if self.shaft_idx_ < #trampolines then
			self.dip_path_:begin(trampolines[self.shaft_idx_ + 1], true)
			self.state_ = "trampoline_dip"
			self.state_sec_ = 0.0
			self:step_dip(ctx)
		else
			self.state_ = "trampoline_rise"
			self.state_sec_ = 0.0
		end
	elseif own_trampoline_torn then
		local caught_below = false
		local n = min(#layout.shafts, #trampolines)
		for i = 0, n - 1 do
			if not (i == self.shaft_idx_ or trampolines[i + 1]:is_broken()) then
				local sh = layout.shafts[i + 1]
				if abs((self.wx_ - kCatLayoutOffsetX) - sh.actor_center_wx) <= sh.tramp_w * 0.5
					and sh.bottom_floor_uy > shaft_bottom_uy + 1.0
					and self.uy_ + 1e-6 >= sh.bottom_floor_uy then
					self.shaft_idx_ = i
					restore_anim(self, c0, p0, f0, t0)
					self.dip_path_:begin(trampolines[i + 1], true)
					self.state_ = "trampoline_dip"
					self.state_sec_ = 0.0
					self:step_dip(ctx)
					caught_below = true
					break
				end
			end
		end
		if not caught_below then
			local fx = self.wx_ - kCatLayoutOffsetX
			for _, fl in ipairs(layout.floors) do
				if fl.uy > shaft_bottom_uy + 2.0 and fx >= fl.x_min - 1e-6 and fx <= fl.x_max + 1e-6
					and prev_uy < fl.uy + 1e-6 and self.uy_ + 1e-6 >= fl.uy then
					self.uy_ = fl.uy
					restore_anim(self, c0, p0, f0, t0)
					self:land_on_floor_from_fall()
					break
				end
			end
		end
	end
end

function CatActor:step_aimed_rise(dt_sec, ctx)
	local sh = effective_rise_shaft(ctx.layout, self.shaft_idx_, ctx.trampolines)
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
	local caught = false
	while self.rise_tick_sec_ + 1e-9 >= kSimStepSec do
		self.rise_tick_sec_ = self.rise_tick_sec_ - kSimStepSec
		local f = 0
		while sh.bottom_floor_uy - kFloorSpacing * f >= sh.top_floor_uy - 1e-6 do
			local fl_uy = sh.bottom_floor_uy - f * kFloorSpacing
			local above = fl_uy - floor(self.uy_ + 1e-9)
			if above >= 1.0 - 1e-9 and above <= 3.0 + 1e-9 then
				self.uy_ = self.uy_ - (3.0 - above)
				self.catch_floor_uy_ = fl_uy
				caught = true
				break
			end
			f = f + 1
		end
		if caught then
			break
		end
		self.uy_ = self.uy_ - self.shaft_speed_px_per_sec_ * kSimStepSec
		if self.uy_ <= sh.ceiling_bounce_uy - 0.5 then
			break
		end
	end
	if caught then
		self.arc_origin_wx_ = self.wx_
		self.arc_origin_uy_ = self.uy_
		self.state_sec_ = max(0.0, self.rise_tick_sec_)
		if mansion_layout.shaft_has_floor_on_side(sh, self.arc_dir_) then
			self.state_ = "bounce_to_floor"
		else
			self:begin_wall_rebound()
			local center_wx = sh.actor_center_wx + kCatLayoutOffsetX
			local off_center = floor(self.arc_origin_wx_ + 1e-6) - floor(center_wx + 1e-6)
			self.rebound_out_steps_ = clamp(5 - self.arc_dir_ * off_center, 1, 6)
		end
		return
	end

	local aim_ceil_trig = sh.ceiling_bounce_uy - 0.5
	if self.uy_ <= aim_ceil_trig then
		self.ceil_base_uy_ = self.uy_
		self.ceil_from_plain_rise_ = false
		self.state_ = "ceiling_bounce"
		self.state_sec_ = 0.0
		self:enter_ceiling_bounce_ai(sh.top_floor_uy)
	end
end

function CatActor:step_bounce_to_floor(dt_sec, ctx)
	do
		local gx = floor(self.wx_ - 1.0 + 1e-6)
		local ahead_col = arshift(self.arc_dir_ < 0 and gx or gx + 15, 3)
		local blocked = false
		for _, d in ipairs(ctx.doors) do
			if not d:is_power() and d:is_closed() and abs(d:floor_uy() - self.catch_floor_uy_) < 6.0
				and col_of(d:hinge_wx()) == ahead_col then
				blocked = true
			end
		end
		if blocked then
			self:begin_wall_rebound()
			self:update_live_motion_wall_rebound(dt_sec)
			return
		end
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
		self.waiting_for_rise_ = false
		self.waiting_for_ceil_dip_ = false
		if self.kind_ == "goro" then
			self.patrol_hdir_ = self.arc_dir_
			self.ai_goal_ = "patrol"
			if self.uy_ <= ctx.layout.top_floor_uy + 2.0 then
				self.patrol_vdir_ = 1
			elseif self.uy_ >= ctx.layout.bottom_floor_uy - 2.0 then
				self.patrol_vdir_ = -1
			end
		else
			self.ai_goal_ = "chase_mappy"
		end
	end
end

function CatActor:step_walk(dt_sec, ctx)
	if self.move_dir_ == 0 then
		self.state_ = "idle"
		return
	end
	self.facing_right_ = (self.move_dir_ > 0)

	local whole_wx = floor(self.wx_ + 1e-6)
	local probe_wx = (self.move_dir_ < 0) and (whole_wx - 1.0) or (whole_wx + 14.0)
	for i, d in ipairs(ctx.doors) do
		if not (abs(d:floor_uy() - self.uy_) > 2.0) then
			local hinge = d:hinge_wx()
			local opened_now = false
			if d:is_closed() then
				local touching = probe_wx >= hinge - 0.5 and probe_wx < hinge + 7.5
				if touching then
					if not d:is_power() then
						if self.waiting_door_idx_ < 0 then
							opened_now = d:open()
							self.waiting_door_idx_ = i - 1
						end
					else
						self:advance_walk_anim(dt_sec)
						local blocked_dir = self.move_dir_
						self.move_dir_ = -blocked_dir
						self.facing_right_ = (self.move_dir_ > 0)
						self.obstacle_floor_uy_ = self.uy_
						self.escape_dir_ = blocked_dir
						if self.kind_ == "goro" then
							self.patrol_hdir_ = self.move_dir_
							self.target_floor_uy_ = self.uy_
							self.waiting_for_rise_ = true
							self.ai_goal_ = "patrol"
							self.sitting_pose_ = false
						else
							self.ai_goal_ = "avoid_obstacle_floor"
							self.waiting_for_rise_ = true
						end
						self.anim_sec_ = self.anim_sec_ + dt_sec
						return
					end
				end
			end
			if d:is_opening() then
				local swings_against = (self.move_dir_ < 0 and d:opens_right()) or (self.move_dir_ > 0 and not d:opens_right())
				local right_from
				if d:swing_frame() >= 2 and not d:opens_right() then
					right_from = d:wx() - 14.0
				elseif d:swing_frame() >= 1 then
					right_from = d:wx() - 7.0
				else
					right_from = hinge - 14.0
				end
				local left_to = (d:swing_frame() >= 2) and (hinge + 24.0) or (hinge + 13.0)
				local in_swing
				if self.move_dir_ < 0 then
					in_swing = whole_wx >= hinge - 11.0 and whole_wx <= left_to
				else
					in_swing = whole_wx >= right_from and whole_wx <= hinge + 6.0
				end
				if swings_against and in_swing then
					if d:mappy_request_pending() or (d:last_mappy_press() and not opened_now) then
						ctx.door_knock_bonus_out = ctx.door_knock_bonus_out + 1
					end
					self:hit_by_door(d:opens_right() and 1 or -1, true)
					return
				end
			end
			local shut_dir = d:opens_right() and -1 or 1
			if d:has_swung_shut() and front_on_open_leaf(d, self.wx_, self.move_dir_) then
				if d:mappy_request_pending() then
					ctx.door_knock_bonus_out = ctx.door_knock_bonus_out + 1
				end
				self:hit_by_door(shut_dir, true)
				return
			end
			if d:is_closing() and (d:has_swung_shut() or self.move_dir_ == shut_dir)
				and (self.move_dir_ ~= shut_dir or d:swing_frame() <= 4) then
				local col_wx
				if self.move_dir_ < 0 and not d:opens_right() then
					col_wx = d:wx()
				elseif self.move_dir_ > 0 then
					col_wx = d:wx() + 16.0
				else
					col_wx = hinge
				end
				local in_swing
				if self.move_dir_ < 0 then
					in_swing = whole_wx >= col_wx + 1.0 and whole_wx < col_wx + 25.0
				else
					in_swing = whole_wx >= col_wx - 30.0 and whole_wx < col_wx - 6.0
				end
				if in_swing then
					if d:mappy_request_pending() then
						ctx.door_knock_bonus_out = ctx.door_knock_bonus_out + 1
					end
					self:hit_by_door(d:opens_right() and -1 or 1, true)
					return
				end
			end
		end
	end

	self.wx_ = self.wx_ + self.move_dir_ * self.walk_speed_px_per_sec_ * dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	self:advance_walk_anim(dt_sec)

	for _, fl in ipairs(ctx.layout.floors) do
		if not (abs(fl.uy - self.uy_) > 2.0) then
			local min_wx = fl.x_min + kCatLayoutOffsetX
			local max_wx = fl.x_max + kCatLayoutOffsetX
			if not (self.wx_ < min_wx - 2.0 or self.wx_ > max_wx + 2.0) then
				if (self.move_dir_ < 0 and floor(self.wx_ + 1e-6) <= min_wx) or (self.move_dir_ > 0 and self.wx_ + 1e-6 >= max_wx) then
					local sh = mansion_layout.find_ledge_shaft(ctx.layout, self.wx_, self.uy_, self.move_dir_, kCatLayoutOffsetX)
					if sh ~= nil then
						self:begin_hop_off_ledge(sh, self.move_dir_)
						return
					end
					self.wx_ = clamp(self.wx_, min_wx, max_wx)
				end
				break
			end
		end
	end
end

function CatActor:begin_wall_rebound()
	self.rebound_out_steps_ = 5
	self.obstacle_floor_uy_ = self.catch_floor_uy_
	self.escape_dir_ = -self.arc_dir_
	if self.kind_ == "goro" then
		self.patrol_hdir_ = -self.arc_dir_
		self.waiting_for_rise_ = true
		self.target_floor_uy_ = self.catch_floor_uy_
		self.ai_goal_ = "patrol"
		self.behind_items_ = false
		self.sitting_pose_ = false
	else
		self.ai_goal_ = "avoid_obstacle_floor"
		self.waiting_for_rise_ = true
	end
	self.state_ = "wall_rebound"
end

-- 12 points, 1-based (C++ index k is element k + 1).
local kBackDy = { 1.0, 0.0, 1.0, 1.0 }
local function wall_rebound_path(out)
	local path = {}
	for k = 0, 11 do
		path[k + 1] = { x = 0.0, y = 0.0 }
	end
	for k = 0, out do
		local src = kWallReboundPath[min(k, 5) + 1]
		path[k + 1] = { x = k + 0.0, y = src.y }
	end
	path[out + 2] = { x = path[out + 1].x, y = path[out + 1].y }
	for k = 0, 3 do
		local prev = path[out + 2 + k]
		path[out + 3 + k] = { x = prev.x - 1.0, y = prev.y + kBackDy[k + 1] }
	end
	for k = out + 6, 11 do
		local src = path[out + 6]
		path[k + 1] = { x = src.x, y = src.y }
	end
	return path
end

function CatActor:update_live_motion_wall_rebound(dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	local path = wall_rebound_path(self.rebound_out_steps_)
	local last = self.rebound_out_steps_ + 5
	local idx = min(self.state_sec_ / kSimStepSec, last)
	local off = motion.interpolate_2d(path, idx)
	self.wx_ = self.arc_origin_wx_ + self.arc_dir_ * off.x
	self.uy_ = self.arc_origin_uy_ + off.y
	if self.state_sec_ + 1e-9 >= (last + 1.0) * kSimStepSec then
		local rebound_flip = self.facing_right_
		self:begin_shaft_fall(self.arc_origin_wx_ + self.arc_dir_ * (self.rebound_out_steps_ - 5),
			floor(self.arc_origin_uy_ + 1e-6) + 1.0 + self.shaft_speed_px_per_sec_ * kSimStepSec)
		self.anim_count_ = 0
		self.anim_flip_ = rebound_flip
	end
end

function CatActor:update_live(dt_sec, ctx)
	if self.control_mode_ ~= "live" or self.state_ == "inactive" or dt_sec <= 0.0 then
		return
	end
	self.prev_step_start_wx_ = self.step_start_wx_
	self.prev_step_start_walking_ = self.step_start_walking_
	self.step_start_wx_ = self.wx_
	self.step_start_walking_ = self.state_ == "walk"

	local st = self.state_
	if st ~= "idle" then
		-- Keep the float loop running through a dip and the following rise.
		self.float_sec_ = floating(st) and self.float_sec_ + dt_sec or 0.0
	end
	if not self:is_swept() and st ~= "bell_stunned" and st ~= "trap_fall" and st ~= "trap_stunned" then
		if self.kind_ == "goro" then
			self:update_goro_ai(dt_sec, ctx)
		else
			self:update_meowky_ai(ctx)
		end
	end
	-- Only actual travel along a floor advances MK01 and G02. A blocked turn, a
	-- knockback or landing from a shaft must not count as a walking step.
	self.previous_walk_sec_ = self.walk_sec_
	local walking = self.state_ == "walk"
	self:step_live_physics(dt_sec, ctx)
	if walking and self.state_ == "walk" then
		local clips = self.kind_ == "goro" and goro_clips or meowky_clips
		self.walk_sec_ = self.walk_sec_ + abs(self.wx_ - self.step_start_wx_) / clips.speed
	end
end

function CatActor:update_game_over(dt_sec, ctx)
	if self.control_mode_ ~= "live" or self.kind_ == "goro" or dt_sec <= 0.0 then
		return
	end
	local st = self.state_
	self.previous_walk_sec_ = self.walk_sec_
	if st == "walk" then
		self.wx_ = self.wx_ + self.move_dir_ * kGameOverWalkSpeedPxPerSec * dt_sec
		self.walk_sec_ = self.walk_sec_ + kGameOverWalkSpeedPxPerSec * dt_sec / kMeowkyWalkSpeedPxPerSec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		self:advance_walk_anim(dt_sec)
	elseif st == "stunned" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 >= self.stun_duration_sec_ then
			self.state_ = "blinking"
			self.state_sec_ = 0.0
		end
	elseif st == "blinking" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 >= kBlinkDurationSec then
			self.state_ = "walk"
			self.state_sec_ = 0.0
			self.anim_count_ = 0
			self.anim_pose_ = 6
			self.anim_flip_ = self.facing_right_
			self.anim_tick_sec_ = 0.0
			self.move_dir_ = self.knock_dir_
			self.facing_right_ = (self.move_dir_ > 0)
		end
	elseif st == "shaft_fall" or st == "trampoline_dip" or st == "trampoline_rise" or st == "ceiling_bounce" then
		self.house_cleared_ = true
		self.float_sec_ = self.float_sec_ + dt_sec
		self:step_live_physics(dt_sec, ctx)
	end
end

function CatActor:select_sprite_frame()
	local st = self.state_
	local live = self.control_mode_ == "live"
	if not live then
		if st == "door_knockback" or st == "stunned" or st == "swept_by_wave" then
			return 6
		end
		local k = floor(self.state_sec_ / kSimStepSec + 1e-6)
		if k == 2 then
			return 1
		end
		if k < 3 then
			return 0
		end
		return band(idiv(k - 3, 4), 1)
	end

	if st == "bell_stunned" then
		return self.frozen_frame_
	end
	if st == "trap_stunned" then
		return kTrapStunnedFrame
	end
	if self.surprise_sec_ > 1e-9 and st == "idle" then
		return kGoroSurpriseFrame
	end
	if self.sitting_pose_ then
		return 8
	end
	if st == "swept_by_wave" or st == "chimney_wait" then
		return self.frozen_frame_
	elseif st == "door_knockback" or st == "stunned" then
		return self.bumped_ and 8 or 6
	elseif st == "blinking" then
		local blink_ticks = floor(self.state_sec_ / kSimStepSec + 1e-6)
		local remaining = 45 - blink_ticks
		local dark = blink_ticks > 0 and remaining > 0 and imod(idiv(remaining, 4), 2) == 0
		if self.bumped_ then
			return (dark and self.kind_ == "meowky") and 10 or 8
		end
		return dark and 9 or 6
	elseif st == "hop_off_ledge" then
		if self.hop_from_knock_ then
			return self.knock_dir_ < 0 and 1 or 0
		end
		return 7
	elseif st == "ceiling_bounce" then
		if self.ceil_from_plain_rise_ and live then
			return self.anim_pose_
		end
		return 7
	elseif st == "aimed_rise" or st == "wall_rebound" or st == "bounce_to_floor" then
		return 7
	elseif st == "shaft_fall" or st == "trap_fall" or st == "trampoline_dip" or st == "trampoline_rise" then
		if live and self.chimney_rest_sec_ <= 0.0 then
			return self.anim_pose_
		end
		local step = floor(self.anim_sec_ / (4.0 * kSimStepSec) + 1e-6)
		return 4 + band(step, 1)
	elseif st == "idle" then
		return live and self.anim_pose_ or 0
	elseif st == "walk" then
		if live then
			return self.anim_pose_
		end
		local step = floor(self.anim_sec_ / (3.0 * kSimStepSec) + 1e-6)
		return band(step, 3)
	end
	return 0
end

-- Keep the original sprite command for replay and collision checks. The
-- foreground roof masks the model once it is below the ridge.
local function align_roof_entry(self, cmd, cam, wx, uy)
	local st = self.state_
	if st == "chimney_wait" or (self.chimney_drop_ and st == "shaft_fall" and uy < kRoofTopUy) then
		cmd.roof_hidden = true
		return
	end
	if not self.chimney_drop_ or uy >= kRoofBottomUy + 16 then return end
	if st ~= "shaft_fall" and st ~= "idle" and st ~= "walk" then return end

	-- Restore normal placement over one body height below the arch. The
	-- bell roof has a floor inside the window, so cats can also leave sideways.
	local weight = 1 - max(0, (uy - kRoofBottomUy) / 16, abs(wx - kChimneyDropWx) / 8)
	if weight > 0 then
		local center = cam:world_to_screen_x(kRoofCenterWx)
		cmd.roof_offset_x = (center - (cam:sprite_to_screen_x(kChimneyDropWx) + 8)) * weight
	end
end

function CatActor:emit_draw(out, cam, held, game_over)
	local st = self.state_
	if st == "inactive" then
		return
	end
	local live = self.control_mode_ == "live"
	local sign
	if self.surprise_sec_ > kSimStepSec + 1e-9 and self.surprise_sec_ <= kGoroSurpriseSec + 1e-9 then
		local sign_sx = cam:sprite_to_screen_x(self.sign_wx_)
		if sign_sx + 16.0 > 0.0 and sign_sx < kRefW then
			sign = draw_commands.image_cmd(out)
			sign.image = "sprites/goro"
			sign.frame_index = (st == "idle") and kGoroSignFrame or kGoroSignWalkFrame
			sign.frame_w = 16
			sign.rel_x = sign_sx / kRefW
			sign.rel_y = cam.to_rel_y(self.sign_uy_)
			out.sprites[#out.sprites + 1] = sign
		end
	end
	local draw_wx = live and floor(self.wx_ + 1e-6) or self.wx_
	local draw_uy = live and floor(self.uy_ + 1e-6) or self.uy_
	local sx = cam:sprite_to_screen_x(draw_wx)
	if sx + 16.0 <= 0.0 or sx >= kRefW then
		return
	end
	local frame = self:select_sprite_frame()
	if frame < 0 then
		return
	end
	local counted = live and (st == "walk" or st == "hop_off_ledge" or st == "shaft_fall"
		or st == "trap_fall" or st == "trampoline_dip" or st == "trampoline_rise")
	local flip
	if (st == "swept_by_wave" or st == "chimney_wait") and live then
		flip = self.frozen_flip_
	elseif counted then
		flip = self.anim_flip_
	else
		flip = self.facing_right_
	end
	local cmd = draw_commands.image_cmd(out)
	cmd.image = (self.kind_ == "goro") and "sprites/goro" or "sprites/meowky"
	cmd.frame_index = frame
	cmd.frame_w = 16
	if live then align_roof_entry(self, cmd, cam, draw_wx, draw_uy) end
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(draw_uy)
	cmd.flip_h = flip
	local act, sec, right, hold, rate = cat_motion(self, frame, held or false, game_over)
	cmd.motion_sec, cmd.motion_held, cmd.motion_rate = sec, hold, rate
	local clips = self.kind_ == "goro" and goro_clips or meowky_clips
	if live and act == clips.walk then
		-- Keep rel_x on the recorded sprite grid. Only the model uses the
		-- fractional position and the start of the current step.
		cmd.walk_x = sx + (self.wx_ - draw_wx)
		cmd.walk_prev_sec = self.previous_walk_sec_
	end
	if self.kind_ == "goro" then
		cmd.goro_act, cmd.goro_right = act, right
		-- Only suppress a paired sign. The actor may have been culled even
		-- though its placard at x - 8 is still visible.
		if sign and cmd.goro_act == 6 then sign.goro_sign = true end
	else
		cmd.meowky_act, cmd.meowky_right = act, right
		if st == "trap_stunned" then
			-- Falling can advance slightly beyond the floor. Seat the model
			-- on it without changing the position used by physics and replays.
			cmd.meowky_floor_offset = self.trap_land_uy_ - draw_uy
		end
	end
	out.sprites[#out.sprites + 1] = cmd
end

function CatActor:advance_walk_anim(dt_sec)
	self.pre_walk_anim_count_ = self.anim_count_
	self.anim_tick_sec_ = self.anim_tick_sec_ + dt_sec
	while self.anim_tick_sec_ + 1e-9 >= kSimStepSec do
		self.anim_tick_sec_ = self.anim_tick_sec_ - kSimStepSec
		self.anim_count_ = self.anim_count_ + 1
		if imod(self.anim_count_, 2) == 0 then
			self.anim_pose_ = imod(idiv(self.anim_count_, 2), 4)
			self.anim_flip_ = (self.move_dir_ > 0)
			self.sitting_pose_ = false
		end
	end
end

function CatActor:advance_fall_anim(dt_sec)
	self.anim_tick_sec_ = self.anim_tick_sec_ + dt_sec
	while self.anim_tick_sec_ + 1e-9 >= kSimStepSec do
		self.anim_tick_sec_ = self.anim_tick_sec_ - kSimStepSec
		self.anim_count_ = self.anim_count_ + 1
		if imod(self.anim_count_, 2) == 0 then
			self.anim_pose_ = 4 + imod(idiv(self.anim_count_, 4), 2)
			self.anim_flip_ = false
		end
	end
end

function CatActor:step_dip(ctx)
	local st = self.dip_path_:step(ctx.trampolines[self.shaft_idx_ + 1], false, self.uy_, true)
	self.uy_ = st.uy
	if st.fell_through then
		local count = self.anim_count_
		local flip = self.anim_flip_
		self:begin_shaft_fall(self.wx_, 2.0 * floor((self.uy_ + 1e-6) / 2.0) + self.shaft_speed_px_per_sec_ * kSimStepSec)
		self.anim_count_ = count
		self.anim_flip_ = flip
		return
	end
	if st.ended then
		self.state_ = "trampoline_rise"
		self.state_sec_ = 0.0
	end
end

return CatActor
