local numeric = require "mappy.support.numeric"
local constants = require "mappy.core.constants"
local lround = numeric.lround
local REF_W, REF_H = constants.kRefW, constants.kRefH
local atlas = require "generated.atlas_map"
local SCALE = atlas.render_scale or 1
local Trampolines = {}

-- Trampolines use one column per target pixel, at the original thickness.
local function eval_parabola(abs_dip)
	local k1, k2 = 1.0 / 3.0, 2.0 / 3.0
	if abs_dip <= 1e-6 then
		return 0.0, 0.0
	elseif abs_dip <= k1 then
		local t = abs_dip / k1
		return -0.05 * t, 1.70 * t
	elseif abs_dip <= k2 then
		local t = (abs_dip - k1) / (k2 - k1)
		return -0.05 + (-0.35 - (-0.05)) * t, 1.70 + (4.25 - 1.70) * t
	end
	local t = (abs_dip - k2) / (1.0 - k2)
	return -0.35 + (0.95 - (-0.35)) * t, 4.25 + (4.80 - 4.25) * t
end

local function parabola(dip)
	local y, depth = eval_parabola(math.abs(dip))
	if dip < 0 then return -y, -depth end
	return y, depth
end

function Trampolines.draw(batch, cmds, fraction)
	local moving = false
	local white = atlas.white
	local abs = math.abs
	for _, cmd in ipairs(cmds) do
		local span_px = lround(cmd.rel_w * REF_W)
		-- Only a stationary, intact strip is guaranteed to be flat for the whole step.
		if span_px > 0 and cmd.dip == 0 and not cmd.previous_dip and not cmd.torn then
			local x, y = lround(cmd.rel_x * REF_W), lround(cmd.rel_y * REF_H)
			local c = cmd.color
			batch:quad(x, y, x + span_px, y + 1, white.x, white.y, white.w, white.h,
				false, false, c.r, c.g, c.b, 255)
		elseif span_px > 0 then
			local y0, d = parabola(cmd.previous_dip or cmd.dip)
			local y1, d1
			if cmd.previous_dip then
				moving = true
				y1, d1 = parabola(cmd.dip)
			end
			local columns = span_px * SCALE
			local half_w = 0.5 * columns
			local center = 0.5 * (columns - 1)
			local left = lround(cmd.rel_x * REF_W)
			local c = cmd.color
			local top = lround(cmd.rel_y * REF_H)
			-- At 4x, merge consecutive columns that match at both ends of the
			-- step. The same runs then work for every interpolation fraction.
			local first, from, to = 0
			for i = 0, columns do
				local a, b
				if i < columns then
					if cmd.torn then
						if i < 2 * SCALE or i >= columns - 2 * SCALE then a = 0 end
					else
						local u = abs((i - center) / half_w)
						local curve = 1.0 - u * u
						a = numeric.round((y0 + d * curve) * SCALE)
						if y1 then b = numeric.round((y1 + d1 * curve) * SCALE) end
					end
				end
				-- A gap or the end of the strip flushes the last visible run.
				if SCALE < 4 or a ~= from or b ~= to then
					if from then
						local dy = to and from + (to - from) * fraction or from
						local py = top + dy / SCALE
						batch:quad(left + first / SCALE, py, left + i / SCALE, py + 1,
							white.x, white.y, white.w, white.h, false, false, c.r, c.g, c.b, 255)
					end
					first, from, to = i, a, b
				end
			end
		end
	end
	return moving
end

return Trampolines
