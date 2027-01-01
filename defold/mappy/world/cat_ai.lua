-- Meowky and Goro share the actor's state. Choose a goal before motion,
-- and respond to contacts at the point where physics detects them.
local rules = require "mappy.world.cat_rules"
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local effective_rise_shaft = require("mappy.world.mansion_layout").effective_rise_shaft
local abs, floor, min, max = math.abs, math.floor, math.min, math.max
local kCatLayoutOffsetX, kFloorSpacing = rules.kCatLayoutOffsetX, rules.kFloorSpacing
local kCeilingToFloorUy = 4.0
local kGoroSignOffset = 8.0
local M = {}

function M.reset(self)
	self.ai_role_ = "chaser"
	self.ai_slot_ = 0
	self.ai_goal_ = "chase_mappy"
	self.obstacle_floor_uy_ = rules.kBottomFloorUy
	self.target_floor_uy_ = rules.kBottomFloorUy
	self.escape_dir_ = 1
	self.patrol_hdir_ = -1
	self.patrol_vdir_ = 1
	self.waiting_for_rise_ = false
	self.waiting_for_ceil_dip_ = false
end

function M.resume(self)
	self.ai_goal_ = self:is_goro() and "patrol" or "chase_mappy"
	self.waiting_for_rise_ = false
	self.waiting_for_ceil_dip_ = false
end

function M.start(self, role, initial_vdir)
	self.ai_role_ = role
	self.patrol_hdir_ = self.move_dir_ ~= 0 and self.move_dir_ or -1
	self.patrol_vdir_ = initial_vdir >= 0 and 1 or -1
	self.target_floor_uy_ = self.uy_
	M.resume(self)
end

-- A closed Power Door sends Goro back along the floor, while Meowky
-- keeps the blocked direction for its exit on the adjacent floor.
function M.avoid_obstacle(self, floor_uy, escape_dir, patrol_dir)
	self.obstacle_floor_uy_ = floor_uy
	self.escape_dir_ = escape_dir
	self.waiting_for_rise_ = true
	if self:is_goro() then
		self.patrol_hdir_ = patrol_dir or escape_dir
		self.target_floor_uy_ = floor_uy
		self.ai_goal_ = "patrol"
		self.sitting_pose_ = false
	else
		self.ai_goal_ = "avoid_obstacle_floor"
	end
end

function M.leave_ledge(self)
	self.behind_items_ = false
	self.sitting_pose_ = false
	if self:is_goro() and not self.waiting_for_rise_ then
		self.target_floor_uy_ = self.uy_
	end
end

function M.enter_ceiling_bounce_ai(self, top_uy)
	self.waiting_for_ceil_dip_ = true
	if self:is_goro() then
		self.target_floor_uy_ = top_uy - self.patrol_vdir_ * kFloorSpacing
		self.waiting_for_rise_ = true
		self.ai_goal_ = "patrol"
		self.behind_items_ = false
		self.sitting_pose_ = false
	else
		self.ai_goal_ = "recover_from_ceiling"
	end
end

function M.finish_bounce(self, layout)
	M.resume(self)
	if not self:is_goro() then return end
	self.patrol_hdir_ = self.arc_dir_
	if self.uy_ <= layout.top_floor_uy + 2.0 then
		self.patrol_vdir_ = 1
	elseif self.uy_ >= layout.bottom_floor_uy - 2.0 then
		self.patrol_vdir_ = -1
	end
end

function M.trap_landing(self)
	self.patrol_hdir_ = self.facing_right_ and 1 or -1
	self.ai_goal_ = "trap_landed"
	self.trap_land_delay_ = true
	self.waiting_for_rise_ = false
	self.waiting_for_ceil_dip_ = false
end

function M.chimney_landing(self)
	if self:is_goro() then
		self.sitting_pose_ = true
		self.facing_right_ = false
		self.chimney_rest_sec_ = rules.kGoroChimneyRestSec
	else
		self.state_ = "idle"
		self.move_dir_ = 0
		self.ai_goal_ = "chase_mappy"
	end
