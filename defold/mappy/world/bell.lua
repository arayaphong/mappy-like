-- a bell above an outer shaft (rounds 8-10).
-- State is one of "hanging", "falling", "gone" (the C++ state_name text).

local constants = require "mappy.core.constants"
local draw_commands = require "mappy.core.draw_commands"

local kRefW = constants.kRefW
local abs, floor = math.abs, math.floor

local kReachUy = 44.0
local kReachHalfWidth = 4.0
local kMappyToCatX = 2.0
local kSwingSteps = 60
local kFirstSwingExtraSteps = 1
local kFallPxPerStep = 4.0
local kGoneUy = 272.0
local kHitHalfSize = 15.0

local Bell = {}
Bell.__index = Bell

function Bell.new(def)
	return setmetatable({
		state_ = "hanging",
		wx_ = def.wx,
		uy_ = def.uy,
		swing_steps_ = -kFirstSwingExtraSteps,
		picture_ = 0,
		dropped_ = false,
	}, Bell)
end

function Bell:copy()
	local c = {}
	for k, v in pairs(self) do
		c[k] = v
	end
	return setmetatable(c, Bell)
end

-- Omit the player position to advance the bell without triggering a drop.
function Bell:step(mappy_wx, mappy_uy)
	self.dropped_ = false
	if self.state_ == "hanging" then
		if mappy_wx ~= nil and mappy_uy <= kReachUy + 1e-6
			and abs(mappy_wx + kMappyToCatX - self.wx_) <= kReachHalfWidth + 1e-6 then
			self.state_ = "falling"
			return
		end
		self.swing_steps_ = self.swing_steps_ + 1
		if self.swing_steps_ >= kSwingSteps then
			self.swing_steps_ = 0
			self.picture_ = bit.bxor(self.picture_, 1)
		end
	elseif self.state_ == "falling" then
		self.uy_ = self.uy_ + kFallPxPerStep
		if self.uy_ >= kGoneUy - 1e-6 then
			self.state_ = "gone"
		else
			self.dropped_ = true
		end
	end
end

-- The cat counts by whole pixels, as in the original.
function Bell:hits(cat_wx, cat_uy)
	return self.dropped_ and abs(self.uy_ - floor(cat_uy + 1e-6)) <= kHitHalfSize
		and abs(self.wx_ - floor(cat_wx + 1e-6)) <= kHitHalfSize
end

function Bell:state() return self.state_ end
function Bell:state_name() return self.state_ end
function Bell:wx() return self.wx_ end
function Bell:uy() return self.uy_ end
function Bell:picture() return self.picture_ end

function Bell:emit_draw(out, cam, paused)
	if self.state_ == "gone" then
		return
	end
	local sx = cam:sprite_to_screen_x(self.wx_)
	if sx + 16.0 <= 0.0 or sx >= kRefW then
		return
	end
	local cmd = draw_commands.image_cmd(out)
	cmd.image = "sprites/bell"
	cmd.frame_index = self.picture_
	cmd.motion_sec = (self.picture_ * kSwingSteps + math.max(0, self.swing_steps_)) * constants.kSimStepSec
	cmd.motion_held = paused or self.state_ ~= "hanging" or self.swing_steps_ < 0
	cmd.frame_w = 16
	cmd.rel_x = sx / kRefW
	cmd.rel_y = cam.to_rel_y(self.uy_)
	out.sprites[#out.sprites + 1] = cmd
end

return Bell
