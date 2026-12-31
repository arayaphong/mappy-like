-- the cast introduction.
-- The camera scrolls from the title to "STARRING", the MAPPY logo slides down like a curtain
-- revealing the cast, wraps to the top, holds, then slides to the how-to house position.

local constants = require "mappy.core.constants"
local dc = require "mappy.core.draw_commands"
local hud_lib = require "mappy.core.hud"

local kSimStepSec, kTimeEpsilon = constants.kSimStepSec, constants.kTimeEpsilon
local kRefW, kRefH = constants.kRefW, constants.kRefH
local kGridCols, kGridRows = constants.kGridCols, constants.kGridRows
local kStageTextOffsetCells = constants.kStageTextOffsetCells
local c = constants.colors
local max = math.max

-- Phase (enum class Phase, in its order).
local P = {
	ScrollToStarring = 0, HoldStarring = 1, SlideToMicroPolice = 2, HoldMicroPolice = 3,
	SlideToGoro = 4, HoldGoro = 5, SlideToBoss = 6, HoldBoss = 7, SlideToMeowky = 8,
	HoldMeowky = 9, SlideToNaughty = 10, HoldNaughty = 11, SlideOffBottom = 12,
	HoldOffBottom = 13, SlideFromTop = 14, HoldFullCast = 15, ClearTextFrame = 16,
	SlideToHowtoPos = 17, HoldFinal = 18,
}

-- 2 picture pixels per step, as fractions of the picture per second.
local kScrollSpeedRelX = (2.0 / kRefW) / kSimStepSec
local kLogoSpeedRelY = (2.0 / kRefH) / kSimStepSec

local kScrollStartRelX = 2.0 / kRefW
local kScrollEndRelX = 254.0 / kRefW

local kLogoRelX = 25.0 / kRefW
local kLogoStartRelY = 64.0 / kRefH
local kLogoRevealMappyRelY = 82.0 / kRefH
local kLogoMicroPoliceRelY = 120.0 / kRefH
local kLogoGoroRelY = 138.0 / kRefH
local kLogoBossRelY = 184.0 / kRefH
local kLogoMeowkyRelY = 202.0 / kRefH
local kLogoNaughtyRelY = 250.0 / kRefH
local kLogoOffBottomRelY = 282.0 / kRefH
local kLogoWrapTopRelY = -36.0 / kRefH
local kLogoCastHeaderRelY = 32.0 / kRefH
local kLogoHowtoRelY = 80.0 / kRefH

-- Moves val up towards target at speed. Returns done, the new val and the leftover dt.
local function advance_toward(val, target, speed, dt)
	local dist = target - val
	if dist <= kTimeEpsilon then
		return true, target, dt
	end
	local step = speed * dt
	if step + 1e-12 >= dist then
		local used = dist / speed
		return true, target, max(0.0, dt - used)
	end
	return false, val + step, 0.0
end

-- Returns done, the new hold_rem and the leftover dt.
local function advance_hold(hold_rem, dt)
	if dt + kTimeEpsilon >= hold_rem then
		return true, 0.0, max(0.0, dt - hold_rem)
	end
	return false, hold_rem - dt, 0.0
end

local StarringScene = {}
StarringScene.__index = StarringScene

function StarringScene.new()
	local self = setmetatable({ last_score_ = 0 }, StarringScene)
	self:reset()
	return self
end

function StarringScene:name() return "starring" end
function StarringScene:set_last_score(score) self.last_score_ = score end
function StarringScene:is_finished() return self.finished_ end

function StarringScene:reset()
	self.phase_ = P.ScrollToStarring
	self.scroll_rel_x_ = kScrollStartRelX
	self.logo_rel_y_ = kLogoStartRelY
	self.hold_rem_sec_ = 0.0
	self.revealed_ = 0
	self.show_starring_text_ = true
	self.show_cast_sprites_ = true
	self.finished_ = false
end

-- For the ending: the cast without the way there from the title.
function StarringScene:begin_cast()
	self:reset()
	self.scroll_rel_x_ = kScrollEndRelX
	self.phase_, self.hold_rem_sec_ = P.HoldStarring, 60 * kSimStepSec
end

function StarringScene:is_cast_over() return self.phase_ >= P.ClearTextFrame end

