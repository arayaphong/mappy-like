-- after a game over with a
-- TOP 5 score the board scrolls in with Goro on its roof, the player picks three initials (lever
-- through A-Z and '.', button to set each), then the board scrolls away as Goro walks off.

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"
local control_events = require "mappy.core.control_events"
local numeric = require "mappy.support.numeric"
local top5_lib = require "mappy.scenes.top5_scene"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local clamp = numeric.clamp
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local band = bit.band

local kBoardStep = 1
local kTuneStartStep = 3
local kBoardStartDx = 236.0
local kScrollInPxPerStep = 2.0
local kScrollInStartStep = 3
local kEntryStartStep = 228
local kEntryTimeoutStep = 2019
local kLetterRepeatIntervalSteps = 16
local kPromptBlinkPeriodSteps = 8
local kRowBlinkPeriodSteps = 8

local kGoroLeaveStep = 405
local kScrollOutStartStep = 406
local kBoardGoneStep = 674
local kCreditEndStep = 676

local kGoroHomeX = 340.0
local kGoroRoofY = 32.0
local kGoroTurnLeftX = 272.0
local kGoroTurnRightX = 408.0
local kGoroHopX = 235.0
local kGoroHopSteps = 21
local kGoroHopArc = { -- 0-based by step: kGoroHopArc[n + 1]
	{ 0, 0 }, { 1, 0 }, { 1, -1 }, { 1, -2 }, { 2, -3 }, { 2, -4 }, { 3, -5 },
	{ 4, -6 }, { 5, -6 }, { 6, -7 }, { 7, -7 }, { 8, -7 }, { 9, -7 }, { 10, -7 },
	{ 11, -6 }, { 12, -6 }, { 13, -5 }, { 14, -4 }, { 14, -3 }, { 15, -2 }, { 15, -1 },
}
local kGoroHopDropX = 15.0
local kGoroFallPxPerStep = 2.5
local kGoroGoneY = 232.0
local kGoroStandFrame = 8
local kGoroHopFrame = 7

local kPrompt = "ENTER YOUR INITIALS!"
local kLetters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ."

local function next_letter(ch, dir)
	local n = #kLetters
	local pos = kLetters:find(ch, 1, true)
	local idx = pos and (pos - 1) or (n - 1)
	local j = ((idx + dir) % n + n) % n -- non-negative here, as the C++ expression gives
	return kLetters:sub(j + 1, j + 1)
end

local NameEntryScene = {}
NameEntryScene.__index = NameEntryScene

function NameEntryScene.new()
	local self = setmetatable({
		entries_ = top5_lib.default_top5_entries(),
		rank_ = 0,
		hud_ = hud_lib.hud_state(),
	}, NameEntryScene)
	-- C++ value-initialises the table to zero scores with empty names.
	for i = 1, 5 do
		self.entries_[i] = top5_lib.entry(0, 1, "")
	end
	self:reset()
	return self
end

function NameEntryScene:name() return "name-entry" end
function NameEntryScene:is_finished() return self.finished_ end
function NameEntryScene:entries() return self.entries_ end
function NameEntryScene:rank() return self.rank_ end
function NameEntryScene:entry_done() return self.entry_done_step_ >= 0 end

function NameEntryScene:begin(entries, rank, hud)
	self.entries_ = top5_lib.copy_entries(entries)
	self.rank_ = clamp(rank, 0, 4)
	self.hud_ = hud_lib.copy_hud_state(hud)
	self.hud_.show_lives = false
	self.hud_.show_credit_line = false
	self:reset()
end

function NameEntryScene:reset()
	self.step_ = 0
	self.carry_sec_ = 0.0
	self.finished_ = false
	self.cursor_ = 0
	self.entry_done_step_ = -1
	self.entry_end_step_ = -1
	self.pending_sfx_ = {}
	self.letter_repeat_cooldown_ = 0
	self.row_blink_steps_ = 0
	self.prompt_alt_ = false
	self.row_alt_ = true
	self.row_blink_started_ = false
	self.input_ = control_events.player_input()
	self.button_pressed_ = false
	self.goro_mode_ = "stand"
	self.goro_x_ = kGoroHomeX
	self.goro_y_ = kGoroRoofY
	self.goro_dir_ = -1
	self.goro_walk_steps_ = 0
	self.goro_stand_step_ = 0
	self.goro_pose_ = kGoroStandFrame
	self.goro_flip_ = false
	self.goro_mode_steps_ = 0
end

function NameEntryScene:drain_sfx(out)
	event_queue.drain(self.pending_sfx_, out)
end

function NameEntryScene:set_controls(input, button_pressed)
	local p = control_events.player_input()
	p.move_x = input.move_x
	p.action_door = input.action_door
	self.input_ = p
	self.button_pressed_ = self.button_pressed_ or button_pressed
end

