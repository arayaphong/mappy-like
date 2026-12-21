-- Port of reimpl/src/scenes/play_scene.hpp / play_scene.cpp: the playable game (round entry,
-- live play, Hurry-Up and the coin, catches, round clear, game over) and the attract demo (the
-- same game on round 1 with its own entry, the controls from a DemoScript and a shorter end).
-- The bonus round is still a stand-in (mappy.scenes.pending, phase 4).

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"
local control_events = require "mappy.core.control_events"
local numeric = require "mappy.support.numeric"
local mansion_layout = require "mappy.world.mansion_layout"
local round_difficulty = require "mappy.world.round_difficulty"
local MansionWorld = require "mappy.world.mansion_world"
local demo_script = require "mappy.scenes.demo_script"
local pending = require "mappy.scenes.pending"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH, kGridRows = constants.kRefW, constants.kRefH, constants.kGridRows
local c = constants.colors
local clamp = numeric.clamp
local floor, max, min = math.floor, math.max, math.min
local band, rshift = bit.band, bit.rshift
local is_bonus_round = round_difficulty.is_bonus_round

local kBlackIntroSec = 1.0 * kSimStepSec
local kWaitOutsideSec = 33.0 * kSimStepSec
local kStoryItemsSec = 1.0 * kSimStepSec
local kStoryBlinkLagSec = 10.0 * kSimStepSec
local kWalkLeftInputSec = 50.0 * kSimStepSec
local kQuestionDelaySec = 21.0 * kSimStepSec
local kDoorFlashDelaySec = 31.0 * kSimStepSec
local kTrampolineResetDelaySec = 31.0 * kSimStepSec
local kPrePlayPauseSec = 62.0 * kSimStepSec

local kReadyBlankSec = 2.0 * kSimStepSec
local kReadyOnlySec = 63.0 * kSimStepSec
local kReadyTotalSec = 124.0 * kSimStepSec
local kRoundOnlySec = 62.0 * kSimStepSec
local kClearCardStep = 3

local kRespawnSpawnSec = 64.0 * kSimStepSec
local kRespawnHouseSec = 1.0 * kSimStepSec
local kRespawnItemsSec = 3.0 * kSimStepSec
local kRespawnDoorFlashSec = 0.0
local kRespawnPrePlayTotalSec = 126.0 * kSimStepSec

local kBlink1UpIntervalSec = 16.0 * kSimStepSec
local kPlayBlinkBaseSec = -1.0 * kSimStepSec

local function one_up_blink_on(t)
	return t >= 0.0 and band(floor(t / kBlink1UpIntervalSec + 1e-6), 1) ~= 0
end

local kDeathShockStep = 103
local kDeathFreezeSec = kDeathShockStep * kSimStepSec
local kDeathLifeTakenSec = 294.0 * kSimStepSec
local kDeathTotalSec = 296.0 * kSimStepSec

local kClearHideCatsSec = 93.0 * kSimStepSec
local kClearFanfareSec = 103.0 * kSimStepSec
local kClearTotalSec = 253.0 * kSimStepSec
local kClearBonusBlankStep = 254
local kClearBonusTotalSec = 256.0 * kSimStepSec

local kDeathGameOverSec = 293.0 * kSimStepSec
local kGameOverCatsStep = 0
local kGameOverViewStep = 2
local kGameOverClearStep = 422
local kGameOverCreditEndSteps = 456
local kGameOverCreditEndSec = kGameOverCreditEndSteps * kSimStepSec
local kGameOverEntrySteps = 454
local kGameOverEntrySec = kGameOverEntrySteps * kSimStepSec
local kGameOverViewShiftPx = 116.0
local kGameOverTextX = 84.0
local kHurrySfxDurationSec = 121.0 * kSimStepSec
local kHurryEndWaitSec = 1.0 * kSimStepSec
local kHurryBannerSpeedPxPerSec = 2.0 / kSimStepSec
local kHurryBannerAnimStepSec = 4.0 * kSimStepSec

local kDemoHouseStep = 9
local kDemoFlashStep = 10
local kDemoCatsStep = 72
local kDemoMappyStep = 104
local kDemoMappyStandStep = 105
local kDemoPlayStep = 134
local kDemoScriptDelaySec = 1.0 * kSimStepSec
local kDemoDeathShockStep = 102
local kDemoClearStep = 268
local kDemoDeathTotalSec = (kDemoClearStep + 1) * kSimStepSec
local kDemoGameOverX = 97.0
local kDemoGameOverY = 171.0

local kDemoEntryMarks = { kDemoHouseStep, kDemoFlashStep, kDemoCatsStep, kDemoMappyStep, kDemoMappyStandStep, kDemoPlayStep }

local function input(move_x, door)
	local p = control_events.player_input()
	p.move_x = move_x
	p.action_door = door or false
	return p
end

local function power_doors(world, fn)
	for _, door in ipairs(world:doors()) do
		if door:is_power() then
			fn(door)
		end
	end
end

local PlayScene = {}
PlayScene.__index = PlayScene

