-- Ground movement for Meowky and Goro. The mansion handles player requests
-- and awards points. A cat can also open a door or walk into its moving leaf.
local constants = require "mappy.core.constants"
local rules = require "mappy.world.cat_rules"
local ai = require "mappy.world.cat_ai"
local motion = require "mappy.world.enemy_motion"
local layout = require "mappy.world.mansion_layout"
local clamp = require("mappy.support.numeric").clamp
local kSimStepSec = constants.kSimStepSec
local kCatLayoutOffsetX = rules.kCatLayoutOffsetX
local floor, abs, min = math.floor, math.abs, math.min
local arshift = bit.arshift
local kLeftWallTurnWx, kRightWallTurnWx = 8, 434
local M = {}

-- A knock can leave a cat this far past the end of its floor: its longest step, then the first step
-- of the walk that takes the cat into the shaft.
local kPastLedgePx = 9.0

local kKnockbackDx = {
	0.0, 1.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0,
	30.0, 32.0, 34.0, 35.0, 36.0, 37.0, 38.0,
}

local function door_probe(whole_wx, dir)
	return dir < 0 and whole_wx - 1.0 or whole_wx + 14.0
end

local function touches_hinge(probe, hinge)
	return probe >= hinge - 0.5 and probe < hinge + 7.5
end

local kShutReach = 24.0

-- dir: the way the leaf shuts. reach: how far it stands out from the hinge.
local function in_shut_swing(whole_wx, dir, origin, reach)
	reach = reach or kShutReach
	if dir < 0 then return whole_wx >= origin + 1.0 and whole_wx < origin + 1.0 + reach end
	return whole_wx >= origin - 6.0 - reach and whole_wx < origin - 6.0
end

local function front_on_open_leaf(d, wx, move_dir)
	local gx = floor(wx - 1.0 + 1e-6)
	local hinge_col = rules.door_column(d:hinge_wx())
	if d:opens_right() then
		local front_col = arshift(gx + 15, 3)
		return move_dir > 0 and (front_col == hinge_col + 1 or front_col == hinge_col + 2)
	end
	local front_col = arshift(gx, 3)
	return move_dir < 0 and (front_col == hinge_col - 1 or front_col == hinge_col - 2)
end

function M.hit_by_door(self, dir, walked_in)
	if self.state_ == "inactive" or self:is_swept() then return end
	self.knock_dir_ = dir >= 0 and 1 or -1
	self.knock_origin_wx_ = self.wx_
	self.state_sec_ = 0.0
	self.behind_items_ = false
	self.sitting_pose_ = false
	self.move_dir_ = self.knock_dir_
	self.state_ = "door_knockback"
	if self.control_mode_ == "scripted" then
		self.wx_ = self.knock_origin_wx_ + self.knock_dir_
		return
	end
	self.facing_right_ = self.knock_dir_ < 0
	if not walked_in then
		self.wx_ = self.knock_origin_wx_ + self.knock_dir_
		self.state_sec_ = kSimStepSec
	end
	-- Goro keeps the way he was heading, whichever side the door came from.
	ai.avoid_obstacle(self, self.uy_, -self.knock_dir_, self.patrol_hdir_)
end

-- A cat that stands in front of a moving door, facing the leaf, is in its swing. Goro turns left
-- as soon as he has stopped, so then only a door that opens right can catch him.
local function stands_in_swing(self, d, reach)
	if d:is_power() or abs(d:floor_uy() - self.uy_) > 2.0 then return false end
	local shut_dir = d:opens_right() and -1 or 1
	local dir = self.facing_right_ and 1 or -1
	if self:is_goro() and self.stood_last_step_ and not self.turned_dir_ then dir = -1 end
	return dir == shut_dir and in_shut_swing(floor(self.wx_ + 1e-6), shut_dir, d:hinge_wx(), reach), shut_dir
end

