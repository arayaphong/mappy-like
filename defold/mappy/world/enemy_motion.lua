-- Shared movement paths for the cats and Gosenzo. Each actor decides when to
-- enter and leave a movement. Only the displacement depends on these samples.
local kSimStepSec = require("mappy.core.constants").kSimStepSec
local clamp = require("mappy.support.numeric").clamp
local floor, min = math.floor, math.min

local M = {}

M.kHopDurationSec = 21.0 * kSimStepSec
M.kBounceDurationSec = 20.0 * kSimStepSec
M.kCeilingBounceDurationSec = 11.0 * kSimStepSec

function M.points(list)
	local out = {}
	for i, p in ipairs(list) do
		out[i] = { x = p[1], y = p[2] }
	end
	return out
end

local kHopArc = M.points({
	{ 0.0, 0.0 },
	{ 1.0, 0.0 }, { 1.0, -1.0 }, { 1.0, -2.0 }, { 2.0, -3.0 }, { 2.0, -4.0 },
	{ 3.0, -5.0 }, { 4.0, -6.0 }, { 5.0, -6.0 }, { 6.0, -7.0 }, { 7.0, -7.0 },
	{ 8.0, -7.0 }, { 9.0, -7.0 }, { 10.0, -7.0 }, { 11.0, -6.0 }, { 12.0, -6.0 },
	{ 13.0, -5.0 }, { 14.0, -4.0 }, { 14.0, -3.0 }, { 15.0, -2.0 }, { 15.0, -1.0 },
	{ 15.0, 0.0 },
})

local kBounceArc = M.points({
	{ 0.0, 0.0 },
	{ 1.0, -1.0 }, { 2.0, -2.0 }, { 3.0, -2.0 }, { 4.0, -3.0 }, { 5.0, -3.0 },
	{ 6.0, -4.0 }, { 7.0, -4.0 }, { 8.0, -4.0 }, { 9.0, -4.0 }, { 10.0, -4.0 },
	{ 11.0, -4.0 }, { 12.0, -3.0 }, { 13.0, -3.0 }, { 14.0, -3.0 }, { 15.0, -2.0 },
	{ 16.0, -1.0 }, { 16.0, 0.0 }, { 17.0, 1.0 }, { 17.0, 2.0 },
})

local kCeilingBounceDy = { 0.0, -2.0, -3.0, -4.0, -5.0, -5.0, -5.0, -5.0, -4.0, -3.0, -2.0, 0.0 }

-- samples is 1-based; sample_pos counts from 0 as in C++.
function M.interpolate_1d(samples, sample_pos)
	local n = #samples
	local clamped = clamp(sample_pos, 0.0, n - 1)
	local i0 = floor(clamped)
	if i0 + 1 >= n then
		return samples[n]
	end
	local frac = clamped - i0
	return samples[i0 + 1] + (samples[i0 + 2] - samples[i0 + 1]) * frac
end

function M.interpolate_2d(samples, sample_pos)
	local n = #samples
	local clamped = clamp(sample_pos, 0.0, n - 1)
	local i0 = floor(clamped)
	if i0 + 1 >= n then
		return samples[n]
	end
	local frac = clamped - i0
	local a, b = samples[i0 + 1], samples[i0 + 2]
	return { x = a.x + (b.x - a.x) * frac, y = a.y + (b.y - a.y) * frac }
end

function M.hop(seconds)
	local t = min(1.0, seconds / M.kHopDurationSec)
	return M.interpolate_2d(kHopArc, t * (#kHopArc - 1))
end

function M.bounce(seconds)
	return M.interpolate_2d(kBounceArc, seconds / kSimStepSec)
end

function M.ceiling_bounce_dy(seconds)
	local t = min(1.0, seconds / M.kCeilingBounceDurationSec)
	return M.interpolate_1d(kCeilingBounceDy, t * (#kCeilingBounceDy - 1))
end

return M