function PlayScene.new()
	local self = setmetatable({}, PlayScene)
	self.world_ = MansionWorld.new()
	self.bonus_scene_ = pending.bonus_round_scene()
	self.difficulty_ = round_difficulty.make_round_difficulty(1)
	self.phase_ = "first_round_entry"
	self.entry_stage_ = "black"
	self.start_round_ = 1
	self.phase_sec_ = 0.0
	self.play_elapsed_sec_ = 0.0
	self.scene_clock_sec_ = 0.0
	self.pan_scroll_px_ = 256.0
	self.hurry_stage_ = 0
	self.hurry_timer_sec_ = 0.0
	self.hurry_banner_wx_ = 0.0
	self.hurry_banner_uy_ = 120.0
	self.hurry_banner_sec_ = 0.0
	self.hurry_end_sec_ = 0.0
	self.show_question_mark_ = false
	self.story_entry_ = false
	self.delayed_sfx_ = {}
	self.story_clock_sec_ = 0.0
	self.blink_base_sec_ = 0.0
	self.is_respawn_ = false
	self.round_from_clear_ = false
	self.round_from_bonus_ = false
	self.test_clear_round_ = 0
	self.respawn_actors_spawned_ = false
	self.respawn_door_flash_pending_ = false
	self.respawn_door_beat_color_ = false
	self.respawn_mappy_stage_ = 0
	self.death_sfx_played_ = false
	self.death_life_taken_ = false
	self.death_wave_wait_steps_ = 0
	self.death_tasks_steps_ = 0
	self.clear_cats_hidden_ = false
	self.clear_fanfare_played_ = false
	self.clear_parked_ = false
	self.finished_ = false
	self.live_move_x_ = 0
	self.door_pulse_pending_ = false
	self.high_score_cutoff_ = 0x7FFFFFFF
	self.demo_ = false
	self.demo_script_ = demo_script.DemoScript.new()
	self.demo_player_ = demo_script.DemoScriptPlayer.new()
	self.demo_cat_script_ = nil
	self.demo_script_delay_sec_ = 0.0
	self.demo_game_over_shown_ = false
	self.death_shock_step_ = 0
	return self
end

-- Scene interface and accessors.
function PlayScene:name() return self.demo_ and "demo-play" or "play" end
function PlayScene:is_finished() return self.finished_ end
function PlayScene:reset_timers() self.world_:reset_timers() end
function PlayScene:advance_timers(dt_sec) self.world_:advance_timers(dt_sec) end
function PlayScene:is_demo() return self.demo_ end
function PlayScene:demo_cat_unused_decisions()
	return self.demo_cat_script_ and self.demo_cat_script_:unused_decision_count() or 0
end
function PlayScene:high_score()
	if self.phase_ == "bonus_round" then
		return self.bonus_scene_:high_score()
	end
	return self.world_:hud().high_score
end
function PlayScene:set_high_score_cutoff(score) self.high_score_cutoff_ = score end
function PlayScene:name_entry_due() return self.world_:hud().score_1up >= self.high_score_cutoff_ end
function PlayScene:final_hud() return self.world_:hud() end
function PlayScene:in_bonus_round() return self.phase_ == "bonus_round" end
function PlayScene:is_game_over_phase() return self.phase_ == "game_over" end
function PlayScene:is_awaiting_bonus_secret_start()
	return self.phase_ == "bonus_round" and self.bonus_scene_:is_awaiting_secret_start()
end
function PlayScene:world() return self.world_ end
function PlayScene:test_world() return self.world_ end
function PlayScene:test_bonus_scene() return self.bonus_scene_ end
function PlayScene:bonus_scene() return self.bonus_scene_ end
function PlayScene:hurry_stage() return self.hurry_stage_ end

function PlayScene:set_start_round(round_number)
	self.start_round_ = clamp(round_number, 1, 99)
end

function PlayScene:start_new_game(high_score, start_round)
	start_round = start_round or 1
	local w = self.world_
	w:set_demo_cat_script(nil)
	self.demo_ = false
	self.death_shock_step_ = kDeathShockStep
	self:set_start_round(start_round)
	self.phase_sec_ = 0.0
	self.play_elapsed_sec_ = 0.0
	self.scene_clock_sec_ = 0.0
	self.pan_scroll_px_ = 256.0
	self.show_question_mark_ = false
	self.is_respawn_ = false
	self.round_from_clear_ = false
	self.round_from_bonus_ = false
	self.respawn_actors_spawned_ = false
	self.respawn_door_flash_pending_ = false
	self.respawn_mappy_stage_ = 0
	self.death_sfx_played_ = false
	self.death_life_taken_ = false
	self.death_wave_wait_steps_ = 0
	self.death_tasks_steps_ = 0
	self.clear_cats_hidden_ = false
	self.clear_fanfare_played_ = false
	self.finished_ = false
	self.live_move_x_ = 0
	self.door_pulse_pending_ = false

	if is_bonus_round(self.start_round_) then
		self:setup_round_layout(self.start_round_, 0, high_score, 2)
		self.story_entry_ = false
		self.phase_ = "bonus_round"
		self.bonus_scene_:start_bonus(self.start_round_, 0, high_score, 2, 0)
		return
	end

	self:setup_round_layout(self.start_round_, 0, high_score, 2)
	self.phase_ = "first_round_entry"
	self.entry_stage_ = "black"
	w:set_trampoline_task(false)
	self.story_entry_ = true
	self.story_clock_sec_ = 0.0
	w:items():set_visible(false)
	power_doors(w, function(door) door:set_closed_color_idx(0) end)