-- A shutting leaf hits as soon as Mappy presses, one of a spent Power Door from its first beat.
-- A cat can also come to a stop while the door shuts. An opening leaf hits when it gets to the cat,
-- and pushes the cat the other way. The half open leaf reaches less far.
local function meet_swing(self, d, open_beats, shut_beats)
	if open_beats == 0 and shut_beats == 0 then return false end
	local half = open_beats == 1 or shut_beats == 2
	local reach = half and (d:opens_right() and 8.0 or 16.0) or kShutReach
	local hit, shut_dir = stands_in_swing(self, d, reach)
	if hit then self:hit_by_door(open_beats > 0 and -shut_dir or shut_dir, true) end
	return hit
end

function M.step_stand(self, ctx)
	for _, d in ipairs(ctx.doors) do
		if meet_swing(self, d, d:open_beats(), d:shut_beats()) then
			if d:mappy_request_pending() then ctx.door_knock_bonus_out = ctx.door_knock_bonus_out + 1 end
			return
		end
	end
	self.stood_last_step_ = true
end

-- A door whose press took the beat just gone has already swung once.
function M.knock_by_open_press(self, d)
	return self.control_mode_ == "live" and self.state_ == "idle" and d:took_press_beat() and meet_swing(self, d, 1, 0)
end

-- A cat already in the swing at the previous step takes the first knock
-- immediately. A new contact starts at the current step's original position.
function M.knock_by_shut_press(self, d)
	if self.control_mode_ ~= "live" then return 0 end
	if self.state_ == "idle" then
		local waits_for_beat = d:shows_spent_leaf()
		if waits_for_beat and not d:took_press_beat() or not stands_in_swing(self, d) then return 0 end
		self:hit_by_door(d:opens_right() and -1 or 1, waits_for_beat)
		return rules.kKnockScoreNow
	end
	if self.state_ ~= "walk" or not self.step_start_walking_
		or not self.prev_step_start_walking_ or d:is_power() or abs(d:floor_uy() - self.uy_) > 2.0 then
		return 0
	end
	local shut_dir = d:opens_right() and -1 or 1
	if self.move_dir_ ~= shut_dir then
		local swung = d:has_swung_shut() or (d:takes_shut_step_now() and d:took_press_beat())
		if not swung or not front_on_open_leaf(d, self.step_start_wx_, self.move_dir_) then return 0 end
	else
		local hinge = d:hinge_wx()
		if in_shut_swing(floor(self.prev_step_start_wx_ + 1e-6), shut_dir, hinge) then
			self.wx_ = self.prev_step_start_wx_
			self:hit_by_door(shut_dir, false)
			return rules.kKnockScoreNow
		end
		if not in_shut_swing(floor(self.step_start_wx_ + 1e-6), shut_dir, hinge) then return 0 end
	end
	self.wx_ = self.step_start_wx_
	self:hit_by_door(shut_dir, true)
	return rules.kKnockScoreNextStep
end

local function opening_hits(d, whole_wx, dir, hinge)
	local right = d:opens_right()
	if (dir < 0 and not right) or (dir > 0 and right) then return false end
	local frame = d:swing_frame()
	if dir < 0 then
		local reach = frame >= 2 and 24.0 or 13.0
		return whole_wx >= hinge - 11.0 and whole_wx <= hinge + reach
	end
	local from = hinge - 14.0
	if frame >= 2 then
		from = d:wx() - 14.0
	elseif frame >= 1 then
		from = d:wx() - 7.0
	end
	return whole_wx >= from and whole_wx <= hinge + 6.0
end

local function closing_hits(d, wx, whole_wx, dir, shut_dir)
	if dir ~= shut_dir then
		if not d:has_swung_shut() then return false end
		if front_on_open_leaf(d, wx, dir) then return true end
	elseif d:swing_frame() > 4 then
		return false
	end
	local origin = dir < 0 and d:wx() or d:wx() + 16.0
	return in_shut_swing(whole_wx, dir, origin)
end

