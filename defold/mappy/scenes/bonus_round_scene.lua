-- Bonus movement, phase changes and scoring for rounds 3, 7, 11, 15, ...
local course = require "mappy.scenes.bonus.course"
local rules = require "mappy.scenes.bonus.rules"
local view = require "mappy.scenes.bonus.view"
local bonus_hud = require "mappy.scenes.bonus.hud"
local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local hud_lib = require "mappy.core.hud"
local rumble = require "mappy.core.rumble_events"
local numeric = require "mappy.support.numeric"
local Camera = require "mappy.world.camera"
local TrampolineDipPath = require("mappy.world.trampoline").TrampolineDipPath

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local clamp, lround = numeric.clamp, numeric.lround
local floor, abs, min, max = math.floor, math.abs, math.min, math.max

local kBonusCamRightStopWx = 337.0
local kBonusCamMaxScrollPx = 232.0

-- 0-based by step: kLeapArc[i + 1]. A leap goes from the middle of a shaft to the middle of the next;
-- a rebound uses only the heights of its table.
local kLeapArc = {
	{ 0.0, 0.0 }, { 2.0, -3.0 }, { 4.0, -6.0 }, { 6.0, -8.0 }, { 8.0, -10.0 },
	{ 10.0, -12.0 }, { 12.0, -14.0 }, { 14.0, -15.0 }, { 16.0, -16.0 }, { 18.0, -17.0 },
	{ 20.0, -18.0 }, { 22.0, -19.0 }, { 24.0, -19.0 }, { 26.0, -19.0 }, { 28.0, -19.0 },
	{ 30.0, -19.0 }, { 32.0, -19.0 }, { 34.0, -18.0 }, { 36.0, -17.0 }, { 38.0, -16.0 },
	{ 40.0, -15.0 }, { 42.0, -14.0 }, { 44.0, -13.0 }, { 46.0, -11.0 }, { 48.0, -9.0 },
}
local kWallReboundArc = {
	{ 0.0, 0.0 }, { -2.0, 0.0 }, { -4.0, 0.0 }, { -6.0, 0.0 }, { -8.0, 1.0 }, { -10.0, 2.0 }, { -12.0, 4.0 },
}
local kCeilingBounceDy = { -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0 }
local kTrampolineLandPoints = 10
local kTearFirstDy = 3.0
local kTearSecondDy = 2.0
local kShaftSpeedPxPerSec = 2.0 / kSimStepSec

local kPreStartNudgeSec = 95.0 * kSimStepSec
local kGoroCallSpacingSteps = 38
local kBonusPlayMusicSec = 2216.0 * kSimStepSec
local kEndPauseSec = 46.0 * kSimStepSec
local kEndPauseAfterFallSec = 46.0 * kSimStepSec

local kSecretComplete = 6
local kSecretRound = 11
local kTallyEndStep = 580

local kBalloonHitDy = 8.0
local kBalloonHitDxLow = -8.0
local kBalloonHitDxHigh = 7.0
local kGoroBalloonHitDxLow = -16.0
local kGoroBalloonHitDxHigh = 15.0