end

function PlayScene:reset()
	if self.demo_ then
		self:restart_demo()
		return
	end
	self:start_new_game(20000, self.start_round_)
end

-- The attract demo, played with these scripts (C++ copies them; here they are kept as given).
function PlayScene:start_demo(script, cat_script)
	self.demo_script_ = script
	self.demo_cat_script_ = cat_script
	self:restart_demo()
	self.world_:set_demo_cat_script(self.demo_cat_script_)
end

function PlayScene:restart_demo()
	local w = self.world_
	w:reset_timers()
	self:start_new_game(20000, 1)
	self.demo_cat_script_:reset()
	w:set_demo_cat_script(self.demo_cat_script_)
	self.demo_ = true
	self.death_shock_step_ = kDemoDeathShockStep
	self.demo_player_:start(self.demo_script_)
	self.demo_script_delay_sec_ = 0.0
	self.demo_game_over_shown_ = false
	self.story_entry_ = false
	self.phase_ = "demo_entry"
	self.phase_sec_ = 0.0

	w:set_catch_grace(false)
	w:set_entry_doorway_open(false)
	w:camera():lock_at(232.0)
	w:items():set_visible(true)
	power_doors(w, function(door) door:set_closed_color_idx(3) end)
	local hud = hud_lib.hud_state()
	hud.score_enabled = false
	hud.round_number = 1
	w:set_hud(hud)
end

-- Returns the remaining time.
function PlayScene:step_demo_entry(remaining)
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
	if before + kTimeEpsilon >= kDemoHouseStep * kSimStepSec then
		w:step(step_dt, input(0, false))
	end
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt

	local function reached(b)
		local at = b * kSimStepSec
		return before + kTimeEpsilon < at and self.phase_sec_ + kTimeEpsilon >= at
	end
	if reached(kDemoHouseStep) then
		power_doors(w, function(door) door:enable_flashing(true) end)
		w:door_timer():set_running(true)
	end
	if reached(kDemoFlashStep) then
		self.demo_game_over_shown_ = true
	end
	if reached(kDemoCatsStep) then
		self:spawn_round_cats()
	end
	if reached(kDemoMappyStep) then
		w:mappy():spawn(411.0, 240.0, false, 0)
		w:mappy():set_pose_override(0)
	end
	if reached(kDemoMappyStandStep) then
		w:mappy():set_pose_override(1)
	end
	if self.phase_sec_ + kTimeEpsilon >= kDemoPlayStep * kSimStepSec then
		self:enter_active_play()
		self.demo_script_delay_sec_ = kDemoScriptDelaySec
	end
	return remaining
end

function PlayScene:setup_round_layout(round_number, score_1up, high_score, reserve_lives, bonus_lives_given)
	local w = self.world_
	w:load(mansion_layout.make_round_layout(round_number))
	self.difficulty_ = round_difficulty.make_round_difficulty(round_number)
	w:apply_difficulty(self.difficulty_)
	self.hurry_stage_ = 0
	self.hurry_timer_sec_ = self.difficulty_.hurry_first_sec
	self.hurry_banner_wx_ = 0.0
	self.hurry_banner_uy_ = 120.0
	self.hurry_banner_sec_ = 0.0

	w:set_frozen(true)
	w:set_catch_grace(true)
	w:camera():lock_unclamped(256.0)
	w:set_entry_doorway_open(true)
	w:items():set_visible(true)
	power_doors(w, function(door) door:set_closed_color_idx(3) end)

	local hud = w:hud()
	hud.score_1up = score_1up
	hud.high_score = max(high_score, score_1up)
	hud.round_number = round_number
	hud.reserve_lives = reserve_lives
	hud.bonus_lives_given = bonus_lives_given or 0
	hud.show_lives = true
	hud.show_1up_label = true
	hud.score_enabled = true
end

function PlayScene:spawn_round_cats()
	local w = self.world_
	w:spawn_live_cat("goro", "patrol", 385.0, 80.0, -1, 1)
	local n = clamp(self.difficulty_.initial_meowky_count, 1, 7)
	for i = 0, n - 1 do
		local sp = self.difficulty_.meowky_spawns[i + 1]
		local role = (i == 0) and "chaser" or "roamer"
		local idx = w:spawn_live_cat("meowky", role, sp.wx, sp.uy, sp.initial_hdir)
		w:cats()[idx + 1]:set_ai_slot(i)
	end
end

