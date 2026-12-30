-- the wave a power door fires and its
-- sweep score sign.

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"

local kRefW, kSimStepSec = constants.kRefW, constants.kSimStepSec
local trunc, idiv, imod, lround = numeric.trunc, numeric.idiv, numeric.imod, numeric.lround
local floor, abs, min = math.floor, math.abs, math.min

local kWaveScorePoints = { [0] = 0, 200, 400, 800, 1200, 1600, 2000, 3000, 4000, 5000 }
local kWaveScorePointsSize = 10
local kBeamSpeedPxPerSec = 1.25 / kSimStepSec
local kScoreSpeedPxPerSec = 3.0 / kSimStepSec
local kScoreColourStopPx = -20.0

local MicrowaveBeam = {}
MicrowaveBeam.__index = MicrowaveBeam

function MicrowaveBeam.new()
	local m = setmetatable({}, MicrowaveBeam)
	m:reset()
	-- Members reset() leaves alone keep their C++ defaults.
	m.speed_px_per_sec_ = 0.0
	m.last_scroll_px_ = 0.0
	m.score_lead_steps_ = 0
	return m
end

function MicrowaveBeam:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	return setmetatable(c, MicrowaveBeam)
end

function MicrowaveBeam:reset()
	self.active_ = false
	self.at_right_edge_ = false
	self.score_holds_first_step_ = false
	self.score_from_right_edge_ = false
	self.start_wx_ = 0.0
	self.wx_ = 0.0
	self.uy_ = 224.0
	self.dir_ = -1
	self.speed_px_per_sec_ = kBeamSpeedPxPerSec
	self.age_sec_ = 0.0
	self.score_active_ = false
	self.score_dir_ = -1
	self.score_count_idx_ = 1
	self.score_has_goro_ = false
	self.score_wx_ = 0.0
	self.score_uy_ = 230.0
	self.score_age_sec_ = 0.0
	self.score_scroll_px_ = 0.0
	self.score_slot1_active_ = false
	self.score_slot2_active_ = false
end

function MicrowaveBeam:set_speed(v) self.speed_px_per_sec_ = v end
function MicrowaveBeam:speed_px_per_sec()
	return self.speed_px_per_sec_ > 0.0 and self.speed_px_per_sec_ or kBeamSpeedPxPerSec
end
function MicrowaveBeam:is_active() return self.active_ end
function MicrowaveBeam:is_score_active() return self.score_active_ end
function MicrowaveBeam:dir() return self.dir_ end
function MicrowaveBeam:wx() return self.wx_ end
function MicrowaveBeam:uy() return self.uy_ end

function MicrowaveBeam:fire(wx, uy, dir)
	self.active_ = true
	self.at_right_edge_ = false
	self.score_holds_first_step_ = false
	self.last_scroll_px_ = -1.0e9
	self.start_wx_ = wx
	self.uy_ = uy
	self.dir_ = (dir >= 0) and 1 or -1
	self.age_sec_ = 0.0
	self.wx_ = wx
end

-- A world can reuse its own result. Other callers get an independent event.
function MicrowaveBeam:update(dt_sec, scroll_px, events)
	local res = events or {}
	res.beam_finished = false
	if dt_sec <= 0.0 then
		return res
	end
	if self.active_ then
		local v = self:speed_px_per_sec()
		if self.at_right_edge_ then
			self.at_right_edge_ = false
			self.active_ = false
			res.beam_finished = true
			return res
		end
		local prev_scroll_px = self.last_scroll_px_
		self.last_scroll_px_ = scroll_px
		if floor(self.wx_ - 1.0 + 1e-6) + 18.0 < prev_scroll_px then
			self.active_ = false
			self.score_holds_first_step_ = true
			res.beam_finished = true
			return res
		end
		self.age_sec_ = self.age_sec_ + dt_sec
		self.wx_ = self.start_wx_ + self.dir_ * (self.age_sec_ * v)
		if self.wx_ >= scroll_px + kRefW + 1.0 - 1e-6 then
			self.at_right_edge_ = true
		end
	end
	if self.score_active_ then
		self.score_scroll_px_ = scroll_px
		if not self.score_holds_first_step_
			and not (self.score_dir_ < 0 and self.score_wx_ - scroll_px <= kScoreColourStopPx + 1e-6)
			and not (self.score_dir_ > 0 and self.score_wx_ - scroll_px >= kRefW) then
			self.score_age_sec_ = self.score_age_sec_ + dt_sec
		end
		if self.score_from_right_edge_ then
			self.score_from_right_edge_ = false
			self.score_wx_ = scroll_px + kRefW - 1.0
		end
		if self.score_holds_first_step_ then
			self.score_holds_first_step_ = false
		else
			self.score_wx_ = self.score_wx_ + self.score_dir_ * kScoreSpeedPxPerSec * dt_sec
		end
		if self.score_dir_ < 0 then
			local right_edge = scroll_px + kRefW
			if not self.score_slot1_active_ and (right_edge - self.score_wx_) >= 13.0 then
				self.score_slot1_active_ = true
			end
			if self.score_has_goro_ and self.score_slot1_active_ and not self.score_slot2_active_
				and (right_edge - (self.score_wx_ + 16.0)) >= 13.0 then
				self.score_slot2_active_ = true
			end
			local rightmost_wx = self.score_wx_
			if self.score_slot2_active_ then
				rightmost_wx = self.score_wx_ + 32.0
			elseif self.score_slot1_active_ then
				rightmost_wx = self.score_wx_ + 16.0
			end
			if rightmost_wx + 17.0 < scroll_px then
				self.score_active_ = false
			end
		else
			local from_left = self.score_wx_ - scroll_px
			if not self.score_slot1_active_ and (from_left >= 13.0 or from_left < 0.0) then
				self.score_slot1_active_ = true
			end
			local from_left2 = (self.score_wx_ - 16.0) - scroll_px
			if self.score_has_goro_ and self.score_slot1_active_ and not self.score_slot2_active_
				and (from_left2 >= 13.0 or from_left2 < 0.0) then
				self.score_slot2_active_ = true
			end
			local leftmost_wx = self.score_wx_
			if self.score_slot2_active_ then
				leftmost_wx = self.score_wx_ - 32.0
			elseif self.score_slot1_active_ then
				leftmost_wx = self.score_wx_ - 16.0
			end
			if leftmost_wx > scroll_px + kRefW then
				self.score_active_ = false
			end
		end
	end
	return res