local function turn_back(self, dt_sec)
	self:advance_walk_anim(dt_sec)
	local blocked_dir = self.move_dir_
	self.move_dir_ = -blocked_dir
	self.facing_right_ = self.move_dir_ > 0
	ai.avoid_obstacle(self, self.uy_, blocked_dir, self.move_dir_)
	self.anim_sec_ = self.anim_sec_ + dt_sec
end

local function walk_into_door(self, dt_sec, ctx)
	local dir = self.move_dir_
	local whole_wx = floor(self.wx_ + 1e-6)
	local probe = door_probe(whole_wx, dir)
	for i, d in ipairs(ctx.doors) do
		if abs(d:floor_uy() - self.uy_) <= 2.0 then
			local hinge = d:hinge_wx()
			local opened_now = false
			if d:is_closed() and touches_hinge(probe, hinge) then
				if d:is_power() then
					turn_back(self, dt_sec)
					return true
				end
				if self.waiting_door_idx_ < 0 then
					opened_now = d:open()
					if opened_now then d:note_cat_opened() end
					self.waiting_door_idx_ = i - 1
				end
			end
			local knock_dir, score
			if d:is_opening() and opening_hits(d, whole_wx, dir, hinge) then
				knock_dir = -dir
				score = d:mappy_request_pending() or (d:last_mappy_press() and not opened_now)
			elseif d:is_closing() then
				local shut_dir = d:opens_right() and -1 or 1
				if closing_hits(d, self.wx_, whole_wx, dir, shut_dir) then
					knock_dir = shut_dir
					score = d:mappy_request_pending()
				end
			end
			if knock_dir then
				if score then
					ctx.door_knock_bonus_out = ctx.door_knock_bonus_out + 1
				elseif opened_now then
					d:note_cat_knocked_itself()
				end
				self:hit_by_door(knock_dir, true)
				return true
			end
		end
	end
	return false
end

-- A floor that runs on to the outer wall has no shaft to hop into. The cat stops for
-- one step with its front at the wall, then walks back, as at a closed Power Door.
local function faces_outer_wall(self)
	local whole_wx = floor(self.wx_ + 1e-6)
	if self.move_dir_ < 0 then return whole_wx <= kLeftWallTurnWx end
	return whole_wx >= kRightWallTurnWx
end

-- Walking looks up the floor after the step. Knockback can skip over an
-- entire ledge, so use its starting floor and probe at the edge itself.
local function reached_edge(self, house, knocked)
	local x, y = self.wx_, self.uy_
	local from = knocked and self.knock_origin_wx_ or x
	local dir = knocked and self.knock_dir_ or self.move_dir_
	for _, fl in ipairs(house.floors) do
		if abs(fl.uy - y) <= 2.0 then
			local left, right = fl.x_min + kCatLayoutOffsetX, fl.x_max + kCatLayoutOffsetX
			if from >= left - 2.0 and from <= right + (dir > 0 and kPastLedgePx or 2.0) then
				if dir < 0 and floor(x + 1e-6) <= left then return left, left, right end
				if dir > 0 and x + (knocked and 0.0 or 1e-6) >= right then return right, left, right end
				return
			end
		end
	end
end

function M.step_walk(self, dt_sec, ctx)
	if self.move_dir_ == 0 then
		self.state_ = "idle"
		return
	end
	self.facing_right_ = self.move_dir_ > 0
	if faces_outer_wall(self) then
		turn_back(self, dt_sec)
		return
	end
	if walk_into_door(self, dt_sec, ctx) then return end

	self.wx_ = self.wx_ + self.move_dir_ * self.walk_speed_px_per_sec_ * dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	self:advance_walk_anim(dt_sec)
	local edge, left, right = reached_edge(self, ctx.layout, false)
	if not edge then return end
	local sh = layout.find_ledge_shaft(ctx.layout, edge, self.uy_, self.move_dir_, kCatLayoutOffsetX)
	if sh then
		self:begin_hop_off_ledge(sh, self.move_dir_)
	else
		self.wx_ = clamp(self.wx_, left, right)
	end
end

