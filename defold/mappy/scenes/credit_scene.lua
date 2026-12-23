-- Port of reimpl/src/scenes/credit_scene.hpp / credit_scene.cpp: the "PUSH START BUTTON" screen
-- and the player-start countdown.

local event_queue = require "mappy.core.event_queue"
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local floor, max = math.floor, math.max

local kIntroClearSec = 3.0 * kSimStepSec
local kScrollStartPx = 232.0
local kScrollSpeedPxPerSec = 4.0 / kSimStepSec
local kStartCountdownSec = 3.0 * kSimStepSec
-- Left alone this long, the screen gives up waiting (defold/divergences.yaml, D002).
local kIdleLimitSec = 10.0

local CreditScene = {}
CreditScene.__index = CreditScene

function CreditScene.new()
	local self = setmetatable({ high_score_ = 20000, idle_sec_ = 0.0 }, CreditScene)
	self:reset()
	return self
end

function CreditScene:name() return "credit" end
function CreditScene:is_finished() return self.finished_ end
function CreditScene:set_high_score(high_score) self.high_score_ = high_score end

function CreditScene:reset()
	self.phase_ = "wait_start"
	self.phase_sec_ = 0.0
	self.idle_sec_ = 0.0
	self.scroll_offset_px_ = 0.0
	self.score_1up_ = 0
	self.round_number_ = 0
	self.show_credit_in_intro_ = true
	self.finished_ = false
	self.pending_sfx_ = {}
end

function CreditScene:enter_from_attract(score_1up)
	self.phase_ = "intro_clear"
	self.phase_sec_ = 0.0
	self.scroll_offset_px_ = kScrollStartPx
	self.score_1up_ = max(0, score_1up or 0)
	self.round_number_ = 0
	self.show_credit_in_intro_ = true
	self.finished_ = false
	self.pending_sfx_ = {}
end

function CreditScene:enter_from_game_end(high_score, score_1up, round_number)
	self.phase_ = "intro_clear"
	self.phase_sec_ = 0.0
	self.scroll_offset_px_ = kScrollStartPx
	self.high_score_ = high_score
	self.score_1up_ = max(0, score_1up)
	self.round_number_ = max(0, round_number)
	self.show_credit_in_intro_ = false
	self.finished_ = false
	self.pending_sfx_ = {}
end

-- The player did something: the wait starts over.
function CreditScene:note_activity() self.idle_sec_ = 0.0 end

function CreditScene:has_waited_too_long()
	return self.phase_ == "wait_start" and self.idle_sec_ + kTimeEpsilon >= kIdleLimitSec
end

function CreditScene:try_begin_start_1p()
	if self.phase_ ~= "wait_start" then
		return false
	end
	self.phase_ = "start_countdown"
	self.phase_sec_ = 0.0
	return true
end

function CreditScene:advance(dt_sec)
	if dt_sec <= 0.0 or self.finished_ then
		return max(0.0, dt_sec)
	end
	local dt = dt_sec
	while dt > kTimeEpsilon and not self.finished_ do
		local p = self.phase_
		if p == "intro_clear" then
			self.phase_sec_ = self.phase_sec_ + dt
			if self.phase_sec_ + kTimeEpsilon >= kIntroClearSec then
				dt = max(0.0, self.phase_sec_ - kIntroClearSec)
				self.phase_sec_ = 0.0
				self.scroll_offset_px_ = kScrollStartPx
				self.phase_ = "scroll_in"
			else
				dt = 0.0
			end
		elseif p == "scroll_in" then
			local move_px = kScrollSpeedPxPerSec * dt
			if move_px + 1e-12 >= self.scroll_offset_px_ then
				local used_sec = self.scroll_offset_px_ / kScrollSpeedPxPerSec
				self.scroll_offset_px_ = 0.0
				dt = max(0.0, dt - used_sec)
				self.phase_ = "wait_start"
				self.idle_sec_ = 0.0
			else
				self.scroll_offset_px_ = self.scroll_offset_px_ - move_px
				dt = 0.0
			end
		elseif p == "wait_start" then
			self.idle_sec_ = self.idle_sec_ + dt
			dt = 0.0
		elseif p == "start_countdown" then
			self.phase_sec_ = self.phase_sec_ + dt
			if self.phase_sec_ + kTimeEpsilon >= kStartCountdownSec then
				local rem = max(0.0, self.phase_sec_ - kStartCountdownSec)
				self.finished_ = true
				return rem
			end
			dt = 0.0
		end
	end
	return 0.0