-- The title, the makers and the year, at rest.
function StarringScene:show_makers()
	self:reset()
	self.scroll_rel_x_ = 0.0
end

-- A logo slide to target; on arrival: revealed (if given), next phase and its hold.
local SLIDES = {
	[P.SlideToGoro] = { kLogoGoroRelY, 3, P.HoldGoro, 60 },
	[P.SlideToBoss] = { kLogoBossRelY, 4, P.HoldBoss, 60 },
	[P.SlideToMeowky] = { kLogoMeowkyRelY, 5, P.HoldMeowky, 60 },
	[P.SlideToNaughty] = { kLogoNaughtyRelY, 6, P.HoldNaughty, 60 },
	[P.SlideOffBottom] = { kLogoOffBottomRelY, nil, P.HoldOffBottom, 61 },
	[P.SlideFromTop] = { kLogoCastHeaderRelY, nil, P.HoldFullCast, 210 },
	[P.SlideToHowtoPos] = { kLogoHowtoRelY, nil, P.HoldFinal, 32 },
}

-- A plain hold and the phase after it.
local HOLDS = {
	[P.HoldStarring] = P.SlideToMicroPolice,
	[P.HoldMicroPolice] = P.SlideToGoro,
	[P.HoldGoro] = P.SlideToBoss,
	[P.HoldBoss] = P.SlideToMeowky,
	[P.HoldMeowky] = P.SlideToNaughty,
	[P.HoldNaughty] = P.SlideOffBottom,
}

function StarringScene:advance(dt_sec)
	if dt_sec <= 0.0 or self.finished_ then
		return max(0.0, dt_sec)
	end
	local dt = dt_sec
	while dt > kTimeEpsilon and not self.finished_ do
		local phase = self.phase_
		local done
		if phase == P.ScrollToStarring then
			done, self.scroll_rel_x_, dt = advance_toward(self.scroll_rel_x_, kScrollEndRelX, kScrollSpeedRelX, dt)
			if done then
				self.phase_ = P.HoldStarring
				self.hold_rem_sec_ = 60 * kSimStepSec
			end
		elseif HOLDS[phase] then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.phase_ = HOLDS[phase]
			end
		elseif phase == P.SlideToMicroPolice then
			done, self.logo_rel_y_, dt = advance_toward(self.logo_rel_y_, kLogoMicroPoliceRelY, kLogoSpeedRelY, dt)
			if self.logo_rel_y_ + 1e-9 >= kLogoRevealMappyRelY and self.revealed_ < 1 then
				self.revealed_ = 1
			end
			if done then
				self.revealed_ = 2
				self.phase_ = P.HoldMicroPolice
				self.hold_rem_sec_ = 60 * kSimStepSec
			end
		elseif SLIDES[phase] then
			local s = SLIDES[phase]
			done, self.logo_rel_y_, dt = advance_toward(self.logo_rel_y_, s[1], kLogoSpeedRelY, dt)
			if done then
				if s[2] then
					self.revealed_ = s[2]
				end
				self.phase_ = s[3]
				self.hold_rem_sec_ = s[4] * kSimStepSec
			end
		elseif phase == P.HoldOffBottom then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.logo_rel_y_ = kLogoWrapTopRelY
				self.phase_ = P.SlideFromTop
			end
		elseif phase == P.HoldFullCast then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.show_starring_text_ = false
				self.phase_ = P.ClearTextFrame
				self.hold_rem_sec_ = 1 * kSimStepSec
			end
		elseif phase == P.ClearTextFrame then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.show_cast_sprites_ = false
				self.phase_ = P.SlideToHowtoPos
			end
		elseif phase == P.HoldFinal then
			done, self.hold_rem_sec_, dt = advance_hold(self.hold_rem_sec_, dt)
			if done then
				self.finished_ = true
				return dt
			end
		end
	end
	return 0.0
end

