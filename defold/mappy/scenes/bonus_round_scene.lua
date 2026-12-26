-- the bonus round
-- (rounds 3, 7, 11, 15, ...): intro card, the trampoline course with 15 red balloons and Goro's
-- balloon, Goro's run, and the EARNINGS tally. Phases are the C++ phase_name() text.

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"
local rumble = require "mappy.core.rumble_events"
local numeric = require "mappy.support.numeric"
local Camera = require "mappy.world.camera"
local trampoline_mod = require "mappy.world.trampoline"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local clamp, idiv, lround = numeric.clamp, numeric.idiv, numeric.lround
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local band, bxor = bit.band, bit.bxor
local Trampoline, TrampolineDipPath = trampoline_mod.Trampoline, trampoline_mod.TrampolineDipPath
local put_stage_text = hud_lib.put_stage_text

local kBonusTitleColors = { [0] = c.kGreen, c.kBlue, c.kYellow, c.kRed, c.kBlue, c.kRed, c.kGreen, c.kIceWhite }

local kShaftCenterWx = { [0] = 28.0, 76.0, 124.0, 172.0, 220.0, 268.0, 316.0, 364.0, 412.0 }

local kBonusCamLeftStopWx = 105.0
local kBonusCamRightStopWx = 337.0
local kBonusCamMaxScrollPx = 232.0

-- { shaft_idx, wx, uy }, 1-based list (C++ index ti is entry ti + 1).
local kBonusTrampolines = {
	{ 8, 400.0, 245.0 }, { 7, 352.0, 245.0 }, { 6, 304.0, 245.0 }, { 5, 256.0, 245.0 },
	{ 4, 208.0, 245.0 }, { 3, 160.0, 245.0 }, { 2, 112.0, 245.0 }, { 1, 64.0, 245.0 },
	{ 8, 400.0, 141.0 }, { 5, 256.0, 157.0 }, { 2, 112.0, 173.0 }, { 0, 16.0, 125.0 },
}

local kCommonBalloons = {
	{ 20.0, 208.0 }, { 412.0, 40.0 }, { 408.0, 152.0 }, { 340.0, 152.0 },
	{ 268.0, 168.0 }, { 196.0, 176.0 }, { 24.0, 32.0 }, { 76.0, 48.0 },
}

local function bonus_course_variant(round_number)
	local cycle = max(0, idiv(round_number - 3, 4))
	return cycle % 4
end

local kFirstSetBalloons = {
	{ 364.0, 64.0 }, { 312.0, 48.0 }, { 264.0, 64.0 }, { 220.0, 48.0 },
	{ 168.0, 40.0 }, { 156.0, 96.0 }, { 128.0, 64.0 }, { 32.0, 56.0 },
}
local kSecondSetBalloons = {
	{ 364.0, 40.0 }, { 320.0, 72.0 }, { 272.0, 40.0 }, { 232.0, 88.0 },
	{ 176.0, 64.0 }, { 120.0, 40.0 }, { 124.0, 184.0 }, { 76.0, 120.0 },
}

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
local kCeilingMeetUy = 40.0
local kTrampolineContactDy = 21.0
local kTrampolineLandPoints = 10
local kTearFirstDy = 3.0
local kTearSecondDy = 2.0
local kShaftSpeedPxPerSec = 2.0 / kSimStepSec
local kActorDrawDx = -1.0
local kBalloonDrawDx = 1.0
local kMovedBalloon3 = { 220.0, 56.0 }

local kIntroTotalSec = 256.0 * kSimStepSec
local kIntroStingTextSec = 46.0 * kSimStepSec
local kIntroStingIconSec = 48.0 * kSimStepSec
local kIntroStingTailSec = 48.0 * kSimStepSec
local kIntroBeforeTextSec = 94.0 * kSimStepSec
local kIntroBeforeIconSec = 96.0 * kSimStepSec
local kIntroBeforeTailSec = 96.0 * kSimStepSec
local kIntroColorStartSec = 100.0 * kSimStepSec
local kIntroColorStepSec = 4.0 * kSimStepSec
local kIntroColorSteps = 24
local kIntroTextClearSec = 254.0 * kSimStepSec
local kIntroBlankSec = 255.0 * kSimStepSec
local kPreStartSec = 157.0 * kSimStepSec
local kPreStartNudgeSec = 95.0 * kSimStepSec
local kPreStartSpritesSec = 50.0 * kSimStepSec
local kPreStartMappyShownSec = 96.0 * kSimStepSec

