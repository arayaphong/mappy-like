-- Port of reimpl/src/world/trampoline.hpp / trampoline.cpp: a trampoline (bounce fatigue
-- green -> blue -> yellow -> red -> torn) and one actor's dip on it (TrampolineDipPath).

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"
local numeric = require "mappy.support.numeric"

local kRefW = constants.kRefW
local colors = constants.colors
local clamp = numeric.clamp
local bor = bit.bor
local floor = math.floor

local M = {}

local kDipWave = {
	[0] = 0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0, 1.0 / 3.0,
	0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0,
}

local Trampoline = {}
Trampoline.__index = Trampoline
Trampoline.kBouncerMappy = 1
Trampoline.kBouncerCat = 2
M.Trampoline = Trampoline

local kBouncerMappy, kBouncerCat = 1, 2

function Trampoline.new(wx, uy, width)
	return setmetatable({
		wx_ = wx,
		uy_ = uy,
		width_ = width,
		bounce_count_ = 0,
		torn_ = false,
		frame_ = 0,
		bouncer_ = 0,
		shape_frame_ = 0,
		claim_pending_ = false,
	}, Trampoline)
end

function Trampoline:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	return setmetatable(c, Trampoline)
end

function Trampoline:increment_bounce()
	if self.bounce_count_ < 4 then
		self.bounce_count_ = self.bounce_count_ + 1
	end
	if self.bounce_count_ >= 4 then
		self.torn_ = true
	end
end

function Trampoline:reset_round()
	self.frame_ = 0
	self.bouncer_ = 0
	self.shape_frame_ = 0
	self.previous_shape_ = nil
	self:reset_bounce()
end

function Trampoline:reset_bounce()
	self.bounce_count_ = 0
	self.torn_ = false
end

function Trampoline:on_fall_out_miss() self.bounce_count_ = 0 end
function Trampoline:frame() return self.frame_ end
function Trampoline:bouncer() return self.bouncer_ end
function Trampoline:claim_next_step() self.claim_pending_ = true end
function Trampoline:hold_for_mappy() self.bouncer_ = kBouncerMappy end
function Trampoline:is_broken() return self.bounce_count_ >= 4 end
function Trampoline:bounce_count() return self.bounce_count_ end
function Trampoline:wx() return self.wx_ end
function Trampoline:uy() return self.uy_ end
function Trampoline:width() return self.width_ end

function Trampoline:frame_after_task()
	if self.bouncer_ == 0 then
		return self.frame_
	end
	return self.frame_ >= 10 and 0 or self.frame_ + 1
end

function Trampoline:apply_pending_claim()
	local claimed = false
	if self.claim_pending_ then
		self.claim_pending_ = false
		claimed = self.bouncer_ == 0
		self:claim(false)
	end
	return claimed
end

function Trampoline:claim(mappy)
	if not mappy and self.bouncer_ ~= 0 then
		return
	end
	self.bouncer_ = mappy and kBouncerMappy or kBouncerCat
	self.frame_ = 1
end

function Trampoline:break_under_mappy()
	self.bouncer_ = kBouncerMappy
	self.frame_ = 11
	self.torn_ = true
end

function Trampoline:task_step()
	self.previous_shape_ = self.shape_frame_
	if self.bouncer_ == 0 then
		return false
	end
	local sound = self.frame_ == 3
	self.shape_frame_ = self.frame_
	if self.frame_ >= 10 then
		if self.bouncer_ == kBouncerMappy then
			self:increment_bounce()
		end
		self.frame_ = 0
		self.bouncer_ = 0
	else
		self.frame_ = self.frame_ + 1
	end
	return sound
end

function Trampoline:current_color()
	local c
	if self.torn_ then
		c = colors.kRed
	elseif self.bounce_count_ == 0 then
		c = colors.kGreen
	elseif self.bounce_count_ == 1 then
		c = colors.kBlue
	elseif self.bounce_count_ == 2 then
		c = colors.kYellow
	else
		c = colors.kRed
	end
	return draw_commands.rgb(c.r, c.g, c.b)
end

function Trampoline:emit_draw(out, cam, running)
	local sx = cam:world_to_screen_x(self.wx_)
	if sx + self.width_ <= 0.0 or sx >= kRefW then
		return
	end
	local cmd = draw_commands.trampoline_cmd()
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(self.uy_)
	cmd.rel_w = self.width_ / kRefW
	cmd.torn = self.torn_ or self.shape_frame_ == 11
	cmd.dip = cmd.torn and 0.0 or kDipWave[clamp(self.shape_frame_, 0, 10)]
	-- Only the renderer samples between beats. Keep the simulation and trace at the current dip.
	if running and not cmd.torn and self.previous_shape_ ~= self.shape_frame_ then
		cmd.previous_dip = kDipWave[self.previous_shape_]
	end
	cmd.color = self:current_color()
	out.bg_trampolines[#out.bg_trampolines + 1] = cmd
end

------------------------------------------------------------------------------------------------
-- TrampolineDipPath. Positions: "odd", "odd_check", "odd_claim_check", "claim", "sink3",
-- "sink2", "sink1", "rise", "late1", "late2".
local DipPath = {}
DipPath.__index = DipPath
M.TrampolineDipPath = DipPath

function DipPath.new()
	return setmetatable({ at_ = "odd" }, DipPath)
end

function DipPath:copy()
	return setmetatable({ at_ = self.at_ }, DipPath)
end

local kPath = {
	[0] = "odd", "sink3", "sink3", "claim", "sink2", "sink1",
	"sink1", "rise", "late1", "late1", "odd", "odd",
}

function DipPath:begin(tr, early)
	local trampoline_frame = early and tr:frame_after_task() or tr:frame()
	self.at_ = kPath[clamp(trampoline_frame, 0, 11)]
end

-- Returns a fresh {uy, ended, fell_through}.
function DipPath:step(tr, mappy, uy, early)
	local frame = early and tr:frame_after_task() or tr:frame()
	local out = { uy = 0.0, ended = false, fell_through = false }
	local whole = floor(uy + 1e-9)
	local frac = uy - whole
	while true do
		local at = self.at_
		if at == "odd" then
			whole = bor(whole, 1) + 0.0
			self.at_ = "odd_check"
			out.uy = whole + frac
			return out
		elseif at == "odd_check" then
			if frame ~= 0 then
				self.at_ = "sink3"
			else
				whole = whole + 2.0
				self.at_ = "odd_claim_check"
				out.uy = whole + frac
				return out
			end
		elseif at == "odd_claim_check" then
			self.at_ = (frame ~= 0) and "sink2" or "claim"
		elseif at == "claim" then
			if not mappy and tr:bouncer() == 0 and tr:bounce_count() >= 4 then
				out.fell_through = true
				out.uy = whole + frac
				return out
			end
			if early then
				tr:claim_next_step()
			else
				tr:claim(mappy)
			end
			self.at_ = "sink2"
		elseif at == "sink3" or at == "sink2" or at == "sink1" then
			whole = whole + 2.0
			if mappy then
				tr:hold_for_mappy()
			end
			self.at_ = (at == "sink3") and "sink2" or (at == "sink2") and "sink1" or "rise"
			out.uy = whole + frac
			return out
		elseif at == "rise" then
			if mappy then
				tr:hold_for_mappy()
			end
			out.ended = true
			out.uy = whole + frac
			return out
		else -- late1 / late2
			whole = whole + 2.0
			self.at_ = (at == "late1") and "late2" or "claim"
			out.uy = whole + frac
			return out
		end
	end
end

return M
