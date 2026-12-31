-- Round clear, the optional bonus round and the handoff to the next house.
local constants = require "mappy.core.constants"
local timing = require "mappy.scenes.play.timing"
local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local input = require("mappy.core.control_events").player_input
local is_bonus_round = require("mappy.world.round_difficulty").is_bonus_round
local max, min = math.max, math.min
local M = {}

local kClearHideCatsSec = 93.0 * kSimStepSec
local kClearFanfareSec = 103.0 * kSimStepSec
local kClearTotalSec = 253.0 * kSimStepSec
local kClearBonusTotalSec = 256.0 * kSimStepSec

function M.bonus_round_next(self)
	return not self.demo_ and not self.single_round_ and is_bonus_round(self.next_round_)
end

local function pass_single_round(self)
	self.round_passed_, self.finished_ = true, true
end

function M.begin_round_clear(self, round)
	self.next_round_ = (round or self.world_:hud().round_number) + 1
	self:stop_all_bgm()
	local w = self.world_
	w:door_timer():set_running(false)
	w:set_frozen(true)
	self:change_phase("round_clear")
	self.clear_cats_hidden_ = false
	self.clear_fanfare_played_ = false
	self.clear_parked_ = w:microwave_busy()
end

function M.step_round_clear(self, remaining)
	local w = self.world_
	if self.phase_sec_ <= kTimeEpsilon and w:microwave_busy() then
		local wait_dt = min(remaining, kSimStepSec)
		w:step_microwave_only(wait_dt)
		if w:microwave_busy() then
			remaining = remaining - wait_dt
			self.play_elapsed_sec_ = self.play_elapsed_sec_ + wait_dt
			return remaining
		end
	end
	local clear_total_sec = self:bonus_round_next() and kClearBonusTotalSec or kClearTotalSec
	local step_dt = min(remaining, max(0.0, clear_total_sec - self.phase_sec_))
	if not self.clear_cats_hidden_ and self.phase_sec_ + kTimeEpsilon < kClearHideCatsSec then
		step_dt = min(step_dt, kClearHideCatsSec - self.phase_sec_)
	elseif not self.clear_fanfare_played_ and self.phase_sec_ + kTimeEpsilon < kClearFanfareSec then
		step_dt = min(step_dt, kClearFanfareSec - self.phase_sec_)
	end
	if self.phase_sec_ <= kTimeEpsilon and step_dt > kTimeEpsilon and not self.clear_parked_ then
		w:settle_after_catch()
		w:step_item_popups_only(kSimStepSec)
	end
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt

	if not self.clear_cats_hidden_ and self.phase_sec_ + kTimeEpsilon >= kClearHideCatsSec then
		self.clear_cats_hidden_ = true
		w:set_mappy_only_sprites(true)
	end
	if not self.clear_fanfare_played_ and self.phase_sec_ + kTimeEpsilon >= kClearFanfareSec then
		self.clear_fanfare_played_ = true
		self:queue_sfx_after(1, "bgm_round_clear")
	end
	if self.phase_sec_ + kTimeEpsilon >= clear_total_sec then
		if self.demo_ then
			self:finish_demo()
			return remaining
		elseif self.single_round_ then
			pass_single_round(self)
			return remaining
		end
		local hud = w:hud()
		hud.round_number = self.next_round_
		if self:bonus_round_next() then
			self:change_phase("bonus_round")
			self.bonus_scene_:start_bonus(hud.round_number, hud.score_1up, hud.high_score, hud.reserve_lives,
				hud.bonus_lives_given)
		else
			self:change_phase("respawn_ready")
		end
	end
	return remaining
end

function M.step_bonus_round(self, remaining)
	local bs = self.bonus_scene_
	local controls = input()
	controls.move_x = self.live_move_x_
	bs:set_player_controls(controls)
	remaining = bs:advance(remaining)
	if bs:is_finished() then
		local hud = self.world_:hud()
		hud.score_1up = bs:score_1up()
		hud.high_score = bs:high_score()
		hud.reserve_lives = bs:reserve_lives()
		hud.bonus_lives_given = bs:bonus_lives_given()
		if self.single_round_ then
			pass_single_round(self)
			return remaining
		end
		hud.round_number = bs:round_number() + 1
		self.play_elapsed_sec_ = bs:elapsed_sec() + 14.0 * kSimStepSec
		self.blink_base_sec_ = 0.0
		self:change_phase("respawn_ready")
	end
	return remaining
end

return M