local kGoroCallSpacingSteps = 38
local kGoroStartWx = kShaftCenterWx[0]
local kGoroStartUy = 208.0
local kCeilingUnderside = 29
local kShaftBottom = 256
local kLedgeX, kLedgeY = 3, 224
local kLandingSteps = 24
local kBonusPlayMusicSec = 2216.0 * kSimStepSec
local kBlink1UpIntervalSec = 16.0 * kSimStepSec
local kBalloonBobIntervalSec = 40.0 * kSimStepSec
local kEndPauseSec = 46.0 * kSimStepSec
local kEndPauseAfterFallSec = 46.0 * kSimStepSec

local kTallyTitleStep = 2
local kTallyRedIconStep = 124
local kTallyRedCountStep = 145
local kTallyRedPointsStep = 166
local kTallyGoroIconStep = 228
local kTallyGoroLineStep = 238
local kTallyGoroCountStep = 259
local kTallyGoroPointsStep = 280
local kTallyPerfectLineStep = 341
local kTallyPerfectPointsStep = 362
local kTallyTotalLineStep = 423
local kTallyTotalPointsStep = 444
local kTallyAwardStep = 486
local kTallySecretStep = 486
local kSecretComplete = 6
local kSecretRound = 11
local kTallyNextRoundStep = 577
local kTallyClearStep = 578
local kTallyEndStep = 580
local kRedBalloonPoints = 200
local kGoroBalloonPoints = 2000
local kPerfectPoints = 5000

local kBalloonHitDy = 8.0
local kBalloonHitDxLow = -8.0
local kBalloonHitDxHigh = 7.0
local kGoroBalloonHitDxLow = -16.0
local kGoroBalloonHitDxHigh = 15.0

local function is_wall_column(col)
	return col >= 1 and col <= 55 and col % 6 == 1
end

local function wall_gap_open_at_row(col, row)
	if col == 7 then
		return (row >= 6 and row <= 10) or (row >= 18 and row <= 26)
	elseif col == 13 then
		return row >= 22 and row <= 26
	elseif col == 19 then
		return row >= 6 and row <= 14
	elseif col == 25 then
		return row >= 14 and row <= 22
	elseif col == 31 then
		return (row >= 6 and row <= 14) or (row >= 18 and row <= 22)
	elseif col == 37 then
		return row >= 10 and row <= 14
	elseif col == 43 then
		return row >= 14 and row <= 22
	elseif col == 49 then
		return (row >= 6 and row <= 10) or (row >= 22 and row <= 26)
	end
	return false
end

local function wall_anchor_at_row(col, row)
	if col == 1 or col == 7 then
		return row == 12 or row == 13
	elseif col == 13 or col == 19 then
		return row == 18 or row == 19
	elseif col == 31 or col == 37 then
		return row == 16 or row == 17
	elseif col == 49 or col == 55 then
		return row == 14 or row == 15
	end
	return false
end

local function cell_blocks_upper(col, row)
	if not is_wall_column(col) or row < 2 or row > 26 then
		return false
	end
	return not wall_gap_open_at_row(col, row) and not wall_anchor_at_row(col, row)
end

local function cell_blocks_lower(col, row)
	if col < 0 or col > 55 or row < 1 or row > 31 then
		return false
	end
	if row == 1 and col >= 1 and col <= 55 then
		return true
	end
	if is_wall_column(col) then
		return not wall_gap_open_at_row(col, row)
	end
	if col == 0 or col == 2 or col == 6 then
		return row >= 28
	end
	if col >= 8 and col <= 54 and (col % 6 == 0 or col % 6 == 2) then
		return row >= 29
	end
	return false
end