function PlayScene:queue_sfx_after(steps, name)
	self.delayed_sfx_[#self.delayed_sfx_ + 1] = { sec_left = steps * kSimStepSec, name = name }
end

function PlayScene:release_delayed_sfx(dt_sec)
	local list = self.delayed_sfx_
	local i = 1
	while i <= #list do
		list[i].sec_left = list[i].sec_left - dt_sec
		if list[i].sec_left <= kTimeEpsilon then
			self.world_:queue_sfx(list[i].name)
			table.remove(list, i)
		else
			i = i + 1
		end
	end
end

function PlayScene:stop_all_bgm()
	local list = self.delayed_sfx_
	local i = 1
	while i <= #list do
		if list[i].name:sub(1, 5) == "loop:" then
			table.remove(list, i)
		else
			i = i + 1
		end
	end
	self:queue_sfx_after(1, "stop:bgm_main")
	self:queue_sfx_after(1, "stop:bgm_main_hurry")
	local w = self.world_
	w:queue_sfx("stop:bgm_bonus_intro")
	w:queue_sfx("stop:bgm_bonus_play")
	w:queue_sfx("stop:bgm_bonus_end")
end

function PlayScene:bonus_round_next()
	local round = self.test_clear_round_ > 0 and self.test_clear_round_ or self.world_:hud().round_number
	return is_bonus_round(round + 1)
end

function PlayScene:begin_round_clear()
	self:stop_all_bgm()
	local w = self.world_
	w:door_timer():set_running(false)
	w:set_frozen(true)
	self.phase_ = "round_clear"
	self.phase_sec_ = 0.0
	self.clear_cats_hidden_ = false
	self.clear_fanfare_played_ = false
	self.clear_parked_ = w:microwave_busy()
end

function PlayScene:test_force_clear(round_number)
	if self.phase_ ~= "active_play" then
		return
	end
	self.test_clear_round_ = round_number
	self:begin_round_clear()
	for _, door in ipairs(self.world_:doors()) do
		door:refresh_flash_color()
	end
end

function PlayScene:test_set_hurry_steps(steps, frame_count)
	if self.phase_ ~= "active_play" or (self.hurry_stage_ ~= 0 and self.hurry_stage_ ~= 2) or steps < 1 then
		return
	end
	self.hurry_timer_sec_ = steps * kSimStepSec
	if frame_count >= 0 then
		self.blink_base_sec_ = (frame_count - 1) * kSimStepSec - self.play_elapsed_sec_
	end
end

function PlayScene:set_player_controls(raw_input, door_pressed_edge)
	self.live_move_x_ = raw_input.move_x
	if door_pressed_edge then
		self.door_pulse_pending_ = true
	end
	if self.phase_ == "bonus_round" then
		self.bonus_scene_:set_player_controls(raw_input)
	end
end

function PlayScene:note_buttons(door, start1)
	if self.phase_ == "bonus_round" then
		self.bonus_scene_:note_buttons(door, start1)
	end
end

function PlayScene:enter_active_play()
	local w = self.world_
	self.round_from_clear_ = false
	self.blink_base_sec_ = kPlayBlinkBaseSec
	local tune_after_steps = self.story_entry_ and 3 or 2
	self.round_from_bonus_ = false
	self.story_entry_ = false
	w:set_trampoline_task(true)
	self.phase_ = "active_play"
	self.phase_sec_ = 0.0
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

function PlayScene:caught_step()
	return floor(self.phase_sec_ / kSimStepSec + 1e-6)
end

function PlayScene:update_caught_pose()
	local w = self.world_
	local m = w:mappy()
	local d = floor(self.phase_sec_ / kSimStepSec + 1e-6) - self.death_shock_step_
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

-- FirstRoundEntry; returns the remaining time.
function PlayScene:step_first_round_entry(remaining)
	local w = self.world_
	local es = self.entry_stage_
	if es == "black" then
		local step_dt = min(remaining, max(0.0, kBlackIntroSec - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kBlackIntroSec then
			self.entry_stage_ = "wait_outside"
			w:set_trampoline_task(false)
			self.phase_sec_ = 0.0
		end
	elseif es == "wait_outside" then
		local step_dt = min(remaining, max(0.0, kWaitOutsideSec - self.phase_sec_))
		if self.story_entry_ and self.phase_sec_ <= kTimeEpsilon then
			power_doors(w, function(door) door:enable_flashing(true) end)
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
			self.entry_stage_ = "walk_and_bounce"
			self.phase_sec_ = 0.0
		end
	elseif es == "walk_and_bounce" then
		local step_dt = remaining
		if self.phase_sec_ + kTimeEpsilon < kWalkLeftInputSec then
			step_dt = min(step_dt, kWalkLeftInputSec - self.phase_sec_)
		end
		local walk_in = input((self.phase_sec_ + kTimeEpsilon < kWalkLeftInputSec) and -1 or 0, false)
		w:step(step_dt, walk_in)
		w:camera():lock_unclamped(256.0)
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ >= 40.0 * kSimStepSec and w:mappy():is_on_floor() then
			w:mappy():set_position(411.0, 240.0)
			w:mappy():set_moving_visual(false)
			w:set_frozen(true)
			self.pan_scroll_px_ = 258.0
			self.entry_stage_ = "pan_camera"
			self.phase_sec_ = 0.0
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
			self.entry_stage_ = "question_delay"
			self.phase_sec_ = 0.0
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
			power_doors(w, function(door) door:enable_flashing(true) end)
			w:door_timer():set_running(true)
			self.entry_stage_ = "door_flash_delay"
			self.phase_sec_ = 0.0
		end
	elseif es == "door_flash_delay" then
		local step_dt = min(remaining, max(0.0, kDoorFlashDelaySec - self.phase_sec_))
		w:step(step_dt, input(0, false))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kDoorFlashDelaySec then
			w:reset_trampolines()
			self.entry_stage_ = "trampoline_reset_delay"
			self.phase_sec_ = 0.0
		end
	elseif es == "trampoline_reset_delay" then
		local step_dt = min(remaining, max(0.0, kTrampolineResetDelaySec - self.phase_sec_))
		w:step(step_dt, input(0, false))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kTrampolineResetDelaySec then
			self.show_question_mark_ = false
			self.entry_stage_ = "pre_play_pause"
			self.phase_sec_ = 0.0
		end
	elseif es == "pre_play_pause" then
		local step_dt = min(remaining, max(0.0, kPrePlayPauseSec - self.phase_sec_))
		if self.phase_sec_ <= 0.0 then
			w:mappy():set_position(410.0, 240.0)
			w:mappy():set_facing_right(false)
			self:spawn_round_cats()
		end
		w:step(step_dt, input(0, false))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kPrePlayPauseSec then
			self:enter_active_play()
		end
	end
	return remaining
end

function PlayScene:step_respawn_ready(remaining)
	local w = self.world_
	local target_sec
	if self.is_respawn_ then
		target_sec = kReadyTotalSec
	else
		local extra = 0.0
		if self.round_from_clear_ then
			extra = (kClearCardStep - 1) * kSimStepSec
		elseif self.round_from_bonus_ then
			extra = -kSimStepSec
		end
		target_sec = kRoundOnlySec + extra
	end
	local step_dt = min(remaining, max(0.0, target_sec - self.phase_sec_))
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	if self.round_from_clear_ or self.round_from_bonus_ then
		self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt
	end
	if self.phase_sec_ + kTimeEpsilon >= target_sec then
		if not self.is_respawn_ and (self.round_from_clear_ or self.round_from_bonus_) then
			local h = w:hud()
			self:setup_round_layout(h.round_number, h.score_1up, h.high_score, h.reserve_lives, h.bonus_lives_given)
			w:hud().show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
		end
		if self.is_respawn_ or self.round_from_clear_ or self.round_from_bonus_ then
			w:reset_for_respawn()
			w:set_frozen(true)
			w:camera():lock_at(232.0)
			power_doors(w, function(door)
				door:enable_flashing(false)
				door:set_closed_color_idx(0)
			end)
			self.respawn_door_flash_pending_ = true
			self.respawn_door_beat_color_ = self.is_respawn_
			w:set_items_shown(false)
			self.phase_ = "respawn_pre_play"
			self.phase_sec_ = 0.0
			self.respawn_actors_spawned_ = false
		else
			local h = w:hud()
			self:setup_round_layout(h.round_number, h.score_1up, h.high_score, h.reserve_lives, h.bonus_lives_given)
			self.phase_ = "first_round_entry"
			self.entry_stage_ = "wait_outside"
			w:set_trampoline_task(false)
			self.story_entry_ = false
			self.phase_sec_ = 0.0
			self.pan_scroll_px_ = 256.0
			self.show_question_mark_ = false
		end
	end
	return remaining
end

function PlayScene:step_respawn_pre_play(remaining)
	local w = self.world_
	local step_dt = min(remaining, max(0.0, kRespawnPrePlayTotalSec - self.phase_sec_))
	if not self.respawn_actors_spawned_ and self.phase_sec_ + kTimeEpsilon < kRespawnSpawnSec then
		step_dt = min(step_dt, kRespawnSpawnSec - self.phase_sec_)
	end
	if self.phase_sec_ + kTimeEpsilon < kRespawnItemsSec then
		step_dt = min(step_dt, kRespawnItemsSec - self.phase_sec_)
	end
	w:step(step_dt, input(0, false))
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	if self.round_from_clear_ or self.round_from_bonus_ then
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
		if self.respawn_door_beat_color_ then
			self.respawn_door_flash_pending_ = false
			power_doors(w, function(door) door:enable_flashing(true) end)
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

function PlayScene:step_active_play(remaining)
	local w = self.world_
	if self.hurry_stage_ == 1 then
		self.door_pulse_pending_ = false
		w:hud().show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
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
		local next_blink_stop = (floor((self.play_elapsed_sec_ + self.blink_base_sec_) / kBlink1UpIntervalSec + 1e-6) + 1.0)
			* kBlink1UpIntervalSec - self.blink_base_sec_
		local step_dt = min(remaining, until_done, max(kSimStepSec * 0.1, next_blink_stop - self.play_elapsed_sec_))
		self.play_elapsed_sec_ = self.play_elapsed_sec_ + step_dt
		self.hurry_banner_sec_ = self.hurry_banner_sec_ + step_dt
		self.hurry_banner_wx_ = self.hurry_banner_wx_ - kHurryBannerSpeedPxPerSec * step_dt
		remaining = remaining - step_dt
		return remaining
	end

	if not self.demo_ then
		w:hud().show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
	end
	local next_blink = (floor((self.play_elapsed_sec_ + self.blink_base_sec_) / kBlink1UpIntervalSec + 1e-6) + 1.0)
		* kBlink1UpIntervalSec - self.blink_base_sec_
	local step_dt = min(remaining, max(kSimStepSec * 0.1, next_blink - self.play_elapsed_sec_))
	if (self.hurry_stage_ == 0 or self.hurry_stage_ == 2) and self.hurry_timer_sec_ > kTimeEpsilon then
		step_dt = min(step_dt, self.hurry_timer_sec_)
	end
	if self.respawn_door_flash_pending_ and self.play_elapsed_sec_ + kTimeEpsilon < kRespawnDoorFlashSec then
		step_dt = min(step_dt, kRespawnDoorFlashSec - self.play_elapsed_sec_)
	end
	local controls = input(self.live_move_x_, self.door_pulse_pending_)
	self.door_pulse_pending_ = false
	local demo_waiting = self.demo_ and self.demo_script_delay_sec_ > kTimeEpsilon
	if self.demo_ then
		if demo_waiting then
			step_dt = min(step_dt, self.demo_script_delay_sec_)
			controls = input(0, false)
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
		power_doors(w, function(door) door:enable_flashing(true) end)
		w:door_timer():set_running(true)
	end

	local hud = w:hud()
	if w:is_catch_settled() then
		w:door_timer():set_running(false)
	end
	if self.demo_ and w:is_catch_settled() then
		self.phase_ = "caught_and_death"
		self.phase_sec_ = 0.0
	elseif w:is_catch_settled() then
		self:stop_all_bgm()
		hud.show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
		self.phase_ = "caught_and_death"
		self.phase_sec_ = 0.0
		self.death_sfx_played_ = false
		self.death_life_taken_ = false
		self.death_wave_wait_steps_ = 0
		self.death_tasks_steps_ = 0
	elseif w:items():all_collected() then
		self:begin_round_clear()
	elseif self.hurry_stage_ == 0 or self.hurry_stage_ == 2 then
		self.hurry_timer_sec_ = self.hurry_timer_sec_ - step_dt
		if self.hurry_timer_sec_ <= kTimeEpsilon then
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
	end
	return remaining
end

function PlayScene:step_caught_and_death(remaining)
	local w = self.world_
	if self.demo_ then
		local step_dt = min(remaining, max(0.0, kDemoDeathTotalSec - self.phase_sec_))
		self.phase_sec_ = self.phase_sec_ + step_dt
		remaining = remaining - step_dt
		if self.phase_sec_ + kTimeEpsilon >= kDemoDeathTotalSec then
			self.finished_ = true
			w:door_timer():set_running(false)
			return remaining
		end
		if self:caught_step() < kDemoClearStep then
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
			w:hud().show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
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
		step_dt = min(step_dt, max(0.0, kDeathGameOverSec - self.phase_sec_))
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
	if last_life and self.phase_sec_ + kTimeEpsilon >= kDeathGameOverSec then
		self.phase_ = "game_over"
		self.phase_sec_ = 0.0
		self:queue_sfx_after(2, "bgm_game_over")
	elseif self.phase_sec_ + kTimeEpsilon >= kDeathTotalSec then
		if self.death_life_taken_ then
			self.is_respawn_ = true
			self.phase_ = "respawn_ready"
			self.phase_sec_ = 0.0
		else
			self.phase_ = "game_over"
			self.phase_sec_ = 0.0
			self:queue_sfx_after(2, "bgm_game_over")
		end
	end
	return remaining
end

function PlayScene:step_round_clear(remaining)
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
		local hud = w:hud()
		if self.test_clear_round_ > 0 then
			hud.round_number = self.test_clear_round_
			self.test_clear_round_ = 0
		end
		hud.round_number = hud.round_number + 1
		if is_bonus_round(hud.round_number) then
			self.phase_ = "bonus_round"
			self.phase_sec_ = 0.0
			self.bonus_scene_:start_bonus(hud.round_number, hud.score_1up, hud.high_score, hud.reserve_lives,
				hud.bonus_lives_given)
		else
			self.is_respawn_ = false
			self.round_from_clear_ = true
			self.phase_ = "respawn_ready"
			self.phase_sec_ = 0.0
		end
	end
	return remaining
end

function PlayScene:step_bonus_round(remaining)
	local bs = self.bonus_scene_
	bs:set_player_controls(input(self.live_move_x_, false))
	remaining = bs:advance(remaining)
	if bs:is_finished() then
		local hud = self.world_:hud()
		hud.score_1up = bs:score_1up()
		hud.high_score = bs:high_score()
		hud.reserve_lives = bs:reserve_lives()
		hud.bonus_lives_given = bs:bonus_lives_given()
		hud.round_number = bs:round_number() + 1
		self.is_respawn_ = false
		self.round_from_clear_ = false
		self.round_from_bonus_ = true
		self.play_elapsed_sec_ = bs:elapsed_sec() + 14.0 * kSimStepSec
		self.blink_base_sec_ = 0.0
		self.phase_ = "respawn_ready"
		self.phase_sec_ = 0.0
	end
	return remaining
end

function PlayScene:step_game_over(remaining)
	local total_sec = self:name_entry_due() and kGameOverEntrySec or kGameOverCreditEndSec
	local step_dt = min(remaining, kSimStepSec, max(0.0, total_sec - self.phase_sec_))
	local g = floor(self.phase_sec_ / kSimStepSec + 1e-6)
	if g >= kGameOverCatsStep and g < kGameOverClearStep then
		self.world_:step_game_over(step_dt)
	end
	self.phase_sec_ = self.phase_sec_ + step_dt
	remaining = remaining - step_dt
	if self.phase_sec_ + kTimeEpsilon >= total_sec then
		self.finished_ = true
	end
	return remaining
end

function PlayScene:advance(dt_sec)
	if self.finished_ or dt_sec <= 0.0 then
		return max(0.0, dt_sec)
	end
	local w = self.world_
	self.scene_clock_sec_ = self.scene_clock_sec_ + dt_sec
	self:release_delayed_sfx(dt_sec)
	if self.phase_ == "first_round_entry" and self.story_entry_ then
		self.story_clock_sec_ = self.story_clock_sec_ + dt_sec
	end
	if self.demo_ then
		w:advance_timers(dt_sec)
	end
	local remaining = dt_sec
	while remaining > kTimeEpsilon and not self.finished_ do
		local p = self.phase_
		if p == "demo_entry" then
			remaining = self:step_demo_entry(remaining)
		elseif p == "first_round_entry" then
			remaining = self:step_first_round_entry(remaining)
		elseif p == "respawn_ready" then
			remaining = self:step_respawn_ready(remaining)
		elseif p == "respawn_pre_play" then
			remaining = self:step_respawn_pre_play(remaining)
		elseif p == "active_play" then
			remaining = self:step_active_play(remaining)
		elseif p == "caught_and_death" then
			remaining = self:step_caught_and_death(remaining)
		elseif p == "round_clear" then
			remaining = self:step_round_clear(remaining)
		elseif p == "bonus_round" then
			remaining = self:step_bonus_round(remaining)
		elseif p == "game_over" then
			remaining = self:step_game_over(remaining)
		end
	end

	local p = self.phase_
	if p == "first_round_entry" and self.story_entry_ and self.entry_stage_ ~= "black" then
		local t = self.story_clock_sec_ - kStoryBlinkLagSec
		w:hud().show_1up_label = t < 0.0 or band(floor(t / kBlink1UpIntervalSec + 1e-6), 1) ~= 0
	elseif (p == "active_play" or p == "round_clear"
			or ((p == "respawn_ready" or p == "respawn_pre_play") and (self.round_from_clear_ or self.round_from_bonus_)))
		and not self.demo_ then
		w:hud().show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
	end
	return self.finished_ and max(0.0, remaining) or 0.0
end

function PlayScene:drain_sfx(out)
	self.world_:drain_sfx(out)
	self.bonus_scene_:drain_sfx(out)
end

function PlayScene:drain_rumble(out)
	if self.demo_ then
		local discarded = {}
		self.world_:drain_rumble(discarded)
		self.bonus_scene_:drain_rumble(discarded)
		return
	end
	self.world_:drain_rumble(out)
	self.bonus_scene_:drain_rumble(out)
end

function PlayScene:phase_name()
	if self.phase_ == "bonus_round" then
		return self.bonus_scene_:phase_name()
	end
	return self.phase_
end

local function steps_of(sec)
	return floor(sec / kSimStepSec + 1e-6)
end

function PlayScene:collect_draw_commands(out)
	dc.clear(out)
	local w = self.world_
	local p = self.phase_
	if p == "bonus_round" then
		self.bonus_scene_:collect_draw_commands(out)
		return
	end

	if p == "demo_entry" then
		local k = steps_of(self.phase_sec_)
		if k == 0 then
			local logo = dc.image_cmd()
			logo.image = "ui/mappy_logo"
			logo.rel_x = 25.0 / kRefW
			logo.rel_y = 80.0 / kRefH
			out.sprites[#out.sprites + 1] = logo
			local mappy = dc.image_cmd()
			mappy.image = "sprites/mappy"
			mappy.frame_index = 3
			mappy.frame_w = 16
			mappy.rel_x = 104.0 / kRefW
			mappy.rel_y = 208.0 / kRefH
			out.sprites[#out.sprites + 1] = mappy
			hud_lib.emit_hud(out, hud_lib.hud_state())
			return
		end
		if k < kDemoHouseStep then
			hud_lib.emit_hud(out, hud_lib.hud_state())
			return
		end
	end

	if p == "first_round_entry" and self.entry_stage_ == "black" then
		hud_lib.emit_hud(out, w:hud())
		return
	end

	if p == "round_clear" and self:bonus_round_next() then
		local k = steps_of(self.phase_sec_)
		if k >= kClearBonusBlankStep then
			local hud = hud_lib.copy_hud_state(w:hud())
			hud.show_1up_label = one_up_blink_on(self.play_elapsed_sec_ + self.blink_base_sec_)
			hud_lib.emit_hud(out, hud)
			return
		end
	end

	if p == "respawn_ready" then
		hud_lib.emit_hud(out, w:hud())
		local round_text = "ROUND " .. tostring(w:hud().round_number)
		if self.is_respawn_ then
			if self.phase_sec_ + kTimeEpsilon >= kReadyBlankSec then
				hud_lib.put_stage_text(out.fg_texts, 7, 13, c.kGreen, "PLAYER 1  READY!")
			end
			if self.phase_sec_ + kTimeEpsilon >= kReadyOnlySec then
				hud_lib.put_stage_text(out.fg_texts, 11, 17, c.kCream, round_text)
			end
		else
			local k = steps_of(self.phase_sec_)
			if not self.round_from_clear_ or k >= kClearCardStep then
				hud_lib.put_stage_text(out.fg_texts, 11, 17, c.kCream, round_text)
			end
		end
		return
	end

	if p == "respawn_pre_play" and self.phase_sec_ + kTimeEpsilon < kRespawnHouseSec then
		hud_lib.emit_hud(out, w:hud())
		return
	end

	if p == "game_over" then
		local g = steps_of(self.phase_sec_)
		hud_lib.emit_hud(out, w:hud())
		if g <= 0 then
			w:mappy():emit_draw(out, w:camera())
			return
		end
		if g >= kGameOverClearStep then
			return
		end
		local shift = (g >= kGameOverViewStep) and 0.0 or -kGameOverViewShiftPx
		out.fg_texts[#out.fg_texts + 1] = dc.text_cmd("PLAYER 1", (kGameOverTextX + shift) / kRefW, 16.0 / kGridRows, c.kGreen)
		out.fg_texts[#out.fg_texts + 1] = dc.text_cmd("GAME OVER", (kGameOverTextX + shift) / kRefW, 18.0 / kGridRows, c.kGreen)
		if g < kGameOverViewStep then
			return
		end
		local view = w:camera():copy()
		view:lock_unclamped(view:scroll_px() - kGameOverViewShiftPx)
		w:emit_cats(out, view)
		return
	end

	if self.demo_ and p == "caught_and_death" and self:caught_step() >= kDemoClearStep then
		local last = dc.frame_draw_list()
		w:emit_draw(last, true)
		out.sprites = last.sprites
		hud_lib.emit_hud(out, w:hud())
		return
	end

	w:emit_draw(out, true)
	if self.demo_ and self.demo_game_over_shown_ then
		local spinning = p == "caught_and_death" and steps_of(self.phase_sec_) >= self.death_shock_step_
		if not spinning then
			local go = dc.image_cmd()
			go.image = "ui/game_over"
			go.rel_x = kDemoGameOverX / kRefW
			go.rel_y = kDemoGameOverY / kRefH
			out.sprites[#out.sprites + 1] = go
		end
	end
	if p == "active_play" and self.hurry_stage_ == 1 and self.hurry_banner_sec_ > kTimeEpsilon then
		local sx = w:camera():world_to_screen_x(self.hurry_banner_wx_)
		if sx + 32.0 > 0.0 and sx < kRefW then
			local hurry = dc.image_cmd()
			hurry.image = "ui/hurry"
			hurry.frame_index = floor((self.hurry_banner_sec_ + 3.0 * kHurryBannerAnimStepSec - kSimStepSec)
				/ kHurryBannerAnimStepSec + 1e-6) % 3
			hurry.frame_w = 32
			hurry.rel_x = sx / kRefW
			hurry.rel_y = w:camera().to_rel_y(self.hurry_banner_uy_)
			out.sprites[#out.sprites + 1] = hurry
		end
	end
	if self.show_question_mark_ then
		hud_lib.put_grid_text(out.fg_texts, 25, 30, c.kCream, "?")
		local last = out.fg_texts[#out.fg_texts]
		last.rel_x = last.rel_x - (w:camera():scroll_px() - 232.0) / kRefW
	end
end

function PlayScene:current_hud()
	local hud = hud_lib.copy_hud_state(self.world_:hud())
	if self.phase_ == "bonus_round" then
		local bs = self.bonus_scene_
		hud.score_1up = bs:score_1up()
		hud.high_score = bs:high_score()
		hud.reserve_lives = bs:reserve_lives()
		hud.bonus_lives_given = bs:bonus_lives_given()
		hud.round_number = bs:round_number()
	end
	return hud
end

return PlayScene