local function put_scrolled_text(dst, base_rel_x, row, scroll_rel_x, color, text)
	dst[#dst + 1] = dc.text_cmd(text, base_rel_x - scroll_rel_x, row / kGridRows, color)
end

local function put_cast_text(out, ux_px, row, color, text)
	out.bg_texts[#out.bg_texts + 1] = dc.text_cmd(text, ux_px / kRefW, row / kGridRows, color)
end

local function put_cast_sprite(out, image, frame_idx, ux_px, uy_px)
	local cmd = dc.image_cmd()
	cmd.image = image
	cmd.frame_index = frame_idx
	cmd.frame_w = 16
	cmd.rel_x = ux_px / kRefW
	cmd.rel_y = uy_px / kRefH
	-- The cast portraits hold the high point of the sideways jump.
	cmd.motion_sec, cmd.motion_held = 10 * kSimStepSec, true
	if image == "sprites/mappy" then
		cmd.mappy_act = 4
	elseif image == "sprites/goro" then
		cmd.goro_act, cmd.goro_right = 4, false
	elseif image == "sprites/meowky" then
		cmd.meowky_act, cmd.meowky_right = 3, false
	end
	out.sprites[#out.sprites + 1] = cmd
end

function StarringScene:collect_draw_commands(out)
	local hud = hud_lib.hud_state()
	hud.score_1up = self.last_score_
	hud_lib.emit_hud(out, hud)

	local scroll = self.scroll_rel_x_
	-- During the camera scroll the title text and the NAMCO mark slide out to the left.
	if self.phase_ == P.ScrollToStarring then
		put_scrolled_text(out.bg_texts, (7.0 + kStageTextOffsetCells) / kGridCols, 5, scroll, c.kIceWhite, "NAMCO PRESENTS.")
		put_scrolled_text(out.bg_texts, (8.0 + kStageTextOffsetCells) / kGridCols, 24, scroll, c.kIceWhite, "\194\169 1983 NAMCO")
		put_scrolled_text(out.bg_texts, (5.0 + kStageTextOffsetCells) / kGridCols, 26, scroll, c.kIceWhite, "ALL RIGHTS RESERVED")
		local namco = dc.image_cmd()
		namco.image = "ui/namco_logo"
		namco.rel_x = (11.0 + kStageTextOffsetCells) / kGridCols - scroll
		namco.rel_y = 30.0 / kGridRows
		out.bg_images[#out.bg_images + 1] = namco
	end

	-- "STARRING" is foreground text, so the logo slides behind it.
	if self.show_starring_text_ then
		put_scrolled_text(out.fg_texts, 335.0 / kRefW, 3, scroll, c.kGreen, "STARRING")
	end

	-- Cast names (background text, behind the logo).
	local revealed = self.revealed_
	if self.show_starring_text_ then
		if revealed >= 1 then
			put_cast_text(out, 89, 14, c.kIceWhite, "MAPPY")
		end
		if revealed >= 2 then
			put_cast_text(out, 49, 16, c.kCream, "AS")
			put_cast_text(out, 73, 16, c.kBlue, "MICRO POLICE")
		end
		if revealed >= 3 then
			put_cast_text(out, 97, 22, c.kYellow, "GORO")
		end
		if revealed >= 4 then
			put_cast_text(out, 33, 24, c.kCream, "AS")
			put_cast_text(out, 57, 24, c.kRed, "BOSS THE BIG BIT")
		end
		if revealed >= 5 then
			put_cast_text(out, 89, 30, c.kOrange, "MEOWKY")
		end
		if revealed >= 6 then
			put_cast_text(out, 49, 32, c.kCream, "AS")
			put_cast_text(out, 73, 32, c.kPink, "NAUGHTY FOLKS")
		end
	end

	-- Cast sprites, before the logo so the curtain covers them.
	if self.show_cast_sprites_ then
		if revealed >= 1 then
			put_cast_sprite(out, "sprites/mappy", 7, 104, 92)
		end
		if revealed >= 3 then
			put_cast_sprite(out, "sprites/goro", 7, 105, 154)
		end
		if revealed >= 5 then
			put_cast_sprite(out, "sprites/meowky", 7, 103, 218)
		end
	end

	local logo = dc.image_cmd()
	logo.image = "ui/mappy_logo"
	logo.curtain = self.show_cast_sprites_
	logo.rel_x = kLogoRelX
	logo.rel_y = self.logo_rel_y_
	out.sprites[#out.sprites + 1] = logo
end

function StarringScene:drain_sfx(out) end

return StarringScene
