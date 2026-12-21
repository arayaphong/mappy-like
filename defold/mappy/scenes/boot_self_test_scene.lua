-- Port of reimpl/src/scenes/boot_self_test_scene.hpp / boot_self_test_scene.cpp: the pretend
-- self test and settings summary on the character grid, then the score header.

local constants = require "mappy.core.constants"
local hud = require "mappy.core.hud"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kCream = constants.colors.kCream
local max = math.max

-- Duration of each screen (55 steps in all).
local kPhaseHoldSec = {
	22 * kSimStepSec, -- 0: check line 1 + line 2 label
	4 * kSimStepSec, -- 1: line 2 OK
	2 * kSimStepSec, -- 2: I/O label
	4 * kSimStepSec, -- 3: I/O OK
	1 * kSimStepSec, -- 4: configuration labels
	2 * kSimStepSec, -- 5: configuration values
	7 * kSimStepSec, -- 6: SCROLL 00
	13 * kSimStepSec, -- 7: score header + CREDIT
}

local BootSelfTestScene = {}
BootSelfTestScene.__index = BootSelfTestScene

function BootSelfTestScene.new()
	local self = setmetatable({}, BootSelfTestScene)
	self:reset()
	return self
end

function BootSelfTestScene:name() return "boot-self-test" end

function BootSelfTestScene:reset()
	self.phase_ = 0
	self.phase_elapsed_sec_ = 0.0
	self.finished_ = false
end

function BootSelfTestScene:advance(dt_sec)
	if dt_sec <= 0.0 or self.finished_ then
		return max(0.0, dt_sec)
	end
	self.phase_elapsed_sec_ = self.phase_elapsed_sec_ + dt_sec
	while self.phase_ < #kPhaseHoldSec and self.phase_elapsed_sec_ + kTimeEpsilon >= kPhaseHoldSec[self.phase_ + 1] do
		self.phase_elapsed_sec_ = self.phase_elapsed_sec_ - kPhaseHoldSec[self.phase_ + 1]
		self.phase_ = self.phase_ + 1
	end
	if self.phase_ >= #kPhaseHoldSec then
		self.finished_ = true
		self.phase_ = #kPhaseHoldSec - 1 -- hold the score header if no scene follows
		return max(0.0, self.phase_elapsed_sec_)
	end
	return 0.0
end

function BootSelfTestScene:is_finished() return self.finished_ end

local function put_stage(out, col, row, color, text)
	hud.put_stage_text(out.bg_texts, col, row, color, text)
end

local function put_scroll_header(out, text)
	hud.put_grid_text(out.bg_texts, 2, 0, kCream, text)
end

local function put_checks(out, line2, line3)
	put_stage(out, 2, 2, kCream, "RAM OK")
	put_stage(out, 2, 4, kCream, line2)
	if line3 then
		put_stage(out, 2, 6, kCream, line3)
	end
end

function BootSelfTestScene:collect_draw_commands(out)
	local phase = self.phase_
	if phase == 0 then
		put_checks(out, "ROM")
	elseif phase == 1 then
		put_checks(out, "ROM OK")
	elseif phase == 2 then
		put_checks(out, "ROM OK", "I/O")
	elseif phase == 3 then
		put_checks(out, "ROM OK", "I/O OK")
	elseif phase == 4 then
		put_scroll_header(out, "SCROLL")
		put_checks(out, "ROM OK", "I/O OK")
		put_stage(out, 2, 15, kCream, "RANK")
		put_stage(out, 2, 17, kCream, "MAPPY")
		put_stage(out, 2, 19, kCream, "SOUND  00")
		put_stage(out, 2, 21, kCream, "ATS")
		put_stage(out, 2, 23, kCream, "RND")
	elseif phase == 5 then
		put_scroll_header(out, "SCROLL 00")
		put_checks(out, "ROM OK", "I/O OK")
		put_stage(out, 2, 8, kCream, "UPRIGHT")
		put_stage(out, 2, 11, kCream, "FREE PLAY")
		put_stage(out, 2, 15, kCream, "RANK    A")
		put_stage(out, 2, 17, kCream, "MAPPY   3")
		put_stage(out, 2, 19, kCream, "SOUND  00")
		put_stage(out, 2, 21, kCream, "ATS    ON")
		put_stage(out, 2, 23, kCream, "RND   OFF")
		for i = 0, hud.bonus_life_line_count() - 1 do
			put_stage(out, 2, 26 + 2 * i, kCream, hud.bonus_life_line(i))
		end
	elseif phase == 6 then
		put_scroll_header(out, "SCROLL 00")
	else -- 7: hold the score header afterwards if last scene
		hud.emit_hud(out)
	end
end

function BootSelfTestScene:drain_sfx(out) end

return BootSelfTestScene
