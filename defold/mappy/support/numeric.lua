-- Number helpers that give the results of the C++ game (reimpl/) bit for bit.
-- Lua numbers are doubles; these stand in for the C++ integer conversions and rounding.
-- Rules for using them: docs/defold-port-plan.md, section 6.

local floor = math.floor
local ceil = math.ceil
local fmod = math.fmod

local M = {}

-- static_cast<int>(x) from a double: towards zero.
function M.trunc(x)
	if x >= 0 then
		return floor(x)
	end
	return ceil(x)
end

-- a / b for C++ ints: the quotient towards zero. Exact for 32-bit operands.
function M.idiv(a, b)
	local q = a / b
	if q >= 0 then
		return floor(q)
	end
	return ceil(q)
end

-- a % b for C++ ints: the remainder takes the sign of a (Lua's % takes the sign of b).
function M.imod(a, b)
	return fmod(a, b)
end

-- std::lround / std::round: halves away from zero. x - floor(x) is exact for doubles, so the
-- halfway test is exact too (floor(x + 0.5) is not: it fails at 0.49999999999999994).
function M.lround(x)
	if x >= 0 then
		local r = floor(x)
		if x - r >= 0.5 then
			r = r + 1
		end
		return r
	end
	local r = floor(-x)
	if -x - r >= 0.5 then
		r = r + 1
	end
	return -r
end

M.round = M.lround

-- std::clamp(v, lo, hi), in the order of its comparisons.
function M.clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if hi < v then
		return hi
	end
	return v
end

return M
