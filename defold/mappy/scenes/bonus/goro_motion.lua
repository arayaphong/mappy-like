-- Goro's flight in the last shaft. The scene advances the reveal clock and queues sounds.
local course = require "mappy.scenes.bonus.course"
local rules = require "mappy.scenes.bonus.rules"
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local abs, min, max = math.abs, math.min, math.max

local M = {}
local kStepDy = rules.kShaftSpeedPxPerSec * kSimStepSec
local kBalloonReachX = 16.0

function M.reset_position(self)
	self.goro_wx_ = course.kGoroStartWx
	self.goro_uy_ = course.kGoroStartUy
end

function M.start(self)
	M.reset_position(self)
	self.goro_motion_ = "rise"
end

local function pop_red_balloons(self)
	local count = 0
	for _, b in ipairs(self.balloons_) do
		if not b.popped and not b.is_goro and abs(b.wx - self.goro_wx_) < kBalloonReachX
			and abs(b.uy - self.goro_uy_) <= rules.kBalloonHitDy then
			b.popped = true
			count = count + 1
		end
	end
	return count
end

-- Report the movement just completed. The apex still counts as a rising step.
function M.step(self)
	if self.goro_motion_ == "rise" then
		local top, broken = course.goro_limit(self.trampolines_)
		self.goro_uy_ = max(top, self.goro_uy_ - kStepDy)
		local popped = broken and pop_red_balloons(self) or 0
		if self.goro_uy_ <= top then self.goro_motion_ = "fall" end
		return "rise", popped
	end

	self.goro_uy_ = min(course.kShaftBottom, self.goro_uy_ + kStepDy)
	if self.goro_uy_ >= course.kShaftBottom then return "fell_out" end
	return "fall"
end

return M
