-- The actor owns state, animation clocks and update order. cat_ai chooses
-- actions, cat_ground and cat_shaft move the cat, and cat_draw reads the pose.

local constants = require "mappy.core.constants"
local ai = require "mappy.world.cat_ai"
local ground = require "mappy.world.cat_ground"
local shaft = require "mappy.world.cat_shaft"
local cat_draw = require "mappy.world.cat_draw"
local rules = require "mappy.world.cat_rules"
local adrenaline = require "mappy.world.adrenaline"
local numeric = require "mappy.support.numeric"
local shaft_serves_floor = require("mappy.world.mansion_layout").shaft_serves_floor
local trampoline_mod = require "mappy.world.trampoline"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local idiv, imod = numeric.idiv, numeric.imod
local floor, abs, max = math.floor, math.abs, math.max
local TrampolineDipPath = trampoline_mod.TrampolineDipPath

local kScriptedWalkSpeedPxPerSec = 1.0 / kSimStepSec
local kMeowkyWalkSpeedPxPerSec = constants.kMeowkyWalkSpeedPxPerSec
local kMeowkyShaftSpeedPxPerSec = 1.875 / kSimStepSec
local kGoroWalkSpeedPxPerSec = constants.kGoroWalkSpeedPxPerSec
local kGoroShaftSpeedPxPerSec = 2.0 / kSimStepSec

local kScriptedSweepDurationSec = 83.0 * kSimStepSec
local kGoroBusy = { approach_item = true, hiding_behind_item = true, surprised_behind_item = true,
	leave_item = true, trap_landed = true }
local kBellStunSec = 211.0 * kSimStepSec
local kGoroItemHideSec = 120.0 * kSimStepSec

local kChimneySpawnUy = rules.kChimneySpawnUy
local kChimneyDropPoseCount = 1
local kTopFloorUy, kBottomFloorUy = rules.kTopFloorUy, rules.kBottomFloorUy
local kCatLayoutOffsetX = rules.kCatLayoutOffsetX

local CatActor = {}
CatActor.__index = CatActor
CatActor.mappy_side = ai.mappy_side
CatActor.choose_side = ai.choose_side
CatActor.turn_back = ai.turn_back
CatActor.ceiling_floor_uy = ai.ceiling_floor_uy
CatActor.enter_ceiling_bounce_ai = ai.enter_ceiling_bounce_ai
CatActor.update_meowky_ai = ai.update_meowky_ai
CatActor.update_goro_ai = ai.update_goro_ai
CatActor.goro_surprised_tick = ai.goro_surprised_tick
CatActor.hit_by_door = ground.hit_by_door
CatActor.knock_by_shut_press = ground.knock_by_shut_press
CatActor.knock_by_open_press = ground.knock_by_open_press
CatActor.step_walk = ground.step_walk
CatActor.begin_hop_off_ledge = shaft.begin_hop_off_ledge
CatActor.begin_shaft_fall = shaft.begin_shaft_fall
CatActor.land_on_floor_from_fall = shaft.land_on_floor_from_fall
CatActor.step_shaft_fall = shaft.step_shaft_fall
CatActor.step_dip = shaft.step_dip
CatActor.begin_aimed_rise = shaft.begin_aimed_rise
CatActor.step_aimed_rise = shaft.step_aimed_rise
CatActor.step_bounce_to_floor = shaft.step_bounce_to_floor
CatActor.begin_wall_rebound = shaft.begin_wall_rebound
CatActor.update_live_motion_wall_rebound = shaft.update_live_motion_wall_rebound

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
		stood_last_step_ = false,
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
	self.lying_sec_ = 0.0 -- Only for the stars of a scripted cat, which never gets up.
	ai.reset(self)
	self.anim_count_ = 0
	self.anim_pose_ = 0
	self.anim_flip_ = false
	self.anim_tick_sec_ = 0.0
	self.state_ = "inactive"

	self.wx_ = 0.0
	self.uy_ = kBottomFloorUy
	self.walk_speed_px_per_sec_ = kScriptedWalkSpeedPxPerSec
	self.shaft_speed_px_per_sec_ = kMeowkyShaftSpeedPxPerSec
	self.stun_duration_sec_ = rules.kStunDurationSec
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
	self.landed_sec_ = nil -- Since it came out of a shaft.
	self.turned_dir_, self.think_sec_ = nil, nil -- While the clover sends it back.
	self.charm_sec_, self.charm_left_sec_ = nil, nil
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
	self.wx_ = wx
	self.uy_ = uy
	self.walk_speed_px_per_sec_ = (kind == "goro") and kGoroWalkSpeedPxPerSec or kMeowkyWalkSpeedPxPerSec
	self.shaft_speed_px_per_sec_ = (kind == "goro") and kGoroShaftSpeedPxPerSec or kMeowkyShaftSpeedPxPerSec
	self.move_dir_ = (initial_hdir > 0) and 1 or ((initial_hdir < 0) and -1 or 0)
	self.facing_right_ = false
	self.state_ = (self.move_dir_ ~= 0) and "walk" or "idle"
	ai.start(self, role, initial_vdir)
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
-- On its feet and out to catch him. Goro is not while he is busy with an item, nor a cat on its way back.
function CatActor:is_hunting()
	return self:is_knockable() and not self.turned_dir_ and not (self:is_goro() and kGoroBusy[self.ai_goal_])
