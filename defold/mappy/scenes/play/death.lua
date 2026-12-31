-- From a confirmed catch through the next life or the end of the game.
local constants = require "mappy.core.constants"
local timing = require "mappy.scenes.play.timing"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local extra_life = require "mappy.scenes.play.extra_life"
local band, rshift = bit.band, bit.rshift
local max, min = math.max, math.min
local M = {}

local kDeathFreezeSec = timing.kDeathShockStep * kSimStepSec
local kDeathLifeTakenSec = 294.0 * kSimStepSec
local kDeathTotalSec = 296.0 * kSimStepSec
local kGameOverCatsStep = 0
local kGameOverCreditEndSteps = 456
local kGameOverCreditEndSec = kGameOverCreditEndSteps * kSimStepSec
local kGameOverEntrySteps = 454
local kGameOverEntrySec = kGameOverEntrySteps * kSimStepSec
local kDemoDeathTotalSec = (timing.kDemoClearStep + 1) * kSimStepSec

function M.begin_caught(self)
	local w = self.world_
	w:door_timer():set_running(false)
	self:stop_all_bgm()
	if not self.demo_ then
		w:hud().show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
		self.death_sfx_played_ = false
		self.death_life_taken_ = false
		self.death_wave_wait_steps_ = 0
		self.death_tasks_steps_ = 0
	end
	self:change_phase("caught_and_death")
end

function M.begin_game_over(self)
	self:change_phase("game_over")
	self:queue_sfx_after(2, "bgm_game_over")
end

function M.caught_step(self)
	return timing.steps_of(self.phase_sec_)
end

function M.update_caught_pose(self)
	local w = self.world_
	local m = w:mappy()
	local d = timing.steps_of(self.phase_sec_) - self.death_shock_step_
	if d < 0 then
		if self.phase_sec_ > kTimeEpsilon then
			m:set_pose_override(9)
		end
		return
	end
	w:set_mappy_only_sprites(true)
	if d == 0 then
		m:set_pose_override(9)
	elseif d <= 72 then
		m:set_pose_override(12 + band(rshift(d, 1), 7))
	elseif d == 73 then
		m:set_pose_override(16)
	elseif d <= 104 then
		m:set_pose_override(band(d, 2) ~= 0 and 10 or 11)
	else
		m:set_pose_override(11)
	end
end

function M.step_caught_and_death(self, remaining)
	local w = self.world_
	if self.demo_ then
		local step_dt = min(remaining, max(0.0, kDemoDeathTotalSec - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kDemoDeathTotalSec then
			self:finish_demo()
			return remaining
		end
		if self:caught_step() < timing.kDemoClearStep then
			self:update_caught_pose()
		end
		return remaining
	end
	w:settle_after_catch()
	if self.death_tasks_steps_ > 0 then
		self.death_tasks_steps_ = self.death_tasks_steps_ - 1
		w:step_microwave_only(min(remaining, kSimStepSec))
	end
	if self.phase_sec_ <= kTimeEpsilon and (w:microwave_busy() or self.death_wave_wait_steps_ > 0) then
		local wave_was_out = w:microwave():is_active()
		local sign_was_out = w:microwave():is_score_active()
		local wait_dt = min(remaining, kSimStepSec)
		w:step_microwave_only(wait_dt)
		w:mappy():set_pose_override(9)
		local waiting = w:microwave_busy()
		if wave_was_out and not sign_was_out and not waiting then
			self.death_wave_wait_steps_ = 2
		end
		if self.death_wave_wait_steps_ > 0 and not waiting then
			waiting = true
			self.death_wave_wait_steps_ = self.death_wave_wait_steps_ - 1
			if self.death_wave_wait_steps_ == 0 then
				self.death_tasks_steps_ = 2
			end
		end
		if waiting then
			remaining = remaining - wait_dt
			self.play_elapsed_sec_ = self.play_elapsed_sec_ + wait_dt
			w:hud().show_1up_label = timing.one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
			return remaining
		end
	end
	local step_dt = min(remaining, max(0.0, kDeathTotalSec - self.phase_sec_))
	if not self.death_sfx_played_ and self.phase_sec_ + kTimeEpsilon < kDeathFreezeSec then
		step_dt = min(step_dt, kDeathFreezeSec - self.phase_sec_)
	end
	if not self.death_life_taken_ and self.phase_sec_ + kTimeEpsilon < kDeathLifeTakenSec then
		step_dt = min(step_dt, kDeathLifeTakenSec - self.phase_sec_)
	end
	local last_life = not self.death_life_taken_ and w:hud().reserve_lives <= 0
	if last_life then
		step_dt = min(step_dt, max(0.0, timing.kDeathGameOverSec - self.phase_sec_))
	end
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	w:hud().show_1up_label = true

	if not self.death_sfx_played_ and self.phase_sec_ + kTimeEpsilon >= kDeathFreezeSec then
		self.death_sfx_played_ = true
		w:set_mappy_only_sprites(true)
		w:queue_sfx("sfx_death")
	end
	self:update_caught_pose()

	if not self.death_life_taken_ and self.phase_sec_ + kTimeEpsilon >= kDeathLifeTakenSec then
		local hud = w:hud()
		if hud.reserve_lives > 0 then
			hud.reserve_lives = hud.reserve_lives - 1
			self.death_life_taken_ = true
		end
	end
	if (last_life and self.phase_sec_ + kTimeEpsilon >= timing.kDeathGameOverSec)
		or self.phase_sec_ + kTimeEpsilon >= kDeathTotalSec then
		if self.death_life_taken_ then
			self:change_phase("respawn_ready")
		elseif extra_life.can_ask(self) then
			extra_life.begin_ask(self)
		else
			self:begin_game_over()
		end
	end
	return remaining
end

function M.step_game_over(self, remaining)
	local total_sec = self:name_entry_due() and kGameOverEntrySec or kGameOverCreditEndSec
	local step_dt = min(remaining, kSimStepSec, max(0.0, total_sec - self.phase_sec_))
	local g = timing.steps_of(self.phase_sec_)
	if g >= kGameOverCatsStep and g < timing.kGameOverClearStep then
		self.world_:step_game_over(step_dt)
	end
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	if self.phase_sec_ + kTimeEpsilon >= total_sec then
		self.finished_ = true
	end
	return remaining
end

return M