local function push(list, v)
	list[#list + 1] = v
end

local BonusRoundScene = {}
BonusRoundScene.__index = BonusRoundScene

-- Preserve the scene interface for the game and its replay tools.
BonusRoundScene.collect_draw_commands = view.collect_draw_commands
BonusRoundScene.select_mappy_sprite = view.select_mappy_sprite
BonusRoundScene.mappy_motion = view.mappy_motion
BonusRoundScene.tally_step = bonus_hud.tally_step
BonusRoundScene.label_1up_visible = bonus_hud.label_1up_visible
BonusRoundScene.emit_tally = bonus_hud.emit_tally

function BonusRoundScene.new()
	return setmetatable({
		phase_ = "bonus_intro",
		mappy_state_ = "shaft_fall",
		camera_ = Camera.new(),
		hud_ = hud_lib.hud_state(),
		trampolines_ = {},
		balloons_ = {},
		pending_sfx_ = {},
		next_step_sfx_ = {},
		pending_rumble_ = {},
		live_move_x_ = 0,
		finished_ = false,
		phase_sec_ = 0.0,
		play_elapsed_sec_ = 0.0,
		play_remaining_sec_ = 0.0,
		shaft_idx_ = course.kStartShaft,
		active_tramp_idx_ = 0,
		mappy_wx_ = course.kStartWx,
		mappy_uy_ = course.kStartUy,
		mappy_facing_right_ = false,
		state_sec_ = 0.0,
		ceil_base_uy_ = 36.0,
		ceiling_step_ = 0,
		dip_path_ = TrampolineDipPath.new(),
		anim_count_ = 0,
		mappy_pose_ = 4,
		tear_steps_left_ = -1,
		fall_start_pending_ = false,
		play_step_accum_sec_ = 0.0,
		arc_origin_wx_ = course.kStartWx,
		arc_origin_uy_ = 120.0,
		arc_dir_ = -1,
		leap_from_wx_ = course.kStartWx,
		arc_step_ = 0,
		prestart_nudged_ = false,
		scene_sec_ = 0.0,
		goro_wx_ = course.kGoroStartWx,
		goro_uy_ = course.kGoroStartUy,
		goro_step_accum_sec_ = 0.0,
		goro_step_ = 0,
		goro_motion_ = "rise",
		red_popped_ = 0,
		goro_popped_ = false,
		course_round_ = 3,
		goro_count_ = 0,
		is_perfect_ = false,
		tally_awarded_ = false,
		show_secret_text_ = false,
		secret_count_ = 0,
		tally_music_started_ = false,
		end_pause_sec_ = 0.0,
		total_bonus_pts_ = 0,
	}, BonusRoundScene)
end

function BonusRoundScene:name() return "bonus" end
function BonusRoundScene:is_finished() return self.finished_ end
function BonusRoundScene:goro_wx() return self.goro_wx_ end
function BonusRoundScene:goro_uy() return self.goro_uy_ end
function BonusRoundScene:score_1up() return self.hud_.score_1up end
function BonusRoundScene:high_score() return self.hud_.high_score end
function BonusRoundScene:reserve_lives() return self.hud_.reserve_lives end
function BonusRoundScene:bonus_lives_given() return self.hud_.bonus_lives_given end
function BonusRoundScene:phase_name() return self.phase_ end
function BonusRoundScene:mappy_state_name() return self.mappy_state_ end
function BonusRoundScene:mappy_wx() return self.mappy_wx_ end
function BonusRoundScene:mappy_uy() return self.mappy_uy_ end
function BonusRoundScene:mappy_facing_right() return self.mappy_facing_right_ end
function BonusRoundScene:shaft_idx() return self.shaft_idx_ end
function BonusRoundScene:round_number() return self.course_round_ end
function BonusRoundScene:camera_scroll_px() return self.camera_:scroll_px() end
function BonusRoundScene:trampolines() return self.trampolines_ end
function BonusRoundScene:elapsed_sec() return self.scene_sec_ end
function BonusRoundScene:is_awaiting_secret_start()
	return self.phase_ == "bonus_playing" and self.secret_count_ >= 3 and self.secret_count_ < 6
end

function BonusRoundScene:start_bonus(round_number, score_1up, high_score, reserve_lives, bonus_lives_given)
	local hud = hud_lib.hud_state()
	hud.score_1up = score_1up
	hud.high_score = max(high_score, score_1up)
	hud.round_number = clamp(round_number, 1, 99)
	self.course_round_ = hud.round_number
	hud.reserve_lives = max(0, reserve_lives)
	hud.show_lives = true
	hud.show_1up_label = true
	hud.score_enabled = true
	hud.bonus_lives_given = bonus_lives_given
	self.hud_ = hud
	self.live_move_x_ = 0
	self.finished_ = false
	self.phase_ = "bonus_intro"
	self.prestart_nudged_ = false
	self.scene_sec_ = 0.0
	self.phase_sec_ = 0.0
	self.play_elapsed_sec_ = 0.0
	self.play_remaining_sec_ = kBonusPlayMusicSec
	self.red_popped_ = 0
	self.goro_popped_ = false
	self.goro_count_ = 0
	self.is_perfect_ = false
	self.tally_awarded_ = false
	self.tally_music_started_ = false
	self.end_pause_sec_ = kEndPauseSec
	self.total_bonus_pts_ = 0
	self.pending_sfx_ = {}
	self.next_step_sfx_ = { "bgm_bonus_intro" } -- the tune starts the step after the card is drawn
	self.pending_rumble_ = {}
	self:setup_course()
end

function BonusRoundScene:reset()
	self:start_bonus(3, 0, 20000, 2, 0)
end

function BonusRoundScene:set_player_controls(raw_input)
	self.live_move_x_ = raw_input.move_x
end

function BonusRoundScene:note_buttons(door, start1)
	if self.phase_ ~= "bonus_playing" then
		return
	end
	if self.secret_count_ >= kSecretComplete then
		if door or start1 then
			self.secret_count_ = 0
		end
		return
	end
	local expected, unexpected
	if self.secret_count_ < 3 then
		expected, unexpected = door, start1
	else
		expected, unexpected = start1, door
	end
	if expected and not unexpected then
		self.secret_count_ = self.secret_count_ + 1
	elseif door or start1 then
		self.secret_count_ = 0
	end
end

function BonusRoundScene:setup_course()
	self.trampolines_ = course.new_trampolines()
	self.balloons_ = course.new_balloons(self.course_round_)

	self.shaft_idx_ = course.kStartShaft
	self.active_tramp_idx_ = 0
	self.mappy_wx_ = course.kStartWx
	self.mappy_uy_ = course.kStartUy
	self.goro_wx_ = course.kGoroStartWx
	self.goro_uy_ = course.kGoroStartUy
	self.mappy_facing_right_ = false
	self.mappy_state_ = "shaft_fall"
	self.state_sec_ = 0.0
	self.ceil_base_uy_ = 36.0
	self.ceiling_step_ = 0
	self.anim_count_ = 0
	self.mappy_pose_ = 4
	self.fall_start_pending_ = false
	self.tear_steps_left_ = -1
	self.play_step_accum_sec_ = 0.0
	self.arc_origin_wx_ = self.mappy_wx_
	self.arc_origin_uy_ = self.mappy_uy_
	self.arc_dir_ = -1
	self.arc_step_ = 0
	self.camera_:reset(kBonusCamMaxScrollPx)
	self.camera_:lock_at(kBonusCamMaxScrollPx)
end

function BonusRoundScene:award_points(points)
	if points <= 0 then
		return
	end
	if hud_lib.add_score(self.hud_, points) then
		push(self.pending_sfx_, "sfx_extra_life")
	end
end

function BonusRoundScene:update_camera() end

function BonusRoundScene:check_balloon_pops()
	for _, b in ipairs(self.balloons_) do
		if not b.popped then
			local dy = b.uy - self.mappy_uy_
			local dx = b.wx - self.mappy_wx_
			local dx_low = b.is_goro and kGoroBalloonHitDxLow or kBalloonHitDxLow
			local dx_high = b.is_goro and kGoroBalloonHitDxHigh or kBalloonHitDxHigh
			if not (abs(dy) > kBalloonHitDy + 1e-6 or dx < dx_low - 1e-6 or dx >= dx_high + 1.0 - 1e-6) then
				b.popped = true
				push(self.pending_sfx_, "sfx_item")
				if b.is_goro then
					self.goro_popped_ = true
					self.goro_count_ = 1
					self:start_goro_run()
					return
				end
				self.red_popped_ = self.red_popped_ + 1
				if self.mappy_state_ == "trampoline_rise" then
					self.mappy_state_ = "shaft_fall"
					self.state_sec_ = 0.0
					self.fall_start_pending_ = true
				end
				return
			end
		end
	end
end

function BonusRoundScene:begin_rise()
	self.mappy_state_ = "trampoline_rise"
	self.state_sec_ = 0.0
end

function BonusRoundScene:advance_pose()
	self.anim_count_ = self.anim_count_ + 1
	if self.anim_count_ % 2 == 0 then
		self.mappy_pose_ = 4 + floor(self.anim_count_ / 4) % 2
		self.mappy_facing_right_ = false
	end
end

function BonusRoundScene:sync_shaft_idx()
	self.shaft_idx_ = course.shaft_index(self.mappy_wx_)
end

function BonusRoundScene:start_shaft_fall_from_arc()
	self.mappy_state_ = "shaft_fall"
	self.state_sec_ = 0.0
	self.fall_start_pending_ = false
	self.anim_count_ = 0
	self.mappy_uy_ = 2.0 * floor(self.mappy_uy_ / 2.0 + 1e-9) + 2.0
	self.mappy_pose_ = 4
	self:sync_shaft_idx()
end

function BonusRoundScene:scroll_camera_for_move(dir, dx)
	local scroll = self.camera_:scroll_px()
	if dir < 0 then
		if self.mappy_wx_ <= rules.kBonusCamLeftStopWx + 1e-6 then
			scroll = 1.0
		elseif self.mappy_wx_ < kBonusCamRightStopWx - 1e-6 then
			scroll = max(1.0, scroll - dx)
		end
	elseif dir > 0 then
		if self.mappy_wx_ >= kBonusCamRightStopWx - 1e-6 then
			scroll = kBonusCamMaxScrollPx
		elseif self.mappy_wx_ > rules.kBonusCamLeftStopWx + 1e-6 then
			scroll = min(kBonusCamMaxScrollPx, scroll + dx)
		end
	end
	self.camera_:set_scroll(scroll)
end

function BonusRoundScene:step_mappy(dt_sec)
	if dt_sec <= 0.0 then
		return
	end
	self:step_mappy_motion(dt_sec)
	for _, tr in ipairs(self.trampolines_) do
		if tr:task_step() then
			push(self.pending_sfx_, "sfx_trampoline")
		end
	end
end

function BonusRoundScene:step_mappy_motion(dt_sec)
	local st = self.mappy_state_
	if st == "shaft_fall" then
		local prev_anim_count = self.anim_count_
		local prev_pose = self.mappy_pose_
		if self.fall_start_pending_ then
			self.fall_start_pending_ = false
			self.mappy_uy_ = 2.0 * floor(self.mappy_uy_ / 2.0 + 1e-9) + kShaftSpeedPxPerSec * dt_sec
			self.mappy_pose_ = 4
		else
			self.mappy_uy_ = self.mappy_uy_ + kShaftSpeedPxPerSec * dt_sec
			self:advance_pose()
		end
		local tr, index = course.landing(self.trampolines_, self.mappy_wx_, self.mappy_uy_)
		if tr then
			self:award_points(kTrampolineLandPoints)
			self.anim_count_, self.mappy_pose_ = prev_anim_count, prev_pose
			self.active_tramp_idx_ = index
			self.mappy_state_ = "trampoline_dip"
			self.state_sec_ = 0.0
			if tr:bounce_count() >= 3 then
				push(self.pending_rumble_, rumble.TrampolineBreak)
				self.tear_steps_left_ = 1
				self.mappy_uy_ = self.mappy_uy_ + kTearFirstDy
				return
			end
			push(self.pending_rumble_, rumble.trampoline_rumble_for_bounce_count(tr:bounce_count()))
			self.dip_path_:begin(tr, false)
			local step = self.dip_path_:step(tr, true, self.mappy_uy_)
			self.mappy_uy_ = step.uy
			if step.ended then
				self:begin_rise()
			end
			return
		end
		if self.mappy_uy_ >= course.kShaftBottom then
			self.mappy_pose_ = 4
			push(self.next_step_sfx_, "stop:bgm_bonus_play")
			self.phase_ = "bonus_end_pause"
			self.phase_sec_ = 0.0
			self.end_pause_sec_ = kEndPauseAfterFallSec
		end
	elseif st == "trampoline_dip" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.tear_steps_left_ > 0 then
			self.tear_steps_left_ = self.tear_steps_left_ - 1
			self.mappy_uy_ = self.mappy_uy_ + kTearSecondDy
			self.trampolines_[self.active_tramp_idx_ + 1]:break_under_mappy()
			return
		end
		if self.tear_steps_left_ == 0 then
			self.tear_steps_left_ = -1
			self.mappy_state_ = "shaft_fall"
			self.fall_start_pending_ = true
			self:step_mappy_motion(dt_sec)
			return
		end
		local step = self.dip_path_:step(self.trampolines_[self.active_tramp_idx_ + 1], true, self.mappy_uy_)
		self.mappy_uy_ = step.uy
		if step.ended then
			self:begin_rise()
		end
	elseif st == "trampoline_rise" then
		self.state_sec_ = self.state_sec_ + dt_sec
		if self.mappy_uy_ <= course.kCeilingMeetUy + 1e-6 then
			self.ceil_base_uy_ = self.mappy_uy_
			self.ceiling_step_ = 0
			self.mappy_uy_ = self.ceil_base_uy_ + kCeilingBounceDy[1]
			self.mappy_state_ = "ceiling_bounce"
			self.state_sec_ = 0.0
			return
		end
		if self.live_move_x_ ~= 0 then
			self.mappy_facing_right_ = self.live_move_x_ > 0
			self.arc_dir_ = (self.live_move_x_ > 0) and 1 or -1
			self.arc_origin_wx_ = self.mappy_wx_
			self.arc_origin_uy_ = self.mappy_uy_
			self.leap_from_wx_ = self.mappy_wx_
			self.arc_step_ = 0
			self.mappy_state_ = "leap_arc"
			self.state_sec_ = 0.0
			return
		end
		self.mappy_uy_ = self.mappy_uy_ - kShaftSpeedPxPerSec * dt_sec
		self:advance_pose()
	elseif st == "ceiling_bounce" then
		self.ceiling_step_ = self.ceiling_step_ + 1
		if self.ceiling_step_ >= #kCeilingBounceDy then
			self.mappy_state_ = "shaft_fall"
			self.state_sec_ = 0.0
			self.fall_start_pending_ = true
			self:step_mappy_motion(dt_sec)
			return
		end
		self.mappy_uy_ = self.ceil_base_uy_ + kCeilingBounceDy[self.ceiling_step_ + 1]
	elseif st == "leap_arc" then
		if course.leap_blocked(self.mappy_wx_, self.mappy_uy_, self.arc_dir_) then
			self.arc_origin_wx_ = self.mappy_wx_
			self.arc_origin_uy_ = self.mappy_uy_
			self.arc_step_ = 0
			self.mappy_state_ = "wall_rebound"
			self.state_sec_ = 0.0
			return
		end
		self.arc_step_ = self.arc_step_ + 1
		local off = kLeapArc[self.arc_step_ + 1]
		self.mappy_wx_ = self.arc_origin_wx_ + self.arc_dir_ * off[1]
		self.mappy_uy_ = self.arc_origin_uy_ + off[2]
		self:scroll_camera_for_move(self.arc_dir_, 2.0)
		self:sync_shaft_idx()
		if self.arc_step_ >= #kLeapArc - 1 then
			self:start_shaft_fall_from_arc()
			return
		end
		if course.at_outer_edge(self.mappy_wx_) then
			self.arc_origin_wx_ = self.mappy_wx_
			self.arc_origin_uy_ = self.mappy_uy_
			self.arc_step_ = 0
			self.mappy_state_ = "wall_rebound"
			self.state_sec_ = 0.0
		end
	elseif st == "wall_rebound" then
		self.arc_step_ = self.arc_step_ + 1
		local off = kWallReboundArc[self.arc_step_ + 1]
		-- Evenly back to the middle of the shaft: Mappy always falls and rises there.
		local from_wx = self.mappy_wx_
		self.mappy_wx_ = lround(self.arc_origin_wx_
			+ (self.leap_from_wx_ - self.arc_origin_wx_) * self.arc_step_ / (#kWallReboundArc - 1))
		self.mappy_uy_ = self.arc_origin_uy_ + off[2]
		self:scroll_camera_for_move(-self.arc_dir_, abs(self.mappy_wx_ - from_wx))
		self:sync_shaft_idx()
		if self.arc_step_ >= #kWallReboundArc - 1 then
			self:start_shaft_fall_from_arc()
		end
	end
end

function BonusRoundScene:start_goro_run()
	if self.play_remaining_sec_ <= kTimeEpsilon then
		self.play_remaining_sec_ = 0
		push(self.pending_sfx_, "stop:bgm_bonus_play")
	end
	self.camera_:set_scroll(1)
	self.goro_step_ = 0
	self.goro_step_accum_sec_ = 0.0
	self.goro_wx_ = course.kGoroStartWx
	self.goro_uy_ = course.kGoroStartUy
	self.goro_motion_ = "rise"
	self.arc_origin_wx_, self.arc_origin_uy_ = self.mappy_wx_, self.mappy_uy_
	self.mappy_state_ = "leap_arc"
	self.mappy_facing_right_ = false
	push(self.pending_sfx_, "sfx_bonus_goro")
	self.phase_ = "bonus_goro_reveal"
	self.phase_sec_ = 0.0
end

function BonusRoundScene:step_goro_run()
	self.goro_step_ = self.goro_step_ + 1
	local gs = self.goro_step_
	if gs <= rules.kLandingSteps then
		local t = gs / rules.kLandingSteps
		self.mappy_wx_ = self.arc_origin_wx_ + (course.kLedgeWx - self.arc_origin_wx_) * t
		self.mappy_uy_ = self.arc_origin_uy_ + (course.kLedgeUy - self.arc_origin_uy_) * t - 40 * t * (1 - t)
		if gs == rules.kLandingSteps then
			self.mappy_state_ = "on_floor"
			self.mappy_pose_ = 1
			self.mappy_facing_right_ = true
		end
	end

	local dy = kShaftSpeedPxPerSec * kSimStepSec
	if self.goro_motion_ == "rise" then
		if gs % kGoroCallSpacingSteps == 0 then
			push(self.pending_sfx_, "sfx_bonus_goro")
		end
		local top, broken = course.goro_limit(self.trampolines_)
		self.goro_uy_ = max(top, self.goro_uy_ - dy)
		if broken then
			for _, b in ipairs(self.balloons_) do
				if not b.popped and not b.is_goro and abs(b.wx - self.goro_wx_) < 16
					and abs(b.uy - self.goro_uy_) <= kBalloonHitDy then
					b.popped = true
					self.red_popped_ = self.red_popped_ + 1
					push(self.pending_sfx_, "sfx_item")
				end
			end
		end
		if self.goro_uy_ <= top then self.goro_motion_ = "fall" end
	else
		self.goro_uy_ = min(course.kShaftBottom, self.goro_uy_ + dy)
		if self.goro_uy_ >= course.kShaftBottom then
			if self.play_remaining_sec_ > 0 then
				push(self.pending_sfx_, "stop:bgm_bonus_play")
				self.play_remaining_sec_ = 0
			end
			self.phase_ = "bonus_end_pause"
			self.phase_sec_ = 0.0
			self.end_pause_sec_ = kEndPauseSec
		end
	end
end

function BonusRoundScene:start_tally()
	self.phase_ = "bonus_tally"
	self.phase_sec_ = 0.0
	self.tally_awarded_ = false
	self.tally_music_started_ = false
	self.show_secret_text_ = (self.secret_count_ == kSecretComplete and self.course_round_ == kSecretRound)
	self.is_perfect_ = (self.red_popped_ == 15 and self.goro_popped_)
	self.total_bonus_pts_ = self.red_popped_ * rules.kRedBalloonPoints
		+ self.goro_count_ * rules.kGoroBalloonPoints
		+ (self.is_perfect_ and rules.kPerfectPoints or 0)
end

function BonusRoundScene:advance(dt_sec)
	if self.finished_ or dt_sec <= 0.0 then
		return max(0.0, dt_sec)
	end
	for _, sfx in ipairs(self.next_step_sfx_) do
		push(self.pending_sfx_, sfx)
	end
	self.next_step_sfx_ = {}
	local remaining = dt_sec
	while remaining > kTimeEpsilon and not self.finished_ do
		local before = remaining
		remaining = self:advance_phase(remaining)
		self.scene_sec_ = self.scene_sec_ + (before - remaining)
	end
	return self.finished_ and max(0.0, remaining) or 0.0
end

-- Returns the remaining time.
function BonusRoundScene:advance_phase(remaining)
	local p = self.phase_
	if p == "bonus_intro" then
		local step_dt = min(remaining, max(0.0, rules.kIntroTotalSec - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= rules.kIntroTotalSec then
			self.phase_ = "bonus_pre_start"
			self.phase_sec_ = 0.0
		end
	elseif p == "bonus_pre_start" then
		local step_dt = min(remaining, max(0.0, rules.kPreStartSec - self.phase_sec_))
		if not self.prestart_nudged_ and self.phase_sec_ + kTimeEpsilon < kPreStartNudgeSec then
			step_dt = min(step_dt, kPreStartNudgeSec - self.phase_sec_)
		end
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if not self.prestart_nudged_ and self.phase_sec_ + kTimeEpsilon >= kPreStartNudgeSec then
			self.prestart_nudged_ = true
			self.mappy_uy_ = self.mappy_uy_ + kShaftSpeedPxPerSec * kSimStepSec
		end
		if self.phase_sec_ + kTimeEpsilon >= rules.kPreStartSec then
			self.camera_:unlock()
			self:update_camera()
			push(self.next_step_sfx_, "bgm_bonus_play")
			self.phase_ = "bonus_playing"
			self.phase_sec_ = 0.0
			self.play_elapsed_sec_ = 0.0
			self.play_step_accum_sec_ = 0.0
			self.secret_count_ = 0
			self.play_remaining_sec_ = kBonusPlayMusicSec
		end
	elseif p == "bonus_playing" then
		local step_dt = min(remaining, max(0.0, self.play_remaining_sec_))
		if step_dt <= kTimeEpsilon then
			push(self.next_step_sfx_, "stop:bgm_bonus_play")
			self.phase_ = "bonus_end_pause"
			self.phase_sec_ = 0.0
			self.end_pause_sec_ = kEndPauseSec
			return remaining
		end
		self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt
		self.play_remaining_sec_ = self.play_remaining_sec_ - step_dt
		remaining = remaining - step_dt
		self.play_step_accum_sec_ = self.play_step_accum_sec_ + step_dt
		if self.play_step_accum_sec_ + kTimeEpsilon >= kSimStepSec then
			self.play_step_accum_sec_ = 0.0
			self:step_mappy(kSimStepSec)
			self:update_camera()
			if self.phase_ == "bonus_playing" then
				self:check_balloon_pops()
			end
		end
		if self.phase_ == "bonus_playing" and self.play_remaining_sec_ <= kTimeEpsilon then
			push(self.next_step_sfx_, "stop:bgm_bonus_play")
			self.phase_ = "bonus_end_pause"
			self.phase_sec_ = 0.0
			self.end_pause_sec_ = kEndPauseSec
		end
	elseif p == "bonus_goro_reveal" then
		local step_dt = min(remaining, kSimStepSec - self.goro_step_accum_sec_)
		self.phase_sec_ = self.phase_sec_ + step_dt
		if self.play_remaining_sec_ > 0 then
			self.play_remaining_sec_ = self.play_remaining_sec_ - step_dt
			if self.play_remaining_sec_ <= kTimeEpsilon then
				self.play_remaining_sec_ = 0
				push(self.pending_sfx_, "stop:bgm_bonus_play")
			end
		end
		self.goro_step_accum_sec_ = self.goro_step_accum_sec_ + step_dt
		remaining = remaining - step_dt
		if self.goro_step_accum_sec_ + kTimeEpsilon >= kSimStepSec then
			self.goro_step_accum_sec_ = 0.0
			self:step_goro_run()
		end
	elseif p == "bonus_end_pause" then
		local step_dt = min(remaining, max(0.0, self.end_pause_sec_ - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= self.end_pause_sec_ then
			self:start_tally()
		end
	elseif p == "bonus_tally" then
		local end_sec = kTallyEndStep * kSimStepSec
		local step_dt = min(remaining, max(0.0, end_sec - self.phase_sec_))
		local music_sec = rules.kTallyTitleStep * kSimStepSec
		local award_sec = rules.kTallyAwardStep * kSimStepSec
		if not self.tally_music_started_ and self.phase_sec_ + kTimeEpsilon < music_sec then
			step_dt = min(step_dt, music_sec - self.phase_sec_)
		elseif not self.tally_awarded_ and self.phase_sec_ + kTimeEpsilon < award_sec then
			step_dt = min(step_dt, award_sec - self.phase_sec_)
		end
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if not self.tally_music_started_ and self.phase_sec_ + kTimeEpsilon >= music_sec then
			self.tally_music_started_ = true
			push(self.next_step_sfx_, "bgm_bonus_end")
		end
		if not self.tally_awarded_ and self.phase_sec_ + kTimeEpsilon >= award_sec then
			self.tally_awarded_ = true
			self:award_points(self.total_bonus_pts_)
		end
		if self.phase_sec_ + kTimeEpsilon >= end_sec then
			self.finished_ = true
		end
	end
	return remaining
end

function BonusRoundScene:drain_sfx(out)
	event_queue.drain(self.pending_sfx_, out)
end

function BonusRoundScene:drain_rumble(out)
	event_queue.drain(self.pending_rumble_, out)
end

function BonusRoundScene:balloons_remaining()
	local count = 0
	for _, b in ipairs(self.balloons_) do
		if not b.popped then
			count = count + 1
		end
	end
	return count
end

return BonusRoundScene
