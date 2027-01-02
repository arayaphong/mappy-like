-- The tutorial-style walk into the mansion, the demo and the READY sequence.
local constants = require "mappy.core.constants"
local timing = require "mappy.scenes.play.timing"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local input = require("mappy.core.control_events").player_input
local max, min = math.max, math.min
local M = {}

local kBlackIntroSec = 1.0 * kSimStepSec
local kWaitOutsideSec = 33.0 * kSimStepSec
local kStoryItemsSec = 1.0 * kSimStepSec
local kWalkLeftInputSec = 50.0 * kSimStepSec
local kQuestionDelaySec = 21.0 * kSimStepSec
local kDoorFlashDelaySec = 31.0 * kSimStepSec
local kTrampolineResetDelaySec = 31.0 * kSimStepSec
local kPrePlayPauseSec = 62.0 * kSimStepSec

local kReadyTotalSec = 124.0 * kSimStepSec
local kRoundOnlySec = 62.0 * kSimStepSec
local kRespawnSpawnSec = 64.0 * kSimStepSec
local kRespawnItemsSec = 3.0 * kSimStepSec
local kRespawnPrePlayTotalSec = 126.0 * kSimStepSec

local kDemoFlashStep = 10
local kDemoCatsStep = 72
local kDemoMappyStep = 104
local kDemoMappyStandStep = 105
local kDemoPlayStep = 134
local kDemoEntryMarks = { timing.kDemoHouseStep, kDemoFlashStep, kDemoCatsStep, kDemoMappyStep, kDemoMappyStandStep, kDemoPlayStep }

-- As long as in a round the player starts.
function M.step_demo_card(self, remaining)
	local step_dt = min(remaining, max(0.0, kRoundOnlySec - self.phase_sec_))
	self.phase_sec_ = self.phase_sec_ + step_dt
	if self.phase_sec_ + kTimeEpsilon >= kRoundOnlySec then self:change_phase("demo_entry") end
	return remaining - step_dt
end

-- Returns the remaining time.
function M.step_demo_entry(self, remaining)
	local w = self.world_
	local before = self.phase_sec_
	local step_dt = remaining
	for _, b in ipairs(kDemoEntryMarks) do
		local at = b * kSimStepSec
		if before + kTimeEpsilon < at then
			step_dt = min(step_dt, at - before)
			break
		end
	end
	if before + kTimeEpsilon >= timing.kDemoHouseStep * kSimStepSec then
		w:step(step_dt, input())
	end
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt

	local function reached(b)
		local at = b * kSimStepSec
		return before + kTimeEpsilon < at and self.phase_sec_ + kTimeEpsilon >= at
	end
	if reached(timing.kDemoHouseStep) then
		self:for_power_doors(function(door) door:enable_flashing(true) end)
		w:door_timer():set_running(true)
	end
	if reached(kDemoFlashStep) then
		self.demo_game_over_shown_ = not self.demo_with_map_
	end
	if reached(kDemoCatsStep) then
		self:spawn_round_cats()
	end
	if reached(kDemoMappyStep) then
		w:mappy():spawn(411.0, 240.0, false, 0)
		w:mappy():set_pose_override(0)
	end
	if w:mappy():is_on_floor() then self.demo_controls_:routes(w):prepare(w) end
	if reached(kDemoMappyStandStep) then
		w:mappy():set_pose_override(1)
	end
	if self.phase_sec_ + kTimeEpsilon >= kDemoPlayStep * kSimStepSec then
		self:enter_active_play()
	end
	return remaining
end

local function next_stage(self, stage)
	self.entry_stage_, self.phase_sec_ = stage, 0.0
end