-- Scripted and GAME OVER walks ignore the doors and ledges.
function M.step_scripted_walk(self, dt_sec)
	self.state_sec_ = self.state_sec_ + dt_sec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	self.wx_ = self.wx_ + self.move_dir_ * self.walk_speed_px_per_sec_ * dt_sec
end

function M.step_game_over_walk(self, dt_sec)
	self.wx_ = self.wx_ + self.move_dir_ * rules.kGameOverWalkSpeedPxPerSec * dt_sec
	self.walk_sec_ = self.walk_sec_ + rules.kGameOverWalkSpeedPxPerSec * dt_sec / constants.kMeowkyWalkSpeedPxPerSec
	self.anim_sec_ = self.anim_sec_ + dt_sec
	self:advance_walk_anim(dt_sec)
end

local function knockback_dx(elapsed)
	local t = min(1.0, elapsed / rules.kKnockbackDurationSec)
	return motion.interpolate_1d(kKnockbackDx, t * (#kKnockbackDx - 1))
end

local function stun(self)
	self.state_ = "stunned"
	self.state_sec_ = 0.0
end

function M.step_scripted_knockback(self, dt_sec)
	-- The tutorial has an extra pixel of travel and no floor or door checks.
	self.state_sec_ = self.state_sec_ + dt_sec
	local done = self.state_sec_ + constants.kTimeEpsilon >= rules.kKnockbackDurationSec
	local dx = done and kKnockbackDx[#kKnockbackDx] or knockback_dx(self.state_sec_)
	self.wx_ = self.knock_origin_wx_ + self.knock_dir_ * dx + self.knock_dir_
	if done then stun(self) end
end

function M.step_knockback(self, dt_sec, ctx)
	self.state_sec_ = self.state_sec_ + dt_sec
	local dir = self.knock_dir_
	self.wx_ = self.knock_origin_wx_ + dir * knockback_dx(self.state_sec_)
	local whole_wx = floor(self.wx_ + 1e-6)
	local probe = door_probe(whole_wx, dir)
	for _, d in ipairs(ctx.doors) do
		if not d:is_power() and d:is_closed() and abs(d:floor_uy() - self.uy_) <= 2.0
			and touches_hinge(probe, d:hinge_wx()) then
			d:open()
		end
	end

	-- A knock that ends on the edge leaves the cat stunned there. It hops in when it walks again.
	local spent = self.state_sec_ + 1e-9 >= rules.kKnockbackDurationSec
	local edge = reached_edge(self, ctx.layout, true)
	if edge then
		local sh = layout.find_ledge_shaft(ctx.layout, edge, self.uy_, dir, kCatLayoutOffsetX)
		-- On the bottom floor a rightward knock stops over the ledge.
		if not sh then
			self.wx_ = edge
		elseif not spent and not (dir > 0 and abs(sh.bottom_floor_uy - self.uy_) <= 2.0) then
			self.move_dir_ = dir
			self:begin_hop_off_ledge(sh, dir)
			self.anim_flip_ = false
			self.hop_from_knock_ = true
			self.bumped_ = false
			return
		end
	end
	if edge or spent then stun(self) end
end

function M.step_recovery(self, dt_sec, game_over)
	self.state_sec_ = self.state_sec_ + dt_sec
	if self.state_ == "stunned" then
		if self.state_sec_ + 1e-9 >= self.stun_duration_sec_ then
			self.state_ = "blinking"
			self.state_sec_ = 0.0
		end
		return
	end
	if self.state_sec_ + 1e-9 < rules.kBlinkDurationSec then return end
	self.state_ = "walk"
	self.state_sec_ = 0.0
	self.anim_count_ = 0
	self.anim_pose_ = not game_over and self.bumped_ and 8 or 6
	if not game_over then self.bumped_ = false end
	self.anim_flip_ = self.facing_right_
	self.anim_tick_sec_ = 0.0
	self.move_dir_ = self.knock_dir_
	self.facing_right_ = self.move_dir_ > 0
end

return M
