-- "NAMCO PRESENTS.", then the
-- MAPPY logo, then the copyright lines and the NAMCO mark.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kGridCols, kGridRows = constants.kGridCols, constants.kGridRows
local kIceWhite = constants.colors.kIceWhite
local max = math.max

local kPhaseHoldSec = {
	32 * kSimStepSec, -- 0: NAMCO PRESENTS.
	60 * kSimStepSec, -- 1: + MAPPY logo
	123 * kSimStepSec, -- 2: + copyright + red NAMCO mark
	90 * kSimStepSec, -- 3: sign drops out below the screen
}

local TitleScene = {}
TitleScene.__index = TitleScene

function TitleScene.new()
	local self = setmetatable({ last_score_ = 0 }, TitleScene)
	self:reset()
	return self
end

function TitleScene:name() return "title" end
function TitleScene:set_last_score(score) self.last_score_ = score end

function TitleScene:reset()
	self.phase_ = 0
	self.phase_elapsed_sec_ = 0.0
	self.finished_ = false
end

function TitleScene:advance(dt_sec)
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
		self.phase_ = #kPhaseHoldSec - 1
		return max(0.0, self.phase_elapsed_sec_)
	end
	return 0.0
end

function TitleScene:is_finished() return self.finished_ end

-- Screen-space centre of the model. Ease to rest, then accelerate off screen.
local function centre_y(phase, elapsed)
	local t = math.min(1, math.max(0, elapsed / kPhaseHoldSec[phase + 1]))
	if phase == 1 then return 91 - 112 * (1 - t*t*(3 - 2*t)) end
	if phase == 3 then return 91 + 221 * t*t*(2 - t) end
	return 91
end

function TitleScene:collect_draw_commands(out)
	local hud = hud_lib.hud_state()
	hud.score_1up = self.last_score_
	hud_lib.emit_hud(out, hud)

	hud_lib.put_stage_text(out.bg_texts, 7, 5, kIceWhite, "NAMCO PRESENTS.")

	if self.phase_ >= 1 and not self.finished_ then
		local logo = dc.image_cmd()
		logo.image = "title/sign"
		logo.rel_x = 109 / constants.kRefW
		logo.rel_y = centre_y(self.phase_, self.phase_elapsed_sec_) / constants.kRefH
		if self.phase_ ~= 2 then
			logo.previous_y = centre_y(self.phase_, self.phase_elapsed_sec_ - kSimStepSec)
		end
		out.sprites[#out.sprites + 1] = logo
	end

	if self.phase_ >= 2 then
		hud_lib.put_stage_text(out.bg_texts, 8, 24, kIceWhite, "\194\169 1983 NAMCO")
		hud_lib.put_stage_text(out.bg_texts, 5, 26, kIceWhite, "ALL RIGHTS RESERVED")
		local namco = dc.image_cmd()
		namco.image = "ui/namco_logo"
		namco.rel_x = (11.0 + constants.kStageTextOffsetCells) / kGridCols
		namco.rel_y = 30.0 / kGridRows
		out.sprites[#out.sprites + 1] = namco
	end
end

function TitleScene:drain_sfx(out) end

return TitleScene