function M.step_first_round_entry(self, remaining)
	local w = self.world_
	local es = self.entry_stage_
	if es == "black" then
		local step_dt = min(remaining, max(0.0, kBlackIntroSec - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kBlackIntroSec then
			next_stage(self, "wait_outside")
			w:set_trampoline_task(false)
		end
	elseif es == "wait_outside" then
		local step_dt = min(remaining, max(0.0, kWaitOutsideSec - self.phase_sec_))
		if self.story_entry_ and self.phase_sec_ <= kTimeEpsilon then
			self:for_power_doors(function(door) door:enable_flashing(true) end)
			w:door_timer():set_running(true)
		end
		if self.story_entry_ then
			for _, door in ipairs(w:doors()) do
				door:update_flash(step_dt)
			end
		end
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.story_entry_ and self.phase_sec_ + kTimeEpsilon >= kStoryItemsSec then
			w:items():set_visible(true)
		end
		if self.phase_sec_ + kTimeEpsilon >= kWaitOutsideSec then
			local m = w:mappy()
			m:spawn(454.0, 240.0, false, 0)
			m:set_walk_anim(1, 0)
			m:set_moving_visual(true)
			m:set_entry_ledge_enabled(true)
			w:set_frozen(false)
			w:queue_sfx("bgm_round_start")
			next_stage(self, "walk_and_bounce")
		end
	elseif es == "walk_and_bounce" then
		local step_dt = remaining
		if self.phase_sec_ + kTimeEpsilon < kWalkLeftInputSec then
			step_dt = min(step_dt, kWalkLeftInputSec - self.phase_sec_)
		end
		local walk_in = input()
		walk_in.move_x = self.phase_sec_ + kTimeEpsilon < kWalkLeftInputSec and -1 or 0
		w:step(step_dt, walk_in)
		w:camera():lock_unclamped(256.0)
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ >= 40.0 * kSimStepSec and w:mappy():is_on_floor() then
			w:mappy():set_position(411.0, 240.0)
			w:mappy():set_moving_visual(false)
			w:set_frozen(true)
			self.pan_scroll_px_ = 258.0
			next_stage(self, "pan_camera")
		end
	elseif es == "pan_camera" then
		local to_target = max(0.0, (self.pan_scroll_px_ - 232.0) * kSimStepSec)
		local step_dt = min(remaining, to_target)
		self.pan_scroll_px_ = max(232.0, self.pan_scroll_px_ - (1.0 / kSimStepSec) * step_dt)
		w:camera():lock_unclamped(min(256.0, self.pan_scroll_px_))
		w:set_entry_doorway_open(false)
		w:mappy():set_entry_ledge_enabled(false)
		w:mappy():set_pose_override(self.pan_scroll_px_ > 256.5 and 0 or -1)
		for _, door in ipairs(w:doors()) do
			door:update_flash(step_dt)
		end
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.pan_scroll_px_ <= 233.0 + 1e-6 then
			self.show_question_mark_ = true
			next_stage(self, "question_delay")
		end
	elseif es == "question_delay" then
		local step_dt = min(remaining, max(0.0, kQuestionDelaySec - self.phase_sec_))
		w:camera():lock_at(232.0)
		w:mappy():set_facing_right(true)
		for _, door in ipairs(w:doors()) do
			door:update_flash(step_dt)
		end
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kQuestionDelaySec then
			local entry_shaft = w:layout().entry_shaft
			if entry_shaft >= 0 and entry_shaft < #w:trampolines() then
				w:trampolines()[entry_shaft + 1]:claim(true)
			end
			w:set_trampoline_task(true)
			self:for_power_doors(function(door) door:enable_flashing(true) end)
			w:door_timer():set_running(true)
			next_stage(self, "door_flash_delay")
		end
	elseif es == "door_flash_delay" then
		local step_dt = min(remaining, max(0.0, kDoorFlashDelaySec - self.phase_sec_))
		w:step(step_dt, input())
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kDoorFlashDelaySec then
			w:reset_trampolines()
			next_stage(self, "trampoline_reset_delay")
		end
	elseif es == "trampoline_reset_delay" then
		local step_dt = min(remaining, max(0.0, kTrampolineResetDelaySec - self.phase_sec_))
		w:step(step_dt, input())
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kTrampolineResetDelaySec then
			self.show_question_mark_ = false
			next_stage(self, "pre_play_pause")
		end
	elseif es == "pre_play_pause" then
		local step_dt = min(remaining, max(0.0, kPrePlayPauseSec - self.phase_sec_))
		if self.phase_sec_ <= 0.0 then
			w:mappy():set_position(410.0, 240.0)
			w:mappy():set_facing_right(false)
			self:spawn_round_cats()
		end
		w:step(step_dt, input())
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kPrePlayPauseSec then
			self:enter_active_play()
		end
	else
		error("unknown mansion entry stage: " .. tostring(es))
	end
	return remaining
end

-- The reason for entering READY determines its length and whether to
-- load another layout. Only a lost life keeps the previous mansion.
local ready_duration = {
	caught_and_death = kReadyTotalSec,
	round_clear = kRoundOnlySec + (timing.kClearCardStep - 1) * kSimStepSec,
	bonus_round = kRoundOnlySec - kSimStepSec,
}

function M.step_respawn_ready(self, remaining)
	local w = self.world_
	local target = assert(ready_duration[self.ready_from_], "missing READY origin")
	local step_dt = min(remaining, max(0.0, target - self.phase_sec_))
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	local reload = self.ready_from_ ~= "caught_and_death"
	if reload then self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt end
	if self.phase_sec_ + kTimeEpsilon < target then return remaining end

	if reload then
		local h = w:hud()
		self:setup_round_layout(h.round_number, h.score_1up, h.high_score, h.reserve_lives, h.bonus_lives_given)
		w:hud().show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
	end
	w:reset_for_respawn()
	w:set_frozen(true)
	w:camera():lock_at(232.0)
	self:for_power_doors(function(door)
		door:enable_flashing(false)
		door:set_closed_color_idx(0)
	end)
	self.respawn_door_flash_pending_ = true
	w:set_items_shown(false)
	self:change_phase("respawn_pre_play")
	self.respawn_actors_spawned_ = false
	return remaining
end

function M.step_respawn_pre_play(self, remaining)
	local w = self.world_
	local step_dt = min(remaining, max(0.0, kRespawnPrePlayTotalSec - self.phase_sec_))
	if not self.respawn_actors_spawned_ and self.phase_sec_ + kTimeEpsilon < kRespawnSpawnSec then
		step_dt = min(step_dt, kRespawnSpawnSec - self.phase_sec_)
	end
	if self.phase_sec_ + kTimeEpsilon < kRespawnItemsSec then
		step_dt = min(step_dt, kRespawnItemsSec - self.phase_sec_)
	end
	w:step(step_dt, input())
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	if self.ready_from_ ~= "caught_and_death" then
		self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt
	end
	if self.phase_sec_ + kTimeEpsilon >= kRespawnItemsSec then
		w:set_items_shown(true)
	end
	if not self.respawn_actors_spawned_ and self.phase_sec_ + kTimeEpsilon >= kRespawnSpawnSec then
		self.respawn_actors_spawned_ = true
		self:spawn_round_cats()
	end
	if self.phase_sec_ + kTimeEpsilon >= kRespawnPrePlayTotalSec then
		w:mappy():set_position(383.0, 240.0)
		if self.ready_from_ == "caught_and_death" then
			self.respawn_door_flash_pending_ = false
			self:for_power_doors(function(door) door:enable_flashing(true) end)
			if w:door_timer():start_with_this_step() then
				for _, door in ipairs(w:doors()) do
					door:show_beat_color()
				end
			end
		end
		self:enter_active_play()
		self.blink_base_sec_ = 0.0
		self.respawn_mappy_stage_ = 1
	end
	return remaining
end

return M
