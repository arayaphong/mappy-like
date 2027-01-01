-- Draw the bonus HUD, instructions and earnings card. Previewing the next
-- round changes only the copy sent to the HUD, never the current course.
local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local Skills = require "mappy.world.skills"
local hud_lib = require "mappy.core.hud"
local rules = require "mappy.scenes.bonus.rules"
local idiv = require("mappy.support.numeric").idiv

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local c = constants.colors
local floor, min = math.floor, math.min
local put_stage_text = hud_lib.put_stage_text
local M = {}

local kBlink1UpSteps = 16
local kBonusTitleColors = { [0] = c.kGreen, c.kBlue, c.kYellow, c.kRed, c.kBlue, c.kRed, c.kGreen, c.kIceWhite }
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
local kTallyNextRoundStep = 577
local kTallyClearStep = 578

local kRedRate = " " .. rules.kRedBalloonPoints .. " ×"
local kGoroRate = " " .. rules.kGoroBalloonPoints .. " ×"
local kGoroThousands = tostring(idiv(rules.kGoroBalloonPoints, 1000))
local kPerfectThousands = tostring(idiv(rules.kPerfectPoints, 1000))

function M.tally_step(self)
	return floor(self.phase_sec_ / kSimStepSec + 1e-6)
end

function M.label_1up_visible(self)
	local steps = floor(self.scene_sec_ / kSimStepSec + 1e-6)
	-- The first tally picture keeps the previous step's actors and 1UP.
	if self.phase_ == "bonus_tally" and self:tally_step() == 0 then
		steps = steps - 1
	end
	return (steps - 2) % (2 * kBlink1UpSteps) < kBlink1UpSteps
end

function M.emit_hud(self, out)
	local hud = hud_lib.copy_hud_state(self.hud_)
	hud.show_1up_label = self:label_1up_visible()
	if self.phase_ == "bonus_tally" and self:tally_step() >= kTallyNextRoundStep and not self.single_round_ then
		hud.round_number = min(self.course_round_ + 1, 99)
	end
	hud_lib.emit_hud(out, hud)
end

local function sprite(out, image, frame_index, frame_w, x, y, motion_sec)
	local cmd = dc.image_cmd(out)
	cmd.image = image
	cmd.motion_sec = motion_sec
	cmd.frame_index = frame_index
	cmd.frame_w = frame_w
	cmd.rel_x = x / kRefW
	cmd.rel_y = y / kRefH
	out.sprites[#out.sprites + 1] = cmd
end

function M.emit_intro(out, t)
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
end

local function digit(v)
	return string.char(48 + v)
end

function M.emit_tally(self, out)
	local t = self:tally_step()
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
	if t >= rules.kTallyTitleStep then
		put_stage_text(f, 10, 6, c.kPink, "EARNINGS")
	end
	if t >= kTallyRedIconStep then
		sprite(out, "sprites/balloon_red", 0, 16, 43.0, 82.0, self.phase_sec_)
		put_stage_text(f, 7, 11, c.kIceWhite, kRedRate)
	end
	if t >= kTallyRedCountStep then
		if red >= 10 then
			put_stage_text(f, 14, 11, c.kYellow, "1")
		end
		put_stage_text(f, 15, 11, c.kYellow, digit(red % 10))
		put_stage_text(f, 17, 11, c.kIceWhite, "=")
	end
	if t >= kTallyRedPointsStep then
		local hundreds = idiv(red * rules.kRedBalloonPoints, 100)
		if hundreds >= 10 then
			put_stage_text(f, 19, 11, c.kRed, digit(idiv(hundreds, 10)))
		end
		put_stage_text(f, 20, 11, c.kRed, digit(hundreds % 10) .. "00")
	end
	if t >= kTallyGoroIconStep then
		sprite(out, "sprites/balloon_goro", 0, 32, 31.0, 112.0, self.phase_sec_)
	end
	if t >= kTallyGoroLineStep then
		put_stage_text(f, 7, 16, c.kIceWhite, kGoroRate)
	end
	if t >= kTallyGoroCountStep then
		put_stage_text(f, 15, 16, c.kYellow, digit(goro_count))
		put_stage_text(f, 17, 16, c.kIceWhite, "=")
	end
	if t >= kTallyGoroPointsStep then
		if self.goro_popped_ then
			put_stage_text(f, 19, 16, c.kBlue, kGoroThousands)
		end
		put_stage_text(f, 20, 16, c.kBlue, "000")
	end
	if t >= kTallyPerfectLineStep then
		put_stage_text(f, 4, 21, c.kIceWhite, "PERFECT GAME")
		put_stage_text(f, 17, 21, c.kIceWhite, "=")
	end
	if t >= kTallyPerfectPointsStep then
		if self.is_perfect_ then
			put_stage_text(f, 19, 21, c.kYellow, kPerfectThousands)
		end
		put_stage_text(f, 20, 21, c.kYellow, "000")
	end
	if t >= rules.kTallyAwardStep and self.is_perfect_ and self.perfect_gives_ then
		local skill = self.perfect_gives_
		put_stage_text(f, 4, 24, c.kYellow, Skills.kNames[skill])
		put_stage_text(f, 17, 24, c.kIceWhite, "=")
		sprite(out, "ui/skills", hud_lib.skill_cell(skill), 16, 166.0, 184.0)
		out.sprites[#out.sprites].src_h = 16
		local hint = Skills.kHints[skill]
		hud_lib.put_grid_text(f, (constants.kGridCols - #hint) / 2, 25.25, c.kCyan, hint)
	end
	if t >= kTallyTotalLineStep then
		put_stage_text(f, 11, 27, c.kOrange, "TOTAL")
		put_stage_text(f, 17, 27, c.kIceWhite, "=")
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

return M