function NameEntryScene:advance(dt_sec)
	if dt_sec <= 0.0 or self.finished_ then
		return max(0.0, dt_sec)
	end
	self.carry_sec_ = self.carry_sec_ + dt_sec
	while self.carry_sec_ + kTimeEpsilon >= kSimStepSec and not self.finished_ do
		self.carry_sec_ = self.carry_sec_ - kSimStepSec
		self:step_once()
	end
	if self.finished_ then
		local rem = max(0.0, self.carry_sec_)
		self.carry_sec_ = 0.0
		return rem
	end
	return 0.0
end

function NameEntryScene:current_letter()
	local name = self.entries_[self.rank_ + 1].name
	if self.cursor_ < #name then
		return name:sub(self.cursor_ + 1, self.cursor_ + 1)
	end
	return "."
end

local function push(list, v)
	list[#list + 1] = v
end

function NameEntryScene:step_once()
	self.step_ = self.step_ + 1
	local step = self.step_
	if self.letter_repeat_cooldown_ > 0 then
		self.letter_repeat_cooldown_ = self.letter_repeat_cooldown_ - 1
	end
	if step == kTuneStartStep then
		push(self.pending_sfx_, "bgm_name_entry")
	end
	if self.entry_end_step_ >= 0 and step == self.entry_end_step_ + 1 then
		push(self.pending_sfx_, "stop:bgm_name_entry")
	end
	if self.entry_end_step_ >= 0 and step == self.entry_end_step_ + 2 then
		push(self.pending_sfx_, "bgm_name_entry_end")
	end
	local pressed = self.button_pressed_
	self.button_pressed_ = false

	if self.entry_done_step_ < 0 and step >= kEntryStartStep then
		local k = step - kEntryStartStep
		if floor(k / kPromptBlinkPeriodSteps) % 2 == 1 then
			self.prompt_alt_ = not self.prompt_alt_
		end
		local entry = self.entries_[self.rank_ + 1]
		if step >= kEntryTimeoutStep then
			self.entry_done_step_ = step
			self.entry_end_step_ = step
		elseif k > 0 and pressed then
			self.cursor_ = self.cursor_ + 1
			if self.cursor_ >= 3 then
				self.entry_done_step_ = step
				self.entry_end_step_ = step
			end
		elseif k > 0 and self.input_.move_x ~= 0 and self.letter_repeat_cooldown_ == 0 then
			local letter = next_letter(self:current_letter(), self.input_.move_x)
			local name = entry.name
			entry.name = name:sub(1, self.cursor_) .. letter .. name:sub(self.cursor_ + 2)
			self.letter_repeat_cooldown_ = kLetterRepeatIntervalSteps
		elseif self.input_.move_x == 0 then
			self.letter_repeat_cooldown_ = 0
		end
		if self.entry_done_step_ >= 0 and self.goro_mode_ == "walk" then
			self.goro_mode_ = "settle"
		end
	elseif self.entry_done_step_ >= 0 then
		local goro_stands_now = self.goro_mode_ == "settle" and abs(self.goro_x_ + self.goro_dir_ - kGoroHomeX) < 0.5
		self.row_blink_steps_ = self.row_blink_steps_ + 1
		if floor(self.row_blink_steps_ / kRowBlinkPeriodSteps) % 2 == 0 and not goro_stands_now then
			self.row_alt_ = not self.row_alt_
			self.row_blink_started_ = true
		end
		if goro_stands_now then
			self.entry_done_step_ = self.entry_done_step_ + 1
		end
		local k = step - self.entry_done_step_
		if k == kGoroLeaveStep then
			self.goro_mode_ = "leave"
			self.goro_dir_ = -1
		end
		if step - self.entry_end_step_ >= kCreditEndStep then
			self.finished_ = true
		end
	end

	if step == kEntryStartStep + 1 then
		self.goro_mode_ = "walk"
		self.goro_dir_ = -1
	end
	self:step_goro()
end

function NameEntryScene:step_goro()
	local function walk(turn)
		if turn and (self.goro_x_ <= kGoroTurnLeftX or self.goro_x_ >= kGoroTurnRightX) then
			self.goro_dir_ = -self.goro_dir_
		end
		self.goro_x_ = self.goro_x_ + self.goro_dir_
		self.goro_walk_steps_ = self.goro_walk_steps_ + 1
		if self.goro_walk_steps_ % 2 == 0 then
			self.goro_pose_ = floor(self.goro_walk_steps_ / 2) % 4
			self.goro_flip_ = self.goro_dir_ > 0
		end
	end

	local mode = self.goro_mode_
	if mode == "walk" then
		walk(true)
	elseif mode == "settle" then
		if abs(self.goro_x_ - kGoroHomeX) < 0.5 then
			self.goro_mode_ = "stand"
			self.goro_stand_step_ = self.step_
			self.goro_pose_ = kGoroStandFrame
			self.goro_flip_ = false
		else
			walk(true)
		end
	elseif mode == "leave" then
		walk(false)
		if self.goro_x_ <= kGoroHopX then
			self.goro_mode_ = "hop"
			self.goro_mode_steps_ = 0
			self.goro_pose_ = kGoroHopFrame
		end
	elseif mode == "hop" or mode == "fall" then
		if mode == "hop" then
			self.goro_mode_steps_ = self.goro_mode_steps_ + 1
			if self.goro_mode_steps_ < kGoroHopSteps then
				local p = kGoroHopArc[self.goro_mode_steps_ + 1]
				self.goro_x_ = kGoroHopX - p[1]
				self.goro_y_ = kGoroRoofY + p[2]
				return
			end
			-- The hop ends where the fall starts: from the roof's height, falling at once.
			self.goro_x_ = kGoroHopX - kGoroHopDropX
			self.goro_y_ = kGoroRoofY
			self.goro_mode_ = "fall"
			self.goro_mode_steps_ = 0
		end
		if self.goro_y_ > kGoroGoneY then
			self.goro_mode_ = "gone"
			return
		end
		self.goro_mode_steps_ = self.goro_mode_steps_ + 1
		self.goro_y_ = self.goro_y_ + kGoroFallPxPerStep
		local n = self.goro_mode_steps_
		self.goro_pose_ = (n == 1 or band(floor((n - 1) / 4), 1) ~= 0) and 4 or 5
	end
end

function NameEntryScene:board_dx()
	if self.entry_done_step_ >= 0 then
		local k = self.step_ - self.entry_done_step_
		if k >= kScrollOutStartStep then
			return min(kBoardStartDx, k - kScrollOutStartStep + 1)
		end
		return 0.0
	end
	if self.step_ < kScrollInStartStep then
		return kBoardStartDx
	end
	return max(0.0, kBoardStartDx - kScrollInPxPerStep * (self.step_ - kScrollInStartStep + 1))
end

function NameEntryScene:goro_motion()
	local mode = self.goro_mode_
	if mode == "stand" then
		return 1, (self.step_ - self.goro_stand_step_) * kSimStepSec, false
	elseif mode == "hop" then
		return 4, self.goro_mode_steps_ * kSimStepSec, false
	elseif mode == "fall" then
		return 3, (self.goro_mode_steps_ - 1) * kSimStepSec, false
	end
	-- Direction changes one tick before the old strip updates its flip.
	return 2, self.goro_walk_steps_ * kSimStepSec, self.goro_dir_ > 0
end

function NameEntryScene:collect_draw_commands(out)
	dc.clear(out)
	local board_gone = self.entry_done_step_ >= 0 and self.step_ - self.entry_done_step_ >= kBoardGoneStep
	hud_lib.emit_hud(out, self.hud_)
	if self.step_ < kBoardStep or board_gone then
		return
	end
	local dx = self:board_dx()
	local entering = self.entry_done_step_ < 0 and self.step_ >= kEntryStartStep
	local row_blinks = self.row_blink_started_
	local new_row = row_blinks and (self.row_alt_ and c.kBlue or c.kGreen) or c.kYellow
	local row_colors = {}
	for i = 0, 4 do
		row_colors[i + 1] = (i == self.rank_) and new_row or c.kIceWhite
	end
	top5_lib.emit_top5_board(out, self.entries_, dx, row_colors, self.rank_)

	local name = self.entries_[self.rank_ + 1].name
	for i = 0, min(3, #name) - 1 do
		local col = (not row_blinks and self.step_ >= kEntryStartStep and i == self.cursor_) and c.kCyan or new_row
		push(out.bg_texts, dc.text_cmd(name:sub(i + 1, i + 1), (3.0 + (20.0 + i) * 8.0 + dx) / kRefW,
			((17 + 3 * self.rank_) * 8.0) / kRefH, col))
	end
	if entering then
		push(out.bg_texts, dc.text_cmd(kPrompt, (3.0 + 3.0 * 8.0 + dx) / kRefW, (10.0 * 8.0) / kRefH,
			self.prompt_alt_ and c.kBlue or c.kGreen))
	end
	if self.goro_mode_ ~= "gone" then
		local sx = floor(self.goro_x_ + 1e-6) - kBoardStartDx + dx
		if sx > -16.0 and sx < kRefW then
			local cmd = dc.image_cmd()
			cmd.image = "sprites/goro"
			cmd.frame_index = self.goro_pose_
			cmd.frame_w = 16
			cmd.rel_x = sx / kRefW
			cmd.rel_y = (floor(self.goro_y_ + 1e-6) + 16.0) / kRefH
			cmd.flip_h = self.goro_flip_
			cmd.goro_act, cmd.motion_sec, cmd.goro_right = self:goro_motion()
			cmd.motion_held = false
			push(out.sprites, cmd)
		end
	end
end

return NameEntryScene
