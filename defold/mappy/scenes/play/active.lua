-- Live controls, the scripted demo, HURRY and the first Gosenzo.
local constants = require "mappy.core.constants"
local timing = require "mappy.scenes.play.timing"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local input = require("mappy.core.control_events").player_input
local clamp = require("mappy.support.numeric").clamp
local kRefW = constants.kRefW
local max, min = math.max, math.min
local M = {}

local kRespawnDoorFlashSec = 0.0
local kPlayBlinkBaseSec = -1.0 * kSimStepSec
local kHurrySfxDurationSec = 121.0 * kSimStepSec
local kHurryEndWaitSec = 1.0 * kSimStepSec
local kHurryBannerSpeedPxPerSec = 2.0 / kSimStepSec

function M.enter_active_play(self)
	local w = self.world_
	self.blink_base_sec_ = kPlayBlinkBaseSec
	local tune_after_steps = self.story_entry_ and 3 or 2
	self.story_entry_ = false
	w:set_trampoline_task(true)
	self:change_phase("active_play")
	self.play_elapsed_sec_ = 0.0
	self.hurry_stage_ = 0
	self.hurry_timer_sec_ = self.difficulty_.hurry_first_sec
	self.hurry_banner_wx_ = 0.0
	self.hurry_banner_sec_ = 0.0
	self.door_pulse_pending_ = false
	w:set_frozen(false)
	w:set_entry_doorway_open(false)
	w:camera():unlock()
	w:mappy():clear_pose_override()
	if self.demo_ then
		w:mappy():set_walk_anim(0, 1)
		return
	end
	w:mappy():set_walk_anim(1, 0)
	w:hud().show_1up_label = false
	self:queue_sfx_after(tune_after_steps, "loop:bgm_main")
end

local function step_hurry_banner(self, remaining)
	local w = self.world_
	self.door_pulse_pending_ = false
	w:hud().show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
	local until_done = max(0.0, self.hurry_end_sec_ - self.hurry_banner_sec_)
	if not w:door_timer():running()
		and self.hurry_banner_sec_ + kTimeEpsilon >= self.hurry_end_sec_ - kHurryEndWaitSec then
		w:door_timer():set_running(true)
	end
	if until_done <= kTimeEpsilon then
		w:unfreeze_before_mappy_step()
		w:spawn_hurry_reinforcements()
		self:queue_sfx_after(2, "loop:bgm_main_hurry")
		self.hurry_stage_ = 2
		self.hurry_timer_sec_ = max(kSimStepSec, self.difficulty_.hurry_second_sec - self.hurry_banner_sec_)
		return remaining
	end
	local step_dt = min(remaining, until_done, timing.until_blink(self.play_elapsed_sec_, self.blink_base_sec_))
	self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt
	self.hurry_banner_sec_ = self.hurry_banner_sec_ + step_dt
	self.hurry_banner_wx_ = self.hurry_banner_wx_ - kHurryBannerSpeedPxPerSec * step_dt
	return remaining - step_dt
end

local function advance_hurry(self, step_dt)
	local w = self.world_
	self.hurry_timer_sec_ = self.hurry_timer_sec_ - step_dt
	if self.hurry_timer_sec_ > kTimeEpsilon then return end
	if self.hurry_stage_ == 0 then
		self.hurry_stage_ = 1
		self.hurry_banner_sec_ = 0.0
		self.hurry_banner_wx_ = w:camera():scroll_px() + kRefW - 4.0
		self.hurry_banner_uy_ = clamp(w:mappy():uy() - 10.0, 32.0, 248.0)
		self.hurry_end_sec_ = max((self.hurry_banner_wx_ + 32.0 - w:camera():scroll_px()) / kHurryBannerSpeedPxPerSec,
			kHurrySfxDurationSec) + kHurryEndWaitSec
		w:set_frozen(true)
		self:queue_sfx_after(1, "stop:bgm_main")
		self:queue_sfx_after(1, "sfx_hurry")
	else
		self.hurry_stage_ = 3
		w:queue_sfx("sfx_gosenzo")
		w:spawn_gosenzo()
	end
end

function M.step_active_play(self, remaining)
	if self.hurry_stage_ == 1 then return step_hurry_banner(self, remaining) end
	local w = self.world_
	if not self.demo_ then
		w:hud().show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
	end
	local step_dt = min(remaining, timing.until_blink(self.play_elapsed_sec_, self.blink_base_sec_))
	if (self.hurry_stage_ == 0 or self.hurry_stage_ == 2) and self.hurry_timer_sec_ > kTimeEpsilon then
		step_dt = min(step_dt, self.hurry_timer_sec_)
	end
	if self.respawn_door_flash_pending_ and self.play_elapsed_sec_ + kTimeEpsilon < kRespawnDoorFlashSec then
		step_dt = min(step_dt, kRespawnDoorFlashSec - self.play_elapsed_sec_)
	end
	local controls = input()
	controls.move_x, controls.action_door = self.live_move_x_, self.door_pulse_pending_
	self.door_pulse_pending_ = false
	local demo_waiting = self.demo_ and self.demo_script_delay_sec_ > kTimeEpsilon
	if self.demo_ then
		if demo_waiting then
			step_dt = min(step_dt, self.demo_script_delay_sec_)
			controls = input()
		else
			local to_change = self.demo_player_:time_to_next_change()
			if to_change > kTimeEpsilon then
				step_dt = min(step_dt, to_change)
			end
			controls = self.demo_player_:current()
		end
	end

	if self.hurry_stage_ == 0 and self.hurry_timer_sec_ <= step_dt + kTimeEpsilon and not w:is_mappy_caught() then
		w:freeze_after_mappy_step()
		w:door_timer():set_running(false)
	end
	w:step(step_dt, controls)
	self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt
	remaining = remaining - step_dt
	if demo_waiting then
		self.demo_script_delay_sec_ = max(0.0, self.demo_script_delay_sec_ - step_dt)
	elseif self.demo_ and not w:is_mappy_caught() then
		self.demo_player_:advance(step_dt)
	end
	if self.respawn_mappy_stage_ == 1 then
		w:mappy():spawn(383.0, 240.0, false, 0)
		w:mappy():set_pose_override(0)
		self.respawn_mappy_stage_ = 2
	elseif self.respawn_mappy_stage_ == 2 then
		w:mappy():clear_pose_override()
		self.respawn_mappy_stage_ = 0
	end
	if self.respawn_door_flash_pending_ and self.play_elapsed_sec_ + kTimeEpsilon >= kRespawnDoorFlashSec then
		self.respawn_door_flash_pending_ = false
		self:for_power_doors(function(door) door:enable_flashing(true) end)
		w:door_timer():set_running(true)
	end

	-- A pickup and a confirmed catch can share a step, including the grace recheck.
	if w:items():all_collected() then
		w:clear_catch()
		self:begin_round_clear()
		return remaining
	end
	if w:is_catch_settled() then
		self:begin_caught()
	elseif self.hurry_stage_ == 0 or self.hurry_stage_ == 2 then
		advance_hurry(self, step_dt)
	end
	return remaining
end

return M