end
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

local function freeze_pose(self, cause)
	self.frozen_frame_, self.frozen_act_, self.frozen_sec_, self.frozen_right_ = cat_draw.frozen_pose(self, cause)
end

-- speed: the wave's own, so the cat stays in front of it in every round.
function CatActor:sweep_by_microwave(dir, speed)
	local st = self.state_
	if st == "inactive" or self:is_swept() or st == "bell_stunned" or st == "trap_stunned" then
		return
	end
	freeze_pose(self, "wave")
	self.frozen_flip_ = self.facing_right_
	self.move_dir_ = (dir >= 0) and 1 or -1
	self.sweep_speed_px_per_sec_ = speed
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
		self.wx_ = self.wx_ - self.move_dir_ * self.sweep_speed_px_per_sec_ * kSimStepSec
	end
	self.state_ = "chimney_wait"
	self.state_sec_ = 0.0
	self.chimney_beats_ = 4 + max(0, slot_index)
	self.chimney_checked_step_ = chimney_timer:steps()
	if restarts_cooldown then
		chimney_timer:restart_cooldown()
		self.chimney_checked_step_ = self.chimney_checked_step_ + 1
	end
	self.wx_ = rules.kChimneyDropWx + (self.wx_ - floor(self.wx_ + 1e-9))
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
	freeze_pose(self, "bell")
	self.bell_in_shaft_ = st == "hop_off_ledge" or st == "bounce_to_floor" or st == "wall_rebound"
		or st == "aimed_rise" or rules.is_floating(st)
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
		ground.step_scripted_walk(self, dt_sec)
	elseif st == "door_knockback" then
		ground.step_scripted_knockback(self, dt_sec)
	elseif st == "stunned" then
		self.lying_sec_ = self.lying_sec_ + dt_sec
	elseif st == "swept_by_wave" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + kTimeEpsilon >= kScriptedSweepDurationSec then
			self.state_ = "inactive"
		else
			local step = floor(self.state_sec_ * self.sweep_speed_px_per_sec_ + 1e-6)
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
	if ctx.runaway and adrenaline.outruns(ctx.runaway, self.wx_ - kCatLayoutOffsetX, self, ctx.mappy_wx) then return end
	if self:reaches_mappy_at(ctx.mappy_catch_wx, ctx.mappy_uy) then
		ctx.mappy_caught_out = true
		ctx.caught_by_cat = true
		ctx.caught_cat_wx = floor(self.wx_ + 1e-6) - kCatLayoutOffsetX
		ctx.caught_cat_uy = floor(self.uy_ + 1e-6)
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
	if st == "idle" then return ground.step_stand(self, ctx) end
	self.stood_last_step_ = false
	if st == "inactive" then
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
			ai.resume(self)
			self:step_live_physics(dt_sec, ctx)
			return
		end
	elseif st == "swept_by_wave" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ > kSimStepSec + 1e-9 then
			self.wx_ = self.wx_ + self.move_dir_ * self.sweep_speed_px_per_sec_ * dt_sec
		end
	elseif st == "door_knockback" then
		ground.step_knockback(self, dt_sec, ctx)
	elseif st == "stunned" or st == "blinking" then
		ground.step_recovery(self, dt_sec, false)
	elseif st == "trap_fall" then
		self.uy_ = self.uy_ + self.shaft_speed_px_per_sec_ * dt_sec
		self.anim_sec_ = self.anim_sec_ + dt_sec
		if self.uy_ + 1e-9 >= self.trap_land_uy_ then
			self.state_sec_ = 0.0
			if self.kind_ == "goro" then
				self.uy_ = self.trap_land_uy_
				self.state_ = "idle"
				ai.trap_landing(self)
			else
				self.state_ = "trap_stunned"
				self.trap_landed_ = true
			end
		else
			self:advance_fall_anim(dt_sec)
		end
	elseif st == "trap_stunned" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.state_sec_ + 1e-9 >= rules.kTrapStunSec then
			self.uy_ = self.trap_land_uy_
			self.walk_sec_, self.previous_walk_sec_ = 0.0, 0.0
			self.state_ = "idle"
			self.state_sec_ = 0.0
			ai.resume(self)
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
		-- A hop from the top floor can be hit above every floor its shaft serves.
		local own = self.bell_in_shaft_ and ctx.layout.shafts[self.shaft_idx_ + 1]
		if own then
			self:begin_shaft_fall(own.actor_center_wx + kCatLayoutOffsetX, self.uy_)
			return
		end
		self.state_ = "walk"
		self.state_sec_ = 0.0
		self.move_dir_ = self.facing_right_ and 1 or -1
	elseif st == "walk" then
		self:step_walk(dt_sec, ctx)
	else
		shaft.step(self, dt_sec, ctx)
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
	if self.landed_sec_ then self.landed_sec_ = self.landed_sec_ + dt_sec end
	if self.charm_sec_ then
		self.charm_sec_ = self.charm_sec_ + dt_sec
		if self.charm_left_sec_ then
			self.charm_left_sec_ = self.charm_left_sec_ + dt_sec
			if self.charm_left_sec_ >= rules.kCharmFadeSec then self.charm_sec_, self.charm_left_sec_ = nil, nil end
		end
	end

	local st = self.state_
	if st ~= "idle" then
		-- Keep the float loop running through a dip and the following rise.
		self.float_sec_ = rules.is_floating(st) and self.float_sec_ + dt_sec or 0.0
	end
	ai.step(self, dt_sec, ctx)
	-- Only actual travel along a floor advances MK01 and G02. A blocked turn, a
	-- knockback or landing from a shaft must not count as a walking step.
	self.previous_walk_sec_ = self.walk_sec_
	local walking = self.state_ == "walk"
	self:step_live_physics(dt_sec, ctx)
	if walking and self.state_ == "walk" then
		local speed = self.kind_ == "goro" and kGoroWalkSpeedPxPerSec or kMeowkyWalkSpeedPxPerSec
		self.walk_sec_ = self.walk_sec_ + abs(self.wx_ - self.step_start_wx_) / speed
	end
end

function CatActor:update_game_over(dt_sec, ctx)
	if self.control_mode_ ~= "live" or self.kind_ == "goro" or dt_sec <= 0.0 then
		return
	end
	local st = self.state_
	self.previous_walk_sec_ = self.walk_sec_
	if st == "walk" then
		ground.step_game_over_walk(self, dt_sec)
	elseif st == "stunned" or st == "blinking" then
		ground.step_recovery(self, dt_sec, true)
	elseif st == "shaft_fall" or st == "trampoline_dip" or st == "trampoline_rise" or st == "ceiling_bounce" then
		self.house_cleared_ = true
		self.float_sec_ = self.float_sec_ + dt_sec
		self:step_live_physics(dt_sec, ctx)
	end
end

function CatActor:select_sprite_frame()
	return cat_draw.select_sprite_frame(self)
end

function CatActor:emit_draw(out, cam, held, game_over)
	cat_draw.emit(self, out, cam, held, game_over)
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

return CatActor