end

function M.step_chimney_rest(self, dt_sec)
	self.chimney_rest_sec_ = max(0.0, self.chimney_rest_sec_ - dt_sec)
	if self.chimney_rest_sec_ > 0.0 then return end
	self.sitting_pose_ = false
	self.move_dir_ = -1
	self.patrol_hdir_ = -1
	self.patrol_vdir_ = 1
	self.facing_right_ = false
	self.state_ = "walk"
	self.state_sec_ = 0.0
	self.ai_goal_ = "patrol"
end

-- Meowky chases the player's projected height, unless returning from
-- an obstacle or the ceiling. A broken trampoline can join two shafts.
function M.ceiling_floor_uy(layout, shaft_idx, trampolines)
	if shaft_idx >= #layout.shafts then return rules.kTopFloorUy end
	local shaft = trampolines and effective_rise_shaft(layout, shaft_idx, trampolines)
		or layout.shafts[shaft_idx + 1]
	return shaft.ceiling_bounce_uy + kCeilingToFloorUy
end

function M.mappy_side(self, ctx)
	local dx = floor(self.wx_ + 1e-6) - kCatLayoutOffsetX - floor(ctx.mappy_wx + 1e-6)
	return (dx > 0.0) and -1 or 1
end

function M.choose_side(self, ctx)
	if self.ai_role_ == "chaser" then
		local held = ctx.side_choices and ctx.side_choices.at_step and ctx.side_choices.at_step(self.ai_slot_)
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

function M.update_meowky_ai(self, ctx)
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
			self:begin_aimed_rise(self:mappy_side(ctx))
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
			self:begin_aimed_rise(self.escape_dir_)
			self.ai_goal_ = "chase_mappy"
		end
	elseif goal == "recover_from_ceiling" then
		if self.state_ == "trampoline_dip" then
			self.waiting_for_ceil_dip_ = false
		elseif not self.waiting_for_ceil_dip_ and self.state_ == "trampoline_rise" then
			local ceil_fl_uy = M.ceiling_floor_uy(ctx.layout, self.shaft_idx_, ctx.trampolines)
			if floor(self.uy_ + 1e-6) <= ceil_fl_uy then
				self:begin_aimed_rise(self:mappy_side(ctx))
				self.ai_goal_ = "chase_mappy"
			end
		end
	else
		self.ai_goal_ = "chase_mappy"
	end
end

-- Goro chooses the first uncollected item in range, in layout order.
local function scan_goro_items(self, items)
	for _, inst in ipairs(items) do
		local item = inst.def
		if not inst.collected and abs(item.uy - self.uy_) <= 2.0 then
			local dx = abs(floor(self.wx_ + 1e-6) - item.wx)
			if dx <= 2.5 then return "at_item", item.wx end
			if dx <= 16.5 then return "nearby" end
		end
	end
end

local function begin_surprise(self, ctx)
	ctx.goro_surprise_bonus_out = ctx.goro_surprise_bonus_out + 1
	self.surprise_sec_ = rules.kGoroSurpriseSec
	self.sign_wx_ = self.wx_ - kGoroSignOffset
	self.sign_uy_ = self.uy_ - kGoroSignOffset
	self.hide_timer_sec_ = rules.kGoroSurpriseSec - kSimStepSec
	self.ai_goal_ = "surprised_behind_item"
end

function M.goro_surprised_tick(self, dt_sec)
	self.hide_timer_sec_ = self.hide_timer_sec_ - dt_sec
	if self.hide_timer_sec_ <= 1e-9 then
		self.move_dir_ = self.patrol_hdir_
		self.facing_right_ = (self.move_dir_ > 0)
		self.state_ = "walk"
		self.state_sec_ = 0.0
		self.ai_goal_ = "leave_item"
	end
end