end

local function image(list, name, frame_index, frame_w, x, y, src_h)
	local cmd = dc.image_cmd()
	cmd.image = name
	cmd.frame_index = frame_index or 0
	if frame_w then
		cmd.frame_w = frame_w
	end
	if src_h then
		cmd.src_h = src_h
	end
	cmd.rel_x = x / kRefW
	cmd.rel_y = y / kRefH
	list[#list + 1] = cmd
end

function CreditScene:collect_draw_commands(out)
	dc.clear(out)
	if self.phase_ == "intro_clear" then
		local hud = hud_lib.hud_state()
		hud.score_1up = self.score_1up_
		hud.high_score = self.high_score_
		hud.show_credit_line = self.show_credit_in_intro_
		hud.round_number = self.round_number_
		hud_lib.emit_hud(out, hud)
		return
	end

	local hud = hud_lib.hud_state()
	hud.score_1up = self.score_1up_
	hud.high_score = self.high_score_
	if self.phase_ == "start_countdown" then
		hud.score_1up = 0
		local s = floor(self.phase_sec_ / kSimStepSec + 1e-6)
		if s == 0 then
			hud.round_number = self.round_number_
		elseif s == 1 then
			hud.show_lives = true
			hud.reserve_lives = 2
			hud.round_number = self.round_number_
		else
			hud.show_lives = true
			hud.reserve_lives = 2
			hud.round_number = 1
		end
	else
		hud.round_number = self.round_number_
	end
	hud_lib.emit_hud(out, hud)

	local dx = self.scroll_offset_px_
	image(out.fg_images, "house/credit_roof", 0, nil, 3.0 + dx, 24.0)
	image(out.bg_images, "house/walls", 0, 8, 3.0 + dx, 64.0, 192)
	image(out.bg_images, "house/walls", 1, 8, 211.0 + dx, 64.0, 192)
	for i = 0, 24 do
		image(out.bg_images, "house/beam", 1, 8, 11.0 + i * 8.0 + dx, 64.0)
	end
	image(out.bg_images, "house/foundation_caps", 0, 8, -5.0 + dx, 256.0)
	image(out.bg_images, "house/foundation", 0, 216, 3.0 + dx, 256.0)
	image(out.bg_images, "house/foundation_caps", 1, 8, 219.0 + dx, 256.0)

	local function put_credit_text(col, row, color, text)
		out.bg_texts[#out.bg_texts + 1] = dc.text_cmd(text, (3.0 + col * 8.0 + dx) / kRefW, (row * 8.0) / kRefH, color)
	end
	put_credit_text(5, 11, c.kGreen, "PUSH START BUTTON")
	put_credit_text(7, 14, c.kYellow, "1 PLAYER ONLY")
	for i = 0, hud_lib.bonus_life_line_count() - 1 do
		put_credit_text(1, 18 + 2 * i, c.kCream, hud_lib.bonus_life_line(i))
	end
	put_credit_text(7, 26, c.kCream, "\194\169 1983 NAMCO")
	put_credit_text(4, 28, c.kCream, "ALL RIGHTS RESERVED")
	image(out.bg_images, "ui/namco_logo", 0, nil, 83.0 + dx, 240.0)
end

function CreditScene:drain_sfx(out)
	event_queue.drain(self.pending_sfx_, out)
end

return CreditScene