local function is_leap_blocked_by_wall(wx, uy, dir)
	local x_check = floor(wx + 1e-6) + (dir > 0 and 15 or 0)
	local col = idiv(x_check, 8)
	local row = idiv(floor(uy + 1e-6) - 16, 8)
	return cell_blocks_upper(col, row) or cell_blocks_lower(col, row + 1)
end

local function push(list, v)
	list[#list + 1] = v
end

local BonusRoundScene = {}
BonusRoundScene.__index = BonusRoundScene

-- The C++ member defaults (the scene is not set up until start_bonus).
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
		shaft_idx_ = 8,
		active_tramp_idx_ = 0,
		mappy_wx_ = 412.0,
		mappy_uy_ = 96.0,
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
		arc_origin_wx_ = 412.0,
		arc_origin_uy_ = 120.0,
		arc_dir_ = -1,
		leap_from_wx_ = 412.0,
		arc_step_ = 0,
		prestart_nudged_ = false,
		scene_sec_ = 0.0,
		goro_wx_ = 28.0,
		goro_uy_ = 208.0,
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
	self.trampolines_ = {}
	for _, def in ipairs(kBonusTrampolines) do
		push(self.trampolines_, Trampoline.new(def[2] + 6.0, def[3], 28.0))
	end
	self.balloons_ = {}
	for i, p in ipairs(kCommonBalloons) do
		push(self.balloons_, { wx = p[1], uy = p[2], is_goro = (i == 1), popped = false, first_frame = 0 })
	end
	local variant = bonus_course_variant(self.course_round_)
	if variant >= 2 then
		self.balloons_[4].wx = kMovedBalloon3[1]
		self.balloons_[4].uy = kMovedBalloon3[2]
	end
	for _, p in ipairs((variant == 0) and kFirstSetBalloons or kSecondSetBalloons) do
		push(self.balloons_, { wx = p[1], uy = p[2], is_goro = false, popped = false, first_frame = 1 })
	end

	self.shaft_idx_ = 8
	self.active_tramp_idx_ = 0
	self.mappy_wx_ = kShaftCenterWx[self.shaft_idx_]
	self.mappy_uy_ = 96.0
	self.goro_wx_ = kGoroStartWx
	self.goro_uy_ = kGoroStartUy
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
	self.camera_:reset(232.0)
	self.camera_:lock_at(232.0)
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
	self.shaft_idx_ = clamp(lround((self.mappy_wx_ - 28.0) / 48.0), 0, 8)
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
		if self.mappy_wx_ <= kBonusCamLeftStopWx + 1e-6 then
			scroll = 1.0
		elseif self.mappy_wx_ < kBonusCamRightStopWx - 1e-6 then
			scroll = max(1.0, scroll - dx)
		end
	elseif dir > 0 then
		if self.mappy_wx_ >= kBonusCamRightStopWx - 1e-6 then
			scroll = kBonusCamMaxScrollPx
		elseif self.mappy_wx_ > kBonusCamLeftStopWx + 1e-6 then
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
		local mappy_col = idiv(floor(self.mappy_wx_ + 8.0 + 1e-6), 8)
		local mappy_row = idiv(floor(self.mappy_uy_ + 1e-6), 8)
		for ti, tr in ipairs(self.trampolines_) do
			if not tr:is_broken() then
				local def = kBonusTrampolines[ti]
				local tramp_col = idiv(numeric.trunc(def[2]), 8)
				local tramp_row = idiv(numeric.trunc(def[3] - kTrampolineContactDy), 8)
				if mappy_row == tramp_row and mappy_col >= tramp_col and mappy_col <= tramp_col + 3 then
					self:award_points(kTrampolineLandPoints)
					self.anim_count_ = prev_anim_count
					self.mappy_pose_ = prev_pose
					if tr:bounce_count() >= 3 then
						push(self.pending_rumble_, rumble.TrampolineBreak)
						self.active_tramp_idx_ = ti - 1
						self.mappy_state_ = "trampoline_dip"
						self.state_sec_ = 0.0
						self.tear_steps_left_ = 1
						self.mappy_uy_ = self.mappy_uy_ + kTearFirstDy
						return
					end
					push(self.pending_rumble_, rumble.trampoline_rumble_for_bounce_count(tr:bounce_count()))
					self.active_tramp_idx_ = ti - 1
					self.mappy_state_ = "trampoline_dip"
					self.state_sec_ = 0.0
					self.dip_path_:begin(tr, false)
					local step = self.dip_path_:step(tr, true, self.mappy_uy_)
					self.mappy_uy_ = step.uy
					if step.ended then
						self:begin_rise()
					end
					return
				end
			end
		end
		if self.mappy_uy_ >= kShaftBottom then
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
		if self.mappy_uy_ <= kCeilingMeetUy + 1e-6 then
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
		if is_leap_blocked_by_wall(self.mappy_wx_, self.mappy_uy_, self.arc_dir_) then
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
		if self.mappy_wx_ <= 5.0 or self.mappy_wx_ >= 435.0 then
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
	self.goro_wx_ = kGoroStartWx
	self.goro_uy_ = kGoroStartUy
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
	if gs <= kLandingSteps then
		local t = gs / kLandingSteps
		self.mappy_wx_ = self.arc_origin_wx_ + (kLedgeX - self.arc_origin_wx_) * t
		self.mappy_uy_ = self.arc_origin_uy_ + (kLedgeY - self.arc_origin_uy_) * t - 40 * t * (1 - t)
		if gs == kLandingSteps then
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
		local cap = self.trampolines_[#kBonusTrampolines] -- shaft zero
		local top = cap:is_broken() and kCeilingUnderside or cap:uy() + 1
		self.goro_uy_ = max(top, self.goro_uy_ - dy)
		if cap:is_broken() then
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
		self.goro_uy_ = min(kShaftBottom, self.goro_uy_ + dy)
		if self.goro_uy_ >= kShaftBottom then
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
	self.total_bonus_pts_ = self.red_popped_ * kRedBalloonPoints + self.goro_count_ * kGoroBalloonPoints
		+ (self.is_perfect_ and kPerfectPoints or 0)
end

function BonusRoundScene:tally_step()
	return floor(self.phase_sec_ / kSimStepSec + 1e-6)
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

function BonusRoundScene:label_1up_visible()
	local steps = floor(self.scene_sec_ / kSimStepSec + 1e-6)
	if self.phase_ == "bonus_tally" and self:tally_step() == 0 then
		steps = steps - 1
	end
	local cycle = floor(2.0 * kBlink1UpIntervalSec / kSimStepSec + 0.5)
	local pos = ((steps - 2) % cycle + cycle) % cycle
	return pos < idiv(cycle, 2)
end

-- Returns the remaining time.
function BonusRoundScene:advance_phase(remaining)
	local p = self.phase_
	if p == "bonus_intro" then
		local step_dt = min(remaining, max(0.0, kIntroTotalSec - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kIntroTotalSec then
			self.phase_ = "bonus_pre_start"
			self.phase_sec_ = 0.0
		end
	elseif p == "bonus_pre_start" then
		local step_dt = min(remaining, max(0.0, kPreStartSec - self.phase_sec_))
		if not self.prestart_nudged_ and self.phase_sec_ + kTimeEpsilon < kPreStartNudgeSec then
			step_dt = min(step_dt, kPreStartNudgeSec - self.phase_sec_)
		end
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if not self.prestart_nudged_ and self.phase_sec_ + kTimeEpsilon >= kPreStartNudgeSec then
			self.prestart_nudged_ = true
			self.mappy_uy_ = self.mappy_uy_ + kShaftSpeedPxPerSec * kSimStepSec
		end
		if self.phase_sec_ + kTimeEpsilon >= kPreStartSec then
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
		local music_sec = kTallyTitleStep * kSimStepSec
		local award_sec = kTallyAwardStep * kSimStepSec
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

local function sprite(out, image, frame_index, frame_w, x, y, motion_sec)
	local cmd = dc.image_cmd(out)
	cmd.image = image
	cmd.motion_sec = motion_sec
	cmd.frame_index = frame_index
	cmd.frame_w = frame_w
	cmd.rel_x = x / kRefW
	cmd.rel_y = y / kRefH
	push(out.sprites, cmd)
end

local function digit(v)
	return string.char(48 + v)
end

function BonusRoundScene:emit_tally(out)
	local t = self:tally_step()
	local times = "\195\151" -- the multiplication sign of the font
	local f = out.fg_texts
	if t > kTallyClearStep then
		return
	end
	if t == kTallyClearStep then
		sprite(out, "sprites/balloon_red", 0, 16, 43.0, 82.0, self.phase_sec_)
		sprite(out, "sprites/balloon_goro", 0, 32, 31.0, 112.0, self.phase_sec_)
		return
	end
	local red, goro_count, total = self.red_popped_, self.goro_count_, self.total_bonus_pts_
	if t >= kTallyTitleStep then
		put_stage_text(f, 10, 6, c.kPink, "EARNINGS")
	end
	if t >= kTallyRedIconStep then
		sprite(out, "sprites/balloon_red", 0, 16, 43.0, 82.0, self.phase_sec_)
		put_stage_text(f, 7, 11, c.kIceWhite, " 200 " .. times)
	end
	if t >= kTallyRedCountStep then
		if red >= 10 then
			put_stage_text(f, 14, 11, c.kYellow, "1")
		end
		put_stage_text(f, 15, 11, c.kYellow, digit(red % 10))
		put_stage_text(f, 17, 11, c.kIceWhite, "=")
	end
	if t >= kTallyRedPointsStep then
		local hundreds = red * 2
		if hundreds >= 10 then
			put_stage_text(f, 19, 11, c.kRed, digit(idiv(hundreds, 10)))
		end
		put_stage_text(f, 20, 11, c.kRed, digit(hundreds % 10) .. "00")
	end
	if t >= kTallyGoroIconStep then
		sprite(out, "sprites/balloon_goro", 0, 32, 31.0, 112.0, self.phase_sec_)
	end
	if t >= kTallyGoroLineStep then
		put_stage_text(f, 7, 16, c.kIceWhite, " 2000 " .. times)
	end
	if t >= kTallyGoroCountStep then
		put_stage_text(f, 15, 16, c.kYellow, digit(goro_count))
		put_stage_text(f, 17, 16, c.kIceWhite, "=")
	end
	if t >= kTallyGoroPointsStep then
		if self.goro_popped_ then
			put_stage_text(f, 19, 16, c.kBlue, "2")
		end
		put_stage_text(f, 20, 16, c.kBlue, "000")
	end
	if t >= kTallyPerfectLineStep then
		put_stage_text(f, 4, 21, c.kIceWhite, "PERFECT GAME")
		put_stage_text(f, 17, 21, c.kIceWhite, "=")
	end
	if t >= kTallyPerfectPointsStep then
		if self.is_perfect_ then
			put_stage_text(f, 19, 21, c.kYellow, "5")
		end
		put_stage_text(f, 20, 21, c.kYellow, "000")
	end
	if t >= kTallyTotalLineStep then
		put_stage_text(f, 11, 27, c.kOrange, "TOTAL")
		put_stage_text(f, 17, 27, c.kIceWhite, "=")
	end
	if self.show_secret_text_ and t >= kTallySecretStep then
		put_stage_text(f, 7, 31, c.kIceWhite, "\194\169 1983 NAMCO")
		put_stage_text(f, 4, 33, c.kIceWhite, "ALL RIGHTS RESERVED")
	end
	if t >= kTallyTotalPointsStep then
		if total >= 10000 then
			put_stage_text(f, 19, 27, c.kGreen, "10000")
		else
			local thousands = idiv(total, 1000) % 10
			if thousands ~= 0 then
				put_stage_text(f, 19, 27, c.kGreen, digit(thousands))
			end
			put_stage_text(f, 20, 27, c.kGreen, digit(idiv(total, 100) % 10) .. "00")
		end
	end
end

function BonusRoundScene:select_mappy_sprite()
	local st = self.mappy_state_
	if st == "leap_arc" or st == "wall_rebound" then
		return 7
	end
	return self.mappy_pose_
end

function BonusRoundScene:mappy_motion()
	local held = self.phase_ ~= "bonus_playing" and self.phase_ ~= "bonus_goro_reveal"
	if self.mappy_state_ == "on_floor" then
		return 1, (self.goro_step_ - kLandingSteps) * kSimStepSec, held
	elseif self.mappy_state_ == "leap_arc" or self.mappy_state_ == "wall_rebound" then
		-- The leap onto the ledge runs on Goro's clock after the last balloon pops.
		local step = self.goro_popped_ and self.goro_step_ or self.arc_step_
		return 4, step * kSimStepSec, held
	end
	return 3, self.play_elapsed_sec_, held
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

local function stage_piece(out, cam, frame, width, y, height)
	local cmd = dc.image_cmd(out)
	cmd.image = "house/bonus_stage"
	cmd.frame_index, cmd.frame_w = frame, width
	cmd.src_y, cmd.src_h = y, height
	cmd.rel_x = frame * width / kRefW - cam:scroll_rel_x()
	cmd.rel_y = (16 + y) / kRefH
	push(out.bg_images, cmd)
end

function BonusRoundScene:collect_draw_commands(out)
	dc.clear(out)
	local hud = hud_lib.copy_hud_state(self.hud_)
	hud.show_1up_label = self:label_1up_visible()
	local p = self.phase_
	if p == "bonus_tally" and self:tally_step() >= kTallyNextRoundStep then
		hud.round_number = min(self.course_round_ + 1, 99)
	end
	hud_lib.emit_hud(out, hud)

	local t = self.phase_sec_
	if p == "bonus_intro" then
		if t + kTimeEpsilon >= kIntroBlankSec then
			return
		end
		local text_on = t + kTimeEpsilon < kIntroTextClearSec
		local col_step = 0
		if t + kTimeEpsilon >= kIntroColorStartSec then
			col_step = min(kIntroColorSteps, 1 + floor((t - kIntroColorStartSec) / kIntroColorStepSec + 1e-6))
		end
		local f = out.fg_texts
		if text_on then
			put_stage_text(f, 9, 8, kBonusTitleColors[col_step % 8], "BONUS ROUND")
		end
		if text_on and t + kTimeEpsilon >= kIntroStingTextSec then
			put_stage_text(f, 10, 16, c.kIceWhite, "STING")
		end
		if t + kTimeEpsilon >= kIntroStingIconSec then
			sprite(out, "sprites/balloon_red", 0, 16, 126.0, 124.0, t - kIntroStingIconSec)
		end
		if text_on and t + kTimeEpsilon >= kIntroStingTailSec then
			put_stage_text(f, 18, 16, c.kIceWhite, "S")
		end
		if text_on and t + kTimeEpsilon >= kIntroBeforeTextSec then
			put_stage_text(f, 8, 19, c.kPink, "BEFORE")
		end
		if t + kTimeEpsilon >= kIntroBeforeIconSec then
			sprite(out, "ui/music_note", 0, 16, 115.0, 145.0)
		end
		if text_on and t + kTimeEpsilon >= kIntroBeforeTailSec then
			put_stage_text(f, 17, 19, c.kPink, "ENDS")
		end
		return
	end

	local cam = self.camera_
	local sprites_only = (p == "bonus_tally" and self:tally_step() == 0)
	if p == "bonus_tally" and not sprites_only then
		self:emit_tally(out)
		return
	end
	if not sprites_only then
		if self.balloons_[1].popped then
			-- Leave the brickwork at y=240. Omit only the left column and foot at y=200..239.
			stage_piece(out, cam, 0, 0, 0, 184)
			stage_piece(out, cam, 0, 0, 224, 32)
			-- Frame 1 of each strip begins at x=width. Cover x=24..383.
			local width = 24
			while width < kRefW do
				stage_piece(out, cam, 1, width, 184, 40)
				width = width * 2
			end
		else
			stage_piece(out, cam, 0, 0, 0, 0)
		end
		for _, tr in ipairs(self.trampolines_) do
			tr:emit_draw(out, cam, p == "bonus_playing")
		end
	end
	if p == "bonus_pre_start" and t + kTimeEpsilon < kPreStartSpritesSec then
		return
	end

	local mappy_scroll
	if cam:scroll_px() <= 1.0 + 1e-6 then
		mappy_scroll = max(Camera.kPlayerMinScrollPx, self.mappy_wx_ - (kBonusCamLeftStopWx + 1.0))
	else
		mappy_scroll = cam:snapped_scroll_px()
	end
	local msx = self.mappy_wx_ + kActorDrawDx - mappy_scroll
	local mappy_held_hidden = p == "bonus_pre_start" and t + kTimeEpsilon < kPreStartMappyShownSec
	if not mappy_held_hidden and msx + 16.0 > 0.0 and msx < kRefW then
		local cmd = dc.image_cmd(out)
		cmd.image = "sprites/mappy"
		cmd.frame_index = self:select_mappy_sprite()
		cmd.frame_w = 16
		cmd.rel_x = msx / kRefW
		cmd.rel_y = Camera.to_rel_y(self.mappy_uy_)
		cmd.flip_h = self.mappy_facing_right_
		cmd.mappy_act, cmd.motion_sec, cmd.motion_held = self:mappy_motion()
		push(out.sprites, cmd)
	end

	if p == "bonus_playing" or p == "bonus_goro_reveal" or p == "bonus_end_pause" or (sprites_only and self.goro_popped_) then
		local gsx = cam:sprite_to_screen_x(self.goro_wx_ + kBalloonDrawDx)
		if gsx + 16.0 > 0.0 and gsx < kRefW then
			local cmd = dc.image_cmd(out)
			cmd.image = "sprites/goro"
			-- The seated body stays behind the animated face balloon, including
			-- a timeout with the balloon intact. The original cells stay below.
			local seated = not self.goro_popped_ or self.goro_step_ < 2
			cmd.goro_act = seated and 1 or 3
			cmd.goro_right = false
			cmd.motion_held = p ~= "bonus_playing" and p ~= "bonus_goro_reveal"
			local step = self.goro_popped_ and self.goro_step_ or 0
			cmd.motion_sec = seated and self.play_elapsed_sec_ + step * kSimStepSec or (step - 2) * kSimStepSec
			if p == "bonus_playing" or (p == "bonus_goro_reveal" and self.goro_step_ < 2) then
				cmd.frame_index = 8
			else
				cmd.frame_index = 5 - band(idiv(max(0, self.goro_step_ - 2), 4), 1)
			end
			cmd.frame_w = 16
			cmd.rel_x = gsx / kRefW
			cmd.rel_y = Camera.to_rel_y(self.goro_uy_)
			push(out.sprites, cmd)
		end
	end

	-- A continuous clock through the countdown, play and Goro's reveal.
	local motion_sec = self.scene_sec_ - kIntroTotalSec - kPreStartSec
	local bob_sec = max(0.0, self.play_elapsed_sec_ - kSimStepSec)
	local bob = band(floor(bob_sec / kBalloonBobIntervalSec + 1e-6), 1)
	for _, b in ipairs(self.balloons_) do
		if not b.popped then
			local sx = cam:sprite_to_screen_x(b.wx + kBalloonDrawDx)
			local cull_w = b.is_goro and 19.0 or 16.0
			if not (sx + cull_w <= 0.0 or sx >= kRefW) then
				local cmd = dc.image_cmd(out)
				cmd.image = b.is_goro and "sprites/balloon_goro" or "sprites/balloon_red"
				cmd.frame_index = b.is_goro and bob or bxor(bob, b.first_frame)
				cmd.motion_sec = motion_sec + b.first_frame * kBalloonBobIntervalSec
				cmd.frame_w = b.is_goro and 32 or 16
				cmd.rel_x = sx / kRefW
				cmd.rel_y = Camera.to_rel_y(b.uy)
				push(out.sprites, cmd)
			end
		end
	end
end

return BonusRoundScene