local function start_patrol_walk(self)
	self.move_dir_ = self.patrol_hdir_
	self.facing_right_ = (self.move_dir_ > 0)
	self.state_ = "walk"
	self.state_sec_ = 0.0
end

local function patrol(self, ctx)
	if self.state_ == "idle" or self.state_ == "walk" then
		if not self.waiting_for_rise_ then
			if scan_goro_items(self, ctx.items) == "nearby" then
				self.behind_items_ = true
				self.ai_goal_ = "approach_item"
				-- He can land from a shaft already near the item: walk on towards it.
				if self.state_ == "idle" then start_patrol_walk(self) end
				return
			end
			self:check_catch_mappy(ctx)
		end
		if self.state_ == "idle" then start_patrol_walk(self) end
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
			self:begin_aimed_rise(self.patrol_hdir_)
		end
	elseif self.state_ == "trampoline_dip" then
		self.waiting_for_ceil_dip_ = false
	end
end

local function approach_item(self, ctx)
	if self.waiting_for_rise_ then
		self.ai_goal_ = "patrol"
		return
	end
	local scan, item_wx = scan_goro_items(self, ctx.items)
	if scan ~= "at_item" then return end
	self.wx_ = item_wx + (self.wx_ - floor(self.wx_ + 1e-6))
	self.move_dir_ = 0
	self.state_ = "idle"
	self.sitting_pose_ = true
	self.facing_right_ = false
	self.hide_timer_sec_ = self.goro_hide_duration_sec_
	self.ai_goal_ = "hiding_behind_item"
end

function M.update_goro_ai(self, dt_sec, ctx)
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
		patrol(self, ctx)
	elseif goal == "approach_item" then
		approach_item(self, ctx)
	elseif goal == "hiding_behind_item" and self:touches_mappy(ctx) then
		begin_surprise(self, ctx)
	elseif goal == "hiding_behind_item" or goal == "surprised_behind_item" then
		self:goro_surprised_tick(dt_sec)
	elseif goal == "trap_landed" then
		if self.trap_land_delay_ then
			self.trap_land_delay_ = false
			return
		end
		begin_surprise(self, ctx)
		self.sitting_pose_ = true
	elseif goal == "leave_item" then
		if not scan_goro_items(self, ctx.items) then
			self.behind_items_ = false
			self.ai_goal_ = "patrol"
		end
	else
		self.ai_goal_ = "patrol"
	end
end

-- Sent back into its shaft by the clover: it thinks, then walks the few steps and hops in.
function M.turn_back(self, think_sec)
	local dir = -self.arc_dir_
	self.turned_dir_, self.think_sec_ = dir, think_sec
	self.charm_sec_, self.charm_left_sec_ = 0.0, nil
	self.state_, self.state_sec_ = "idle", 0.0
	self.move_dir_, self.facing_right_ = dir, dir > 0
	self.patrol_hdir_ = dir
	self.waiting_door_idx_ = -1
	M.resume(self)
end

-- Returns whether the cat still minds nobody. Anything that takes it off its feet or turns it ends that.
local function step_turned(self, dt_sec)
	if self.state_ == "idle" then
		self.think_sec_ = self.think_sec_ - dt_sec
		if self.think_sec_ <= 1e-9 then
			self.state_, self.state_sec_ = "walk", 0.0
		end
		return true
	end
	if self.state_ == "walk" and self.move_dir_ == self.turned_dir_ then return true end
	self.turned_dir_, self.think_sec_ = nil, nil
	self.charm_left_sec_ = 0.0
	return false
end

function M.step(self, dt_sec, ctx)
	if self.turned_dir_ and step_turned(self, dt_sec) then return end
	local st = self.state_
	if self:is_swept() or st == "bell_stunned" or st == "trap_fall" or st == "trap_stunned" then return end
	if self:is_goro() then
		self:update_goro_ai(dt_sec, ctx)
	else
		self:update_meowky_ai(ctx)
	end
end

return M
