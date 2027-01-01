-- Replay-only state setup. Keep these mutations out of the classes bundled with the game.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local clamp = require("mappy.support.numeric").clamp
local max, push = math.max, table.insert
local M = {}

function M.set_top5_row(self, row, score, round)
	if row < 0 or row >= 5 then
		return
	end
	self.top5_[row + 1].score = score
	self.top5_[row + 1].round = round
	self.play_scene_:set_high_score_cutoff(self.top5_[5].score)
	self:push_top5()
end

function M.force_clear(self, round_number)
	if self.phase_ ~= "active_play" then
		return
	end
	self:begin_round_clear(round_number > 0 and round_number or nil)
	for _, door in ipairs(self.world_:doors()) do
		door:refresh_flash_color()
	end
end

function M.set_hurry_steps(self, steps, frame_count)
	if self.phase_ ~= "active_play" or (self.hurry_stage_ ~= 0 and self.hurry_stage_ ~= 2) or steps < 1 then
		return
	end
	self.hurry_timer_sec_ = steps * kSimStepSec
	if frame_count >= 0 then
		self.blink_base_sec_ = (frame_count - 1) * kSimStepSec - self.play_elapsed_sec_
	end
end

function M.pop_goro_balloon(self)
	local b = self.balloons_[1]
	if self.phase_ ~= "bonus_playing" or b == nil or b.popped then
		return
	end
	b.popped = true
	self.goro_popped_ = true
	self.goro_count_ = 1
	push(self.pending_sfx_, "sfx_item")
	self:start_goro_run()
end

function M.pop_red_balloons(self, count, count_goro)
	if count_goro then
		self.goro_popped_ = true
		self.goro_count_ = 1
	end
	for _, b in ipairs(self.balloons_) do
		if count <= 0 then
			break
		end
		if not b.is_goro and not b.popped then
			b.popped = true
			self.red_popped_ = self.red_popped_ + 1
			count = count - 1
		end
	end
end

function M.set_pop_count(self, total, goro)
	self.goro_popped_ = goro
	self.goro_count_ = goro and 1 or 0
	self.red_popped_ = max(0, total - self.goro_count_)
end

function M.set_course_round(self, round_number)
	if self.phase_ ~= "bonus_intro" then
		return
	end
	self.course_round_ = clamp(round_number, 1, 99)
	self:setup_course()
end

function M.mappy_place_on_floor(self, wx, uy, facing_right)
	self:reset()
	self.wx_ = wx
	self.uy_ = uy
	self.facing_right_ = facing_right
	self.state_ = "on_floor"
end

function M.mappy_start_shaft_fall(self, shaft, wx, uy)
	self:reset()
	self.shaft_idx_ = shaft
	self.wx_ = wx
	self.uy_ = uy
	self.fall_start_uy_ = uy
	self.state_ = "shaft_fall"
end

function M.cat_start_shaft_fall(self, shaft, wx, uy)
	self.shaft_idx_ = shaft
	self.wx_ = wx
	self.uy_ = uy
	self.state_ = "shaft_fall"
	self.state_sec_ = 0.0
end

function M.cat_place_walking(self, wx, uy, dir)
	self.wx_ = wx
	self.uy_ = uy
	self.move_dir_ = (dir >= 0) and 1 or -1
	self.facing_right_ = (self.move_dir_ > 0)
	self.state_ = "walk"
	self.state_sec_ = 0.0
	self.ai_goal_ = (self.kind_ == "goro") and "patrol" or "chase_mappy"
	self.waiting_for_rise_ = false
	self.waiting_for_ceil_dip_ = false
	self.waiting_door_idx_ = -1
end

function M.gosenzo_place_walking(self, wx, uy, dir)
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

-- On the last arc out of a shaft onto its floor at uy. shaft: index from one.
function M.mappy_leave_shaft(mappy, layout, shaft, uy, dir)
	local sh = layout.shafts[shaft]
	local wx = sh.actor_center_wx
	mappy:spawn(wx, uy - 3, dir > 0, 0)
	for i, f in ipairs(layout.floors) do
		local edge = dir > 0 and f.x_min or f.x_max
		if f.uy == uy and (edge - wx) * dir >= 0 and (edge - wx) * dir < 30 then mappy.target_floor_idx_ = i - 1 end
	end
	mappy.shaft_idx_, mappy.rise_aim_dir_, mappy.bounce_base_uy_ = shaft - 1, dir, uy
	mappy:start_bounce_to_floor(wx, uy - 3)
end

function M.cat_leave_shaft(cat, layout, shaft, uy, dir)
	cat.shaft_idx_, cat.arc_dir_, cat.catch_floor_uy_ = shaft - 1, dir, uy
	cat.wx_, cat.uy_ = layout.shafts[shaft].actor_center_wx + 2, uy - 3
	cat.arc_origin_wx_, cat.arc_origin_uy_ = cat.wx_, cat.uy_
	cat.behind_items_, cat.sitting_pose_, cat.landed_sec_ = false, false, nil
	cat.state_, cat.state_sec_ = "bounce_to_floor", 0.0
end

-- Mappy on his way up in a shaft of the bonus round.
function M.bonus_rise(bonus, wx, uy)
	bonus.mappy_wx_, bonus.mappy_uy_ = wx, uy
	bonus:sync_shaft_idx()
	bonus:begin_rise()
end

return M