end

function MicrowaveBeam:hits_cat(cat_wx, cat_uy, scroll_px, live_cat)
	if live_cat == nil then
		live_cat = true
	end
	if not self.active_ then
		return false
	end
	if self.wx_ + 17.0 < scroll_px or self.wx_ > scroll_px + kRefW then
		return false
	end
	if not live_cat then
		return cat_uy >= self.uy_ - 12.0 and cat_uy <= self.uy_ + 28.0 and abs(self.wx_ - cat_wx) <= 13.0
	end
	local v = self:speed_px_per_sec()
	local wave_x = floor(self.wx_ + self.dir_ * v * kSimStepSec - 1.0 + 1e-6)
	local cat_x = floor(cat_wx - 1.0 + 1e-6)
	return cat_uy >= self.uy_ - 12.0 - 1e-6 and cat_uy <= self.uy_ + 28.0 + 1e-6 and abs(wave_x - cat_x) <= 15.0
end

function MicrowaveBeam:start_score_popup(swept_count, goro_included, scroll_px)
	if swept_count <= 0 then
		return 0
	end
	local idx = min(swept_count, kWaveScorePointsSize - 1)
	local pts = kWaveScorePoints[idx] * (goro_included and 2 or 1)
	self.score_active_ = true
	self.score_dir_ = (self.dir_ >= 0) and -1 or 1
	self.score_count_idx_ = idx
	self.score_has_goro_ = goro_included
	self.score_uy_ = self.uy_ + 6.0
	self.score_age_sec_ = 0.0
	self.score_lead_steps_ = imod(trunc(floor(self.age_sec_ / kSimStepSec + 1e-6)) - (self.dir_ > 0 and 1 or 0), 12)
	self.score_scroll_px_ = scroll_px
	self.score_slot1_active_ = false
	self.score_slot2_active_ = false
	self.score_wx_ = self.wx_ - 1.0
	self.score_from_right_edge_ = self.dir_ > 0
	return pts
end

function MicrowaveBeam:emit_draw(out, cam, paused)
	if self.active_ then
		local sx = cam:sprite_to_screen_x(self.wx_)
		if sx + 16.0 > 0.0 and sx < kRefW then
			local age_steps = trunc(floor(self.age_sec_ / kSimStepSec + 1e-6))
			local cmd = draw_commands.image_cmd(out)
			cmd.image = "sprites/microwave"
			cmd.frame_index = imod(idiv(age_steps, 4), 3)
			cmd.motion_sec = self.age_sec_
			cmd.motion_held = paused or age_steps == 0
			cmd.frame_w = 16
			cmd.rel_x = floor(sx + 1e-6) / kRefW
			cmd.rel_y = cam.to_rel_y(self.uy_)
			cmd.flip_h = (self.dir_ > 0) and age_steps > 0
			out.sprites[#out.sprites + 1] = cmd
		end
	end
	if self.score_active_ then
		local age_int = trunc(floor(self.score_age_sec_ / kSimStepSec + 1e-6))
		local color_variant = imod(idiv(age_int + self.score_lead_steps_, 4), 3)
		local score_uy = self.score_uy_
		local function emit_glyph(glyph_idx, glyph_wx)
			local sx = cam:sprite_to_screen_x(glyph_wx)
			if sx + 16.0 <= 0.0 or sx >= kRefW then
				return
			end
			local cmd = draw_commands.image_cmd(out)
			cmd.image = "sprites/wave_scores"
			cmd.frame_index = glyph_idx * 3 + color_variant
			cmd.frame_w = 16
			cmd.rel_x = lround(sx + 1e-6) / kRefW
			cmd.rel_y = cam.to_rel_y(score_uy)
			cmd.flip_h = false
			out.sprites[#out.sprites + 1] = cmd
		end
		local wx = self.score_wx_
		if self.score_dir_ < 0 then
			emit_glyph(self.score_count_idx_, wx)
			if self.score_slot1_active_ then
				emit_glyph(0, wx + 16.0)
			end
			if self.score_has_goro_ and self.score_slot2_active_ then
				emit_glyph(11, wx + 32.0)
			end
		elseif self.score_has_goro_ then
			emit_glyph(11, wx)
			if self.score_slot1_active_ then
				emit_glyph(0, wx - 16.0)
			end
			if self.score_slot2_active_ then
				emit_glyph(self.score_count_idx_, wx - 32.0)
			end
		else
			emit_glyph(0, wx)
			if self.score_slot1_active_ then
				emit_glyph(self.score_count_idx_, wx - 16.0)
			end
		end
	end
end

return MicrowaveBeam
